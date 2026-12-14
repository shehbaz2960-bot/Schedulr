-- Run the entire script after migration 002. All test changes are rolled back.
begin;
insert into auth.users (id,email) values
 ('f8b3f7c1-6a44-48b9-8a19-2bd0d1123401','schedulr-monitor-test-a@example.invalid'),
 ('f8b3f7c1-6a44-48b9-8a19-2bd0d1123402','schedulr-monitor-test-b@example.invalid');
set local role authenticated;
select set_config('request.jwt.claim.sub','f8b3f7c1-6a44-48b9-8a19-2bd0d1123401',true);
do $$ declare pair jsonb; begin
  pair := public.pair_monitoring_device('Temporary test PC');
  perform set_config('schedulr.test_device',pair->>'device_id',true);
  perform set_config('schedulr.test_token',pair->>'device_token',true);
  if (select count(*) from public.monitoring_devices) <> 1 then raise exception 'Owner cannot see device'; end if;
  if has_schema_privilege(current_user,'schedulr_monitor_private','USAGE') then raise exception 'Credentials schema exposed'; end if;
  if has_table_privilege(current_user,'public.monitoring_devices','UPDATE') then raise exception 'Direct update allowed'; end if;
end $$;
reset role;
set local role anon;
select set_config('request.jwt.claim.sub','',true);
do $$ declare result jsonb; payload jsonb := '{"schema_version":1,"platform":"Windows","cpu_percent":25,"memory_percent":50,"disk_percent":60,"logical_cpu_percent":[25],"top_cpu":[],"top_memory":[]}'; begin
  if has_table_privilege(current_user,'public.monitoring_devices','SELECT') then raise exception 'Anonymous read allowed'; end if;
  if has_function_privilege(current_user,'public.pair_monitoring_device(text)','EXECUTE') then raise exception 'Anonymous pairing allowed'; end if;
  begin
    perform public.publish_monitoring_snapshot(current_setting('schedulr.test_device')::uuid,repeat('0',64),payload);
    raise exception 'Wrong token accepted';
  exception when insufficient_privilege then null; end;
  begin
    perform public.publish_monitoring_snapshot(current_setting('schedulr.test_device')::uuid,current_setting('schedulr.test_token'),payload || '{"cpu_percent":101}');
    raise exception 'Invalid percentage accepted';
  exception when invalid_parameter_value then null; end;
  result := public.publish_monitoring_snapshot(current_setting('schedulr.test_device')::uuid,current_setting('schedulr.test_token'),payload);
  if result->>'accepted' is distinct from 'true' then raise exception 'Valid publish failed'; end if;
  result := public.publish_monitoring_snapshot(current_setting('schedulr.test_device')::uuid,current_setting('schedulr.test_token'),payload);
  if result->>'reason' is distinct from 'rate_limited' then raise exception 'Rate limit failed'; end if;
end $$;
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','f8b3f7c1-6a44-48b9-8a19-2bd0d1123402',true);
do $$ begin
  if exists (select 1 from public.monitoring_devices) then raise exception 'Other account can read device'; end if;
  perform public.disconnect_monitoring_device();
end $$;
select set_config('request.jwt.claim.sub','f8b3f7c1-6a44-48b9-8a19-2bd0d1123401',true);
do $$ declare pair jsonb; begin
  if not exists(select 1 from public.monitoring_devices where snapshot->>'cpu_percent'='25' and last_seen_at is not null) then raise exception 'Owner cannot read published data'; end if;
  pair := public.pair_monitoring_device('Replacement test PC');
  if pair->>'device_id' is distinct from current_setting('schedulr.test_device') then raise exception 'One device limit failed'; end if;
  perform set_config('schedulr.test_new_token',pair->>'device_token',true);
  if pair->>'device_token' = current_setting('schedulr.test_token') then raise exception 'Token did not rotate'; end if;
  if exists(select 1 from public.monitoring_devices where snapshot is not null) then raise exception 'Old snapshot not cleared'; end if;
end $$;
reset role;
set local role anon;
select set_config('request.jwt.claim.sub','',true);
do $$ declare payload jsonb := '{"schema_version":1,"platform":"Windows","cpu_percent":30,"memory_percent":50,"disk_percent":60,"logical_cpu_percent":[30],"top_cpu":[],"top_memory":[]}'; begin
  begin
    perform public.publish_monitoring_snapshot(current_setting('schedulr.test_device')::uuid,current_setting('schedulr.test_token'),payload);
    raise exception 'Rotated token accepted';
  exception when insufficient_privilege then null; end;
  if (public.publish_monitoring_snapshot(current_setting('schedulr.test_device')::uuid,current_setting('schedulr.test_new_token'),payload)->>'accepted') is distinct from 'true' then raise exception 'New token failed'; end if;
end $$;
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','f8b3f7c1-6a44-48b9-8a19-2bd0d1123401',true);
select public.disconnect_monitoring_device();
do $$ begin
  if not exists(select 1 from public.monitoring_devices where not connected and snapshot is null and last_seen_at is null) then raise exception 'Disconnect did not clear telemetry'; end if;
end $$;
reset role;
set local role anon;
select set_config('request.jwt.claim.sub','',true);
do $$ begin
  begin
    perform public.publish_monitoring_snapshot(current_setting('schedulr.test_device')::uuid,current_setting('schedulr.test_new_token'),'{}');
    raise exception 'Revoked token accepted';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
select 'Pairing, owner isolation, scoped publishing, validation, rate limit, rotation and revocation' as test, 'PASS' as result;
rollback;
