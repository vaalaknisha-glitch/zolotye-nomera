// Золотые номера — серверная логика. Edge Function "zn" (Supabase). Verify JWT: OFF.
// Секрет: BOT_TOKEN (вводит владелец бота в Supabase → Edge Functions → Secrets).
// Маршруты: POST /zn/api (приложение, авторизация по Telegram initData), POST /zn/hook (вебхук Telegram), GET /zn/setup (поставить вебхук).
const TOKEN = Deno.env.get('BOT_TOKEN') ?? '';
const SB = Deno.env.get('SUPABASE_URL') ?? '';
function secretKey(): string {
  const k = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (k) return k;
  try { const m = JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS') ?? '{}'); return m.default ?? Object.values(m)[0] ?? ''; } catch { return ''; }
}
const KEY = secretKey();
const APP_URL = 'https://vaalaknisha-glitch.github.io/zolotye-nomera/';
const PACKS: Record<string, { stars: number; coins: number }> = {
  p50: { stars: 50, coins: 10000 }, p150: { stars: 150, coins: 33000 }, p400: { stars: 400, coins: 95000 },
  p1000: { stars: 1000, coins: 260000 }, p2500: { stars: 2500, coins: 700000 },
};
const CORS = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': 'content-type', 'Access-Control-Allow-Methods': 'POST, GET, OPTIONS' };
const json = (o: unknown, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { ...CORS, 'Content-Type': 'application/json' } });

// ---------- движок номеров (копия клиентского, RNG криптографический) ----------
// deno-lint-ignore-file no-var
function rnd(n){const a=new Uint32Array(1);crypto.getRandomValues(a);return a[0]%n}
function digit(){return String(rnd(10))}
function rep(c,n){return new Array(n+1).join(c)}
var CODES=['900','901','902','903','904','905','906','908','909','910','911','912','913','914','915','916','917','918','919','920','921','922','925','926','927','928','929','930','931','932','936','937','939','950','951','952','953','958','960','961','962','963','964','965','966','967','968','969','977','978','980','981','982','983','985','986','987','988','989','991','992','993','994','995','996','997','999'];
var TEMPL=[
 {w:22,f:function(){var a=digit(),b=digit();return digit()+digit()+digit()+a+a+b+b}},
 {w:18,f:function(){var a=digit(),b=digit();return digit()+digit()+digit()+a+b+a+b}},
 {w:14,f:function(){var a=digit();return digit()+digit()+digit()+digit()+a+a+a}},
 {w:10,f:function(){var s=rnd(6),r='';for(var i=0;i<4;i++)r+=String(s+i);return digit()+digit()+digit()+r}},
 {w:8,f:function(){var a=digit(),b=digit(),c=digit(),d=digit();return a+b+c+d+c+b+a}},
 {w:7,f:function(){return digit()+digit()+digit()+'0000'}},
 {w:6,f:function(){var a=digit();return digit()+digit()+digit()+rep(a,4)}},
 {w:5,f:function(){return digit()+digit()+digit()+(rnd(2)?'19':'20')+String(rnd(2)?60+rnd(40):rnd(26)).padStart(2,'0')}},
 {w:4,f:function(){return digit()+digit()+digit()+'7777'}},
 {w:3,f:function(){var a=digit(),b=digit();return a+a+a+b+b+b+b}},
 {w:1.5,f:function(){var a=digit();return digit()+rep(a,6)}},
 {w:0.3,f:function(){return rep(digit(),7)}}];
