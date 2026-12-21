import React, { useEffect, useRef, useState } from 'react';
import markSvg from '../assets/mark.svg?raw';
import { FAQ } from '../landingFaq';
import { LandingLangContext, LANDING_LANGS, initialLandingLang, landingText, saveLandingLang, type LandingLang } from '../landingLang';
import QrRome from '../QrRome';
import './landing.css';

// The signed-out page of the bank. It looks like the bank inside: light page, white tiles, dark header, yellow as the
// accent. Rates, terms and formulas are the ones of server/backend/services (deposit, credit, fx).

type T = (uk: string, en: string) => string;
const APP_STORE = 'https://apps.apple.com/ua/app/tax-tech-digital-finance-lab/id6830268604';
const DEPOSIT: Record<number, number> = { 1: 8, 3: 10, 6: 12, 12: 14 };
const CREDIT: Record<number, number> = { 3: 18, 6: 20, 12: 22, 24: 24, 36: 26 };

const group = (n: number) => Math.floor(n + 1e-9).toString().replace(/\B(?=(\d{3})+(?!\d))/g, '\u00a0');
const money = (v: number) => { const c = Math.round(v * 100); return `${group(c / 100)},${String(c % 100).padStart(2, '0')}`; };

const ICONS = {
  card: 'M4 5.5h16A1.5 1.5 0 0121.5 7v10a1.5 1.5 0 01-1.5 1.5H4A1.5 1.5 0 012.5 17V7A1.5 1.5 0 014 5.5zM2.5 10h19',
  send: 'M4 12h16M14 6l6 6-6 6',
  deposit: 'M5 11h14v9H5zM8 11V8a4 4 0 018 0v3',
  loan: 'M18 6L6 18M7.5 5a2.500 2.500 0 100 5 2.500 2.500 0 000-5zM16.500 14a2.500 2.500 0 100 5 2.500 2.500 0 000-5z',
  exchange: 'M4 9h14l-4-4M20 15H6l4 4',
  qr: 'M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h2v2h-2zM18 18h2v2h-2zM18 14h2M14 18v2',
  code: 'M7 3h10v18H7zM10.500 17.500h3M10 8.500l1.500 1.500L14.500 7',
  face: 'M3 8V5a2 2 0 012-2h3M3 16v3a2 2 0 002 2h3M21 8V5a2 2 0 00-2-2h-3M21 16v3a2 2 0 01-2 2h-3M9 10h.01M15 10h.01M9 15c1.800 1.500 4.200 1.500 6 0',
  shield: 'M12 3l7 3v5c0 5-3 8-7 10-4-2-7-5-7-10V6zM9 12l2 2 4-4',
  doc: 'M6 3h8l4 4v14H6zM14 3v4h4M9 12h6M9 16h6',
  menu: 'M4 7h16M4 12h16M4 17h16',
  close: 'M6 6l12 12M18 6L6 18',
} as const;
function Icon({ n, size = 24 }: { n: keyof typeof ICONS; size?: number }) {
  return <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={1.6} strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d={ICONS[n]} /></svg>;
}
const Mark = () => <i className="ld-mark" aria-hidden="true" dangerouslySetInnerHTML={{ __html: markSvg }} />;

const FACES: { id: string; uk: string; en: string; photo?: string; bg?: string; dark?: boolean }[] = [
  { id: 'night', uk: 'Колізей уночі', en: 'Colosseum by night', photo: 'roma-colosseum-night' },
  { id: 'pantheon', uk: 'Пантеон', en: 'Pantheon', photo: 'roma-pantheon' },
  { id: 'forum', uk: 'Форум', en: 'Forum', photo: 'roma-forum' },
  { id: 'aqueduct', uk: 'Акведук', en: 'Aqueduct', photo: 'roma-aqueduct' },
  { id: 'colosseum', uk: 'Колізей', en: 'Colosseum', photo: 'roma-colosseum' },
  { id: 'marble', uk: 'Мармур', en: 'Marble', photo: 'roma-marble' },
  { id: 'black', uk: 'Чорний', en: 'Black', bg: 'linear-gradient(135deg,#2a2a2c,#111112 55%,#050505)' },
  { id: 'silver', uk: 'Срібло', en: 'Silver', bg: '#d4d6d8', dark: true },
];
const paint = (f: (typeof FACES)[number]) => ({ background: f.photo ? `url(/cards/${f.photo}.webp) center/cover` : f.bg });

