-- RLS and schema security tests. Run with: npx supabase test db
begin;
create extension if not exists pgtap with schema extensions;
set search_path = extensions, public;

select plan(18);

-- ---------------------------------------------------------------------------
-- Fixtures: two accounts created through auth.users (triggers build their profiles)
-- ---------------------------------------------------------------------------
insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data, created_at, updated_at)
values
  ('11111111-1111-1111-1111-111111111111', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
   'alice@test.local', '{"display_name":"Alice"}', now(), now()),
  ('22222222-2222-2222-2222-222222222222', '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
   'bob@test.local', '{}', now(), now());

select is((select count(*)::int from app.profiles where id in ('11111111-1111-1111-1111-111111111111','22222222-2222-2222-2222-222222222222')), 2, 'profiles created by trigger');
select is((select display_name from app.profiles where id = '11111111-1111-1111-1111-111111111111'), 'Alice', 'display_name copied from metadata');
select is((select r.name from app.user_roles ur join app.roles r on r.id = ur.role_id where ur.user_id = '22222222-2222-2222-2222-222222222222'), 'user', 'new accounts get the plain user role');
select is((select count(*)::int from app.role_permissions rp join app.roles r on r.id = rp.role_id where r.name = 'user'), 0, 'the user role has no permissions');
select ok(not exists(select 1 from app.role_permissions rp join app.roles r on r.id = rp.role_id where r.name = 'admin' and rp.permission = 'roles.manage'), 'admin cannot manage roles');

-- Release data (inserted as owner/postgres)
insert into app.app_versions (id, platform, version, build_number, download_url, is_published)
values ('aaaaaaaa-0000-0000-0000-000000000001', 'windows', '1.0.0', 1, 'https://example.com/setup.exe', true);
insert into app.download_events (app_version_id, platform) values ('aaaaaaaa-0000-0000-0000-000000000001', 'windows');
insert into app.contact_messages (name, email, subject, message) values ('X', 'x@test.local', 'Hi', 'A message body');

-- Schema rules
select throws_ok($$insert into app.app_versions (platform, version, build_number) values ('ios', '1.0.0', 9)$$, '23514', null, 'only android and windows releases');
select throws_ok($$insert into app.app_versions (platform, version, build_number, sha256) values ('android', '1.0.0', 9, 'XYZ')$$, '23514', null, 'sha256 must be 64 lowercase hex digits');
select throws_ok($$insert into app.download_events (app_version_id, platform) values (gen_random_uuid(), 'windows')$$, '23503', null, 'downloads belong to an existing release');

-- ---------------------------------------------------------------------------
-- Act as Alice (signed in, no admin role)
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims', '{"sub":"11111111-1111-1111-1111-111111111111","role":"authenticated"}', true);

select is((select count(*)::int from app.profiles), 1, 'sees only her own profile');
select is((select count(*)::int from app.user_roles), 1, 'sees only her own role links');
select throws_ok($$select count(*) from app.app_versions$$, '42501', null, 'no direct access to releases');
select throws_ok($$select count(*) from app.download_events$$, '42501', null, 'no direct access to downloads');
select throws_ok($$select count(*) from app.contact_messages$$, '42501', null, 'no direct access to contact messages');
select throws_ok($$select count(*) from app.audit_logs$$, '42501', null, 'no direct access to audit logs');
select throws_ok($$insert into app.user_roles (user_id, role_id) select '11111111-1111-1111-1111-111111111111', id from app.roles where name = 'superadmin'$$,
  '42501', null, 'cannot grant herself a role');
select throws_ok($$update app.profiles set is_active = false where id = '11111111-1111-1111-1111-111111111111'$$, '42501', null, 'cannot change her active flag');
select lives_ok($$update app.profiles set display_name = 'Al' where id = '11111111-1111-1111-1111-111111111111'$$, 'can change her display name');

-- ---------------------------------------------------------------------------
-- Anonymous
-- ---------------------------------------------------------------------------
reset role;
set local role anon;
select throws_ok($$select count(*) from app.app_versions$$, '42501', null, 'anon cannot read the app schema');

select * from finish();
rollback;