function pickTempl(){var tot=0,i;for(i=0;i<TEMPL.length;i++)tot+=TEMPL[i].w;var x=rnd(1000000)/1000000*tot;for(i=0;i<TEMPL.length;i++){x-=TEMPL[i].w;if(x<=0)return TEMPL[i].f()}return TEMPL[0].f()}
var SPECIAL=['999','977','900','911','988','966'];
function generate(){var code=rnd(1000000)/1000000<0.15?SPECIAL[rnd(SPECIAL.length)]:CODES[rnd(CODES.length)];var tail='';if(rnd(1000000)/1000000<0.45)tail=pickTempl();else for(var i=0;i<7;i++)tail+=digit();return code+tail}
function runLen(s){var b=1,c=1;for(var i=1;i<s.length;i++){c=s[i]===s[i-1]?c+1:1;if(c>b)b=c}return b}
function tailRun(s){var c=s[s.length-1],n=0;for(var i=s.length-1;i>=0&&s[i]===c;i--)n++;return n}
function stairs(s){var b=1,u=1,d=1;for(var i=1;i<s.length;i++){var k=s.charCodeAt(i)-s.charCodeAt(i-1);u=k===1?u+1:1;d=k===-1?d+1:1;b=Math.max(b,u,d)}return b}
var GEN={'0':'нулей','1':'единиц','2':'двоек','3':'троек','4':'четвёрок','5':'пятёрок','6':'шестёрок','7':'семёрок','8':'восьмёрок','9':'девяток'};
var WORD={'0':'нуля','1':'единицы','2':'двойки','3':'тройки','4':'четвёрки','5':'пятёрки','6':'шестёрки','7':'семёрки','8':'восьмёрки','9':'девятки'};
function score(n){
  var code=n.slice(0,3),t=n.slice(3),l4=t.slice(3),mult=1,why=[];
  function add(m,x){mult*=m;why.push([x,m])}
  var tr=tailRun(t);
  if(tr>=7)add(500,'Монолит');else if(tr===6)add(120,'Шесть '+GEN[t[6]]);else if(tr===5)add(40,'Пять '+GEN[t[6]]);
  else if(tr===4)add(15,'Четыре '+WORD[t[6]]);else if(tr===3)add(4,'Три в конце');
  else{var rl=runLen(t);if(rl>=4)add(5,rl+' подряд');else if(rl===3)add(2,'Тройка')}
  if(tr<4){if(l4[0]===l4[1]&&l4[2]===l4[3]&&l4[0]!==l4[2])add(3,'Две пары');if(l4.slice(0,2)===l4.slice(2)&&l4[0]!==l4[1])add(3,'Повтор блока')}
  if(t===t.split('').reverse().join('')&&tr<7)add(8,'Зеркальный');
  var s=stairs(t);if(s>=5)add(12,'Лесенка из '+s);else if(s===4)add(4,'Лесенка');
  if(/000$/.test(t)&&tr<4)add(6,'Круглый');else if(/00$/.test(t)&&tr<3)add(2,'Два нуля');
  if(/(19[6-9]\d|20[0-2]\d)$/.test(t)&&tr<3)add(2,'Как год');
  if((t.match(/7/g)||[]).length>=4&&t[6]!=='7')add(3,'Семёрки');
  var u={};t.split('').forEach(function(c){u[c]=1});var k=Object.keys(u).length;
  if(k<=2&&tr<7)add(6,'Две цифры');else if(k===3)add(2,'Три цифры');
  if(code[0]===code[1]&&code[1]===code[2])add(3,'Код '+code);else if(code==='911'||code==='900')add(2,'Код '+code);
  var base=Math.round((600+rnd(900))/10)*10,v=base*mult;
  var r=v<2000?1:v<8000?2:v<40000?3:v<200000?4:v<1500000?5:6;
  return{value:v,rarity:r,why:why,base:base};
}

function rollR(target:number){var n,s,g=0;do{n=generate();s=score(n);g++}while(s.rarity!==target&&g<300000);return{n:n,v:s.value,r:s.rarity,why:s.why}}


// ---------- база ----------
async function rpc(fn: string, args: Record<string, unknown>) {
  const h: Record<string, string> = { apikey: KEY, 'Content-Type': 'application/json' };
  if (KEY.startsWith('eyJ')) h.Authorization = 'Bearer ' + KEY;
  const r = await fetch(`${SB}/rest/v1/rpc/${fn}`, { method: 'POST', headers: h, body: JSON.stringify(args) });
  const t = await r.text();
  if (!r.ok) throw new Error(`rpc ${fn} ${r.status} ${t.slice(0, 200)}`);
  return t ? JSON.parse(t) : null;
}

