-- Reference data (roles, permissions, system settings) and Supabase Auth integration.

-- ---------------------------------------------------------------------------
-- Roles & permissions
-- ---------------------------------------------------------------------------
insert into app.roles (name, description, is_system) values
  ('user',       'Signed-in account without admin access', true),
  ('admin',      'Administrator: releases, announcements, messages and settings', true),
  ('superadmin', 'Full access including role management', true)
on conflict (name) do nothing;

insert into app.role_permissions (role_id, permission)
select r.id, p.permission
from app.roles r
cross join lateral (
  select unnest(case r.name
    when 'admin' then array[
      'dashboard.read', 'users.read', 'settings.manage', 'versions.manage',
      'announcements.manage', 'audit.read', 'messages.manage']
    when 'superadmin' then array[
      'dashboard.read', 'users.read', 'users.manage', 'roles.manage', 'settings.manage',
      'versions.manage', 'announcements.manage', 'audit.read', 'messages.manage']
    else array[]::text[]
  end) as permission
) p
on conflict (role_id, permission) do nothing;

-- ---------------------------------------------------------------------------
-- System settings (each one is read and enforced by the API)
-- ---------------------------------------------------------------------------
insert into app.system_settings (key, value, description) values
  ('maintenance_mode',  'false'::jsonb, 'When true, the website shows a maintenance notice and non-admin API calls return 503.'),
  ('downloads_enabled', 'true'::jsonb,  'When false, the website hides the download buttons and download links answer 404.'),
  ('support_email',     '"support@example.com"'::jsonb, 'Support address shown on the website.')
on conflict (key) do nothing;

-- ---------------------------------------------------------------------------
-- New Supabase Auth user -> profile with the plain "user" role (no admin access until granted)
-- ---------------------------------------------------------------------------
create or replace function app.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into app.profiles (id, email, display_name)
  values (new.id, coalesce(new.email, ''), nullif(left(trim(new.raw_user_meta_data ->> 'display_name'), 80), ''));

  insert into app.user_roles (user_id, role_id)
  select new.id, r.id from app.roles r where r.name = 'user';

  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function app.handle_new_user();

-- Keep profile email in sync when the user confirms an email change.
create or replace function app.handle_user_email_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update app.profiles set email = coalesce(new.email, '') where id = new.id;
  return new;
end;
$$;

create trigger on_auth_user_email_changed
  after update of email on auth.users
  for each row
  when (old.email is distinct from new.email)
  execute function app.handle_user_email_change();

revoke all on function app.handle_new_user() from public, anon, authenticated;
revoke all on function app.handle_user_email_change() from public, anon, authenticated;
revoke all on function app.set_updated_at() from public, anon;