function Face({ f, num = '8632', name = 'GIULIA BIANCHI', exp = '10/29', className = '' }: { f: (typeof FACES)[number]; num?: string; name?: string; exp?: string; className?: string }) {
  return (
    <div className={`ld-face ${f.photo ? 'photo' : 'plain'} ${className}`} style={{ ...paint(f), color: f.dark ? '#111' : '#fff' }}>
      <span className="ld-face-logo"><Mark />TaxTech</span>
      <svg className="ld-chip" viewBox="0 0 44 34" aria-hidden="true"><rect x=".5" y=".5" width="43" height="33" rx="6" fill="#d9b765" stroke="#8a6a24" /><path d="M0 12h14M0 22h14M30 12h14M30 22h14M14 5v24M30 5v24M14 17h16" stroke="#8a6a24" strokeWidth="1" fill="none" /></svg>
      <span className="ld-face-num">0000 •••• •••• {num}</span>
      <span className="ld-face-end"><span>{name}</span><span>{exp}</span></span>
    </div>
  );
}

/** Follows the pointer with a small 3-D tilt (desktop only: touch has no hover). */
function useTilt<E extends HTMLElement>(max = 8) {
  const ref = useRef<E | null>(null);
  useEffect(() => {
    const el = ref.current;
    if (!el || !window.matchMedia('(hover: hover) and (prefers-reduced-motion: no-preference)').matches) return;
    let raf = 0;
    const move = (e: PointerEvent) => {
      const r = el.getBoundingClientRect(), x = (e.clientX - r.left) / r.width - .5, y = (e.clientY - r.top) / r.height - .5;
      cancelAnimationFrame(raf);
      raf = requestAnimationFrame(() => { el.style.setProperty('--ry', `${(x * max * 2).toFixed(2)}deg`); el.style.setProperty('--rx', `${(-y * max * 2).toFixed(2)}deg`); el.style.setProperty('--gx', `${((x + .5) * 100).toFixed(1)}%`); });
    };
    const leave = () => { cancelAnimationFrame(raf); el.style.setProperty('--ry', '0deg'); el.style.setProperty('--rx', '0deg'); };
    el.addEventListener('pointermove', move); el.addEventListener('pointerleave', leave);
    return () => { cancelAnimationFrame(raf); el.removeEventListener('pointermove', move); el.removeEventListener('pointerleave', leave); };
  }, [max]);
  return ref;
}

/** Counts up to `to` once, when first drawn; reduced motion shows the figure at once. */
function useCount(to: number, ms = 1400, delay = 500) {
  const [v, setV] = useState(() => (window.matchMedia('(prefers-reduced-motion: reduce)').matches ? to : 0));
  useEffect(() => {
    if (v === to) return;
    let raf = 0, t0 = 0;
    const step = (now: number) => {
      if (!t0) t0 = now;
      const k = Math.min(1, Math.max(0, (now - t0) / ms));
      setV(to * (1 - Math.pow(1 - k, 3)));
      if (k < 1) raf = requestAnimationFrame(step);
    };
    const start = window.setTimeout(() => { raf = requestAnimationFrame(step); }, delay);
    const done = window.setTimeout(() => { cancelAnimationFrame(raf); setV(to); }, delay + ms + 200);   // a background tab gets no frames
    return () => { window.clearTimeout(start); window.clearTimeout(done); cancelAnimationFrame(raf); };
  }, [to]);
  return v;
}

/** The hero's picture: a fan of real card designs, the balance and a payment that has just arrived. */
/** A transfer being confirmed, on a loop: the code types itself in, the button is pressed, done. */
function Secure({ t }: { t: T }) {
  return (
    <div className="ld-3ds" data-rv="" aria-hidden="true">
      <div className="ld-3ds-card">
        <div className="ld-3ds-head"><Mark /><span>TaxTech</span><small>{t('зараз', 'now')}</small></div>
        <b>{t('Підтвердіть переказ', 'Confirm the transfer')}</b>
        <div className="ld-3ds-sum">250,00<small>TAX</small></div>
        <small className="ld-3ds-to">Marco Rossi · KP-100044</small>
        <div className="ld-3ds-code">{['4', '8', '1', '2'].map((d, i) => <i key={i}><span>{d}</span></i>)}</div>
        <div className="ld-3ds-btns"><span>{t('Відхилити', 'Decline')}</span><span className="ok">{t('Підтвердити', 'Confirm')}</span></div>
        <div className="ld-3ds-done"><svg width="34" height="34" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M5 12.5l4.5 4.5L19 7.5" /></svg><b>{t('Підтверджено', 'Confirmed')}</b><small>250,00 TAX · Marco Rossi</small></div>
      </div>
    </div>
  );
}

type LivePay = { id: number; ts: number; a: number; ok: boolean; w: string; n?: string; c?: string };
type Live = { rome: string; hour: number; now: number; stats: { vol: number; n: number; hours: number[] }; weather?: { t: number }; payments: LivePay[]; last_id: number };

