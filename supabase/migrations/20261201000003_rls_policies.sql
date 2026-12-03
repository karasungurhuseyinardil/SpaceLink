-- Row Level Security.
-- Every table has RLS on. Only the backend (service connection) reads and writes them; signed-in
-- accounts may see their own profile and role links, nothing else. anon gets nothing.

alter table app.profiles         enable row level security;
alter table app.roles            enable row level security;
alter table app.role_permissions enable row level security;
alter table app.user_roles       enable row level security;
alter table app.system_settings  enable row level security;
alter table app.app_versions     enable row level security;
alter table app.download_events  enable row level security;
alter table app.announcements    enable row level security;
alter table app.contact_messages enable row level security;
alter table app.audit_logs       enable row level security;

revoke all on all tables in schema app from anon, authenticated;

-- profiles: read own row; only display_name is user-updatable.
grant select on app.profiles to authenticated;
grant update (display_name) on app.profiles to authenticated;

create policy profiles_select_own on app.profiles
  for select to authenticated using (id = (select auth.uid()));
create policy profiles_update_own on app.profiles
  for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

-- user_roles: a user may see their own role links (never modify them).
grant select on app.user_roles to authenticated;
create policy user_roles_select_own on app.user_roles
  for select to authenticated using (user_id = (select auth.uid()));

-- service_role (backend tooling) has full access; it bypasses RLS.
grant all on all tables in schema app to service_role;
