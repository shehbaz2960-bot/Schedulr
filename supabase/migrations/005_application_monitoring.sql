-- Add name-based monitoring without changing existing PID tasks or device credentials.
begin;
alter table public.monitoring_tasks
  add column monitoring_mode text not null default 'process',
  alter column pid drop not null,
  alter column started_ms drop not null;
alter table public.monitoring_tasks add constraint monitoring_tasks_target_shape check (
  (monitoring_mode = 'process' and pid is not null and started_ms is not null) or
  (monitoring_mode = 'application' and pid is null and started_ms is null)
);

create function public.add_application_monitoring_task(
  p_task_name text, p_task_type text, p_process_name text, p_allow_wait boolean default false
) returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); d public.monitoring_devices%rowtype; exe text := lower(trim(p_process_name)); tid uuid;
begin
  if uid is null then raise exception 'Sign in required' using errcode='42501'; end if;
  if p_task_name is null or char_length(trim(p_task_name)) not between 1 and 80 or
     p_task_type is null or exe is null or char_length(exe) not between 1 and 160 or
     strpos(exe, '/') > 0 or strpos(exe, chr(92)) > 0 or exe ~ '[[:cntrl:]]' or exe = '(unknown)' or
     p_allow_wait is null or (p_allow_wait and (char_length(exe) <= 4 or right(exe,4) <> '.exe')) then
    raise exception 'Invalid task or executable name' using errcode='22023';
  end if;
  -- Serialize all task additions with the existing PID-task RPC.
  select * into d from public.monitoring_devices where user_id=uid for update;
  if not found or not d.connected or d.last_seen_at is null or
     clock_timestamp()-d.last_seen_at > interval '20 seconds' or
     jsonb_typeof(d.snapshot->'process_catalog') is distinct from 'array' then
    raise exception 'Start the paired agent with process sharing first' using errcode='22023';
  end if;
  if not p_allow_wait and not exists (
    select 1 from jsonb_array_elements(d.snapshot->'process_catalog') as x(item)
      where lower(item->>'name')=exe
  ) then raise exception 'Application is no longer observable; refresh' using errcode='22023'; end if;
  if (select count(*) from public.monitoring_tasks where user_id=uid) >= 30 then
    raise exception 'Remove an old task first (30 task limit)' using errcode='22023';
  end if;
  insert into public.monitoring_tasks(user_id,device_id,paired_at,task_name,task_type,pid,started_ms,process_name,monitoring_mode)
    values(uid,d.id,d.paired_at,trim(p_task_name),p_task_type,null,null,exe,'application') returning id into tid;
  return tid;
end $$;
revoke all on function public.add_application_monitoring_task(text,text,text,boolean) from public, anon, authenticated;
grant execute on function public.add_application_monitoring_task(text,text,text,boolean) to authenticated;
commit;
