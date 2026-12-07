-- ===== Золотые номера: серверная игра (07.12.2026) =====
-- Все записи только через Edge Function zn (ключ service_role). anon может только читать рейтинг через zn_top.

create table if not exists public.zn_users (
  tg          bigint primary key,
  name        text not null default 'Игрок',
  coins       bigint not null default 20000 check (coins >= 0),
  energy      int    not null default 20 check (energy >= 0),
  day         date   not null default (now() at time zone 'Europe/Moscow')::date,
  pity        int    not null default 0,
  spins       int    not null default 0,
  sold_count  int    not null default 0,
  sold_coins  bigint not null default 0,
  paid_stars  int    not null default 0,
  best_n      text,
  best_v      bigint not null default 0,
  total       bigint not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create table if not exists public.zn_numbers (
  id          bigserial primary key,
  tg          bigint not null references public.zn_users(tg),
  n           text check (n is null or n ~ '^9[0-9]{9}$'),
  v           bigint,
  r           int not null check (r between 1 and 6),
  why         jsonb,
  src         text not null,
  sold        boolean not null default false,
  created_at  timestamptz not null default now()
);
create index if not exists zn_numbers_tg on public.zn_numbers (tg, created_at desc);
create index if not exists zn_numbers_tg_v on public.zn_numbers (tg, v desc) where not sold;
create table if not exists public.zn_payments (
  charge_id   text primary key,
  tg          bigint not null,
  pack        text not null,
  stars       int not null,
  coins       bigint not null,
  created_at  timestamptz not null default now()
);
alter table public.zn_users    enable row level security;
alter table public.zn_numbers  enable row level security;
alter table public.zn_payments enable row level security;
revoke all on public.zn_users, public.zn_numbers, public.zn_payments from anon, authenticated;
grant all on public.zn_users, public.zn_numbers, public.zn_payments to service_role;
grant usage, select on sequence public.zn_numbers_id_seq to service_role;
create index if not exists zn_users_total on public.zn_users (total desc);
create index if not exists zn_users_best  on public.zn_users (best_v desc);

-- Пакеты (должны совпадать с PACKS в функции и в приложении)
create or replace function public.zn_pack_coins(p text) returns bigint language sql immutable as $$
  select case p when 'p50' then 10000 when 'p150' then 33000 when 'p400' then 95000
                when 'p1000' then 260000 when 'p2500' then 700000 end::bigint $$;
create or replace function public.zn_pack_stars(p text) returns int language sql immutable as $$
  select case p when 'p50' then 50 when 'p150' then 150 when 'p400' then 400
                when 'p1000' then 1000 when 'p2500' then 2500 end $$;

-- Пересчёт коллекции (топ-10 непроданных) и рекорда
create or replace function public.zn_recalc(p_tg bigint) returns void language sql security definer set search_path = public as $$
  update zn_users u set
    total = coalesce((select sum(v) from (select v from zn_numbers where tg=p_tg and not sold and v is not null order by v desc limit 10) t),0),
    best_v = coalesce((select max(v) from zn_numbers where tg=p_tg and v is not null),0),
    best_n = (select n from zn_numbers where tg=p_tg and v is not null order by v desc, id limit 1),
    updated_at = now()
  where u.tg = p_tg $$;

-- Состояние игрока: создать, выдать ежедневный бонус, вернуть
create or replace function public.zn_state(p_tg bigint, p_name text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare u zn_users; today date := (now() at time zone 'Europe/Moscow')::date; bonus boolean := false;
begin
  insert into zn_users(tg,name) values (p_tg, left(coalesce(nullif(trim(p_name),''),'Игрок'),20))
  on conflict (tg) do update set name = left(coalesce(nullif(trim(p_name),''),zn_users.name),20);
  select * into u from zn_users where tg=p_tg for update;
  if u.day < today then
    update zn_users set day=today, energy=greatest(energy,20), coins=coins+3000 where tg=p_tg returning * into u;
    bonus := true;
  end if;
  return to_jsonb(u) || jsonb_build_object('bonus',bonus,
    'place',(select count(*)+1 from zn_users where total > u.total),
    'pending',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'r',r)),'[]') from zn_numbers where tg=p_tg and n is null));
end $$;

