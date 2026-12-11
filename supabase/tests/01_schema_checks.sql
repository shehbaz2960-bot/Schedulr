-- Read-only checks. Run after the migration in the Supabase SQL Editor.
with expected(name) as (values ('profiles'),('user_preferences'),('scenarios'),
 ('processes'),('simulation_batches'),('simulation_inputs'),('simulation_runs'),
 ('simulation_metrics'),('gantt_segments'))
select name as table_name,
 case when c.oid is not null and c.relrowsecurity
  and exists (select 1 from pg_policies p where p.schemaname='public' and p.tablename=name)
  and not has_table_privilege('anon', c.oid, 'SELECT')
  and not has_table_privilege('anon', c.oid, 'INSERT')
  and not has_table_privilege('anon', c.oid, 'UPDATE')
  and not has_table_privilege('anon', c.oid, 'DELETE')
 then 'PASS' else 'FAIL' end as result
from expected left join pg_class c on c.relname=name and c.relnamespace='public'::regnamespace
order by name;

select 'authenticated-only workspace RPCs' as test,
 case when has_function_privilege('authenticated','public.load_workspace()','EXECUTE')
 and has_function_privilege('authenticated','public.save_workspace(jsonb,bigint)','EXECUTE')
 and not has_function_privilege('anon','public.load_workspace()','EXECUTE')
 and not has_function_privilege('anon','public.save_workspace(jsonb,bigint)','EXECUTE')
 then 'PASS' else 'FAIL' end as result;
