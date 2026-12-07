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

-- ===== Рейтинг (07.12.2026) =====
alter table public.zn_events drop constraint if exists zn_events_event_check;
alter table public.zn_events add constraint zn_events_event_check
  check (event in ('open','spin','share','want_real','want_pay','sell','case','tab'));

create table if not exists public.zn_players (
  who        text primary key check (char_length(who) between 8 and 40),
  name       text not null default 'Игрок' check (char_length(name) between 1 and 20),
  best_n     text check (best_n is null or best_n ~ '^9[0-9]{9}$'),
  best_v     bigint not null default 0 check (best_v between 0 and 10000000),
  total      bigint not null default 0 check (total between 0 and 100000000),
  spins      int not null default 0 check (spins between 0 and 1000000),
  updated_at timestamptz not null default now()
);
alter table public.zn_players enable row level security;
revoke all on public.zn_players from anon, authenticated;
create index if not exists zn_players_total on public.zn_players (total desc);
create index if not exists zn_players_best on public.zn_players (best_v desc);

-- Записать свой результат, вернуть место по коллекции.
create or replace function public.zn_submit(p_who text, p_name text, p_best_n text, p_best_v bigint, p_total bigint, p_spins int)
returns int language plpgsql security definer set search_path = public as $$
declare r int;
begin
  insert into zn_players(who,name,best_n,best_v,total,spins,updated_at)
  values (p_who, left(coalesce(nullif(trim(p_name),''),'Игрок'),20), p_best_n, greatest(p_best_v,0), greatest(p_total,0), greatest(p_spins,0), now())
  on conflict (who) do update set name=excluded.name, best_n=excluded.best_n, best_v=excluded.best_v,
    total=excluded.total, spins=excluded.spins, updated_at=now();
  select count(*)+1 into r from zn_players where total > (select total from zn_players where who=p_who);
  return r;
end $$;

-- Топ-50 и своё место.
create or replace function public.zn_top(p_mode text, p_who text)
returns table(place bigint, name text, best_n text, best_v bigint, total bigint, is_me boolean)
language sql security definer set search_path = public stable as $$
  with ranked as (
    select row_number() over (order by case when p_mode='best' then best_v else total end desc, updated_at) as place,
           name, best_n, best_v, total, who = p_who as is_me
    from zn_players where total > 0
  )
  select * from ranked where place <= 50 or is_me order by place;
$$;

revoke all on function public.zn_submit(text,text,text,bigint,bigint,int) from public;
revoke all on function public.zn_top(text,text) from public;
grant execute on function public.zn_submit(text,text,text,bigint,bigint,int) to anon;
grant execute on function public.zn_top(text,text) to anon;