const CAT_ICON: Record<string, string> = {
  cafe: 'M5 9h11v5a4 4 0 01-4 4H9a4 4 0 01-4-4zM16 10h1.5a2.5 2.5 0 010 5H16M8 3v3M11 3v3',
  food: 'M7 3v18M4 3v5a3 3 0 006 0V3M17 3c-2 1.500-2.500 4-2.500 7H17v11',
  bar: 'M6 4h12l-6 8zM12 12v8M8 20h8',
  shop: 'M5 8h14l-1 12H6zM9 8V6a3 3 0 016 0v2',
  stay: 'M3 18V7M3 14h18v4M21 14v-3a3 3 0 00-3-3h-7v6M7 11.500a1.500 1.500 0 100 .01',
  culture: 'M4 20h16M5 10h14M12 4l8 4H4zM7 10v8M12 10v8M17 10v8',
  money: 'M12 4v16M16 7.500c-1-1-2.300-1.500-4-1.500-2.200 0-3.500 1-3.500 2.700 0 3.800 7.500 2 7.500 6 0 1.700-1.500 2.800-4 2.800-1.700 0-3.200-.600-4.200-1.600',
  health: 'M12 5v14M5 12h14',
};

/** Rolls a number from where it was to where it is now. */
function useRoll(to: number, ms = 2600) {
  const [v, setV] = useState(to);
  const from = useRef(to);
  useEffect(() => {
    if (!to) return;
    if (!from.current || window.matchMedia('(prefers-reduced-motion: reduce)').matches) { from.current = to; setV(to); return; }
    const a = from.current; let raf = 0, t0 = 0;
    const step = (now: number) => {
      if (!t0) t0 = now;
      const k = Math.min(1, (now - t0) / ms);
      const x = a + (to - a) * k;
      from.current = x; setV(x);
      if (k < 1) raf = requestAnimationFrame(step);
    };
    raf = requestAnimationFrame(step);
    return () => cancelAnimationFrame(raf);
  }, [to, ms]);
  return v;
}

/** Real payments of Roma Live as they happen: the day's totals, the day by the hour, each new payment sliding in. */
function RomeNow({ t, lang }: { t: T; lang: LandingLang }) {
  const sec = useRef<HTMLElement | null>(null);
  const [on, setOn] = useState(false);
  const [live, setLive] = useState<Live | null>(null);
  const [feed, setFeed] = useState<LivePay[]>([]);
  const [tick, setTick] = useState(0);
  const queue = useRef<LivePay[]>([]);
  const last = useRef(0);
  const skew = useRef(0);   // server clock minus ours, for "seconds ago"
  useEffect(() => {
    const el = sec.current;
    if (!el) return;
    const io = new IntersectionObserver(([e]) => setOn(e.isIntersecting), { rootMargin: '200px 0px' });
    io.observe(el);
    return () => io.disconnect();
  }, []);
  useEffect(() => {
    if (!on) return;
    let stop = false;
    const pull = async () => {
      if (document.hidden) return;
      try {
        const r = await fetch(`/api/city/live?since=${last.current}&names=1`);
        const j = await r.json();
        if (stop || !j?.ok) return;
        const d = j.data as Live;
        skew.current = d.now - Date.now() / 1000;
        const fresh = d.payments.filter(p => p.ok && p.n);
        if (!last.current) setFeed(fresh.slice(-5).reverse());
        else queue.current.push(...fresh);
        queue.current = queue.current.slice(-12);
        last.current = d.last_id;
        setLive(d);
      } catch { /* the band just stays as it is */ }
    };
    pull();
    const poll = window.setInterval(pull, 4000);
    const drip = window.setInterval(() => {
      const p = queue.current.shift();
      if (p) setFeed(f => [p, ...f].slice(0, 5));
      setTick(x => x + 1);
    }, 800);
    return () => { stop = true; window.clearInterval(poll); window.clearInterval(drip); };
  }, [on]);
  const n = useRoll(live?.stats.n ?? 0);
  const vol = useRoll(live?.stats.vol ?? 0);
  const loc = { uk: 'uk-UA', en: 'en-GB', it: 'it-IT', de: 'de-DE', ru: 'ru-RU' }[lang] ?? 'en-GB';
  const big = (v: number) => new Intl.NumberFormat(loc, { notation: 'compact', maximumFractionDigits: 1 }).format(v);
  const hours = live?.stats.hours ?? [];
  const top = Math.max(1, ...hours);
  const nowH = Math.floor(live?.hour ?? 0);
  const cat: Record<string, string> = {
    cafe: t('Кафе', 'Café'), food: t('Ресторан', 'Restaurant'), bar: t('Бар', 'Bar'), shop: t('Магазин', 'Shop'),
    stay: t('Готель', 'Hotel'), culture: t('Культура', 'Culture'), money: t('Банк', 'Bank'), health: t('Аптека', 'Pharmacy'),
  };
  const ago = (ts: number) => {
    void tick;
    const s = Math.max(0, Math.round(Date.now() / 1000 + skew.current - ts));
    return s < 5 ? t('щойно', 'just now') : s < 60 ? `${s} ${t('с', 's')}` : `${Math.round(s / 60)} ${t('хв', 'min')}`;
  };
  return (
    <section ref={sec} id="now" className="ld-sec ld-now-sec">
      <div className="ld-wrap ld-now">
        <div className="ld-now-head" data-rv="">
          <p className="ld-now-tag"><i aria-hidden="true" />Live<span>Roma {live?.rome ?? '··:··'}{live?.weather ? ` · ${Math.round(live.weather.t)}°` : ''}</span></p>
          <h2>{t('Рим зараз', 'Rome right now')}</h2>
          <div className="ld-now-stats">
            <div><small>{t('Оплат сьогодні', 'Payments today')}</small><b>{live ? group(n) : '—'}</b></div>
            <div><small>{t('Оборот сьогодні', 'Turnover today')}</small><b>{live ? big(vol) : '—'}<i>TAX</i></b></div>
          </div>
          <figure className="ld-now-day" aria-label={t('Оборот за годинами', 'Turnover by hour')}>
            <div className="ld-now-bars">
              {Array.from({ length: 24 }, (_, h) => (
                <span key={h} className={h === nowH ? 'now' : h > nowH ? 'later' : ''} style={{ height: `${Math.max(3, (hours[h] || 0) / top * 100)}%` }} />
              ))}
            </div>
            <figcaption><span>00</span><span>06</span><span>12</span><span>18</span><span>24</span></figcaption>
          </figure>
        </div>
        <div className="ld-now-side">
          <ol className="ld-now-feed" aria-label={t('Останні оплати', 'Latest payments')}>
            {feed.map(p => (
              <li key={p.id}>
                <span className={`ld-now-ico c-${p.c}`} aria-hidden="true"><svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round"><path d={CAT_ICON[p.c ?? ''] ?? CAT_ICON.shop} /></svg></span>
                <span className="ld-now-name"><b>{p.n}</b><small>{cat[p.c ?? ''] ?? ''} · {p.w.replace(/ •••• /, ' ··')}</small></span>
                <span className="ld-now-sum"><b>{money(p.a)}<i> TAX</i></b><small>{ago(p.ts)}</small></span>
              </li>
            ))}
          </ol>
          <a className="ld-now-go" href="/roma">{t('Відкрити карту', 'Open the map')}<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M5 12h14M13 6l6 6-6 6" /></svg></a>
        </div>
      </div>
    </section>
  );
}

