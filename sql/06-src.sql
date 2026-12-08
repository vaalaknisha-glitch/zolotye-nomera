-- 08.12.2026: метки источников. Ссылки t.me/zolotnomer_bot?startapp=s_yt (или ?start=s_yt).
-- Метка пишется один раз, при первом входе. Реферальные r<код> работают как раньше (src='ref').
alter table public.zn_users add column if not exists src text check (src is null or char_length(src) <= 16);

create or replace function public.zn_state(p_tg bigint, p_name text, p_username text default null, p_start text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare u zn_users; today date := zn_today(); bonus boolean := false; isnew boolean; ref bigint; q int; qm int;
begin
  insert into zn_users(tg,name,username,ref_code) values (p_tg, left(coalesce(nullif(trim(p_name),''),'Игрок'),20), nullif(p_username,''), substr(md5(p_tg::text||'zn-ref'),1,8))
  on conflict (tg) do update set name = left(coalesce(nullif(trim(p_name),''),zn_users.name),20), username = nullif(p_username,'')
  returning (xmax = 0) into isnew;
  if isnew and p_start ~ '^r[0-9a-f]{8}$' then
    select tg into ref from zn_users where ref_code = substr(p_start,2) and tg <> p_tg;
    if ref is not null then update zn_users set referred_by = ref, src = 'ref' where tg = p_tg; end if;
  elsif isnew and p_start ~ '^s_[a-z0-9]{1,12}$' then
    update zn_users set src = p_start where tg = p_tg;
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

-- Отчёт по источникам: select * from zn_report_src;
create or replace view public.zn_report_src as
select coalesce(src, case when referred_by is not null then 'ref' else 'без метки' end) as src,
  count(*) as players,
  count(*) filter (where created_at >= now() - interval '24 hours') as new_24h,
  count(*) filter (where spins >= 10) as spins_10plus,
  count(*) filter (where active_days >= 2) as days_2plus,
  count(*) filter (where paid_stars > 0) as payers,
  coalesce(sum(paid_stars),0) as stars,
  coalesce(sum(spins),0) as spins
from public.zn_users
group by 1 order by players desc;
revoke all on public.zn_report_src from public, anon, authenticated;
