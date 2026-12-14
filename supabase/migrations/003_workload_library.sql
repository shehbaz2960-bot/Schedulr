-- Named workload copies and explicit simulation-history saves. Existing RLS applies.
begin;
create function public.save_named_workload(p_name text,p_processes jsonb)
returns bigint language plpgsql security invoker set search_path = '' as $$
declare uid uuid := auth.uid(); sid bigint;
begin
  if uid is null then raise exception 'Sign in required'; end if;
  if p_name is null or length(trim(p_name)) not between 1 and 120 or trim(p_name) = 'Current workspace' then
    raise exception 'Choose a valid workload name'; end if;
  if p_processes is null or jsonb_typeof(p_processes) <> 'array' then raise exception 'Expected process array'; end if;
  if jsonb_array_length(p_processes) not between 1 and 200 then raise exception 'Invalid process count'; end if;
  if (select coalesce(sum((v->>'burst_time')::integer),0) from jsonb_array_elements(p_processes) x(v)) > 2000 then raise exception 'Combined burst time exceeds 2000'; end if;
  insert into public.scenarios(user_id,name,kind) values(uid,trim(p_name),'saved') returning id into sid;
  insert into public.processes(scenario_id,sort_order,name,arrival_time,burst_time,priority)
    select sid,n::integer,trim(v->>'name'),(v->>'arrival_time')::integer,(v->>'burst_time')::integer,(v->>'priority')::integer
    from jsonb_array_elements(p_processes) with ordinality x(v,n);
  return sid;
end $$;

create function public.save_simulation_history(p_inputs jsonb,p_algorithm text,p_quantum integer,p_run jsonb,p_metrics jsonb,p_segments jsonb)
returns bigint language plpgsql security invoker set search_path = '' as $$
declare uid uuid := auth.uid(); bid bigint; rid bigint; input_count integer;
begin
  if uid is null then raise exception 'Sign in required'; end if;
  if p_inputs is null or jsonb_typeof(p_inputs) <> 'array' or p_metrics is null or jsonb_typeof(p_metrics) <> 'array' or p_segments is null or jsonb_typeof(p_segments) <> 'array' or p_run is null or jsonb_typeof(p_run) <> 'object' then raise exception 'Invalid simulation payload'; end if;
  input_count := jsonb_array_length(p_inputs);
  if input_count not between 1 and 200 or jsonb_array_length(p_metrics) <> input_count or jsonb_array_length(p_segments) not between 1 and 2201 then raise exception 'Invalid simulation size'; end if;
  if (select coalesce(sum((v->>'burst_time')::integer),0) from jsonb_array_elements(p_inputs) x(v)) > 2000 then raise exception 'Combined burst time exceeds 2000'; end if;
  insert into public.simulation_batches(user_id,kind,quantum,engine_version) values(uid,'simulation',p_quantum,'schedulr-v1') returning id into bid;
  insert into public.simulation_inputs(batch_id,position,name,arrival_time,burst_time,priority)
    select bid,n::integer,trim(v->>'name'),(v->>'arrival_time')::integer,(v->>'burst_time')::integer,(v->>'priority')::integer
    from jsonb_array_elements(p_inputs) with ordinality x(v,n);
  insert into public.simulation_runs(batch_id,algorithm,busy_time,idle_time,total_time,average_waiting,average_turnaround,average_response,cpu_utilization,throughput,context_switches)
    values(bid,p_algorithm,(p_run->>'busy_time')::integer,(p_run->>'idle_time')::integer,(p_run->>'total_time')::integer,(p_run->>'average_waiting')::numeric,(p_run->>'average_turnaround')::numeric,(p_run->>'average_response')::numeric,(p_run->>'cpu_utilization')::numeric,(p_run->>'throughput')::numeric,(p_run->>'context_switches')::integer) returning id into rid;
  insert into public.simulation_metrics(batch_id,run_id,input_position,completion_time,turnaround_time,waiting_time,response_time)
    select bid,rid,(v->>'input_position')::integer,(v->>'completion_time')::integer,(v->>'turnaround_time')::integer,(v->>'waiting_time')::integer,(v->>'response_time')::integer from jsonb_array_elements(p_metrics) x(v);
  insert into public.gantt_segments(batch_id,run_id,segment_order,input_position,start_time,end_time)
    select bid,rid,n::integer,(v->>'input_position')::integer,(v->>'start_time')::integer,(v->>'end_time')::integer from jsonb_array_elements(p_segments) with ordinality x(v,n);
  return bid;
end $$;
revoke all on function public.save_named_workload(text,jsonb) from public,anon,authenticated;
revoke all on function public.save_simulation_history(jsonb,text,integer,jsonb,jsonb,jsonb) from public,anon,authenticated;
grant execute on function public.save_named_workload(text,jsonb) to authenticated;
grant execute on function public.save_simulation_history(jsonb,text,integer,jsonb,jsonb,jsonb) to authenticated;
commit;
