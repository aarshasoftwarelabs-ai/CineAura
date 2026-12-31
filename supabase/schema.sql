-- CineAura Production Schema for Supabase PostgreSQL
-- Paste into Supabase SQL Editor to enable live catalog sync, simultaneous releases, and user watch history.

create extension if not exists "pgcrypto";

create table if not exists public.titles (
  id uuid primary key default gen_random_uuid(),
  tmdb_id bigint unique,
  media_type text not null check (media_type in ('movie', 'series')),
  category text not null check (category in ('hollywood', 'bollywood', 'gujarati', 'south', 'web_series')),
  original_language text not null default 'en',
  title text not null,
  tagline text,
  overview text,
  poster_url text,
  backdrop_url text,
  dominant_color text default '#8B5CF6',
  trailer_yt_key text,
  genres text[] default '{}',
  rating numeric(3,1) default 0.0,
  runtime_minutes int default 0,
  release_at timestamptz not null default now(),
  status text not null default 'released' check (status in ('upcoming', 'released', 'draft')),
  is_featured boolean default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.seasons (
  id uuid primary key default gen_random_uuid(),
  title_id uuid not null references public.titles(id) on delete cascade,
  season_number int not null,
  name text not null,
  air_date date
);

create table if not exists public.episodes (
  id uuid primary key default gen_random_uuid(),
  season_id uuid not null references public.seasons(id) on delete cascade,
  title_id uuid not null references public.titles(id) on delete cascade,
  episode_number int not null,
  name text not null,
  overview text,
  still_url text,
  runtime_minutes int default 45,
  intro_start_sec int default 15,
  intro_end_sec int default 75,
  release_at timestamptz not null default now(),
  status text not null default 'released' check (status in ('upcoming', 'released', 'draft'))
);

create table if not exists public.video_sources (
  id uuid primary key default gen_random_uuid(),
  title_id uuid references public.titles(id) on delete cascade,
  episode_id uuid references public.episodes(id) on delete cascade,
  source_type text not null check (source_type in ('r2_hls', 'r2_mp4', 'archive_mp4', 'youtube_official')),
  stream_url text,
  youtube_video_id text,
  quality text default '1080p',
  file_size_mb int default 450,
  is_downloadable boolean default true,
  audio_languages text[] default '{en}',
  subtitles jsonb default '[]'::jsonb
);

create table if not exists public.watch_progress (
  user_id uuid not null references auth.users(id) on delete cascade,
  title_id uuid not null references public.titles(id) on delete cascade,
  episode_id uuid references public.episodes(id) on delete cascade,
  position_seconds int not null default 0,
  duration_seconds int not null default 0,
  completed boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (user_id, title_id)
);

create table if not exists public.watchlist (
  user_id uuid not null references auth.users(id) on delete cascade,
  title_id uuid not null references public.titles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, title_id)
);

create table if not exists public.release_alerts (
  user_id uuid not null references auth.users(id) on delete cascade,
  title_id uuid not null references public.titles(id) on delete cascade,
  fcm_token text,
  notified boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (user_id, title_id)
);

alter table public.titles enable row level security;
alter table public.seasons enable row level security;
alter table public.episodes enable row level security;
alter table public.video_sources enable row level security;
alter table public.watch_progress enable row level security;
alter table public.watchlist enable row level security;
alter table public.release_alerts enable row level security;

drop policy if exists "Public can read released or upcoming metadata" on public.titles;
create policy "Public can read released or upcoming metadata"
  on public.titles for select
  using (status in ('released', 'upcoming'));

drop policy if exists "Public can read seasons" on public.seasons;
create policy "Public can read seasons"
  on public.seasons for select using (true);

drop policy if exists "Public can read released episodes" on public.episodes;
create policy "Public can read released episodes"
  on public.episodes for select
  using (status = 'released' and release_at <= now());

drop policy if exists "Public can read released video sources" on public.video_sources;
create policy "Public can read released video sources"
  on public.video_sources for select
  using (
    exists (
      select 1 from public.titles t
      where t.id = video_sources.title_id and t.status = 'released' and t.release_at <= now()
    )
    or exists (
      select 1 from public.episodes e
      where e.id = video_sources.episode_id and e.status = 'released' and e.release_at <= now()
    )
  );

