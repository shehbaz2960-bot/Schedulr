-- Schedulr Windows monitoring, one device per account, latest snapshot only.
-- Run after 001_initial_schema.sql. No existing simulator objects are changed.
begin;

create schema if not exists schedulr_monitor_private;
revoke all on schema schedulr_monitor_private from public, anon, authenticated;

create table public.monitoring_devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  device_name text not null check (char_length(device_name) between 1 and 80),
  connected boolean not null default true,
  paired_at timestamptz not null default now(),
  last_seen_at timestamptz,
  snapshot jsonb,
  check (snapshot is null or jsonb_typeof(snapshot) = 'object')
);
alter table public.monitoring_devices enable row level security;
revoke all on public.monitoring_devices from public, anon, authenticated;
grant select on public.monitoring_devices to authenticated;
create policy monitoring_devices_owner_read on public.monitoring_devices
  for select to authenticated using (user_id = (select auth.uid()));

-- Tokens are never part of the readable/realtime row. Only their hashes persist.
create table schedulr_monitor_private.device_credentials (
  device_id uuid primary key references public.monitoring_devices(id) on delete cascade,
  token_hash bytea not null check (octet_length(token_hash) = 32)
);
alter table schedulr_monitor_private.device_credentials enable row level security;
revoke all on schedulr_monitor_private.device_credentials from public, anon, authenticated;

-- Explicit authenticated pairing (or replacement). The plaintext token is
-- returned once; replacing a device invalidates the previous token.
create function public.pair_monitoring_device(p_device_name text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  did uuid;
  token text := replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', '');
begin
  if uid is null then raise exception 'Sign in required' using errcode = '42501'; end if;
  if p_device_name is null or char_length(trim(p_device_name)) not between 1 and 80 then
    raise exception 'Enter a device name of 1 to 80 characters' using errcode = '22023';
  end if;
  insert into public.monitoring_devices (user_id, device_name)
    values (uid, trim(p_device_name))
    on conflict (user_id) do update set device_name = excluded.device_name,
      connected = true, paired_at = clock_timestamp(), last_seen_at = null, snapshot = null
    returning id into did;
  insert into schedulr_monitor_private.device_credentials (device_id, token_hash)
    values (did, sha256(convert_to(token, 'UTF8')))
    on conflict (device_id) do update set token_hash = excluded.token_hash;
  return jsonb_build_object('device_id', did, 'device_token', token);
end;
$$;

-- The agent uses a publishable API key and a scoped device token, not a user's
-- password or a service-role key. It can submit only its paired device's data.
create function public.publish_monitoring_snapshot(p_device_id uuid, p_device_token text, p_snapshot jsonb)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  digest bytea;
  seen timestamptz;
  is_connected boolean;
  current_time_utc timestamptz;
  metric text;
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
  if p_snapshot is null or jsonb_typeof(p_snapshot) <> 'object' or octet_length(p_snapshot::text) > 32768 then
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

-- Disconnect invalidates the token immediately and clears the latest telemetry.
-- Keep the device row so subscribers receive an UPDATE, not a DELETE event.
create function public.disconnect_monitoring_device()
returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid(); did uuid;
begin
  if uid is null then raise exception 'Sign in required' using errcode = '42501'; end if;
  update public.monitoring_devices set connected = false, snapshot = null, last_seen_at = null
    where user_id = uid returning id into did;
  if did is not null then
    delete from schedulr_monitor_private.device_credentials where device_id = did;
  end if;
end;
$$;

revoke all on function public.pair_monitoring_device(text) from public, anon, authenticated;
revoke all on function public.disconnect_monitoring_device() from public, anon, authenticated;
revoke all on function public.publish_monitoring_snapshot(uuid,text,jsonb) from public, anon, authenticated;
grant execute on function public.pair_monitoring_device(text) to authenticated;
grant execute on function public.disconnect_monitoring_device() to authenticated;
grant execute on function public.publish_monitoring_snapshot(uuid,text,jsonb) to anon, authenticated;

-- Only the owner-readable table is published, never credentials.
do $$ begin
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime'
    and schemaname='public' and tablename='monitoring_devices') then
    alter publication supabase_realtime add table public.monitoring_devices;
  end if;
end $$;
commit;
