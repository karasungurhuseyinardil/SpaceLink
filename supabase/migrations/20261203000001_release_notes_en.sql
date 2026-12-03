-- Release notes in both site languages: release_notes is Turkish, release_notes_en is English.
alter table app.app_versions
  add column release_notes_en text check (char_length(release_notes_en) <= 4000);

comment on column app.app_versions.release_notes is 'Release notes in Turkish (shown on /tr and as the fallback).';
comment on column app.app_versions.release_notes_en is 'Release notes in English (shown on the English site).';
