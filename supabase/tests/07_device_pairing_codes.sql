-- Run the entire script after migration 006. All fixture rows are rolled back.
begin;

insert into auth.users (id, email) values
  ('f8b3f7c1-6a44-48b9-8a19-2bd0d1123407', 'schedulr-pairing-test@example.invalid');

set local role authenticated;
select set_config('request.jwt.claim.sub', 'f8b3f7c1-6a44-48b9-8a19-2bd0d1123407', true);

do $$
declare
  issued jsonb;
  code text;
begin
  issued := public.create_monitoring_pairing_code('Pairing Test PC');
  code := issued->>'pairing_code';
  if code !~ '^[0-9A-F]{16}$' then raise exception 'Pairing code format is invalid'; end if;
  if issued->>'device_name' is distinct from 'Pairing Test PC' then raise exception 'Device name was not retained'; end if;
  if (issued->>'expires_at')::timestamptz <= clock_timestamp() or
     (issued->>'expires_at')::timestamptz > clock_timestamp() + interval '6 minutes' then
    raise exception 'Pairing code expiry is invalid';
  end if;
  perform set_config('schedulr.test_pairing_code', code, true);
  if has_table_privilege(current_user, 'schedulr_monitor_private.device_pairing_codes', 'SELECT') then
    raise exception 'Authenticated users can read private pairing-code rows';
  end if;
end $$;

reset role;
set local role anon;
select set_config('request.jwt.claim.sub', '', true);

do $$
declare
  code text := current_setting('schedulr.test_pairing_code');
  paired jsonb;
  payload jsonb := '{"schema_version":1,"platform":"Windows","cpu_percent":12,"memory_percent":35,"disk_percent":40,"logical_cpu_percent":[12],"top_cpu":[],"top_memory":[]}';
  publish_result jsonb;
begin
  if has_table_privilege(current_user, 'public.monitoring_devices', 'SELECT') then
    raise exception 'Anonymous users can read monitoring devices';
  end if;
  if has_function_privilege(current_user, 'public.create_monitoring_pairing_code(text)', 'EXECUTE') then
    raise exception 'Anonymous users can issue pairing codes';
  end if;

  begin
    perform public.exchange_monitoring_pairing_code('0000000000000000');
    raise exception 'Invalid code was accepted';
  exception when insufficient_privilege then null;
  end;

  paired := public.exchange_monitoring_pairing_code(code);
  if (paired->>'device_id') is null or (paired->>'device_token') !~ '^[0-9a-f]{64}$' then
    raise exception 'Exchange did not return a scoped device credential';
  end if;
  perform set_config('schedulr.test_device_id', paired->>'device_id', true);
  perform set_config('schedulr.test_device_token', paired->>'device_token', true);

  begin
    perform public.exchange_monitoring_pairing_code(code);
    raise exception 'Pairing code was accepted more than once';
  exception when insufficient_privilege then null;
  end;

  publish_result := public.publish_monitoring_snapshot(
    current_setting('schedulr.test_device_id')::uuid,
    current_setting('schedulr.test_device_token'),
    payload
  );
  if publish_result->>'accepted' is distinct from 'true' then
    raise exception 'Paired credential could not publish a snapshot';
  end if;
end $$;

reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', 'f8b3f7c1-6a44-48b9-8a19-2bd0d1123407', true);

do $$
begin
  if not exists (
    select 1 from public.monitoring_devices
    where user_id = auth.uid() and device_name = 'Pairing Test PC' and connected = true
  ) then
    raise exception 'Paired device is not visible to its owner';
  end if;
  if has_table_privilege(current_user, 'schedulr_monitor_private.device_credentials', 'SELECT') then
    raise exception 'Authenticated users can read device credentials';
  end if;
end $$;

select 'One-time code generation, anonymous exchange, expiry metadata, single use, scoped credential and owner isolation' as test, 'PASS' as result;
rollback;