function Stage({ t }: { t: T }) {
  const tilt = useTilt<HTMLDivElement>(7);
  const bal = useCount(23930);
  return (
    <div className="ld-stage" ref={tilt} aria-hidden="true">
      <div className="ld-deck">
        <Face f={FACES[1]} num="4410" className="d3" />
        <Face f={FACES[6]} num="0275" className="d2" />
        <Face f={FACES[0]} className="d1" />
      </div>
      <div className="ld-float ld-bal"><small>{t('Баланс', 'Balance')}</small><b>{money(bal)} <i>TAX</i></b></div>
      <div className="ld-float ld-toast">
        <span className="ld-toast-ico"><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M17 7L7 17M7 9v8h8" /></svg></span>
        <span><b>+250,00 TAX</b><small>{t('Від Марко', 'From Marco')}</small></span>
      </div>
      <div className="ld-float ld-pill"><svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><path d="M5 12l5 5 9-10" /></svg>3-D Secure</div>
    </div>
  );
}

function Cards({ t, onOpen }: { t: T; onOpen: () => void }) {
  const [at, setAt] = useState(0);
  const f = FACES[at];
  const tilt = useTilt<HTMLDivElement>(9);
  return (
    <section id="cards" className="ld-sec">
      <div className="ld-wrap ld-cards">
        <div className="ld-tilt" ref={tilt} data-rv=""><Face key={f.id} f={f} className="ld-swap" /></div>
        <div data-rv="">
          <h2>{t('Картка з Римом', 'Rome on your card')}</h2>
          <div className="ld-picks" role="group" aria-label={t('Дизайн картки', 'Card design')}>
            {FACES.map((x, i) => <button key={x.id} type="button" aria-pressed={i === at} onClick={() => setAt(i)}><span style={paint(x)} /><small>{t(x.uk, x.en)}</small></button>)}
          </div>
          <button type="button" className="ld-btn main" onClick={onOpen}>{t('Випустити картку', 'Get a card')}</button>
        </div>
      </div>
    </section>
  );
}

