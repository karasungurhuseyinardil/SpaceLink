-- SpaceLink website and admin schema.
-- Application tables live in the `app` schema, which is NOT exposed through the Supabase Data API
-- (PostgREST). The website and admin panel go through the .NET API (backend/).
-- SpaceLink's apps have no accounts: the only people who sign in are admin panel users.

create extension if not exists pg_trgm with schema extensions;

create schema if not exists app;
revoke all on schema app from public;
grant usage on schema app to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
create or replace function app.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Profiles & authorization (admin panel accounts)
-- ---------------------------------------------------------------------------
create table app.profiles (
  id            uuid primary key references auth.users (id) on delete cascade,
  email         text not null,
  display_name  text check (char_length(display_name) <= 80),
  is_active     boolean not null default true,
  last_seen_at  timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index profiles_created_at_idx on app.profiles (created_at desc);
create index profiles_email_trgm_idx on app.profiles using gin (email extensions.gin_trgm_ops);
create index profiles_display_name_trgm_idx on app.profiles using gin (display_name extensions.gin_trgm_ops);

create table app.roles (
  id          uuid primary key default gen_random_uuid(),
  name        text not null unique check (name ~ '^[a-z][a-z0-9_]{1,31}$'),
  description text check (char_length(description) <= 200),
  is_system   boolean not null default false,
  created_at  timestamptz not null default now()
);

create table app.role_permissions (
  id          uuid primary key default gen_random_uuid(),
  role_id     uuid not null references app.roles (id) on delete cascade,
  permission  text not null check (permission ~ '^[a-z]+\.[a-z]+$'),
  unique (role_id, permission)
);

create table app.user_roles (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references app.profiles (id) on delete cascade,
  role_id     uuid not null references app.roles (id) on delete cascade,
  created_at  timestamptz not null default now(),
  unique (user_id, role_id)
);
create index user_roles_role_idx on app.user_roles (role_id);

-- ---------------------------------------------------------------------------
-- Releases and downloads
-- ---------------------------------------------------------------------------
create table app.system_settings (
  id           uuid primary key default gen_random_uuid(),
  key          text not null unique check (key ~ '^[a-z][a-z0-9_.]{1,63}$'),
  value        jsonb not null,
  description  text,
  updated_at   timestamptz not null default now(),
  updated_by   uuid references app.profiles (id) on delete set null
);

-- One row per build: the Android app (.apk) or the Windows host setup (.exe).
create table app.app_versions (
  id                   uuid primary key default gen_random_uuid(),
  platform             text not null check (platform in ('android', 'windows')),
  version              text not null check (version ~ '^\d+\.\d+\.\d+$'),
  build_number         integer not null check (build_number > 0),
  min_supported_build  integer not null default 1 check (min_supported_build > 0),
  download_url         text check (char_length(download_url) <= 500),
  file_size_bytes      bigint,
  sha256               text check (sha256 ~ '^[0-9a-f]{64}$'),
  release_notes        text check (char_length(release_notes) <= 4000),
  is_published         boolean not null default false,
  published_at         timestamptz,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  unique (platform, build_number),
  check (min_supported_build <= build_number)
);

-- A click on a download button. Deliberately anonymous: no IP, no user agent, no account.
create table app.download_events (
  id              uuid primary key default gen_random_uuid(),
  app_version_id  uuid not null references app.app_versions (id) on delete cascade,
  platform        text not null check (platform in ('android', 'windows')),
  created_at      timestamptz not null default now()
);
create index download_events_created_idx on app.download_events (created_at desc);
create index download_events_version_idx on app.download_events (app_version_id);
create index download_events_platform_created_idx on app.download_events (platform, created_at desc);

-- ---------------------------------------------------------------------------
-- Content
-- ---------------------------------------------------------------------------
create table app.announcements (
  id          uuid primary key default gen_random_uuid(),
  title       text not null check (char_length(title) between 1 and 120),
  body        text not null check (char_length(body) between 1 and 2000),
  level       text not null default 'info' check (level in ('info', 'warning', 'critical')),
  audience    text not null default 'all' check (audience in ('all', 'web', 'android', 'windows')),
  starts_at   timestamptz not null default now(),
  ends_at     timestamptz,
  is_active   boolean not null default true,
  created_by  uuid references app.profiles (id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  check (ends_at is null or ends_at > starts_at)
);
create index announcements_active_idx on app.announcements (is_active, starts_at, ends_at);

create table app.contact_messages (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (char_length(name) between 1 and 100),
  email       text not null check (char_length(email) between 3 and 254),
  subject     text not null check (char_length(subject) between 1 and 150),
  message     text not null check (char_length(message) between 1 and 5000),
  status      text not null default 'new' check (status in ('new', 'read', 'archived')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index contact_messages_status_created_idx on app.contact_messages (status, created_at desc);

create table app.audit_logs (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid references app.profiles (id) on delete set null,
  action       text not null check (char_length(action) <= 64),
  entity       text not null check (char_length(entity) <= 64),
  entity_id    text check (char_length(entity_id) <= 64),
  description  text check (char_length(description) <= 1000),
  metadata     jsonb,
  ip_address   text check (char_length(ip_address) <= 64),
  created_at   timestamptz not null default now()
);
create index audit_logs_created_idx on app.audit_logs (created_at desc);
create index audit_logs_entity_action_idx on app.audit_logs (entity, action, created_at desc);
create index audit_logs_user_idx on app.audit_logs (user_id, created_at desc);

-- ---------------------------------------------------------------------------
-- updated_at triggers
-- ---------------------------------------------------------------------------
create trigger set_updated_at before update on app.profiles         for each row execute function app.set_updated_at();
create trigger set_updated_at before update on app.system_settings  for each row execute function app.set_updated_at();
create trigger set_updated_at before update on app.app_versions     for each row execute function app.set_updated_at();
create trigger set_updated_at before update on app.announcements    for each row execute function app.set_updated_at();
create trigger set_updated_at before update on app.contact_messages for each row execute function app.set_updated_at();
