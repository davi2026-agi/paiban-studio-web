-- 公众号排版助手 Pro：Supabase 用户系统初始数据库
-- 在 Supabase Dashboard -> SQL Editor 中以项目管理员身份执行。
-- 注意：不要把 service_role key 放进网页前端。

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  display_name text,
  status text not null default 'active' check (status in ('active','suspended')),
  created_at timestamptz not null default now(),
  last_login_at timestamptz,
  login_count bigint not null default 0
);

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.login_events (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.usage_events (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  event_type text not null check (event_type in ('format','copy','export_html','export_doc','export_pdf')),
  created_at timestamptz not null default now()
);

create index if not exists login_events_user_created_idx on public.login_events(user_id, created_at desc);
create index if not exists usage_events_user_created_idx on public.usage_events(user_id, created_at desc);
create index if not exists profiles_created_idx on public.profiles(created_at desc);

create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.admin_users
    where user_id = auth.uid()
  );
$$;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.profiles(id, email, display_name)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'name', split_part(coalesce(new.email, ''), '@', 1))
  )
  on conflict (id) do update set email = excluded.email;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created_profile on auth.users;
create trigger on_auth_user_created_profile
after insert on auth.users
for each row execute procedure public.handle_new_user();

-- 登录后调用此 RPC。15 分钟内重复调用不会重复计数。
create or replace function public.log_my_login()
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_user_id uuid := auth.uid();
  v_recent boolean;
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;

  select exists (
    select 1 from public.login_events
    where user_id = v_user_id
      and created_at > now() - interval '15 minutes'
  ) into v_recent;

  if v_recent then
    return false;
  end if;

  insert into public.login_events(user_id) values (v_user_id);

  update public.profiles
  set last_login_at = now(), login_count = login_count + 1
  where id = v_user_id;

  return true;
end;
$$;

create or replace function public.log_my_usage(p_event_type text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Authentication required';
  end if;
  if p_event_type not in ('format','copy','export_html','export_doc','export_pdf') then
    raise exception 'Invalid event type';
  end if;
  insert into public.usage_events(user_id, event_type)
  values (v_user_id, p_event_type);
end;
$$;

create or replace function public.admin_dashboard_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  return jsonb_build_object(
    'total_users', (select count(*) from public.profiles),
    'new_users_7d', (select count(*) from public.profiles where created_at >= now() - interval '7 days'),
    'active_users_7d', (select count(distinct user_id) from public.login_events where created_at >= now() - interval '7 days'),
    'logins_7d', (select count(*) from public.login_events where created_at >= now() - interval '7 days'),
    'usage_events_7d', (select count(*) from public.usage_events where created_at >= now() - interval '7 days')
  );
end;
$$;

create or replace function public.admin_list_users(p_limit integer default 100)
returns table (
  id uuid,
  email text,
  display_name text,
  status text,
  created_at timestamptz,
  last_login_at timestamptz,
  login_count bigint
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'Admin access required';
  end if;

  return query
  select p.id, p.email, p.display_name, p.status, p.created_at, p.last_login_at, p.login_count
  from public.profiles p
  order by p.created_at desc
  limit greatest(1, least(coalesce(p_limit, 100), 500));
end;
$$;

alter table public.profiles enable row level security;
alter table public.admin_users enable row level security;
alter table public.login_events enable row level security;
alter table public.usage_events enable row level security;

drop policy if exists "profile read self or admin" on public.profiles;
create policy "profile read self or admin" on public.profiles
for select to authenticated
using (id = auth.uid() or public.is_admin());

drop policy if exists "profile update own display name" on public.profiles;
create policy "profile update own display name" on public.profiles
for update to authenticated
using (id = auth.uid())
with check (id = auth.uid());

drop policy if exists "admin list admins" on public.admin_users;
create policy "admin list admins" on public.admin_users
for select to authenticated
using (public.is_admin());

drop policy if exists "login events read self or admin" on public.login_events;
create policy "login events read self or admin" on public.login_events
for select to authenticated
using (user_id = auth.uid() or public.is_admin());

drop policy if exists "usage events read self or admin" on public.usage_events;
create policy "usage events read self or admin" on public.usage_events
for select to authenticated
using (user_id = auth.uid() or public.is_admin());

revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (display_name) on public.profiles to authenticated;
revoke all on public.admin_users from anon, authenticated;
grant select on public.admin_users to authenticated;
revoke all on public.login_events from anon, authenticated;
grant select on public.login_events to authenticated;
revoke all on public.usage_events from anon, authenticated;
grant select on public.usage_events to authenticated;

grant execute on function public.is_admin() to authenticated;
grant execute on function public.log_my_login() to authenticated;
grant execute on function public.log_my_usage(text) to authenticated;
grant execute on function public.admin_dashboard_stats() to authenticated;
grant execute on function public.admin_list_users(integer) to authenticated;

-- 首个管理员：先在网页完成邮箱注册，再把下面邮箱替换成你的注册邮箱执行。
-- insert into public.admin_users(user_id)
-- select id from auth.users where email = '替换成你的邮箱'
-- on conflict do nothing;
