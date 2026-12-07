-- ===== Золотые номера: задания, стрик, пропуск, друзья, конкурс роликов, профили (07.12.2026) =====
alter table public.zn_users add column if not exists username text;
alter table public.zn_users add column if not exists show_tg boolean not null default true;
alter table public.zn_users add column if not exists ref_code text;
alter table public.zn_users add column if not exists referred_by bigint;
alter table public.zn_users add column if not exists ref_bonus_done boolean not null default false;
alter table public.zn_users add column if not exists active_days int not null default 1;
alter table public.zn_users add column if not exists ref_claimed int not null default 0;
alter table public.zn_users add column if not exists ref_earned bigint not null default 0;
alter table public.zn_users add column if not exists ref_earn_day date;
alter table public.zn_users add column if not exists ref_earn_today bigint not null default 0;
alter table public.zn_users add column if not exists streak int not null default 0;
alter table public.zn_users add column if not exists streak_last date;
alter table public.zn_users add column if not exists prog jsonb not null default '{}';
alter table public.zn_users add column if not exists pass_month text;
alter table public.zn_users add column if not exists pass_pts int not null default 0;
alter table public.zn_users add column if not exists pass_claimed int not null default 0;
create unique index if not exists zn_users_ref_code on public.zn_users (ref_code);
create index if not exists zn_users_referred on public.zn_users (referred_by);
update public.zn_users set ref_code = substr(md5(tg::text||'zn-ref'),1,8) where ref_code is null;

create table if not exists public.zn_videos (
  id bigserial primary key,
  tg bigint not null references public.zn_users(tg),
  url text not null unique check (char_length(url) between 12 and 300),
  month text not null,
  status text not null default 'new' check (status in ('new','ok','bad')),
  created_at timestamptz not null default now()
);
alter table public.zn_videos enable row level security;
revoke all on public.zn_videos from anon, authenticated;
grant all on public.zn_videos to service_role;
grant usage, select on sequence public.zn_videos_id_seq to service_role;

create or replace function public.zn_today() returns date language sql stable as $$ select (now() at time zone 'Europe/Moscow')::date $$;
create or replace function public.zn_week() returns text language sql stable as $$ select to_char(zn_today(),'IYYY-IW') $$;
create or replace function public.zn_month() returns text language sql stable as $$ select to_char(zn_today(),'YYYY-MM') $$;

-- Прогресс заданий: сброс по дню и неделе
create or replace function public.zn_prog_norm(p jsonb) returns jsonb language plpgsql stable as $$
declare d text := zn_today()::text; w text := zn_week(); k text;
begin
  p := coalesce(p,'{}');
  if coalesce(p->>'d','') <> d then
    for k in select jsonb_object_keys(p) loop if k like 'd.%' then p := p - k; end if; end loop;
    p := p - 'dc' || jsonb_build_object('d',d,'dc','[]'::jsonb);
  end if;
  if coalesce(p->>'w','') <> w then
    for k in select jsonb_object_keys(p) loop if k like 'w.%' then p := p - k; end if; end loop;
    p := p - 'wc' || jsonb_build_object('w',w,'wc','[]'::jsonb);
  end if;
  return p;
end $$;
create or replace function public.zn_bump(p_tg bigint, p_keys text[], p_amt bigint) returns void
language plpgsql security definer set search_path = public as $$
declare p jsonb; k text;
begin
  select zn_prog_norm(prog) into p from zn_users where tg=p_tg for update;
  if p is null then return; end if;
  foreach k in array p_keys loop p := jsonb_set(p, array[k], to_jsonb(coalesce((p->>k)::bigint,0)+p_amt)); end loop;
  update zn_users set prog=p where tg=p_tg;
end $$;

