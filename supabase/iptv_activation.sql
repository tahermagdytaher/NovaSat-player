-- =====================================================================
-- NovaSat TV — نظام تفعيل الاشتراكات (رقم موبايل + كود)
-- شغّل الملف ده مرة واحدة في Supabase → SQL Editor
-- =====================================================================

create extension if not exists pgcrypto;

-- توحيد رقم الموبايل: 00201xxxxxxxxx / +201xxxxxxxxx / 201xxxxxxxxx → 01xxxxxxxxx
create or replace function public.iptv_norm_phone(p text)
returns text language sql immutable as $$
  select case
    when d like '0020%' then '0' || substr(d, 5)
    when d like '20%' and length(d) = 12 then '0' || substr(d, 3)
    else d
  end
  from (select regexp_replace(coalesce(p, ''), '\D', '', 'g') as d) x
$$;

-- كود عشوائي من 8 أرقام
create or replace function public.iptv_new_code()
returns text language sql volatile as $$
  select lpad(((('x' || encode(gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 100000000)::text, 8, '0')
$$;

-- ---------------------------------------------------------------- tables

create table if not exists public.iptv_activations (
  id            uuid primary key default gen_random_uuid(),
  customer_name text not null,
  phone         text not null,
  code          text not null default public.iptv_new_code(),
  server_url    text not null,
  username      text not null,
  password      text not null,
  expires_at    timestamptz,
  max_devices   int  not null default 1 check (max_devices between 1 and 10),
  status        text not null default 'active' check (status in ('active', 'suspended')),
  notes         text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (phone, code)
);

create index if not exists iptv_activations_phone_idx on public.iptv_activations (phone);
create index if not exists iptv_activations_expires_idx on public.iptv_activations (expires_at);

create table if not exists public.iptv_devices (
  id            uuid primary key default gen_random_uuid(),
  activation_id uuid not null references public.iptv_activations(id) on delete cascade,
  device_id     text not null,
  device_name   text,
  first_seen    timestamptz not null default now(),
  last_seen     timestamptz not null default now(),
  unique (activation_id, device_id)
);

create table if not exists public.iptv_failed_attempts (
  id    bigserial primary key,
  phone text not null,
  at    timestamptz not null default now()
);
create index if not exists iptv_failed_attempts_idx on public.iptv_failed_attempts (phone, at);

-- توحيد الرقم وتحديث updated_at تلقائياً
create or replace function public.iptv_activations_before_write()
returns trigger language plpgsql as $$
begin
  new.phone := public.iptv_norm_phone(new.phone);
  new.code := trim(new.code);
  new.updated_at := now();
  return new;
end $$;

drop trigger if exists iptv_activations_bw on public.iptv_activations;
create trigger iptv_activations_bw before insert or update on public.iptv_activations
  for each row execute function public.iptv_activations_before_write();

-- ---------------------------------------------------------------- security
-- التطبيق (anon) مالوش أي صلاحية على الجداول؛ بيكلم دالة iptv_activate بس.
-- موظفين سيستم المحل (authenticated) يديروا كل حاجة — عدّلها لو عندك أدوار (roles).

alter table public.iptv_activations     enable row level security;
alter table public.iptv_devices         enable row level security;
alter table public.iptv_failed_attempts enable row level security;

drop policy if exists "staff manage activations" on public.iptv_activations;
create policy "staff manage activations" on public.iptv_activations
  for all to authenticated using (true) with check (true);

drop policy if exists "staff manage devices" on public.iptv_devices;
create policy "staff manage devices" on public.iptv_devices
  for all to authenticated using (true) with check (true);

drop policy if exists "staff read failed attempts" on public.iptv_failed_attempts;
create policy "staff read failed attempts" on public.iptv_failed_attempts
  for select to authenticated using (true);

-- ---------------------------------------------------------------- RPC للتطبيق

create or replace function public.iptv_activate(
  p_phone       text,
  p_code        text,
  p_device_id   text,
  p_device_name text default null
)
returns json
language plpgsql
security definer
set search_path = public
as $$
declare
  v_phone text := public.iptv_norm_phone(p_phone);
  a public.iptv_activations;
  n int;
begin
  if coalesce(p_device_id, '') = '' then
    return json_build_object('ok', false, 'error', 'invalid');
  end if;

  -- حماية من تخمين الأكواد: 10 محاولات غلط في الساعة لكل رقم
  select count(*) into n from public.iptv_failed_attempts
   where phone = v_phone and at > now() - interval '1 hour';
  if n >= 10 then
    return json_build_object('ok', false, 'error', 'too_many');
  end if;

  select * into a from public.iptv_activations
   where phone = v_phone and code = trim(p_code)
   limit 1;

  if not found then
    insert into public.iptv_failed_attempts (phone) values (v_phone);
    return json_build_object('ok', false, 'error', 'invalid');
  end if;

  if a.status <> 'active' then
    return json_build_object('ok', false, 'error', 'suspended');
  end if;

  if a.expires_at is not null and a.expires_at < now() then
    return json_build_object('ok', false, 'error', 'expired', 'expires_at', a.expires_at);
  end if;

  if exists (select 1 from public.iptv_devices
              where activation_id = a.id and device_id = p_device_id) then
    update public.iptv_devices
       set last_seen = now(), device_name = coalesce(p_device_name, device_name)
     where activation_id = a.id and device_id = p_device_id;
  else
    select count(*) into n from public.iptv_devices where activation_id = a.id;
    if n >= a.max_devices then
      return json_build_object('ok', false, 'error', 'device_limit', 'max_devices', a.max_devices);
    end if;
    insert into public.iptv_devices (activation_id, device_id, device_name)
    values (a.id, p_device_id, p_device_name);
  end if;

  return json_build_object(
    'ok', true,
    'name', a.customer_name,
    'server', a.server_url,
    'username', a.username,
    'password', a.password,
    'expires_at', a.expires_at
  );
end $$;

revoke all on function public.iptv_activate(text, text, text, text) from public;
grant execute on function public.iptv_activate(text, text, text, text) to anon, authenticated;

-- ---------------------------------------------------------------- عرض مفيد للوحة التحكم

create or replace view public.iptv_activations_overview
with (security_invoker = true) as
select
  a.*,
  (select count(*) from public.iptv_devices d where d.activation_id = a.id) as devices_count,
  (select max(last_seen) from public.iptv_devices d where d.activation_id = a.id) as last_seen,
  case
    when a.status = 'suspended' then 'suspended'
    when a.expires_at is not null and a.expires_at < now() then 'expired'
    when a.expires_at is not null and a.expires_at < now() + interval '7 days' then 'expiring'
    else 'active'
  end as state
from public.iptv_activations a;