-- Начать крутку: списать ресурс, выбрать редкость (гарант, первый номер, кейсы)
create or replace function public.zn_spin_begin(p_tg bigint, p_src text, p_case text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare u zn_users; target int; x float8 := random(); odds float8[]; c float8 := 0; i int; price bigint; first boolean; nid bigint; tbl text;
begin
  select * into u from zn_users where tg=p_tg for update;
  if not found then return jsonb_build_object('error','no_user'); end if;
  if exists(select 1 from zn_numbers where tg=p_tg and n is null) then return jsonb_build_object('error','pending'); end if;
  first := u.spins = 0;
  if first then
    target := 3; tbl := 'first';
  elsif p_src = 'energy' then
    if u.energy < 1 then return jsonb_build_object('error','no_energy'); end if;
    update zn_users set energy = energy-1 where tg=p_tg; tbl := 'base';
  elsif p_src = 'coins' then
    if u.energy > 0 then return jsonb_build_object('error','use_energy'); end if;
    if u.coins < 2000 then return jsonb_build_object('error','no_coins'); end if;
    update zn_users set coins = coins-2000 where tg=p_tg; tbl := 'base';
  elsif p_src = 'case' then
    price := case p_case when 'silver' then 15000 when 'gold' then 60000 when 'plat' then 250000 end;
    if price is null then return jsonb_build_object('error','bad_case'); end if;
    if u.coins < price then return jsonb_build_object('error','no_coins'); end if;
    update zn_users set coins = coins-price where tg=p_tg; tbl := p_case;
  else return jsonb_build_object('error','bad_src'); end if;

  if tbl <> 'first' then
    odds := case tbl
      when 'base'   then array[.74,.195,.05,.0125,.0023,.0001]
      when 'silver' then array[0,.778,.185,.032,.0047,.00015]
      when 'gold'   then array[0,0,.80,.175,.023,.001]
      when 'plat'   then array[0,0,0,.86,.134,.006] end;
    target := null;
    for i in 1..6 loop c := c + odds[i]; if target is null and x < c then target := i; end if; end loop;
    if target is null then target := case tbl when 'base' then 1 when 'silver' then 2 when 'gold' then 3 else 4 end; end if;
    if tbl = 'base' then
      if u.pity + 1 >= 120 and target < 4 then target := 4; end if;
      update zn_users set pity = case when target >= 4 then 0 else pity+1 end where tg=p_tg;
    end if;
  end if;
  update zn_users set spins = spins+1, updated_at=now() where tg=p_tg;
  insert into zn_numbers(tg,r,src) values (p_tg,target,coalesce(p_case,p_src)) returning id into nid;
  return jsonb_build_object('id',nid,'r',target,'first',first);
end $$;

-- Завершить крутку: записать номер
create or replace function public.zn_spin_finish(p_tg bigint, p_id bigint, p_n text, p_v bigint, p_why jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k int;
begin
  update zn_numbers set n=p_n, v=p_v, why=p_why where id=p_id and tg=p_tg and n is null;
  get diagnostics k = row_count;
  if k = 0 then return jsonb_build_object('error','not_pending'); end if;
  perform zn_recalc(p_tg);
  return jsonb_build_object('ok',true);
end $$;

-- Продажа за 10% оценки
create or replace function public.zn_sell(p_tg bigint, p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare nv bigint; gain bigint;
begin
  update zn_numbers set sold=true where id=p_id and tg=p_tg and not sold and n is not null returning v into nv;
  if nv is null then return jsonb_build_object('error','not_found'); end if;
  gain := round(nv*0.1);
  update zn_users set coins=coins+gain, sold_count=sold_count+1, sold_coins=sold_coins+gain where tg=p_tg;
  perform zn_recalc(p_tg);
  return jsonb_build_object('ok',true,'gain',gain);
end $$;

-- Зачисление оплаты (идемпотентно по charge_id)
create or replace function public.zn_credit(p_charge text, p_tg bigint, p_pack text, p_stars int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare cc bigint := zn_pack_coins(p_pack); k int;
begin
  if cc is null or zn_pack_stars(p_pack) <> p_stars then return jsonb_build_object('error','bad_pack'); end if;
  insert into zn_users(tg) values (p_tg) on conflict do nothing;
  insert into zn_payments(charge_id,tg,pack,stars,coins) values (p_charge,p_tg,p_pack,p_stars,cc) on conflict do nothing;
  get diagnostics k = row_count;
  if k = 0 then return jsonb_build_object('ok',true,'dup',true); end if;
  update zn_users set coins=coins+cc, paid_stars=paid_stars+p_stars where tg=p_tg;
  return jsonb_build_object('ok',true,'coins',cc);
end $$;

-- История игрока: 150 последних и 50 самых дорогих непроданных
create or replace function public.zn_hist(p_tg bigint) returns jsonb
language sql security definer set search_path = public stable as $$
  select coalesce(jsonb_agg(x order by x.id desc),'[]') from (
    select id,n,v,r,why,src,extract(epoch from created_at)::bigint t from zn_numbers where tg=p_tg and not sold and n is not null
    order by id desc limit 150) x $$;
create or replace function public.zn_hist_top(p_tg bigint) returns jsonb
language sql security definer set search_path = public stable as $$
  select coalesce(jsonb_agg(x order by x.v desc),'[]') from (
    select id,n,v,r,why,src,extract(epoch from created_at)::bigint t from zn_numbers where tg=p_tg and not sold and n is not null
    order by v desc limit 50) x $$;

-- Рейтинг (публичный, только чтение)
drop function if exists public.zn_top(text,text);
create function public.zn_top(p_mode text, p_who text)
returns table(place bigint, name text, best_n text, best_v bigint, total bigint, is_me boolean)
language sql security definer set search_path = public stable as $$
  with ranked as (
    select row_number() over (order by case when p_mode='best' then best_v else total end desc, updated_at) as place,
           name, best_n, best_v, total, tg::text = p_who as is_me
    from zn_users where best_v > 0
  )
  select * from ranked where place <= 50 or is_me order by place;
$$;

do $$ declare f text; begin
  foreach f in array array['zn_recalc(bigint)','zn_state(bigint,text)','zn_spin_begin(bigint,text,text)',
    'zn_spin_finish(bigint,bigint,text,bigint,jsonb)','zn_sell(bigint,bigint)','zn_credit(text,bigint,text,int)',
    'zn_hist(bigint)','zn_hist_top(bigint)'] loop
    execute 'revoke all on function public.'||f||' from public, anon, authenticated';
    execute 'grant execute on function public.'||f||' to service_role';
  end loop; end $$;
revoke all on function public.zn_top(text,text) from public;
grant execute on function public.zn_top(text,text) to anon, authenticated;
-- Старый клиентский рейтинг закрыт
revoke all on function public.zn_submit(text,text,text,bigint,bigint,int) from public, anon, authenticated;

-- события оплаты из приложения
alter table public.zn_events drop constraint if exists zn_events_event_check;
alter table public.zn_events add constraint zn_events_event_check
  check (event in ('open','spin','share','want_real','want_pay','sell','case','tab','pay_paid','pay_cancelled','pay_failed','pay_pending'));