-- Определения заданий: ключ, период, счётчик, цель, энергия, монеты, очки пропуска
create or replace function public.zn_task_defs() returns table(key text, per text, metric text, target bigint, en int, coins int, pts int, title text)
language sql immutable as $$ values
  ('d_spin10','d','d.spins',10::bigint,5,0,30,'Сделай 10 круток'),
  ('d_rare','d','d.rare',1,5,0,30,'Выбей «Редкий» или выше'),
  ('d_share','d','d.share',1,10,0,30,'Похвастайся номером'),
  ('d_case','d','d.case',1,10,0,30,'Открой любой кейс'),
  ('d_sell','d','d.sold',10000,5,0,30,'Продай номеров с оценкой от 10 000 монет'),
  ('w_spin150','w','w.spins',150,50,0,60,'Сделай 150 круток'),
  ('w_epic3','w','w.epic',3,60,0,60,'Собери 3 эпических номера'),
  ('w_sell','w','w.sold',500000,50,0,60,'Продай номеров с оценкой от 500 000 монет'),
  ('w_days5','w','w.days',5,50,0,60,'Заходи 5 разных дней'),
  ('w_ref','w','w.ref',1,80,10000,60,'Позови друга (он должен сделать первую крутку)')
$$;
-- Стрик 7 дней: энергия и монеты
create or replace function public.zn_streak_reward(d int, out en int, out coins int) language sql immutable as $$
  select (array[10,0,10,0,15,0,25])[d], (array[0,3000,0,5000,0,8000,20000])[d] $$;
-- Пропуск: 20 уровней по 100 очков
create or replace function public.zn_pass_reward(l int, out en int, out coins int) language sql immutable as $$
  select case when l%5=0 then 0 when l%2=0 then 10 else 0 end,
         case l when 5 then 20000 when 10 then 60000 when 15 then 100000 when 20 then 250000 else case when l%2=1 then 3000+l*500 else 0 end end $$;
-- Лесенка друзей (засчитанные друзья за всё время)
create or replace function public.zn_ref_steps() returns table(i int, need int, coins int) language sql immutable as $$
  values (1,3,10000),(2,10,30000),(3,25,80000),(4,50,200000),(5,100,500000),(6,250,1500000) $$;
drop function if exists public.zn_ref_q(zn_users);
create or replace function public.zn_ref_q(p_spins bigint, p_days bigint, p_paid bigint) returns boolean language sql immutable as $$
  select (p_spins >= 10 and p_days >= 2) or p_paid > 0 $$;

-- Состояние (новая версия: username и стартовый параметр)
drop function if exists public.zn_state(bigint,text);
create or replace function public.zn_state(p_tg bigint, p_name text, p_username text default null, p_start text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare u zn_users; today date := zn_today(); bonus boolean := false; isnew boolean; ref bigint; q int; qm int;
begin
  insert into zn_users(tg,name,username,ref_code) values (p_tg, left(coalesce(nullif(trim(p_name),''),'Игрок'),20), nullif(p_username,''), substr(md5(p_tg::text||'zn-ref'),1,8))
  on conflict (tg) do update set name = left(coalesce(nullif(trim(p_name),''),zn_users.name),20), username = nullif(p_username,'')
  returning (xmax = 0) into isnew;
  if isnew and p_start ~ '^r[0-9a-f]{8}$' then
    select tg into ref from zn_users where ref_code = substr(p_start,2) and tg <> p_tg;
    if ref is not null then update zn_users set referred_by = ref where tg = p_tg; end if;
  end if;
  if isnew then perform zn_bump(p_tg, array['w.days'], 1); end if;
  select * into u from zn_users where tg=p_tg for update;
  if u.day < today then
    update zn_users set day=today, energy=greatest(energy,20), coins=coins+3000, active_days=active_days+1 where tg=p_tg returning * into u;
    perform zn_bump(p_tg, array['w.days'], 1);
    bonus := true;
  end if;
  if coalesce(u.pass_month,'') <> zn_month() then update zn_users set pass_month=zn_month(), pass_pts=0, pass_claimed=0 where tg=p_tg; end if;
  update zn_users set prog = zn_prog_norm(prog) where tg=p_tg returning * into u;
  select count(*) into q from zn_users f where f.referred_by=p_tg and zn_ref_q(f.spins,f.active_days,f.paid_stars);
  select count(*) into qm from zn_users f where f.referred_by=p_tg and zn_ref_q(f.spins,f.active_days,f.paid_stars) and to_char(f.created_at at time zone 'Europe/Moscow','YYYY-MM') = zn_month();
  return to_jsonb(u) || jsonb_build_object('bonus',bonus,
    'place',(select count(*)+1 from zn_users where total > u.total),
    'friends',(select count(*) from zn_users where referred_by=p_tg),
    'friends_q',q, 'friends_qm',qm,
    'can_promo', u.referred_by is null and u.created_at > now() - interval '24 hours',
    'pending',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'r',r)),'[]') from zn_numbers where tg=p_tg and n is null));
