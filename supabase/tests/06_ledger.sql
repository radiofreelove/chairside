-- Month-to-date spend counts only the calendar month in UTC.
begin;

insert into public.ai_ledger (created_at, job, model, prompt_tokens, output_tokens,
  cost_micros, is_batch, ok)
values
  ('2026-11-30T23:59:59Z', 'triage', 'm', 1, 1, 1000, true, true),
  ('2026-12-01T00:00:00Z', 'triage', 'm', 1, 1, 200, true, true),
  ('2026-12-15T08:20:00Z', 'draft', 'm', 1, 1, 30, true, false),
  ('2027-01-01T00:00:00Z', 'draft', 'm', 1, 1, 4000, true, true);

do $$
begin
  assert public.ai_spend_month_to_date_micros('2026-12-15T12:00:00Z') = 230,
    'December counts from the first instant of the month to the last';
  assert public.ai_spend_month_to_date_micros('2026-11-02T00:00:00Z') = 1000,
    'November is separate';
  assert public.ai_spend_month_to_date_micros('2026-10-02T00:00:00Z') = 0,
    'an empty month is zero';
end
$$;

rollback;
