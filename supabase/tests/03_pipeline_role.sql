-- The pipeline role writes sources, candidates, drafts that wait for review,
-- the cost ledger and its runs, and nothing else.
begin;

select tests.seed_people_and_source();
select set_config('tests.waiting', tests.seed_draft(n => 1)::text, true);
select set_config('tests.approved', tests.seed_draft(n => 2)::text, true);
update public.drafts set status = 'approved', approved_at = now()
where id = current_setting('tests.approved')::uuid;

set local role chairside_pipeline;

do $$
declare
  candidate uuid;
  changed integer;
begin
  update public.sources set last_success_at = now(), last_item_count = 3
  where id = 'test_journal';

  insert into public.candidates (source_id, url, url_key, title, license_tier,
    public_text, status)
  values ('test_journal', 'https://example.org/new', 'url:' || repeat('a', 64),
    'New study', 'open_access', 'Text.', 'awaiting_triage')
  returning id into candidate;

  insert into public.drafts (candidate_id, cancer_tag, evidence_stage, jurisdiction,
    approval_pathway, is_supportive_care, badge, headline, why_it_matters,
    layer_two_body, study_context, primary_source, code_scores, final_scores,
    composite, gate_passes, prompt_version, model)
  values (candidate, 'Breast', 'phase2_trial', 'us', 'none', false, 'Badge',
    'Headline.', 'Why.', 'Layer two.', 'Context.', '{}'::jsonb, '{}'::jsonb,
    '{}'::jsonb, 70, false, 'draft-v1', 'test-model');

  update public.drafts set fact_check = '[]'::jsonb, fact_check_flags = 0
  where id = current_setting('tests.waiting')::uuid;
  get diagnostics changed = row_count;
  assert changed = 1, 'the pipeline updates a draft that waits for review';

  update public.drafts set headline = 'Changed.'
  where id = current_setting('tests.approved')::uuid;
  get diagnostics changed = row_count;
  assert changed = 0, 'the pipeline cannot touch an approved draft';

  insert into public.ai_ledger (job, model, prompt_tokens, output_tokens,
    cost_micros, is_batch, ok)
  values ('triage', 'test-model', 100, 20, 7, true, true);
  assert public.ai_spend_month_to_date_micros() = 7, 'the pipeline reads spend';

  insert into public.pipeline_runs (job) values ('nightly');
  update public.pipeline_runs set status = 'succeeded', finished_at = now();

  perform public.purge_expired_source_text();
end
$$;

-- Drafts the pipeline adds or changes must stay in needs_review.
select tests.expect_error(
  $$insert into public.drafts (candidate_id, cancer_tag, evidence_stage, jurisdiction,
    approval_pathway, is_supportive_care, badge, headline, why_it_matters,
    layer_two_body, study_context, primary_source, code_scores, final_scores,
    composite, gate_passes, prompt_version, model, status, version)
  select candidate_id, cancer_tag, evidence_stage, jurisdiction, approval_pathway,
    is_supportive_care, badge, headline, why_it_matters, layer_two_body,
    study_context, primary_source, code_scores, final_scores, composite,
    gate_passes, prompt_version, model, 'held', 2
  from public.drafts where id = current_setting('tests.waiting')::uuid$$,
  '42501'
);
select tests.expect_error(
  $$update public.drafts set status = 'held'
    where id = current_setting('tests.waiting')::uuid$$,
  '42501'
);

-- No access to decisions, editions, ratings, the audit log or the allow list.
select tests.expect_error($$select 1 from public.decisions$$, '42501');
select tests.expect_error($$select 1 from public.editions$$, '42501');
select tests.expect_error($$select 1 from public.draft_ratings$$, '42501');
select tests.expect_error($$select 1 from public.audit_log$$, '42501');
select tests.expect_error($$select 1 from public.editors$$, '42501');
select tests.expect_error(
  $$insert into public.decisions (draft_id, action, from_status, to_status, editor_id)
    values (current_setting('tests.waiting')::uuid, 'approve', 'needs_review',
      'approved', tests.editor_id())$$,
  '42501'
);
select tests.expect_error($$update public.ai_ledger set cost_micros = 0$$, '42501');
select tests.expect_error($$delete from public.ai_ledger$$, '42501');
select tests.expect_error($$delete from public.candidates$$, '42501');
select tests.expect_error(
  $$select public.transition_draft(current_setting('tests.waiting')::uuid, 'approve', now())$$,
  '42501'
);

rollback;
