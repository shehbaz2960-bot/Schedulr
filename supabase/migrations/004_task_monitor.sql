-- Task monitoring; preserves existing device credentials and simulator data.
begin;
create or replace function public.publish_monitoring_snapshot(p_device_id uuid, p_device_token text, p_snapshot jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  digest bytea;
  seen timestamptz;
  is_connected boolean;
  current_time_utc timestamptz;
  metric text;
  entry jsonb;
begin
  if p_device_id is null or p_device_token is null or p_device_token !~ '^[0-9a-f]{64}$' then
    raise exception 'Invalid device credentials' using errcode = '42501';
  end if;
  digest := sha256(convert_to(p_device_token, 'UTF8'));
  -- Reject unauthenticated attempts before acquiring a device row lock.
  if not exists (select 1 from schedulr_monitor_private.device_credentials c
    where c.device_id = p_device_id and c.token_hash = digest) then
    raise exception 'Invalid device credentials' using errcode = '42501';
  end if;
  select d.last_seen_at, d.connected into seen, is_connected
    from public.monitoring_devices d where d.id = p_device_id for update;
  -- Recheck after locking to handle pairing/revocation concurrent with a publish.
  if not found or not is_connected or not exists (
    select 1 from schedulr_monitor_private.device_credentials c
      where c.device_id = p_device_id and c.token_hash = digest) then
    raise exception 'Invalid device credentials' using errcode = '42501';
  end if;
  if p_snapshot is null or jsonb_typeof(p_snapshot) <> 'object' or octet_length(p_snapshot::text) > (case when p_snapshot ? 'process_catalog' then 524288 else 32768 end) then
    raise exception 'Invalid monitoring snapshot' using errcode = '22023';
  end if;
  if p_snapshot->>'schema_version' is distinct from '1' or p_snapshot->>'platform' is distinct from 'Windows' then
    raise exception 'Expected a version 1 Windows snapshot' using errcode = '22023';
  end if;
  foreach metric in array array['cpu_percent','memory_percent','disk_percent'] loop
    if jsonb_typeof(p_snapshot->metric) is distinct from 'number' then
      raise exception 'Invalid percentage: %', metric using errcode = '22023';
    end if;
    if (p_snapshot->>metric)::numeric not between 0 and 100 then
      raise exception 'Invalid percentage: %', metric using errcode = '22023';
    end if;
  end loop;
  foreach metric in array array['logical_cpu_percent','top_cpu','top_memory'] loop
    if jsonb_typeof(p_snapshot->metric) is distinct from 'array' then
      raise exception 'Invalid array: %', metric using errcode = '22023';
    end if;
    if jsonb_array_length(p_snapshot->metric) > (case when metric = 'logical_cpu_percent' then 1024 else 10 end) then
      raise exception 'Too many items: %', metric using errcode = '22023';
    end if;
  end loop;
  if p_snapshot ? 'process_catalog' then
    if jsonb_typeof(p_snapshot->'process_catalog') is distinct from 'array' or
       jsonb_typeof(p_snapshot->'process_ids') is distinct from 'array' or
       jsonb_typeof(p_snapshot->'catalog_truncated') is distinct from 'boolean' or
       jsonb_typeof(p_snapshot->'process_ids_complete') is distinct from 'boolean' then
      raise exception 'Invalid process catalog' using errcode = '22023';
    end if;
    if jsonb_array_length(p_snapshot->'process_catalog') > 1024 or jsonb_array_length(p_snapshot->'process_ids') > 8192 then
      raise exception 'Process catalog too large' using errcode = '22023';
    end if;
    for entry in select value from jsonb_array_elements(p_snapshot->'process_catalog') loop
      if jsonb_typeof(entry) is distinct from 'object' or
         jsonb_typeof(entry->'pid') is distinct from 'number' or
         coalesce(entry->>'pid','') !~ '^[1-9][0-9]{0,9}$' or
         jsonb_typeof(entry->'started_ms') is distinct from 'number' or
         coalesce(entry->>'started_ms','') !~ '^[0-9]{1,15}$' or
         jsonb_typeof(entry->'name') is distinct from 'string' or
         char_length(entry->>'name') not between 1 and 160 then
        raise exception 'Invalid process identity' using errcode = '22023';
      end if;
      foreach metric in array array['cpu_percent','memory_bytes','read_bytes_per_sec','write_bytes_per_sec'] loop
        if jsonb_typeof(entry->metric) is distinct from 'number' and jsonb_typeof(entry->metric) is distinct from 'null' then
          raise exception 'Invalid process metric' using errcode = '22023';
        end if;
        if jsonb_typeof(entry->metric) = 'number' and ((entry->>metric)::numeric < 0 or
          (entry->>metric)::numeric > case when metric = 'cpu_percent' then 100 else 1e18 end) then
          raise exception 'Invalid process metric range' using errcode = '22023';
        end if;
      end loop;
    end loop;
    for entry in select value from jsonb_array_elements(p_snapshot->'process_ids') loop
      if jsonb_typeof(entry) is distinct from 'number' or entry::text !~ '^[0-9]{1,10}$' then
        raise exception 'Invalid PID list' using errcode = '22023';
      end if;
    end loop;
  end if;
  current_time_utc := clock_timestamp();
  -- One latest snapshot, at most one write per three seconds per device.
  if seen is not null and current_time_utc - seen < interval '3 seconds' then
    return jsonb_build_object('accepted', false, 'reason', 'rate_limited');
  end if;
  update public.monitoring_devices set snapshot = p_snapshot, last_seen_at = current_time_utc
    where id = p_device_id;
  return jsonb_build_object('accepted', true, 'last_seen_at', current_time_utc);
end;
$$;


create table public.monitoring_tasks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  device_id uuid not null references public.monitoring_devices(id) on delete cascade,
  paired_at timestamptz not null,
  task_name text not null check (char_length(task_name) between 1 and 80),
  task_type text not null check (task_type in ('Download','Installation','Rendering','Compilation','Gaming','Virtualization','Background service','Custom')),
  pid bigint not null check (pid > 0),
  started_ms bigint not null check (started_ms >= 0),
  process_name text not null,
  state text not null default 'active' check (state in ('active','stopped','completed')),
  created_at timestamptz not null default clock_timestamp(),
  ended_at timestamptz
);
alter table public.monitoring_tasks enable row level security;
revoke all on public.monitoring_tasks from public, anon, authenticated;
grant select on public.monitoring_tasks to authenticated;
create policy monitoring_tasks_owner_read on public.monitoring_tasks for select to authenticated using (user_id = (select auth.uid()));
create index monitoring_tasks_user_idx on public.monitoring_tasks(user_id);

