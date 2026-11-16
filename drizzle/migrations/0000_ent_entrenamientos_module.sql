create table if not exists public.ent_user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('admin', 'coach')),
  unique (user_id, role)
);
grant select, insert, update, delete on public.ent_user_roles to authenticated;
grant all on public.ent_user_roles to service_role;
alter table public.ent_user_roles enable row level security;

create or replace function public.ent_is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.ent_user_roles where user_id = auth.uid() and role = 'admin');
$$;

create policy "ent_roles_read" on public.ent_user_roles for select to authenticated using (true);
create policy "ent_roles_admin_write" on public.ent_user_roles for all to authenticated using (public.ent_is_admin()) with check (public.ent_is_admin());

insert into public.ent_user_roles (user_id, role)
select id, 'admin' from auth.users where lower(email) in ('pinilla.22@gmail.com', 'placido.futbol2@gmail.com')
on conflict do nothing;

create table if not exists public.ent_profiles (
  id uuid primary key,
  email text,
  full_name text,
  created_at timestamptz default now()
);
grant select, insert, update, delete on public.ent_profiles to authenticated;
grant all on public.ent_profiles to service_role;
alter table public.ent_profiles enable row level security;
create policy "ent_profiles_read" on public.ent_profiles for select to authenticated using (true);
create policy "ent_profiles_self" on public.ent_profiles for insert to authenticated with check (id = auth.uid() or public.ent_is_admin());
create policy "ent_profiles_update" on public.ent_profiles for update to authenticated using (id = auth.uid() or public.ent_is_admin());

create table if not exists public.ent_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_by uuid default auth.uid(),
  created_at timestamptz default now()
);
create table if not exists public.ent_subcategories (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.ent_categories(id) on delete cascade,
  name text not null,
  created_by uuid default auth.uid(),
  created_at timestamptz default now()
);
create table if not exists public.ent_exercises (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category_id uuid references public.ent_categories(id) on delete set null,
  subcategory_id uuid references public.ent_subcategories(id) on delete set null,
  explanation text, instructions text,
  image_url text, video_url text,
  total_time text, partial_time text, repetitions text, rest_time text,
  players text, material text, dimensions text,
  objective text, observations text,
  favorite boolean not null default false,
  source_file text,
  design_data jsonb,
  created_by uuid default auth.uid(),
  created_at timestamptz default now(),
  updated_at timestamptz default now()
);
create table if not exists public.ent_teams (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category text, season text,
  primary_color text, secondary_color text,
  crest_url text,
  created_by uuid default auth.uid(),
  created_at timestamptz default now()
);
create table if not exists public.ent_sessions (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  date date,
  team text,
  team_id uuid references public.ent_teams(id) on delete set null,
  age_category text,
  objective text,
  observations text,
  planned_duration integer,
  created_by uuid default auth.uid(),
  created_at timestamptz default now()
);
create table if not exists public.ent_session_exercises (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.ent_sessions(id) on delete cascade,
  exercise_id uuid not null references public.ent_exercises(id) on delete cascade,
  position integer not null default 0,
  duration integer, series text, repetitions text, rest_time text, observations text,
  created_at timestamptz default now()
);
create table if not exists public.ent_app_settings (
  id uuid primary key default gen_random_uuid(),
  app_name text, logo_url text, primary_color text,
  created_at timestamptz default now()
);
create table if not exists public.ent_imports (
  id uuid primary key default gen_random_uuid(),
  filename text, file_type text, status text,
  exercises_detected integer, exercises_imported integer,
  created_by uuid default auth.uid(),
  created_at timestamptz default now()
);

grant select, insert, update, delete on public.ent_categories, public.ent_subcategories, public.ent_exercises, public.ent_teams, public.ent_sessions, public.ent_session_exercises, public.ent_app_settings, public.ent_imports to authenticated;
grant all on public.ent_categories, public.ent_subcategories, public.ent_exercises, public.ent_teams, public.ent_sessions, public.ent_session_exercises, public.ent_app_settings, public.ent_imports to service_role;

create index if not exists ent_subcategories_category_idx on public.ent_subcategories (category_id);
create index if not exists ent_exercises_category_idx on public.ent_exercises (category_id);
create index if not exists ent_sessions_team_idx on public.ent_sessions (team_id);
create index if not exists ent_session_exercises_session_idx on public.ent_session_exercises (session_id, position);

do $$
declare t text;
begin
  foreach t in array array['ent_categories', 'ent_subcategories', 'ent_exercises', 'ent_teams', 'ent_sessions', 'ent_imports'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (true)', t || '_read', t);
    execute format('create policy %I on public.%I for insert to authenticated with check (created_by = auth.uid() or public.ent_is_admin())', t || '_insert', t);
    execute format('create policy %I on public.%I for update to authenticated using (created_by = auth.uid() or public.ent_is_admin())', t || '_update', t);
    execute format('create policy %I on public.%I for delete to authenticated using (created_by = auth.uid() or public.ent_is_admin())', t || '_delete', t);
  end loop;
end $$;

alter table public.ent_session_exercises enable row level security;
create policy "ent_session_exercises_read" on public.ent_session_exercises for select to authenticated using (true);
create policy "ent_session_exercises_write" on public.ent_session_exercises for all to authenticated
  using (public.ent_is_admin() or exists (select 1 from public.ent_sessions s where s.id = session_id and s.created_by = auth.uid()))
  with check (public.ent_is_admin() or exists (select 1 from public.ent_sessions s where s.id = session_id and s.created_by = auth.uid()));

alter table public.ent_app_settings enable row level security;
create policy "ent_app_settings_read" on public.ent_app_settings for select to authenticated using (true);
create policy "ent_app_settings_admin" on public.ent_app_settings for all to authenticated using (public.ent_is_admin()) with check (public.ent_is_admin());

create policy "ent_images_read" on storage.objects for select to authenticated using (bucket_id = 'ent-exercise-images');
create policy "ent_images_insert" on storage.objects for insert to authenticated with check (bucket_id = 'ent-exercise-images');
create policy "ent_images_update" on storage.objects for update to authenticated using (bucket_id = 'ent-exercise-images');
create policy "ent_images_delete" on storage.objects for delete to authenticated using (bucket_id = 'ent-exercise-images');