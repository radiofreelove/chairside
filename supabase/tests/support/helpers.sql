-- Helpers for the desk tests. Loaded after the migrations, locally only.

create schema tests;
grant usage on schema tests to public;

-- Runs a statement and fails unless it raises the expected SQLSTATE.
create function tests.expect_error(statement text, expected_state text)
returns void
language plpgsql
as $$
begin
  begin
    execute statement;
  exception when others then
    if sqlstate <> expected_state then
      raise exception 'expected SQLSTATE % but got % (%) for: %',
        expected_state, sqlstate, sqlerrm, statement;
    end if;
    return;
  end;
  raise exception 'expected SQLSTATE % but it succeeded: %', expected_state, statement;
end;
$$;

-- Sets the claims Supabase would read from a signed-in user's token.
create function tests.sign_in(user_id uuid, aal text)
returns void
language sql
as $$
  select set_config(
    'request.jwt.claims',
    json_build_object('sub', user_id, 'aal', aal, 'role', 'authenticated')::text,
    true
  );
$$;

-- Clears the claims, as for a request without a token.
create function tests.sign_out()
returns void
language sql
as $$
  select set_config('request.jwt.claims', '', true);
$$;

grant execute on all functions in schema tests to public;

-- Fixed ids used across tests.
create function tests.editor_id() returns uuid language sql immutable
  as $$ select '00000000-0000-4000-8000-000000000001'::uuid $$;
create function tests.stranger_id() returns uuid language sql immutable
  as $$ select '00000000-0000-4000-8000-000000000002'::uuid $$;
create function tests.former_editor_id() returns uuid language sql immutable
  as $$ select '00000000-0000-4000-8000-000000000003'::uuid $$;

-- Users, the allow list and a source. Run as the migration owner.
create function tests.seed_people_and_source()
returns void
language sql
as $$
  insert into auth.users (id, email) values
    (tests.editor_id(), 'editor@example.org'),
    (tests.stranger_id(), 'stranger@example.org'),
    (tests.former_editor_id(), 'former@example.org');
  insert into public.editors (user_id, email, active) values
    (tests.editor_id(), 'editor@example.org', true),
    (tests.former_editor_id(), 'former@example.org', false);
  insert into public.sources (id, name, lane, authority, license_tier, url)
  values ('test_journal', 'Test journal', 'literature', 'peer_reviewed_journal',
    'open_access', 'https://example.org/feed');
$$;

-- A candidate and a draft waiting for review. Returns the draft id.
create function tests.seed_draft(gate boolean default true, n integer default 1)
returns uuid
language plpgsql
as $$
declare
  candidate uuid;
  draft uuid;
begin
  insert into public.candidates (source_id, url, url_key, title, license_tier,
    public_text, status)
  values ('test_journal', 'https://example.org/study/' || n,
    'url:' || encode(sha256(convert_to('https://example.org/study/' || n, 'UTF8')), 'hex'),
    'Test study ' || n, 'open_access', 'Public abstract text.', 'drafted')
  returning id into candidate;
  insert into public.drafts (candidate_id, cancer_tag, evidence_stage, jurisdiction,
    approval_pathway, is_supportive_care, badge, headline, why_it_matters,
    layer_two_body, study_context, primary_source, code_scores, final_scores,
    composite, gate_passes, prompt_version, model)
  values (candidate, 'Lung', 'phase3_trial', 'us', 'none', false, 'Phase 3 trial',
    'A test headline.', 'Why it matters.', 'Layer two.', 'Context.',
    '{"title": "Test study", "url": "https://example.org/study"}'::jsonb,
    '{}'::jsonb, '{}'::jsonb, case when gate then 80 else 60 end, gate,
    'draft-v1', 'test-model')
  returning id into draft;
  return draft;
end;
$$;
