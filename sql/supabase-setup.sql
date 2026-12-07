-- «Золотые номера»: таблица событий для теста спроса.
-- Уже выполнено 07.12.2026. Как запустить повторно: Supabase → проект zolotye-nomera → SQL Editor → New query → вставить всё → Run.
-- Можно запускать повторно.

create table if not exists public.zn_events (
  id          bigint generated always as identity primary key,
  created_at  timestamptz not null default now(),
  device_id   text not null check (char_length(device_id) between 8 and 40),
  uid_hash    text check (uid_hash is null or uid_hash ~ '^[0-9a-f]{32}$'),
  event       text not null check (event in ('open','spin','share','want_real','want_pay')),
  data        jsonb not null default '{}'::jsonb check (pg_column_size(data) < 600),
  platform    text check (platform is null or char_length(platform) <= 20),
  start_param text check (start_param is null or char_length(start_param) <= 64)
);
create index if not exists zn_events_created on public.zn_events (created_at);
create index if not exists zn_events_device on public.zn_events (device_id);

alter table public.zn_events enable row level security;

-- Приложение может только ДОБАВЛЯТЬ события. Читать их снаружи нельзя.
drop policy if exists zn_insert on public.zn_events;
create policy zn_insert on public.zn_events for insert to anon with check (true);
revoke select, update, delete on public.zn_events from anon, authenticated;
grant insert on public.zn_events to anon;

-- Отчёт: смотреть тут же в SQL Editor (у тебя полный доступ).
create or replace view public.zn_report as
with u as (
  select coalesce(uid_hash, device_id) as who, created_at::date as day, event, data
  from public.zn_events
), firsts as (
  select who, min(day) as d0 from u group by who
)
select
  (select count(distinct who) from u)                                            as people,
  (select count(*) from u where event = 'spin')                                  as spins,
  (select count(distinct who) from u where event='spin' and (data->>'n')::int > 5) as spun_more_5,
  (select count(distinct u.who) from u join firsts f using (who) where u.day > f.d0) as came_back,
  (select count(*) from u where event = 'share')                                 as shares,
  (select count(distinct who) from u where event = 'want_real')                  as want_real,
  (select count(distinct who) from u where event = 'want_pay')                   as want_pay;
revoke all on public.zn_report from anon, authenticated;
-- Посмотреть: select * from zn_report;
