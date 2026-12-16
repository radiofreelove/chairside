-- Nothing in the desk is reachable without signing in, every table has
-- row-level security, and internal functions are callable by no API role.
begin;

do $$
declare
  t record;
begin
  for t in
    select c.oid::regclass as name, c.relrowsecurity as rls
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'v', 'm', 'p')
  loop
    assert t.rls, format('%s has no row-level security', t.name);
    assert not has_table_privilege(
      'anon', t.name, 'select, insert, update, delete, truncate, references, trigger'
    ), format('anon has a privilege on %s', t.name);
    assert not has_table_privilege(
      'authenticated', t.name, 'insert, update, delete, truncate, references, trigger'
    ), format('authenticated can write %s directly', t.name);
  end loop;
end
$$;

do $$
declare
  s record;
begin
  for s in
    select c.oid as oid, c.oid::regclass as name
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind = 'S'
  loop
    assert not has_sequence_privilege('anon', s.oid, 'select, usage, update'),
      format('anon has a privilege on sequence %s', s.name);
    assert not has_sequence_privilege('authenticated', s.oid, 'usage, update'),
      format('authenticated can advance sequence %s', s.name);
  end loop;
end
$$;

do $$
declare
  f record;
begin
  for f in
    select p.oid::regprocedure as name, n.nspname as schema
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private')
  loop
    assert not has_function_privilege('anon', f.name, 'execute'),
      format('anon can run %s', f.name);
    if f.schema = 'private' then
      assert not has_function_privilege('authenticated', f.name, 'execute'),
        format('authenticated can run %s', f.name);
      assert not has_function_privilege('chairside_pipeline', f.name, 'execute'),
        format('the pipeline can run %s', f.name);
      assert not has_function_privilege('chairside_publisher', f.name, 'execute'),
        format('the publisher can run %s', f.name);
    end if;
  end loop;
  assert not has_function_privilege(
    'authenticated', 'public.purge_expired_source_text()', 'execute'
  ), 'editors cannot run the purge';
  assert not has_table_privilege(
    'chairside_publisher', 'public.drafts', 'insert, update, delete'
  ), 'publisher cannot write drafts directly';
  assert not has_table_privilege(
    'chairside_publisher', 'public.candidates', 'insert, update, delete'
  ), 'publisher cannot write candidates directly';
end
$$;

set local role anon;
do $$
declare
  t text;
begin
  foreach t in array array['sources', 'candidates', 'drafts', 'decisions', 'editions',
    'ai_ledger', 'pipeline_runs', 'draft_ratings', 'audit_log', 'editors']
  loop
    perform tests.expect_error(format('select 1 from public.%I', t), '42501');
  end loop;
  perform tests.expect_error('select public.is_editor()', '42501');
end
$$;

rollback;
