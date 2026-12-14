-- Run entire script. Test rows roll back; no existing user data is modified.
begin;
insert into auth.users(id,email) values
 ('f8b3f7c1-6a44-48b9-8a19-2bd0d1123301','schedulr-library-a@example.invalid'),
 ('f8b3f7c1-6a44-48b9-8a19-2bd0d1123302','schedulr-library-b@example.invalid');
set local role authenticated;
select set_config('request.jwt.claim.sub','f8b3f7c1-6a44-48b9-8a19-2bd0d1123301',true);
do $$
declare sid bigint; bid bigint; inputs jsonb := '[{"name":"Worker","arrival_time":1,"burst_time":2,"priority":1}]';
begin
  sid := public.save_named_workload('Test workload',inputs);
  if (select count(*) from public.processes where scenario_id=sid) <> 1 then raise exception 'Workload save failed'; end if;
  if jsonb_array_length(public.load_workspace()->'processes') <> 0 then raise exception 'Active workspace changed'; end if;
  begin
    perform public.save_named_workload('Test workload',inputs);
    raise exception 'Duplicate name accepted';
  exception when unique_violation then null; end;
  begin
    perform public.save_named_workload('Invalid','[{"name":"Invalid","arrival_time":0,"burst_time":0,"priority":1}]');
    raise exception 'Invalid process accepted';
  exception when check_violation then null; end;
  if exists(select 1 from public.scenarios where name='Invalid') then raise exception 'Partial save'; end if;
  bid := public.save_simulation_history(inputs,'fcfs',2,
    '{"busy_time":2,"idle_time":1,"total_time":3,"average_waiting":0,"average_turnaround":2,"average_response":0,"cpu_utilization":66.666666667,"throughput":0.333333333,"context_switches":0}',
    '[{"input_position":1,"completion_time":3,"turnaround_time":2,"waiting_time":0,"response_time":0}]',
    '[{"input_position":null,"start_time":0,"end_time":1},{"input_position":1,"start_time":1,"end_time":3}]');
  if (select count(*) from public.gantt_segments where batch_id=bid) <> 2 then raise exception 'Timeline missing'; end if;
end $$;
select set_config('request.jwt.claim.sub','f8b3f7c1-6a44-48b9-8a19-2bd0d1123302',true);
do $$ begin
  if exists(select 1 from public.scenarios) or exists(select 1 from public.processes) or exists(select 1 from public.simulation_batches) or exists(select 1 from public.simulation_runs) or exists(select 1 from public.simulation_inputs) or exists(select 1 from public.simulation_metrics) or exists(select 1 from public.gantt_segments) then raise exception 'RLS leaked data'; end if;
end $$;
select set_config('request.jwt.claim.sub','f8b3f7c1-6a44-48b9-8a19-2bd0d1123301',true);
delete from public.scenarios where kind='saved';
delete from public.simulation_batches where kind='simulation';
do $$ begin
  if exists(select 1 from public.processes) or exists(select 1 from public.simulation_runs) or exists(select 1 from public.gantt_segments) then raise exception 'Cascade delete failed'; end if;
end $$;
select 'Named workload, duplicate rejection, atomicity, history, isolation, cascade deletion' as test, 'PASS' as result;
reset role;
rollback;