function Calc({ t, lang, id, title, rates, min, max, step, start, go, onOpen, rows }: {
  t: T; lang: LandingLang; id: string; title: string; rates: Record<number, number>; min: number; max: number; step: number; start: number; go: string; onOpen: () => void;
  rows: (n: number, term: number, rate: number) => [string, number][];
}) {
  const [n, setN] = useState(start);
  const [term, setTerm] = useState(12);
  return (
    <div id={id} className="ld-tile ld-calc" data-rv="">
      <div className="ld-calc-top"><h3>{title}</h3><b>{rates[term]}%</b></div>
      <label className="ld-calc-sum"><span>{t('Сума', 'Amount')}</span><output>{group(n)} TAX</output>
        <input type="range" min={min} max={max} step={step} value={n} onChange={e => setN(Number(e.target.value))} style={{ ['--p' as string]: `${(n - min) / (max - min) * 100}%` }} />
      </label>
      <div className="ld-terms" role="group" aria-label={t('Строк', 'Term')}>
        {Object.keys(rates).map(m => <button key={m} type="button" aria-pressed={Number(m) === term} onClick={() => setTerm(Number(m))}>{m} {m === '1' && lang === 'it' ? 'mese' : t('міс.', 'mo.')}</button>)}
      </div>
      <dl>{rows(n, term, rates[term]).map(([k, v]) => <div key={k}><dt>{k}</dt><dd>{money(v)} TAX</dd></div>)}</dl>
      <button type="button" className="ld-btn main" onClick={onOpen}>{go}</button>
    </div>
  );
}

function Questions({ t, lang }: { t: T; lang: LandingLang }) {
  const [at, setAt] = useState(0);
  return (
    <section id="faq" className="ld-sec ld-white">
      <div className="ld-wrap ld-faq">
        <div>
          <h2>{t('Питання', 'Questions')}</h2>
          <div className="ld-topics" role="group" aria-label={t('Питання', 'Questions')}>{FAQ.map((g, i) => <button key={g.title.en} type="button" aria-pressed={i === at} onClick={() => setAt(i)}>{g.title[lang]}</button>)}</div>
        </div>
        <div key={at}>{FAQ[at].items.map((x, i) => <details key={x.q.en} open={i === 0}><summary>{x.q[lang]}</summary><p>{x.a[lang]}</p></details>)}</div>
      </div>
    </section>
  );
}