drop policy if exists "Users manage own watch progress" on public.watch_progress;
create policy "Users manage own watch progress"
  on public.watch_progress for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "Users manage own watchlist" on public.watchlist;
create policy "Users manage own watchlist"
  on public.watchlist for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "Users manage own release alerts" on public.release_alerts;
create policy "Users manage own release alerts"
  on public.release_alerts for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Required Postgres table grants so anon/publishable & authenticated keys can query with RLS
grant usage on schema public to anon, authenticated;
grant select on public.titles, public.seasons, public.episodes, public.video_sources to anon, authenticated;
grant select, insert, update, delete on public.watch_progress, public.watchlist, public.release_alerts to authenticated;

-- Admin Studio write permissions (run once in Supabase SQL Editor to publish from the app)
drop policy if exists "Authenticated admins can write titles" on public.titles;
create policy "Authenticated admins can write titles"
  on public.titles for all to authenticated
  using (true) with check (true);

drop policy if exists "Authenticated admins can write video_sources" on public.video_sources;
create policy "Authenticated admins can write video_sources"
  on public.video_sources for all to authenticated
  using (true) with check (true);

grant insert, update, delete on public.titles, public.video_sources to authenticated;
grant all on public.titles, public.seasons, public.episodes, public.video_sources to service_role;

-- Fan Demand Tracker ("Request Priority 4K Upload" votes shown in Render Admin Panel)
create table if not exists public.upload_requests (
  request_key text primary key,
  tmdb_id bigint,
  title text not null,
  category text not null default 'hollywood',
  request_count int not null default 1,
  updated_at timestamptz not null default now()
);

alter table public.upload_requests enable row level security;

drop policy if exists "Public can read upload requests" on public.upload_requests;
create policy "Public can read upload requests"
  on public.upload_requests for select using (true);

grant select on public.upload_requests to anon, authenticated;

create or replace function public.increment_upload_request(
  p_key text,
  p_tmdb_id bigint,
  p_title text,
  p_category text
) returns void
language plpgsql
security definer
as $$
begin
  insert into public.upload_requests (request_key, tmdb_id, title, category, request_count, updated_at)
  values (p_key, p_tmdb_id, p_title, p_category, 1, now())
  on conflict (request_key) do update
  set request_count = public.upload_requests.request_count + 1,
      updated_at = now();
end;
$$;

grant execute on function public.increment_upload_request(text, bigint, text, text) to anon, authenticated;

-- Official Cinema Partners showcased on Home Walk of Fame
create table if not exists public.cinema_partners (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  platform text not null default 'Instagram',
  followers_label text not null default 'Partner',
  tagline text not null default 'Official Cinema Partner',
  profile_url text not null default '',
  sort_order int not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

alter table public.cinema_partners enable row level security;

drop policy if exists "Public can read active cinema partners" on public.cinema_partners;
create policy "Public can read active cinema partners"
  on public.cinema_partners for select
  using (is_active = true);

drop policy if exists "Authenticated admins can write cinema partners" on public.cinema_partners;
create policy "Authenticated admins can write cinema partners"
  on public.cinema_partners for all to authenticated
  using (true) with check (true);

grant select on public.cinema_partners to anon, authenticated;
grant insert, update, delete on public.cinema_partners to authenticated;

-- Example: How to attach Full Movies & Multi-Audio (Hindi Dubbed + English, or Gujarati-only)
-- insert into public.titles (title, category, original_language, media_type, poster_url, status)
-- values ('MY HOLLYWOOD FILM', 'hollywood', 'en', 'movie', 'https://image.tmdb.org/t/p/w780/...', 'released');
-- insert into public.video_sources (title_id, source_type, stream_url, audio_languages, is_downloadable)
-- values ('<title_uuid>', 'r2_mp4', 'https://your-cdn/film-hindi-dub.mp4', '{hi}', true),
--        ('<title_uuid>', 'r2_mp4', 'https://your-cdn/film-english.mp4', '{en}', true);
