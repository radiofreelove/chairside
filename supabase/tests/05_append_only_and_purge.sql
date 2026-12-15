-- The audit log, decisions and the ledger are append-only, even for the
-- database owner. Source text that is not public domain is purged after
-- its date, and never copied into the audit log.
begin;

select tests.seed_people_and_source();
select set_config('tests.draft', tests.seed_draft()::text, true);

set local role authenticated;
select tests.sign_in(tests.editor_id(), 'aal2');
select public.transition_draft(d.id, 'hold', d.updated_at)
from public.drafts d where d.id = current_setting('tests.draft')::uuid;
reset role;

insert into public.ai_ledger (job, model, prompt_tokens, output_tokens, cost_micros,
  is_batch, ok)
values ('draft', 'test-model', 1000, 400, 1200, true, true);

select tests.expect_error($$update public.audit_log set actor = 'someone'$$, 'CH403');
select tests.expect_error($$delete from public.audit_log$$, 'CH403');
select tests.expect_error($$update public.decisions set reason = 'Changed.'$$, 'CH403');
select tests.expect_error($$delete from public.decisions$$, 'CH403');
select tests.expect_error($$update public.ai_ledger set cost_micros = 0$$, 'CH403');
select tests.expect_error($$delete from public.ai_ledger$$, 'CH403');

insert into public.sources (id, name, lane, authority, license_tier, url)
values ('test_regulator', 'Test regulator', 'regulators', 'us_fda', 'public_domain',
  'https://example.gov/feed');

insert into public.candidates (source_id, url, url_key, title, license_tier,
  public_text, registry_metadata, status, text_purge_after)
values
  ('test_journal', 'https://example.org/old', 'url:' || repeat('1', 64), 'Old',
    'open_access', 'Old text.', 'Registry.', 'not_news', now() - interval '1 day'),
  ('test_journal', 'https://example.org/recent', 'url:' || repeat('2', 64), 'Recent',
    'open_access', 'Recent text.', null, 'not_news', now() + interval '1 day'),
  ('test_regulator', 'https://example.gov/notice', 'url:' || repeat('3', 64), 'Notice',
    'public_domain', 'Public text.', null, 'not_news', now() - interval '1 day');

do $$
begin
  assert public.purge_expired_source_text() = 1, 'one candidate is past its date';
  assert (select public_text is null and registry_metadata is null
    from public.candidates where title = 'Old'), 'its text and metadata are gone';
  assert (select public_text from public.candidates where title = 'Recent') = 'Recent text.',
    'text before its date stays';
  assert (select public_text from public.candidates where title = 'Notice') = 'Public text.',
    'public-domain text stays';
  assert public.purge_expired_source_text() = 0, 'a second purge finds nothing';
  assert not exists (
    select 1 from public.audit_log
    where table_name = 'candidates'
      and (coalesce(old_row, '{}') ?| array['public_text', 'registry_metadata']
        or coalesce(new_row, '{}') ?| array['public_text', 'registry_metadata'])
  ), 'the audit log holds no source text';
end
$$;

-- A candidate the prefilter dropped never keeps text.
select tests.expect_error(
  $$insert into public.candidates (source_id, url, url_key, title, license_tier,
    public_text, status)
  values ('test_journal', 'https://example.org/dropped', 'url:' || repeat('4', 64),
    'Dropped', 'open_access', 'Text.', 'filtered_out')$$,
  '23514'
);
-- The same URL key never enters twice.
select tests.expect_error(
  $$insert into public.candidates (source_id, url, url_key, title, license_tier, status)
  values ('test_journal', 'https://example.org/old?again', 'url:' || repeat('1', 64),
    'Again', 'open_access', 'filtered_out')$$,
  '23505'
);

rollback;
