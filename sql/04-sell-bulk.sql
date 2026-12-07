-- ===== Золотые номера: массовая продажа обычных и необычных (07.12.2026) =====
create or replace function public.zn_sell_bulk(p_tg bigint, p_maxr int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare cnt int; sumv bigint; gain bigint;
begin
  if p_maxr not between 1 and 2 then return jsonb_build_object('error','bad_rarity'); end if;
  perform 1 from zn_users where tg=p_tg for update;
  if not found then return jsonb_build_object('error','no_user'); end if;
  with s as (update zn_numbers set sold=true where tg=p_tg and not sold and n is not null and r <= p_maxr returning v)
  select count(*), coalesce(sum(v),0), coalesce(sum(round(v*0.1)),0) into cnt, sumv, gain from s;
  if cnt = 0 then return jsonb_build_object('error','nothing'); end if;
  update zn_users set coins=coins+gain, sold_count=sold_count+cnt, sold_coins=sold_coins+gain where tg=p_tg;
  perform zn_bump(p_tg, array['d.sold','w.sold'], sumv);
  perform zn_recalc(p_tg);
  return jsonb_build_object('ok',true,'count',cnt,'gain',gain);
end $$;
revoke all on function public.zn_sell_bulk(bigint,int) from public, anon, authenticated;
grant execute on function public.zn_sell_bulk(bigint,int) to service_role;
