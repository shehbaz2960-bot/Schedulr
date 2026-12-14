-- Run all statements together. Only temporary accounts/data; always rolled back.
begin;
insert into auth.users (id,email) values
 ('f8b3f7c1-6a44-48b9-8a19-2bd0d1123601','schedulr-app-test-a@example.invalid'),
 ('f8b3f7c1-6a44-48b9-8a19-2bd0d1123602','schedulr-app-test-b@example.invalid');
set local role authenticated;
select set_config('request.jwt.claim.sub','f8b3f7c1-6a44-48b9-8a19-2bd0d1123601',true);
do $$ declare pair jsonb; begin
  pair := public.pair_monitoring_device('Task test PC');
  perform set_config('schedulr.test_device',pair->>'device_id',true);
  perform set_config('schedulr.test_token',pair->>'device_token',true);
  if has_table_privilege(current_user,'public.monitoring_tasks','INSERT') then raise exception 'Direct insert allowed'; end if;
end $$;
reset role;
set local role anon;
select set_config('request.jwt.claim.sub','',true);
do $$ declare payload jsonb := '{"schema_version":1,"platform":"Windows","cpu_percent":25,"memory_percent":50,"disk_percent":60,"logical_cpu_percent":[25],"top_cpu":[],"top_memory":[],"process_catalog":[{"pid":123,"started_ms":5000,"name":"test.exe","cpu_percent":5,"memory_bytes":1000,"read_bytes_per_sec":null,"write_bytes_per_sec":10}],"catalog_truncated":false,"process_ids":[123],"process_ids_complete":true}'; begin
  if has_table_privilege(current_user,'public.monitoring_tasks','SELECT') or has_function_privilege(current_user,'public.add_monitoring_task(text,text,bigint,bigint)','EXECUTE') or has_function_privilege(current_user,'public.add_application_monitoring_task(text,text,text,boolean)','EXECUTE') then raise exception 'Anonymous task access'; end if;
  begin
    perform public.publish_monitoring_snapshot(current_setting('schedulr.test_device')::uuid,current_setting('schedulr.test_token'),jsonb_set(payload,'{process_catalog,0,cpu_percent}','101'));
    raise exception 'Invalid metric accepted';
  exception when invalid_parameter_value then null; end;
  if (public.publish_monitoring_snapshot(current_setting('schedulr.test_device')::uuid,current_setting('schedulr.test_token'),payload)->>'accepted') is distinct from 'true' then raise exception 'Catalog rejected'; end if;
end $$;
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub','f8b3f7c1-6a44-48b9-8a19-2bd0d1123601',true);
do $$ declare tid uuid; app_id uuid; wait_id uuid; begin
  begin
    perform public.add_monitoring_task('Wrong identity','Custom',123,6000);
    raise exception 'Invalid process identity accepted';
  exception when invalid_parameter_value then null; end;
  tid := public.add_monitoring_task('Test download','Download',123,5000);
  perform set_config('schedulr.test_task',tid::text,true);
  if not exists(select 1 from public.monitoring_tasks where id=tid and process_name='test.exe' and state='active' and monitoring_mode='process') then raise exception 'PID task missing'; end if;
  app_id := public.add_application_monitoring_task('App group','Custom','TEST.EXE',false);
  wait_id := public.add_application_monitoring_task('Upcoming','Custom','future.exe',true);
  perform set_config('schedulr.test_app',app_id::text,true);
  perform set_config('schedulr.test_wait',wait_id::text,true);
  if not exists(select 1 from public.monitoring_tasks where id=app_id and process_name='test.exe' and monitoring_mode='application' and pid is null and started_ms is null) then raise exception 'Group task missing'; end if;
  if not exists(select 1 from public.monitoring_tasks where id=wait_id and process_name='future.exe' and monitoring_mode='application') then raise exception 'Upcoming task missing'; end if;
  begin
    perform public.add_application_monitoring_task('Missing','Custom','absent.exe',false);
    raise exception 'Absent application accepted in running mode';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.add_application_monitoring_task('Path','Custom','C:/secret.exe',true);
    raise exception 'Path accepted';
  exception when invalid_parameter_value then null; end;
end $$;
select set_config('request.jwt.claim.sub','f8b3f7c1-6a44-48b9-8a19-2bd0d1123602',true);
do $$ begin
  if exists(select 1 from public.monitoring_tasks) then raise exception 'Other owner can read task'; end if;
  begin
    perform public.change_monitoring_task(current_setting('schedulr.test_app')::uuid,'delete');
    raise exception 'Other owner can delete application task';
  exception when insufficient_privilege then null; end;
  begin
    perform public.add_application_monitoring_task('Other device','Custom','test.exe',true);
    raise exception 'Account without paired device can add task';
  exception when invalid_parameter_value then null; end;
  begin
    perform public.change_monitoring_task(current_setting('schedulr.test_task')::uuid,'delete');
    raise exception 'Other owner can delete task';
  exception when insufficient_privilege then null; end;
end $$;
select set_config('request.jwt.claim.sub','f8b3f7c1-6a44-48b9-8a19-2bd0d1123601',true);
select public.change_monitoring_task(current_setting('schedulr.test_task')::uuid,'completed');
do $$ begin
  if not exists(select 1 from public.monitoring_tasks where state='completed' and ended_at is not null) then raise exception 'Completion not saved'; end if;
end $$;
select public.change_monitoring_task(current_setting('schedulr.test_task')::uuid,'delete');
select public.change_monitoring_task(current_setting('schedulr.test_app')::uuid,'delete');
select public.change_monitoring_task(current_setting('schedulr.test_wait')::uuid,'delete');
do $$ begin
  if exists(select 1 from public.monitoring_tasks) then raise exception 'Task not removed'; end if;
end $$;
reset role;
select 'Application grouping, upcoming creation, PID compatibility, owner isolation, completion and removal' as test,'PASS' as result;
rollback;
