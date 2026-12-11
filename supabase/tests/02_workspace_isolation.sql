-- Optional integration test. Execute the ENTIRE script in the SQL Editor.
-- Uses two temporary auth.users fixtures and rolls all changes back.
-- If anything fails, run ROLLBACK; in the same session before investigating.
begin;
insert into auth.users (id,email) values
 ('f8b3f7c1-6a44-48b9-8a19-2bd0d1123301', 'schedulr-sql-test-a@example.invalid'),
 ('f8b3f7c1-6a44-48b9-8a19-2bd0d1123302', 'schedulr-sql-test-b@example.invalid');
set local role authenticated;
select set_config('request.jwt.claim.sub','f8b3f7c1-6a44-48b9-8a19-2bd0d1123301',true);
do $$
declare first_save jsonb; second_save jsonb; first_id text;
begin
  if public.load_workspace()->>'revision' is not null then raise exception 'New workspace is not empty'; end if;
  first_save := public.save_workspace('[{"name":"A","arrival_time":0,"burst_time":2,"priority":1},{"name":"B","arrival_time":2,"burst_time":3,"priority":2}]',null);
  if jsonb_array_length(first_save->'processes') <> 2 then raise exception 'Save failed'; end if;
  first_id := first_save->'processes'->1->>'database_id';
  second_save := public.save_workspace(jsonb_build_array(first_save->'processes'->1),1);
  if jsonb_array_length(second_save->'processes') <> 1 or second_save->'processes'->0->>'database_id' <> first_id then raise exception 'Stable ID failed'; end if;
  begin
    perform public.save_workspace('[]',1);
    raise exception 'Stale revision accepted';
  exception when others then
    if sqlerrm not like 'Workspace changed%' then raise; end if;
  end;
  begin
    perform public.save_workspace('[{"name":"Invalid","arrival_time":0,"burst_time":0,"priority":1}]',2);
    raise exception 'Invalid burst accepted';
  exception when others then
    if sqlerrm <> 'Invalid process input' then raise; end if;
  end;
  if jsonb_array_length(public.load_workspace()->'processes') <> 1 then raise exception 'Failed save changed data'; end if;
end $$;
select 'save, stable ID, stale revision and validation' as test, 'PASS' as result;
select set_config('request.jwt.claim.sub','f8b3f7c1-6a44-48b9-8a19-2bd0d1123302',true);
do $$
begin
  if exists(select 1 from public.scenarios) or exists(select 1 from public.processes) then raise exception 'RLS leaked workspace'; end if;
  if public.load_workspace()->>'revision' is not null then raise exception 'RLS leaked RPC'; end if;
  perform public.save_workspace('[]',null);
  if public.load_workspace()->>'revision' <> '1' then raise exception 'Empty workspace not saved'; end if;
  begin
    insert into public.scenarios(user_id,name,kind) values ('f8b3f7c1-6a44-48b9-8a19-2bd0d1123301','Unauthorized','saved');
    raise exception 'RLS allowed cross-user insert';
  exception when insufficient_privilege then null;
  end;
end $$;
select 'account isolation and empty workspace' as test, 'PASS' as result;
reset role;
rollback;