create function public.add_monitoring_task(p_task_name text,p_task_type text,p_pid bigint,p_started_ms bigint)
returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); d public.monitoring_devices%rowtype; item jsonb; tid uuid;
begin
  if uid is null then raise exception 'Sign in required' using errcode='42501'; end if;
  select * into d from public.monitoring_devices where user_id=uid for update;
  if not found or not d.connected or d.last_seen_at is null or clock_timestamp()-d.last_seen_at > interval '20 seconds' then
    raise exception 'Start the paired agent first' using errcode='22023';
  end if;
  if p_task_name is null or char_length(trim(p_task_name)) not between 1 and 80 or p_task_type is null or p_pid is null or p_started_ms is null then
    raise exception 'Invalid task details' using errcode='22023';
  end if;
  select value into item from jsonb_array_elements(coalesce(d.snapshot->'process_catalog','[]'::jsonb))
    where value->>'pid'=p_pid::text and value->>'started_ms'=p_started_ms::text limit 1;
  if not found then raise exception 'Process is no longer available; refresh' using errcode='22023'; end if;
  if (select count(*) from public.monitoring_tasks where user_id=uid) >= 30 then
    raise exception 'Remove an old task first (30 task limit)' using errcode='22023';
  end if;
  insert into public.monitoring_tasks(user_id,device_id,paired_at,task_name,task_type,pid,started_ms,process_name)
    values(uid,d.id,d.paired_at,trim(p_task_name),p_task_type,p_pid,p_started_ms,item->>'name') returning id into tid;
  return tid;
end $$;

create function public.change_monitoring_task(p_task_id uuid,p_action text)
returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Sign in required' using errcode='42501'; end if;
  if p_action = 'delete' then
    delete from public.monitoring_tasks where id=p_task_id and user_id=uid;
  elsif p_action in ('stopped','completed') then
    update public.monitoring_tasks set state=p_action,ended_at=clock_timestamp()
      where id=p_task_id and user_id=uid and state='active';
  else raise exception 'Invalid task action' using errcode='22023';
  end if;
  if not found then raise exception 'Task not found or already ended' using errcode='42501'; end if;
end $$;
revoke all on function public.add_monitoring_task(text,text,bigint,bigint) from public, anon, authenticated;
revoke all on function public.change_monitoring_task(uuid,text) from public, anon, authenticated;
grant execute on function public.add_monitoring_task(text,text,bigint,bigint) to authenticated;
grant execute on function public.change_monitoring_task(uuid,text) to authenticated;
commit;