end $$;

-- Крутка: + счётчики заданий и бонус за друга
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
  perform zn_bump(p_tg, array['d.spins','w.spins'], 1);
  if target >= 3 then perform zn_bump(p_tg, array['d.rare'], 1); end if;
  if target >= 4 then perform zn_bump(p_tg, array['w.epic'], 1); end if;
  if tbl in ('silver','gold','plat') then perform zn_bump(p_tg, array['d.case'], 1); end if;
  if first and u.referred_by is not null and not u.ref_bonus_done then
    update zn_users set coins = coins + 5000, ref_bonus_done = true where tg = p_tg;
    update zn_users set coins = coins + 5000 where tg = u.referred_by;
    perform zn_bump(u.referred_by, array['w.ref'], 1);
  end if;
  return jsonb_build_object('id',nid,'r',target,'first',first);
end $$;

-- Завершение: + 1% другу-пригласившему с эпических и выше (до 30 000 монет в сутки)
create or replace function public.zn_spin_finish(p_tg bigint, p_id bigint, p_n text, p_v bigint, p_why jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k int; rr int; ref bigint; gain bigint;
begin
  update zn_numbers set n=p_n, v=p_v, why=p_why where id=p_id and tg=p_tg and n is null returning r into rr;
  get diagnostics k = row_count;
  if k = 0 then return jsonb_build_object('error','not_pending'); end if;
  perform zn_recalc(p_tg);
  if rr >= 4 then
    select referred_by into ref from zn_users where tg=p_tg;
    if ref is not null then
      update zn_users set ref_earn_today = case when ref_earn_day = zn_today() then ref_earn_today else 0 end, ref_earn_day = zn_today() where tg = ref;
      select least(p_v/100, 30000 - ref_earn_today) into gain from zn_users where tg = ref;
      if gain > 0 then update zn_users set coins=coins+gain, ref_earned=ref_earned+gain, ref_earn_today=ref_earn_today+gain where tg=ref; end if;
    end if;
  end if;
  return jsonb_build_object('ok',true);
end $$;

-- Продажа: + счётчик проданной оценки
create or replace function public.zn_sell(p_tg bigint, p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare nv bigint; gain bigint;
begin
  update zn_numbers set sold=true where id=p_id and tg=p_tg and not sold and n is not null returning v into nv;
  if nv is null then return jsonb_build_object('error','not_found'); end if;
  gain := round(nv*0.1);
  update zn_users set coins=coins+gain, sold_count=sold_count+1, sold_coins=sold_coins+gain where tg=p_tg;
  perform zn_bump(p_tg, array['d.sold','w.sold'], nv);
  perform zn_recalc(p_tg);
  return jsonb_build_object('ok',true,'gain',gain);
end $$;

-- Действия: стрик, задание, пропуск, лесенка друзей, промокод, ролик, настройки, «поделился»
create or replace function public.zn_act(p_tg bigint, p_op text, p_arg text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare u zn_users; d record; p jsonb; today date := zn_today(); s int; r record; lvl int; e int := 0; c bigint := 0; ref bigint; q int; n int;
begin
  select * into u from zn_users where tg=p_tg for update;
  if not found then return jsonb_build_object('error','no_user'); end if;
  p := zn_prog_norm(u.prog);
  if p_op = 'streak' then
    if u.streak_last = today then return jsonb_build_object('error','already'); end if;
    s := case when u.streak_last = today - 1 then (u.streak % 7) + 1 else 1 end;
    select * into r from zn_streak_reward(s);
    update zn_users set streak=s, streak_last=today, energy=energy+r.en, coins=coins+r.coins where tg=p_tg;
    return jsonb_build_object('ok',true,'en',r.en,'coins',r.coins,'day',s);
  elsif p_op = 'task' then
    select * into d from zn_task_defs() t where t.key = p_arg;
    if not found then return jsonb_build_object('error','bad_task'); end if;
    if coalesce((p->>d.metric)::bigint,0) < d.target then return jsonb_build_object('error','not_done'); end if;
    if (p->(d.per||'c')) ? d.key then return jsonb_build_object('error','already'); end if;
    p := jsonb_set(p, array[d.per||'c'], (p->(d.per||'c')) || to_jsonb(d.key));
    update zn_users set prog=p, energy=energy+d.en, coins=coins+d.coins, pass_pts=least(pass_pts+d.pts,2000) where tg=p_tg;
    return jsonb_build_object('ok',true,'en',d.en,'coins',d.coins,'pts',d.pts);
  elsif p_op = 'pass' then
    lvl := least(u.pass_pts/100, 20);
    if lvl <= u.pass_claimed then return jsonb_build_object('error','nothing'); end if;
    for s in u.pass_claimed+1 .. lvl loop select * into r from zn_pass_reward(s); e := e + r.en; c := c + r.coins; end loop;
    update zn_users set pass_claimed=lvl, energy=energy+e, coins=coins+c where tg=p_tg;
    return jsonb_build_object('ok',true,'en',e,'coins',c);
  elsif p_op = 'ladder' then
    select count(*) into q from zn_users f where f.referred_by=p_tg and zn_ref_q(f.spins,f.active_days,f.paid_stars);
    select coalesce(sum(x.coins),0), coalesce(max(x.i),u.ref_claimed) into c, n from zn_ref_steps() x where x.i > u.ref_claimed and x.need <= q;
    if c = 0 then return jsonb_build_object('error','nothing'); end if;
    update zn_users set ref_claimed=n, coins=coins+c where tg=p_tg;
    return jsonb_build_object('ok',true,'coins',c);
  elsif p_op = 'promo' then
    if u.referred_by is not null or u.created_at < now() - interval '24 hours' then return jsonb_build_object('error','promo_late'); end if;
    select tg into ref from zn_users where ref_code = lower(trim(p_arg)) and tg <> p_tg;
    if ref is null then return jsonb_build_object('error','promo_bad'); end if;
    if (select referred_by from zn_users where tg=ref) = p_tg then return jsonb_build_object('error','promo_bad'); end if;
    update zn_users set referred_by = ref where tg=p_tg;
    if u.spins > 0 and not u.ref_bonus_done then
      update zn_users set coins=coins+5000, ref_bonus_done=true where tg=p_tg;
      update zn_users set coins=coins+5000 where tg=ref;
      perform zn_bump(ref, array['w.ref'], 1);
    end if;
    return jsonb_build_object('ok',true);
  elsif p_op = 'video' then
    if p_arg !~* '^https://(www\.|m\.|vm\.|vt\.)?(tiktok\.com|youtube\.com|youtu\.be|vk\.com|vk\.ru|vkvideo\.ru|instagram\.com|rutube\.ru|dzen\.ru)/' then return jsonb_build_object('error','video_bad'); end if;
    select count(*) into n from zn_videos where tg=p_tg and month=zn_month();
    if n >= 10 then return jsonb_build_object('error','video_limit'); end if;
    insert into zn_videos(tg,url,month) values (p_tg, left(p_arg,300), zn_month()) on conflict (url) do nothing;
    get diagnostics n = row_count;
    if n = 0 then return jsonb_build_object('error','video_dup'); end if;
    return jsonb_build_object('ok',true);
  elsif p_op = 'show_tg' then
    update zn_users set show_tg = (p_arg = '1') where tg=p_tg;
    return jsonb_build_object('ok',true);
  elsif p_op = 'shared' then
    perform zn_bump(p_tg, array['d.share'], 1);
    return jsonb_build_object('ok',true);
  end if;
  return jsonb_build_object('error','bad_op');
end $$;

-- Данные для вкладок «Задания» и «Друзья»
create or replace function public.zn_social(p_tg bigint) returns jsonb
language sql security definer set search_path = public stable as $$
  select jsonb_build_object(
    'tasks',(select jsonb_agg(jsonb_build_object('key',t.key,'per',t.per,'target',t.target,'en',t.en,'coins',t.coins,'pts',t.pts,'title',t.title,
              'have',coalesce((zn_prog_norm(u.prog)->>t.metric)::bigint,0),'done',(zn_prog_norm(u.prog)->(t.per||'c')) ? t.key)) from zn_task_defs() t),
    'streak',jsonb_build_object('n',u.streak,'last',u.streak_last,'today',zn_today()),
    'pass',jsonb_build_object('pts',u.pass_pts,'claimed',u.pass_claimed),
    'ref',jsonb_build_object('code',u.ref_code,'friends',(select count(*) from zn_users f where f.referred_by=u.tg),
            'q',(select count(*) from zn_users f where f.referred_by=u.tg and zn_ref_q(f.spins,f.active_days,f.paid_stars)),'earned',u.ref_earned,'claimed',u.ref_claimed,
            'list',(select coalesce(jsonb_agg(jsonb_build_object('name',f.name,'spins',f.spins,'days',f.active_days,'q',zn_ref_q(f.spins,f.active_days,f.paid_stars)) order by f.created_at desc),'[]') from (select * from zn_users f where f.referred_by=u.tg order by created_at desc limit 30) f)),
    'videos',(select coalesce(jsonb_agg(jsonb_build_object('url',v.url,'status',v.status) order by v.id desc),'[]') from zn_videos v where v.tg=u.tg and v.month=zn_month()))
  from zn_users u where u.tg = p_tg $$;

-- Конкурс роликов (публичный): засчитанные новые игроки за месяц
create or replace function public.zn_contest(p_who text)
returns table(place bigint, name text, username text, cnt bigint, has_video boolean, is_me boolean)
language sql security definer set search_path = public stable as $$
  with c as (
    select f.referred_by as tg, count(*) cnt from zn_users f
    where f.referred_by is not null and zn_ref_q(f.spins,f.active_days,f.paid_stars) and to_char(f.created_at at time zone 'Europe/Moscow','YYYY-MM') = zn_month()
    group by f.referred_by),
  r as (
    select row_number() over (order by c.cnt desc, u.created_at) place, u.name, case when u.show_tg then u.username end username, c.cnt,
      exists(select 1 from zn_videos v where v.tg=u.tg and v.month=zn_month() and v.status='ok') has_video, u.tg::text = p_who is_me
    from c join zn_users u on u.tg=c.tg)
  select * from r where place <= 25 or is_me order by place $$;

-- Рейтинг с Telegram-профилем (только если игрок не скрыл)
drop function if exists public.zn_top(text,text);
create function public.zn_top(p_mode text, p_who text)
returns table(place bigint, name text, username text, best_n text, best_v bigint, total bigint, is_me boolean)
language sql security definer set search_path = public stable as $$
  with ranked as (
    select row_number() over (order by case when p_mode='best' then best_v else total end desc, updated_at) as place,
           name, case when show_tg then username end, best_n, best_v, total, tg::text = p_who as is_me
    from zn_users where best_v > 0
  )
  select * from ranked where place <= 50 or is_me order by place;
$$;

-- Картинки «Похвастаться»: публичное хранилище
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('shares','shares',true, 2000000, array['image/jpeg']) on conflict (id) do nothing;

do $$ declare f text; begin
  foreach f in array array['zn_state(bigint,text,text,text)','zn_spin_begin(bigint,text,text)','zn_spin_finish(bigint,bigint,text,bigint,jsonb)',
    'zn_sell(bigint,bigint)','zn_act(bigint,text,text)','zn_social(bigint)','zn_bump(bigint,text[],bigint)'] loop
    execute 'revoke all on function public.'||f||' from public, anon, authenticated';
    execute 'grant execute on function public.'||f||' to service_role';
  end loop; end $$;
revoke all on function public.zn_top(text,text) from public;
revoke all on function public.zn_contest(text) from public;
grant execute on function public.zn_top(text,text) to anon, authenticated, service_role;
grant execute on function public.zn_contest(text) to anon, authenticated, service_role;

-- Модерация роликов (выполнять вручную):
--   select id, tg, url, status, created_at from zn_videos where status='new' order by id;
--   update zn_videos set status='ok' where id = ...;   -- принять
--   update zn_videos set status='bad' where id = ...;  -- отклонить
