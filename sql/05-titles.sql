-- Знак ₽ заменён на игровые монеты в названиях заданий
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
