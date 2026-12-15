-- Just enough of Supabase for the desk migrations and tests to run on plain
-- Postgres: its API roles, auth.users, auth.uid() and auth.jwt() (read from
-- the request.jwt.claims setting, as Supabase does), and its default
-- privileges, which grant every new table and function in public to the API
-- roles. The migrations must undo those grants, and the tests check that
-- they do. Never apply this file to the hosted project.

create role anon nologin noinherit;
create role authenticated nologin noinherit;
create role service_role nologin noinherit bypassrls;

create schema auth;
grant usage on schema auth to anon, authenticated, service_role;

create table auth.users (
  id uuid primary key,
  email text
);

create function auth.jwt()
returns jsonb
language sql
stable
as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim', true), ''),
    nullif(current_setting('request.jwt.claims', true), '')
  )::jsonb;
$$;

create function auth.uid()
returns uuid
language sql
stable
as $$
  select nullif(
    coalesce(
      current_setting('request.jwt.claim.sub', true),
      auth.jwt() ->> 'sub'
    ),
    ''
  )::uuid;
$$;

grant execute on function auth.jwt() to public;
grant execute on function auth.uid() to public;

grant usage on schema public to anon, authenticated, service_role;
alter default privileges in schema public
  grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public
  grant all on functions to anon, authenticated, service_role;
alter default privileges in schema public
  grant all on sequences to anon, authenticated, service_role;
