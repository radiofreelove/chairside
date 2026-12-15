-- Only an active editor with a second factor sees the desk, and even an
-- editor changes it only through the desk functions.
begin;

select tests.seed_people_and_source();
select tests.seed_draft();

set local role authenticated;

select tests.sign_in(tests.editor_id(), 'aal2');
do $$
begin
  assert public.is_editor(), 'an active editor with aal2 is an editor';
  assert (select count(*) from public.drafts) = 1, 'the editor reads drafts';
  assert (select count(*) from public.candidates) = 1, 'the editor reads candidates';
  assert (select count(*) from public.editors) = 2, 'the editor reads the allow list';
end
$$;

select tests.sign_in(tests.editor_id(), 'aal1');
do $$
begin
  assert not public.is_editor(), 'without the second factor there is no editor';
  assert (select count(*) from public.drafts) = 0, 'aal1 sees no drafts';
  assert (select count(*) from public.editors) = 0, 'aal1 sees no allow list';
end
$$;

select tests.sign_in(tests.stranger_id(), 'aal2');
do $$
begin
  assert not public.is_editor(), 'a user off the allow list is not an editor';
  assert (select count(*) from public.drafts) = 0, 'a stranger sees no drafts';
end
$$;

select tests.sign_in(tests.former_editor_id(), 'aal2');
do $$
begin
  assert not public.is_editor(), 'an inactive editor is not an editor';
  assert (select count(*) from public.drafts) = 0, 'an inactive editor sees no drafts';
end
$$;

select tests.sign_out();
do $$
begin
  assert not public.is_editor(), 'no token means no editor';
  assert (select count(*) from public.drafts) = 0, 'no token sees no drafts';
end
$$;

select tests.sign_in(tests.editor_id(), 'aal2');
select tests.expect_error($$update public.drafts set headline = 'Changed.'$$, '42501');
select tests.expect_error($$delete from public.drafts$$, '42501');
select tests.expect_error(
  $$insert into public.editors (user_id, email) values (tests.stranger_id(), 'stranger@example.org')$$,
  '42501'
);
select tests.expect_error($$delete from public.audit_log$$, '42501');
select tests.expect_error(
  $$insert into public.decisions (draft_id, action, from_status, to_status, editor_id)
    select id, 'approve', 'needs_review', 'approved', tests.editor_id() from public.drafts$$,
  '42501'
);

rollback;