export default function Landing({ onAuth, authed = false }: { onAuth: (m: 'login' | 'register' | 'app') => void; authed?: boolean }) {
  const [lang, setLang] = useState<LandingLang>(initialLandingLang);
  const [menu, setMenu] = useState(false);
  const root = useRef<HTMLDivElement | null>(null);
  const t: T = (uk, en) => landingText(lang, uk, en);
  const join = () => onAuth(authed ? 'app' : 'register');

  // light deterrent only: no right-click menu or dragging on pictures
  useEffect(() => {
    const stop = (e: Event) => { if ((e.target as HTMLElement | null)?.closest?.('img, picture, canvas, svg')) e.preventDefault(); };
    document.addEventListener('contextmenu', stop); document.addEventListener('dragstart', stop);
    return () => { document.removeEventListener('contextmenu', stop); document.removeEventListener('dragstart', stop); };
  }, []);
  useEffect(() => {
    const meta = document.querySelector('meta[name=theme-color]'), was = meta?.getAttribute('content') ?? '', bg = document.body.style.background;
    meta?.setAttribute('content', '#2c3424'); document.body.style.background = '#f4f3ec';
    return () => { meta?.setAttribute('content', was); document.body.style.background = bg; };
  }, []);
  useEffect(() => {
    const id = window.setTimeout(() => { document.documentElement.lang = lang; }, 0);
    saveLandingLang(lang);
    document.title = t('TaxTech · рахунок, картки, депозити й обмін валют', 'TaxTech · account, cards, deposits and currency exchange');
    return () => { window.clearTimeout(id); document.documentElement.lang = 'uk'; };
  }, [lang]);
  // Blocks rise in as they scroll into view; the phone gets a sticky «Open an account» once the hero is gone.
  const [bar, setBar] = useState(false);
  const [at, setAt] = useState('');
  // The section in view is marked in the header menu.
  useEffect(() => {
    const box = root.current;
    if (!box) return;
    const ids = ['cards', 'deposit', 'loan', 'city', 'faq'];
    const els = ids.map(id => box.querySelector<HTMLElement>(`#${id}`)).filter((x): x is HTMLElement => !!x);
    const seen = new Map<string, boolean>();
    const io = new IntersectionObserver(es => {
      es.forEach(e => seen.set(e.target.id, e.isIntersecting));
      setAt(ids.find(id => seen.get(id)) ?? '');
    }, { root: box, rootMargin: '-40% 0px -55% 0px' });
    els.forEach(el => io.observe(el));
    return () => io.disconnect();
  }, []);
  useEffect(() => {
    const box = root.current;
    if (!box || !('IntersectionObserver' in window)) return;
    const still = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    let seen: IntersectionObserver | null = null;
    if (!still) {
      box.classList.add('ld-anim');
      seen = new IntersectionObserver(es => es.forEach(e => { if (e.isIntersecting) { e.target.classList.add('in'); seen?.unobserve(e.target); } }), { root: box, rootMargin: '0px 0px -8% 0px', threshold: .08 });
      box.querySelectorAll('[data-rv]').forEach(el => seen!.observe(el));
    }
    const hero = box.querySelector('#top'), foot = box.querySelector('.ld-foot');
    const state = { hero: true, foot: false };
    const watch = new IntersectionObserver(es => {
      es.forEach(e => { if (e.target === hero) state.hero = e.isIntersecting; else state.foot = e.isIntersecting; });
      setBar(!state.hero && !state.foot);
    }, { root: box, threshold: 0 });
    if (hero) watch.observe(hero);
    if (foot) watch.observe(foot);
    return () => { seen?.disconnect(); watch.disconnect(); box.classList.remove('ld-anim'); };
  }, []);
  useEffect(() => {
    if (!menu) return;
    const key = (e: KeyboardEvent) => { if (e.key === 'Escape') setMenu(false); };
    window.addEventListener('keydown', key);
    return () => window.removeEventListener('keydown', key);
  }, [menu]);

  const nav: [string, string][] = [['#cards', t('Картки', 'Cards')], ['#deposit', t('Депозити', 'Deposits')], ['#loan', t('Кредити', 'Loans')], ['#city', 'Roma Live'], ['#faq', t('Питання', 'Questions')], ['/blog', t('Блог', 'Blog')]];
  const langs = (
    <select className="ld-lang" value={lang} aria-label={t('Мова', 'Language')} onChange={e => setLang(e.target.value as LandingLang)}>
      {LANDING_LANGS.map(l => <option key={l.id} value={l.id}>{l.label}</option>)}
    </select>
  );
  const enter = authed
    ? <button type="button" className="ld-btn main sm" onClick={() => onAuth('app')}>{t('Кабінет', 'My account')}</button>
    : <><button type="button" className="ld-btn dark sm" onClick={() => onAuth('login')}>{t('Увійти', 'Sign in')}</button><button type="button" className="ld-btn main sm ld-wide" onClick={join}>{t('Відкрити рахунок', 'Open an account')}</button></>;

  const services: [string, keyof typeof ICONS, string, string][] = [
    ['#cards', 'card', t('Картки', 'Cards'), t('14 дизайнів', '14 designs')],
    ['#deposit', 'deposit', t('Депозити', 'Deposits'), t('до 14%', 'up to 14%')],
    ['#loan', 'loan', t('Кредити', 'Loans'), t('від 18%', 'from 18%')],
    ['#apps', 'send', t('Перекази', 'Transfers'), t('0 TAX комісії', 'no fee')],
    ['#qr', 'qr', t('Оплата за QR', 'Pay by QR'), t('у Римі', 'in Rome')],
    ['#safety', 'shield', t('Безпека', 'Security'), 'Face ID · 3-D Secure'],
  ];
  const safety: [keyof typeof ICONS, string, string][] = [
    ['code', '3-D Secure', t('Переказ підтверджується кодом або на iPhone.', 'A transfer is confirmed by a code or on your iPhone.')],
    ['face', 'Face ID', t('Вхід без пароля на телефоні й комп’ютері.', 'Sign in without a password on a phone or a computer.')],
    ['shield', t('Антифрод', 'Fraud checks'), t('28 правил оцінюють переказ до списання.', '28 rules score a transfer before money moves.')],
    ['doc', t('Квитанції', 'Receipts'), t('Кожну можна перевірити за QR-кодом.', 'Each one can be verified by its QR code.')],
  ];

  return (
    <LandingLangContext.Provider value={lang}>
      <div className="ld" ref={root}>
        <header className="ld-top">
          <div className="ld-wrap">
            <a href="#top" className="ld-logo" aria-label="TaxTech"><Mark /><span>TaxTech</span></a>
            <nav className="ld-nav" aria-label={t('Розділи', 'Sections')}>{nav.map(([h, x]) => <a key={h} href={h} aria-current={h === `#${at}` ? 'location' : undefined}>{x}</a>)}</nav>
            <div className="ld-tools">
              {langs}{enter}
              <button type="button" className="ld-burger" aria-label={t('Меню', 'Menu')} aria-expanded={menu} onClick={() => setMenu(v => !v)}><Icon n={menu ? 'close' : 'menu'} /></button>
            </div>
          </div>
          {menu && <nav className="ld-sheet" aria-label={t('Меню', 'Menu')}>{nav.map(([h, x]) => <a key={h} href={h} onClick={() => setMenu(false)}>{x}</a>)}</nav>}
        </header>

        <main>
          <section id="top" className="ld-hero">
              <div className="ld-hero-box">
                <div className="ld-hero-text">
                  <h1>{t('Рахунок і картка за хвилину', 'An account and a card in a minute')}</h1>
                  <div className="ld-go">
                    <button type="button" className="ld-btn ink" onClick={join}>{authed ? t('Кабінет', 'My account') : t('Відкрити рахунок', 'Open an account')}</button>
                    <a href={APP_STORE} target="_blank" rel="noreferrer"><img src="/app-store-black.svg" alt="App Store" width="144" height="48" /></a>
                  </div>
                </div>
                <Stage t={t} />
              </div>
              <div className="ld-svc">
                <div className="ld-wrap">
                  <nav className="ld-services" aria-label={t('Послуги', 'Services')}>
                    {services.map(([h, icon, name, sub]) => <a key={h} href={h}><i><Icon n={icon} size={24} /></i><b>{name}</b><small>{sub}</small></a>)}
                  </nav>
                </div>
              </div>
          </section>

          <Cards t={t} onOpen={join} />

          <section className="ld-sec">
            <div className="ld-wrap ld-two">
              <Calc t={t} lang={lang} id="deposit" title={t('Депозит', 'Deposit')} rates={DEPOSIT} min={500} max={100000} step={500} start={20000} go={t('Відкрити депозит', 'Open a deposit')} onOpen={join}
                rows={(n, m, r) => { const x = n * r / 100 * m * 30 / 365; return [[t('Дохід', 'Interest'), x], [t('Наприкінці строку', 'At the end of the term'), n + x]]; }} />
              <Calc t={t} lang={lang} id="loan" title={t('Кредит', 'Loan')} rates={CREDIT} min={1000} max={200000} step={1000} start={30000} go={t('Оформити кредит', 'Get a loan')} onOpen={join}
                rows={(n, m, r) => { const k = r / 1200, x = n * k * (1 + k) ** m / ((1 + k) ** m - 1); return [[t('Платіж на місяць', 'Monthly payment'), x], [t('Усього до сплати', 'Total to pay'), x * m]]; }} />
            </div>
          </section>

          <section id="apps" className="ld-sec ld-white ld-apps">
            <div className="ld-wrap">
              <div className="ld-head"><h2>{t('У браузері й на iPhone', 'In the browser and on iPhone')}</h2><a href={APP_STORE} target="_blank" rel="noreferrer"><img src="/app-store-black.svg" alt="App Store" width="132" height="44" loading="lazy" /></a></div>
              <div className="ld-screens" data-rv="">
                <img className="web" src={`/landing/bank-${lang}.webp`} alt="" width="1920" height="1200" loading="lazy" decoding="async" />
                <img className="ios" src="/landing/iphone-home.webp" alt="" width="780" height="1639" loading="lazy" decoding="async" />
              </div>
            </div>
          </section>

          <section id="safety" className="ld-sec">
            <div className="ld-wrap">
              <div className="ld-safe">
                <div>
                  <h2>{t('Безпека', 'Security')}</h2>
                  <ul className="ld-safety">{safety.map(([icon, name, text]) => <li key={name} className="ld-tile" data-rv=""><Icon n={icon} size={28} /><b>{name}</b><p>{text}</p></li>)}</ul>
                </div>
                <Secure t={t} />
              </div>
            </div>
          </section>

          <RomeNow t={t} lang={lang} />

          <QrRome t={t} />

          <section id="city" className="ld-bleed">
              <div className="ld-city">
                <picture>
                  <source media="(max-width: 767px)" srcSet="/landing/roma-live-m.webp" />
                  <img src="/landing/roma-live.webp" alt="" width="2400" height="1380" loading="lazy" decoding="async" />
                </picture>
                <div>
                  <h2>Roma Live</h2>
                  <p>{t('Центр Рима, де кожне кафе приймає TAX, а погода справжня.', 'Central Rome, where every café takes TAX and the weather is real.')}</p>
                  <a className="ld-btn main" href="/roma">{t('Відкрити карту', 'Open the map')}</a>
                </div>
              </div>
          </section>

          <Questions t={t} lang={lang} />

          <section className="ld-sec ld-end-sec">
            <div className="ld-wrap">
              <div className="ld-end" data-rv="">
                <div className="ld-end-text">
                  <h2>{t('Відкрийте рахунок сьогодні', 'Open an account today')}</h2>
                  <div className="ld-go">
                    <button type="button" className="ld-btn main" onClick={join}>{authed ? t('Кабінет', 'My account') : t('Відкрити рахунок', 'Open an account')}</button>
                    <a href={APP_STORE} target="_blank" rel="noreferrer"><img src="/app-store-black.svg" alt="App Store" width="144" height="48" loading="lazy" /></a>
                  </div>
                </div>
                <div className="ld-end-fan" aria-hidden="true">
                  <Face f={FACES[3]} num="2716" className="f1" />
                  <Face f={FACES[2]} num="5390" className="f2" />
                  <Face f={FACES[0]} num="8632" className="f3" />
                </div>
              </div>
            </div>
          </section>

          <section className="ld-sec">
            <div className="ld-wrap">
              <a className="ld-tile ld-story" href="/blog/how-i-built-my-own-bank" data-rv="">
                <img src="/landing/taxtech-general.webp" alt="" width="160" height="160" loading="lazy" decoding="async" />
                <span><b>How I Built My Own Bank</b><small>{t('В’ячеслав Муністер', 'Viacheslav Munister')}</small></span>
                <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M9 6l6 6-6 6" /></svg>
              </a>
            </div>
          </section>
        </main>

        <div className={`ld-bar${bar ? ' on' : ''}`} aria-hidden={!bar}>
          <button type="button" className="ld-btn ink" tabIndex={bar ? 0 : -1} onClick={join}>{authed ? t('Кабінет', 'My account') : t('Відкрити рахунок', 'Open an account')}</button>
          <a href={APP_STORE} target="_blank" rel="noreferrer" tabIndex={bar ? 0 : -1} aria-label="App Store"><svg width="22" height="22" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M16.4 12.6c0-2.3 1.9-3.4 2-3.5-1.1-1.6-2.8-1.8-3.4-1.8-1.4-.1-2.8.9-3.5.9-.7 0-1.8-.9-3-.8-1.5 0-3 .9-3.8 2.3-1.6 2.8-.4 7 1.2 9.3.8 1.1 1.7 2.4 2.9 2.3 1.2 0 1.6-.7 3-.7s1.8.7 3 .7c1.3 0 2.1-1.1 2.8-2.3.9-1.3 1.3-2.6 1.3-2.6s-2.5-1-2.5-3.8zM14.2 5.8c.6-.8 1.1-1.9 1-3-1 0-2.1.7-2.8 1.5-.6.7-1.1 1.8-1 2.9 1.1.1 2.1-.6 2.8-1.4z" /></svg></a>
        </div>

        <footer className="ld-foot">
          <div className="ld-wrap">
            <div className="ld-foot-top">
              <a href="#top" className="ld-logo" aria-label="TaxTech"><Mark /><span>TaxTech</span></a>
              <nav aria-label={t('Розділи', 'Sections')}>{nav.map(([h, x]) => <a key={h} href={h}>{x}</a>)}<a href="https://shop.munister.com.ua/" target="_blank" rel="noreferrer">Saint Agnes</a><a href="/privacy.html">{t('Приватність', 'Privacy')}</a></nav>
            </div>
            <p>{t('TaxTech є навчальним банком лабораторії цифрових фінансів. TAX є віртуальним токеном: він не є грошима чи електронними грошима й не обмінюється на гривню чи іншу валюту. Справжніх платежів, карток і рахунків немає; номери карток починаються з 0000. Платформа не сертифікована EMVCo, PCI DSS чи FIDO. Face ID є торговельною маркою Apple Inc.', 'TaxTech is the training bank of a digital-finance lab. TAX is a virtual token: it is not money or e-money and cannot be exchanged for hryvnia or any other currency. There are no real payments, cards or accounts; card numbers start with 0000. The platform is not certified by EMVCo, PCI DSS or FIDO. Face ID is a trademark of Apple Inc.')}</p>
            <p>{t('Фото', 'Photos')}: <a href="https://unsplash.com/photos/payment-is-being-made-with-a-credit-card-AAYpF9Vx7Ek" target="_blank" rel="noreferrer">SumUp / Unsplash</a> · Wilfredor (CC0) · John Samuel, Nhartmannphotos, Nicholas Hartmann, Mario2912, Solarence (<a href="https://creativecommons.org/licenses/by-sa/4.0/" target="_blank" rel="noreferrer">CC BY-SA 4.0</a>) · {t('Карта', 'Map')}: <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noreferrer">© OpenStreetMap</a></p>
            <p>© {new Date().getFullYear()} TaxTech &amp; Munister</p>
            <div className="ld-foot-word" aria-hidden="true">TaxTech</div>
          </div>
        </footer>
      </div>
    </LandingLangContext.Provider>
  );
}