// ---------- Telegram ----------
const enc = new TextEncoder();
async function hmac(key: ArrayBuffer | Uint8Array, data: string) {
  const k = await crypto.subtle.importKey('raw', key, { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return new Uint8Array(await crypto.subtle.sign('HMAC', k, enc.encode(data)));
}
const hex = (b: Uint8Array) => [...b].map((x) => x.toString(16).padStart(2, '0')).join('');
type U = { id: number; name: string; username: string; start: string };
async function checkInit(initData: string): Promise<U | null> {
  if (!TOKEN || !initData || initData.length > 4096) return null;
  const p = new URLSearchParams(initData);
  const hash = p.get('hash'); if (!hash) return null;
  p.delete('hash');
  const dcs = [...p.entries()].sort(([a], [b]) => (a < b ? -1 : 1)).map(([k, v]) => `${k}=${v}`).join('\n');
  const secret = await hmac(enc.encode('WebAppData'), TOKEN);
  const calc = hex(await hmac(secret, dcs));
  if (calc.length !== hash.length) return null;
  let diff = 0; for (let i = 0; i < calc.length; i++) diff |= calc.charCodeAt(i) ^ hash.charCodeAt(i);
  if (diff) return null;
  const age = Date.now() / 1000 - Number(p.get('auth_date') || 0);
  if (!(age < 86400)) return null;
  try {
    const u = JSON.parse(p.get('user') || '{}'); if (!u.id) return null;
    const un = /^[A-Za-z0-9_]{4,32}$/.test(String(u.username || '')) ? String(u.username) : '';
    return { id: Number(u.id), name: String(u.first_name || 'Игрок').slice(0, 20), username: un, start: String(p.get('start_param') || '').slice(0, 64) };
  } catch { return null; }
}
async function tg(method: string, body: unknown) {
  const r = await fetch(`https://api.telegram.org/bot${TOKEN}/${method}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  return await r.json();
}
async function hookSecret() { return hex(new Uint8Array(await crypto.subtle.digest('SHA-256', enc.encode('zn-hook:' + TOKEN)))).slice(0, 48); }

// ---------- игра ----------
async function finish(tgid: number, id: number, r: number) {
  const x = rollR(r);
  await rpc('zn_spin_finish', { p_tg: tgid, p_id: id, p_n: x.n, p_v: x.v, p_why: x.why });
  return x;
}
async function state(u: U) {
  const a = { p_tg: u.id, p_name: u.name, p_username: u.username || null, p_start: u.start || null };
  let s = await rpc('zn_state', a);
  if (s.pending && s.pending.length) { for (const p of s.pending) await finish(u.id, p.id, p.r); s = await rpc('zn_state', a); }
  for (const k of ['pending', 'tg', 'referred_by', 'ref_earn_day', 'ref_earn_today', 'pass_month']) delete s[k];
  return s;
}
// Картинка «Похвастаться»: кладём JPEG в Storage и готовим сообщение для tg.shareMessage
async function share(u: U, b: any) {
  const id = Number(b.id) || 0;
  const h: Record<string, string> = { apikey: KEY };
  if (KEY.startsWith('eyJ')) h.Authorization = 'Bearer ' + KEY;
  const q = await fetch(`${SB}/rest/v1/zn_numbers?id=eq.${id}&tg=eq.${u.id}&n=not.is.null&select=n,v,r`, { headers: h });
  const rows = q.ok ? await q.json() : [];
  if (!rows.length) return json({ error: 'not_found' }, 404);
  const img = String(b.img || '');
  if (!img.startsWith('/9j/') || img.length > 2_000_000) return json({ error: 'bad_img' }, 400);
  const bin = Uint8Array.from(atob(img), (c) => c.charCodeAt(0));
  const name = `${u.id}-${id}.jpg`;
  const up = await fetch(`${SB}/storage/v1/object/shares/${name}`, { method: 'POST', headers: { ...h, 'Content-Type': 'image/jpeg', 'x-upsert': 'true', 'cache-control': '3600' }, body: bin });
  if (!up.ok) { console.error('upload', up.status, await up.text()); return json({ error: 'upload' }, 502); }
  const url = `${SB}/storage/v1/object/public/shares/${name}?v=${Date.now() % 100000}`;
  const st = await state(u);
  const link = `https://t.me/${BOT}?startapp=r${st.ref_code}`;
  const caption = `Мой номер в «Золотых номерах»: ${RN[rows[0].r] || ''}, оценка ${Number(rows[0].v).toLocaleString('ru-RU')} монет. Сможешь круче?\nПо ссылке +5 000 монет после первой крутки.`;
  const markup = { inline_keyboard: [[{ text: 'Крутить свой номер', url: link }]] };
  await rpc('zn_act', { p_tg: u.id, p_op: 'shared', p_arg: null });
  const r = await tg('savePreparedInlineMessage', { user_id: u.id, result: { type: 'photo', id: `s${id}`, photo_url: url, thumbnail_url: url, caption, reply_markup: markup },
    allow_user_chats: true, allow_bot_chats: false, allow_group_chats: true, allow_channel_chats: true });
  if (r.ok) return json({ prepared: r.result.id, link });
  console.error('prepared', r.description);
  // запасной путь: присылаем картинку в чат с ботом, её можно переслать
  const s2 = await tg('sendPhoto', { chat_id: u.id, photo: url, caption: caption + '\n\nПерешли это сообщение другу 👆', reply_markup: markup });
  return json({ sent: !!s2.ok, link, detail: r.description });
}
const RN = ['', 'Обычный', 'Необычный', 'Редкий', 'Эпический', 'Легендарный', 'Мифический'];
const BOT = 'zolotnomer_bot';
const ACTS = new Set(['streak', 'task', 'pass', 'ladder', 'promo', 'video', 'show_tg']);
async function api(req: Request) {
  let b: any; try { b = await req.json(); } catch { return json({ error: 'bad_json' }, 400); }
  const u = await checkInit(String(b.initData || ''));
  if (!u) return json({ error: TOKEN ? 'auth' : 'no_token' }, 403);
  const op = String(b.op || '');
  if (op === 'state') {
    const [s, hist, top] = await Promise.all([state(u), rpc('zn_hist', { p_tg: u.id }), rpc('zn_hist_top', { p_tg: u.id })]);
    return json({ state: s, hist, top, me: String(u.id) });
  }
  if (op === 'spin') {
    await state(u);
    const src = String(b.src || ''), cs = b.case ? String(b.case) : null;
    const st = await rpc('zn_spin_begin', { p_tg: u.id, p_src: src, p_case: cs });
    if (st.error) return json(st, 409);
    const x = await finish(u.id, st.id, st.r);
    const s = await state(u);
    return json({ num: { id: st.id, n: x.n, v: x.v, r: x.r, why: x.why, src: cs || src, t: Math.floor(Date.now() / 1000) }, first: st.first, state: s });
  }
  if (op === 'sell') {
    const r = await rpc('zn_sell', { p_tg: u.id, p_id: Number(b.id) || 0 });
    if (r.error) return json(r, 409);
    return json({ gain: r.gain, state: await state(u) });
  }
  if (op === 'sell_bulk') {
    const r = await rpc('zn_sell_bulk', { p_tg: u.id, p_maxr: 2 });
    if (r.error) return json(r, 409);
    const [st, hist, top] = await Promise.all([state(u), rpc('zn_hist', { p_tg: u.id }), rpc('zn_hist_top', { p_tg: u.id })]);
    return json({ count: r.count, gain: r.gain, state: st, hist, top });
  }
  if (op === 'social') {
    await state(u);
    const [soc, contest] = await Promise.all([rpc('zn_social', { p_tg: u.id }), rpc('zn_contest', { p_who: String(u.id) })]);
    return json({ social: soc, contest });
  }
  if (op === 'act') {
    const a = String(b.act || '');
    if (!ACTS.has(a)) return json({ error: 'bad_op' }, 400);
    const r = await rpc('zn_act', { p_tg: u.id, p_op: a, p_arg: b.arg == null ? null : String(b.arg).slice(0, 300) });
    if (r.error) return json(r, 409);
    return json({ ...r, state: await state(u) });
  }
  if (op === 'share') return await share(u, b);
  if (op === 'invoice') {
    const k = String(b.pack || ''), p = PACKS[k];
    if (!p) return json({ error: 'bad_pack' }, 400);
    const r = await tg('createInvoiceLink', {
      title: `${p.coins.toLocaleString('ru-RU')} монет`, description: 'Монеты для игры «Золотые номера»: крутки и кейсы. Номера игровые, не настоящие SIM.',
      payload: `zn1|${k}|${u.id}`, currency: 'XTR', prices: [{ label: 'Монеты', amount: p.stars }],
    });
    if (!r.ok) return json({ error: 'tg', detail: r.description }, 502);
    return json({ link: r.result });
  }
  return json({ error: 'bad_op' }, 400);
}

// ---------- вебхук ----------
function parsePayload(s: string) { const [v, k, id] = String(s || '').split('|'); return v === 'zn1' && PACKS[k] ? { pack: k, tg: Number(id) } : null; }
// ---------- поддержка: всё, что не команда, пишется во входящие; админ отвечает /reply <id> <текст> ----------
const MEDIA: [string, string][] = [['photo', 'фото'], ['video', 'видео'], ['voice', 'голосовое'], ['video_note', 'кружок'], ['audio', 'аудио'],
  ['document', 'файл'], ['sticker', 'стикер'], ['animation', 'гифка'], ['contact', 'контакт'], ['location', 'геопозиция'], ['poll', 'опрос']];
async function support(m: any, pfx: string, label: string) {
  const fu = m.from || {};
  const t = String(m.text || '');
  const rm = /^\/reply(?:@\w+)?\s+#?(\d+)\s+([\s\S]+)$/.exec(t);
  // ответ свайпом на уведомление: номер берём из него
  const ref = t && !t.startsWith("/") && m.reply_to_message && /#(\d+) от /.exec(String(m.reply_to_message.text || m.reply_to_message.caption || ''));
  if (rm || ref) {
    const id = Number(rm ? rm[1] : ref![1]), text = (rm ? rm[2] : t).trim();
    const r = await rpc(pfx + '_inbox_reply', { p_admin: fu.id, p_id: id, p_text: text });
    if (r?.error === 'not_admin') { if (rm) return; }  // чужой /reply молча игнорируем; обычный ответ свайпом — как сообщение
    else {
      if (r?.error) { await tg('sendMessage', { chat_id: m.chat.id, text: `Не нашёл сообщение #${id}` }); return; }
      const s = await tg('sendMessage', { chat_id: r.tg, text: `💬 Ответ поддержки:\n\n${text}` });
      await tg('sendMessage', { chat_id: m.chat.id, text: s.ok ? `✅ Отправлено на #${id}` : `⚠️ Не доставлено на #${id}: ${s.description || 'ошибка'}` });
      return;
    }
  }
  if (t.startsWith('/')) return;  // неизвестные команды не сохраняем
  const kind = MEDIA.find(([k]) => m[k]);
  const body = (t || String(m.caption || '') || '').trim();
  const full = kind ? `[${kind[1]}]${body ? ' ' + body : ''}` : body;
  if (!full) return;
  const nm = [fu.first_name, fu.last_name].filter(Boolean).join(' ').slice(0, 60) || 'Без имени';
  const r = await rpc(pfx + '_inbox_add', { p_tg: fu.id, p_name: nm, p_username: fu.username || null, p_body: full });
  if (!r?.id || r.n > 20) return;  // антиспам: больше 20 за сутки молча копим
  await tg('sendMessage', { chat_id: m.chat.id, text: 'Передали, ответим здесь же 🙌' });
  for (const a of (r.admins || []) as number[]) {
    if (a === fu.id) continue;
    await tg('sendMessage', { chat_id: a, link_preview_options: { is_disabled: true },
      text: `📩 ${label} #${r.id} от ${nm}${fu.username ? ' (@' + fu.username + ')' : ''}, id ${fu.id}\n\n${full.slice(0, 3500)}\n\nОтветить: /reply ${r.id} текст (или свайпом ответь на это сообщение)` });
    if (kind) await tg('copyMessage', { chat_id: a, from_chat_id: m.chat.id, message_id: m.message_id }).catch(() => null);
  }
}

async function hook(req: Request) {
  if (req.headers.get('x-telegram-bot-api-secret-token') !== await hookSecret()) return new Response('forbidden', { status: 403 });
  const up = await req.json().catch(() => ({}));
  const q = up.pre_checkout_query;
  if (q) {
    const p = parsePayload(q.invoice_payload);
    const ok = !!p && p.tg === q.from.id && q.currency === 'XTR' && q.total_amount === PACKS[p.pack].stars;
    await tg('answerPreCheckoutQuery', ok ? { pre_checkout_query_id: q.id, ok: true } : { pre_checkout_query_id: q.id, ok: false, error_message: 'Платёж не прошёл проверку. Открой магазин заново.' });
    return new Response('ok');
  }
  const m = up.message;
  if (m?.successful_payment) {
    const sp = m.successful_payment, p = parsePayload(sp.invoice_payload);
    if (p && p.tg === m.from.id && sp.currency === 'XTR' && sp.total_amount === PACKS[p.pack].stars) {
      const r = await rpc('zn_credit', { p_charge: sp.telegram_payment_charge_id, p_tg: m.from.id, p_pack: p.pack, p_stars: sp.total_amount });
      if (r.ok && !r.dup) await tg('sendMessage', { chat_id: m.chat.id, text: `Зачислено ${PACKS[p.pack].coins.toLocaleString('ru-RU')} монет. Удачи на крутках!` });
    }
    return new Response('ok');
  }
  const t = String(m?.text || '');
  if (t.startsWith('/start')) {
    const pl = t.split(' ')[1] || '';
    const fu = m.from || {};
    let isRef = false;
    if ((/^r[0-9a-f]{8}$/.test(pl) || /^s_[a-z0-9]{1,12}$/.test(pl)) && fu.id) {
      const st = await rpc('zn_state', { p_tg: fu.id, p_name: String(fu.first_name || 'Игрок').slice(0, 20), p_username: fu.username || null, p_start: pl }).catch(() => null);
      isRef = !!(st && st.referred_by && !st.ref_bonus_done);
    }
    const nm = String(fu.first_name || '').replace(/[<>&]/g, '').slice(0, 30);
    const caption = `👋 Добро пожаловать${nm ? ', ' + nm : ''}!\n\nКрути барабан и выбивай красивые номера: зеркальные, лесенки, «777», четыре одинаковых в конце. Чем красивее номер, тем дороже.\n\n🎁 Первый номер бесплатно и не ниже «Редкого»\n⚡ Каждый день +20 круток и 3 000 монет\n🏆 Рейтинг, задания и конкурс роликов${isRef ? '\n👥 Ты пришёл по приглашению: после первой крутки +5 000 монет тебе и другу' : ''}\n\nНомера игровые, это не продажа SIM-карт.`;
    const kb = { inline_keyboard: [[{ text: '🎰 Играть', web_app: { url: APP_URL } }]] };
    const r = await tg('sendAnimation', { chat_id: m.chat.id, animation: APP_URL + 'brand/welcome.mp4', caption, reply_markup: kb });
    if (!r.ok) await tg('sendMessage', { chat_id: m.chat.id, text: caption, reply_markup: kb });
  } else if (t.startsWith('/paysupport')) {
    await tg('sendMessage', { chat_id: m.chat.id, text: 'Проблема с оплатой? Опиши её одним сообщением прямо здесь: дату, пакет и что пошло не так. Монеты, которые не зачислились, вернём или зачислим вручную.' });
  } else if (t.startsWith('/terms')) {
    await tg('sendMessage', { chat_id: m.chat.id, text: 'Условия: «Золотые номера» — игра. Монеты и номера виртуальные, не обмениваются на деньги и не дают права на настоящий номер телефона. Покупка монет за Telegram Stars окончательна, кроме случаев технической ошибки (/paysupport).' });
  } else if (m && m.chat?.type === 'private' && m.from) await support(m, 'zn', '📱 Золотые номера').catch((e) => console.error('support', e));
  return new Response('ok');
}
const DESC = '«Золотые номера» — игра-коллекция красивых номеров телефона.\n\n📱 Крути барабан и выбивай номера: зеркальные, лесенки, «777», четыре одинаковых в конце\n💎 6 редкостей — от Обычного до Мифического\n🏆 Рейтинг игроков и конкурс роликов\n🎁 Каждый день +20 круток, задания и награды за вход\n👥 Зови друзей — бонусы вам обоим\n\nНомера игровые, это не продажа SIM-карт. Нажми «Старт», чтобы начать.';
const SHORT = 'Крути и собирай красивые номера телефонов. Рейтинг, задания, конкурс роликов. Это игра, не продажа SIM.';
// Аватар бота из brand/icon.jpg (Bot API setMyProfilePhoto, загрузка файлом)
async function avatar() {
  if (!TOKEN) return json({ error: 'no_token' }, 500);
  const img = await fetch(APP_URL + 'brand/icon.jpg');
  if (!img.ok) return json({ error: 'no_icon', status: img.status }, 502);
  const fd = new FormData();
  fd.append('photo', JSON.stringify({ type: 'static', photo: 'attach://pic' }));
  fd.append('pic', new Blob([await img.arrayBuffer()], { type: 'image/jpeg' }), 'icon.jpg');
  const r = await fetch(`https://api.telegram.org/bot${TOKEN}/setMyProfilePhoto`, { method: 'POST', body: fd });
  const j = await r.json();
  return json({ ok: j.ok, desc: j.description });
}
async function setup(origin: string) {
  if (!TOKEN) return json({ error: 'no_token' }, 500);
  const url = `${origin}/functions/v1/zn/hook`;
  const a = await tg('setWebhook', { url, secret_token: await hookSecret(), allowed_updates: ['message', 'pre_checkout_query'], drop_pending_updates: true });
  const b = await tg('setMyCommands', { commands: [{ command: 'start', description: 'Играть' }, { command: 'paysupport', description: 'Помощь с оплатой' }, { command: 'terms', description: 'Условия' }] });
  const c = await tg('setMyDescription', { description: DESC });
  const d = await tg('setMyShortDescription', { short_description: SHORT });
  return json({ webhook: a.ok, commands: b.ok, description: c.ok, short: d.ok, desc: a.description || c.description || d.description });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response(null, { headers: CORS });
  const path = new URL(req.url).pathname;
  try {
    if (path.endsWith('/hook')) return await hook(req);
    if (path.endsWith('/setup')) return await setup(SB);
    if (path.endsWith('/avatar')) return await avatar();
    if (path.endsWith('/health')) return json({ ok: true, token: !!TOKEN, key: !!KEY });
    if (req.method === 'POST') return await api(req);
    return json({ ok: true });
  } catch (e) {
    console.error(e);
    return json({ error: 'server' }, 500);
  }
});
