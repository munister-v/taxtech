import React, { useEffect, useRef, useState } from 'react';
import markSvg from '../assets/mark.svg?raw';
import { FAQ } from '../landingFaq';
import { LandingLangContext, LANDING_LANGS, initialLandingLang, landingText, saveLandingLang, type LandingLang } from '../landingLang';
import QrRome from '../QrRome';
import Lupo, { type Worn } from './Lupo';
import Smile from './Smile';
import Board from './Board';
import Jar from './Jar';
import Pay from './Pay';
import Shop from './Shop';
import Soon from './Soon';
import Present from './Present';
import { termDays } from '../termDays';
import Wear from './Wear';
import Rain from './Rain';
import Flight, { RomaNow, canFly } from './flight/Flight';
import still from './flight/first.webp';
import stillM from './flight/first-m.webp';
import grip from './lupo/dusk/grip.webp';
import pantheon from './photo/pantheon.webp';
import './landing.css';

// The signed-out page of the bank: Rome edge to edge, large type, one idea per screen; lime is the accent. Rates, terms and formulas are the ones of server/backend/services (deposit, credit, fx).

type T = (uk: string, en: string) => string;
/** A short word never hangs at the end of a line, and «QR-код» never breaks at its hyphen. */
const tie = (s: string) => { const w = s.replace(/QR-/g, 'QR\u2011').split(' '); return w.reduce((o, x, i) => o + x + (i === w.length - 1 ? '' : /^[«(]?[^\s\d]{1,2}$/.test(x) && !/[A-ZА-Я]{2}/.test(x) ? '\u00a0' : ' '), ''); };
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
  { id: 'olive', uk: 'Оливковий', en: 'Olive', bg: 'linear-gradient(150deg,#3a4530,#2c3424 55%,#1f261a)' },
  { id: 'night', uk: 'Колізей уночі', en: 'Colosseum by night', photo: 'roma-colosseum-night' },
  { id: 'pantheon', uk: 'Пантеон', en: 'Pantheon', photo: 'roma-pantheon' },
  { id: 'forum', uk: 'Форум', en: 'Forum', photo: 'roma-forum' },
  { id: 'aqueduct', uk: 'Акведук', en: 'Aqueduct', photo: 'roma-aqueduct' },
  { id: 'colosseum', uk: 'Колізей', en: 'Colosseum', photo: 'roma-colosseum' },
  { id: 'marble', uk: 'Мармур', en: 'Marble', photo: 'roma-marble', dark: true },
  { id: 'lime', uk: 'Лаймовий', en: 'Lime', bg: 'linear-gradient(150deg,#d8e769,#c9da4f 55%,#b4c63c)', dark: true },
];
/** Lupo's own card in the first screen. */
const BLACK: (typeof FACES)[number] = { id: 'black', uk: '', en: '', bg: 'linear-gradient(155deg,#23272a,#121517 46%,#08090a)' };
const SMALL = import.meta.glob<string>('./face/*.webp', { eager: true, query: '?url', import: 'default' });
const small = (f: (typeof FACES)[number]) => `url(${SMALL[`./face/${f.photo?.replace('roma-', '')}.webp`]}) center/cover`;
/** The big card: the photograph over its own small copy, so there is never an empty card while it loads. */
const paint = (f: (typeof FACES)[number], full = true) => ({ background: f.photo ? (full ? `url(/cards/${f.photo}.webp) center/cover, ` : '') + small(f) : f.bg });

/** Brings a thumbnail to the middle of its own row. scrollIntoView would move the whole stage along with it. */
const centre = (el: HTMLElement) => { const row = el.parentElement!, a = el.getBoundingClientRect(), b = row.getBoundingClientRect(); row.scrollBy({ left: a.left + a.width / 2 - b.left - b.width / 2, behavior: 'smooth' }); };
/** Where the card stands: the place in its photograph, or night Rome for a plain one. */
const placeOf = (f: (typeof FACES)[number]) => f.photo ? `/cards/${f.photo}.webp` : still;

function Face({ f, num = '8632', name = 'GIULIA BIANCHI', exp = '10/29', full = true, className = '' }: { f: (typeof FACES)[number]; num?: string; name?: string; exp?: string; full?: boolean; className?: string }) {
  return (
    <div className={`ld-face ${f.photo ? 'photo' : 'plain'}${f.dark ? ' lit' : ''} ${className}`} style={{ ...paint(f, full), color: f.dark ? '#12160c' : '#fff' }}>
      {!f.photo && f !== BLACK && <span className="ld-face-big"><Mark /></span>}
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

/** A transfer being confirmed, on a loop: the code types itself in, the button is pressed, done. */
function Secure({ t }: { t: T }) {
  return (
    <div className="ld-3ds" data-rv="" aria-hidden="true">
      <Lupo pose="bust" dusk className="ld-3ds-lupo" />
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

/** The hero's picture: Lupo in the dark behind a black card. */
function Stage() {
  const tilt = useTilt<HTMLDivElement>(7);
  return (
    <div className="ld-stage" ref={tilt} aria-hidden="true">
      <div className="ld-lupo">
        <Lupo pose="card" dusk />
        <div className="ld-deck"><Face f={BLACK} className="d1" /><img className="ld-grip" src={grip} alt="" draggable={false} /></div>
      </div>
    </div>
  );
}

/** The card and its eight looks, each in front of its own place. In the flight the light of the payment opens on it (`stage`), without it it is a section. */
function Cards({ t, onOpen, stage = false, near = true }: { t: T; onOpen: () => void; stage?: boolean; near?: boolean }) {
  const [at, setAt] = useState(1);
  const f = FACES[at];
  const [seen, setSeen] = useState([placeOf(f)]);   // the places stay under each other, so one melts into the next
  const pick = (i: number) => { setAt(i); setSeen(l => l.includes(placeOf(FACES[i])) ? l : [...l, placeOf(FACES[i])]); };
  const tilt = useTilt<HTMLDivElement>(9);
  const Box = stage ? 'div' : 'section';
  return (
    <Box id={stage ? undefined : 'cards'} className={`ld-cards${stage ? ' stage' : ''}`}>
      <div className="ld-place" aria-hidden="true">{near && seen.map(x => <i key={x} className={`${x === placeOf(f) ? 'on' : ''}${x === still ? ' city' : ''}`} style={{ backgroundImage: `url(${x})` }} />)}</div>
      <div className="ld-cards-top">
        <h2>{t('Картка з Римом', 'Rome on your card')}</h2>
        <div className="ld-tilt" ref={tilt}><Face key={f.id} f={f} full={near} className="ld-swap" /></div>
        <button type="button" className="ld-btn main" onClick={onOpen}>{t('Випустити картку', 'Get a card')}</button>
      </div>
      <div className="ld-picks" role="group" aria-label={t('Дизайн картки', 'Card design')}>
        {FACES.map((x, i) => <button key={x.id} type="button" aria-pressed={i === at} onClick={e => { pick(i); centre(e.currentTarget); }}><span style={paint(x, false)} /><small>{t(x.uk, x.en)}</small></button>)}
      </div>
    </Box>
  );
}

function Calc({ t, lang, id, title, rates, min, max, step, start, go, onOpen, rows, left }: {
  t: T; lang: LandingLang; id: string; title: string; rates: Record<number, number>; min: number; max: number; step: number; start: number; go: string; onOpen: () => void;
  rows: (n: number, term: number, rate: number) => [string, number][];
  /** How tall the stack of coins is at the part k of the term: a deposit grows, a debt melts. */
  left: (k: number, term: number, rate: number) => number;
}) {
  const [n, setN] = useState(start);
  const [term, setTerm] = useState(12);
  const [main, ...rest] = rows(n, term, rates[term]);
  const size = .6 + .4 * Math.sqrt((n - min) / (max - min));
  return (
    <div id={id} className={`ld-calc ${id}`}>
      <div className="ld-calc-top"><h2>{title}</h2><b>{rates[term]}%</b></div>
      <div className="ld-calc-main">
        <div><span>{main[0]}</span><output>{money(main[1])}<small>TAX</small></output></div>
        <div className="ld-coins" aria-hidden="true">{Array.from({ length: 12 }, (_, i) => <i key={i} style={{ ['--n' as string]: Math.max(1, Math.round(14 * size * left((i + 1) / 12, term, rates[term]))) }} />)}</div>
      </div>
      <label className="ld-calc-sum"><span>{t('Сума', 'Amount')}</span><output>{group(n)} TAX</output>
        <input type="range" min={min} max={max} step={step} value={n} onChange={e => setN(Number(e.target.value))} style={{ ['--p' as string]: `${(n - min) / (max - min) * 100}%` }} />
      </label>
      <div className="ld-terms" role="group" aria-label={t('Строк', 'Term')}>
        {Object.keys(rates).map(m => <button key={m} type="button" aria-pressed={Number(m) === term} onClick={() => setTerm(Number(m))}>{m} {m === '1' && lang === 'it' ? 'mese' : t('міс.', 'mo.')}</button>)}
      </div>
      <dl>{rest.map(([k, v]) => <div key={k}><dt>{k}</dt><dd>{money(v)} TAX</dd></div>)}</dl>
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
        <a className="ld-story" href="/blog/how-i-built-my-own-bank">
          <img src="/landing/taxtech-general.webp" alt="" width="160" height="160" loading="lazy" decoding="async" />
          <span><b>How I Built My Own Bank</b><small>{t('В’ячеслав Муністер', 'Viacheslav Munister')}</small></span>
          <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M9 6l6 6-6 6" /></svg>
        </a>
      </div>
    </section>
  );
}

export default function Landing({ onAuth, authed = false }: { onAuth: (m: 'login' | 'register' | 'app') => void; authed?: boolean }) {
  const [lang, setLang] = useState<LandingLang>(initialLandingLang);
  const [menu, setMenu] = useState(false);
  const [fly, setFly] = useState(canFly);
  const root = useRef<HTMLDivElement | null>(null);
  const t: T = (uk, en) => tie(landingText(lang, uk, en));
  const join = () => onAuth(authed ? 'app' : 'register');

  // light deterrent only: no right-click menu or dragging on pictures
  useEffect(() => {
    const stop = (e: Event) => { if ((e.target as HTMLElement | null)?.closest?.('img, picture, canvas, svg')) e.preventDefault(); };
    document.addEventListener('contextmenu', stop); document.addEventListener('dragstart', stop);
    return () => { document.removeEventListener('contextmenu', stop); document.removeEventListener('dragstart', stop); };
  }, []);
  useEffect(() => {
    const meta = document.querySelector('meta[name=theme-color]'), was = meta?.getAttribute('content') ?? '', bg = document.body.style.background;
    meta?.setAttribute('content', '#0a0d0d'); document.body.style.background = '#0a0d0d'; document.documentElement.classList.add('land');
    return () => { meta?.setAttribute('content', was === '#0a0d0d' ? '#20252a' : was); document.body.style.background = bg; document.documentElement.classList.remove('land'); };
  }, []);
  useEffect(() => {
    const id = window.setTimeout(() => { document.documentElement.lang = lang; }, 0);
    saveLandingLang(lang);
    document.title = t('TaxTech · рахунок, картки, депозити й обмін валют', 'TaxTech · account, cards, deposits and currency exchange');
    return () => { window.clearTimeout(id); document.documentElement.lang = 'uk'; };
  }, [lang]);
  // Blocks rise in as they scroll into view; the phone gets a sticky «Open an account» once the hero is gone.
  const [bar, setBar] = useState(false);
  const [worn, setWorn] = useState<Worn[]>([]);   // what Lupo was given in the wardrobe, he plays in it
  const [past, setPast] = useState(false);   // the header is glass over the photograph and solid below it
  const [at, setAt] = useState('');
  // The section in view is marked in the header menu.
  useEffect(() => {
    const box = root.current;
    if (!box) return;
    const ids = ['cards', 'deposit', 'loan', 'exchange', 'city', 'faq'];
    const els = ids.map(id => box.querySelector<HTMLElement>(`#${id}`)).filter((x): x is HTMLElement => !!x);
    const seen = new Map<string, boolean>();
    const io = new IntersectionObserver(es => {
      es.forEach(e => seen.set(e.target.id, e.isIntersecting));
      setAt(ids.find(id => seen.get(id)) ?? '');
    }, { root: box, rootMargin: '-40% 0px -55% 0px' });
    els.forEach(el => io.observe(el));
    return () => io.disconnect();
  }, [fly]);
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
    const hero = box.querySelector('#top'), own = new Set<Element>();
    let top = true;
    const watch = new IntersectionObserver(es => {
      es.forEach(e => { if (e.target === hero) top = e.isIntersecting; else if (e.isIntersecting) own.add(e.target); else own.delete(e.target); });
      setBar(!top && !own.size);
      setPast(!top);
    }, { root: box, threshold: 0 });
    box.querySelectorAll('#top, .ld-smile .ld-btn, .ld-shop .ld-btn, .qr-side, .ld-cards:not(.stage) .ld-btn, .ld-end .ld-go, .ld-foot').forEach(el => watch.observe(el));
    return () => { seen?.disconnect(); watch.disconnect(); box.classList.remove('ld-anim'); };
  }, [fly]);
  // The page scrolls inside its own box: with the focus on it Space, the arrows and Page Down work from the start.
  useEffect(() => { if (document.activeElement === document.body) root.current?.focus({ preventScroll: true }); }, []);
  // A link with a chapter in it (/#cards): the page is drawn after the browser has looked for the anchor.
  useEffect(() => { const id = location.hash.slice(1); if (/^[\w-]+$/.test(id)) root.current?.querySelector(`#${CSS.escape(id)}`)?.scrollIntoView({ behavior: 'instant' }); }, []);
  // The menu closes on Escape, on a tap beside it, on a scroll and on the phone's Back.
  useEffect(() => {
    if (!menu) return;
    const box = root.current, shut = () => setMenu(false);
    const key = (e: KeyboardEvent) => { if (e.key === 'Escape') { setMenu(false); box?.querySelector<HTMLElement>('.ld-burger')?.focus(); } };
    const down = (e: PointerEvent) => { if (!(e.target as Element).closest?.('.ld-top')) setMenu(false); };
    window.addEventListener('keydown', key); window.addEventListener('pointerdown', down); window.addEventListener('popstate', shut); box?.addEventListener('scroll', shut, { passive: true });
    return () => { window.removeEventListener('keydown', key); window.removeEventListener('pointerdown', down); window.removeEventListener('popstate', shut); box?.removeEventListener('scroll', shut); };
  }, [menu]);

  const nav: [string, string][] = [['#cards', t('Картки', 'Cards')], ['#deposit', t('Депозити', 'Deposits')], ['#loan', t('Кредити', 'Loans')], ['#exchange', t('Обмін', 'Exchange rates')], ['#city', 'Roma Live'], ['#faq', t('Питання', 'Questions')], ['/blog', t('Блог', 'Blog')]];
  const langs = (
    <select className="ld-lang" value={lang} aria-label={t('Мова', 'Language')} onChange={e => setLang(e.target.value as LandingLang)}>
      {LANDING_LANGS.map(l => <option key={l.id} value={l.id}>{l.label}</option>)}
    </select>
  );
  const enter = authed
    ? <button type="button" className="ld-btn main sm" onClick={() => onAuth('app')}>{t('Кабінет', 'My account')}</button>
    : <><button type="button" className="ld-btn dark sm" onClick={() => onAuth('login')}>{t('Увійти', 'Sign in')}</button><button type="button" className="ld-btn main sm ld-wide" onClick={join}>{t('Відкрити рахунок', 'Open an account')}</button></>;

  const hello = (
    <>
      <h1>{t('Рахунок і картка за хвилину', 'An account and a card in a minute')}</h1>
      <div className="ld-go">
        <button type="button" className="ld-btn main" onClick={join}>{authed ? t('Кабінет', 'My account') : t('Відкрити рахунок', 'Open an account')}</button>
        <a href={APP_STORE} target="_blank" rel="noreferrer"><img src="/app-store-black.svg" alt="App Store" width="168" height="56" /></a>
      </div>
    </>
  );
  const safety: [keyof typeof ICONS, string, string][] = [
    ['code', '3-D Secure', t('Переказ підтверджується кодом або на iPhone.', 'A transfer is confirmed by a code or on your iPhone.')],
    ['face', 'Face ID', t('Вхід без пароля на телефоні й комп’ютері.', 'Sign in without a password on a phone or a computer.')],
    ['shield', t('Антифрод', 'Fraud checks'), t('28 правил оцінюють переказ до списання.', '28 rules score a transfer before money moves.')],
    ['doc', t('Квитанції', 'Receipts'), t('Кожну можна перевірити за QR-кодом.', 'Each one can be verified by its QR code.')],
  ];

  return (
    <LandingLangContext.Provider value={lang}>
      <div className="ld" ref={root} tabIndex={-1}>
        <a className="ld-skip" href="#deposit">{t('До змісту', 'Skip to content')}</a>
        <header className={`ld-top${past ? ' solid' : ''}`}>
          <div className="ld-wrap">
            <a href="#top" className="ld-logo" aria-label="TaxTech"><Mark /><span>TaxTech</span></a>
            <nav className="ld-nav" aria-label={t('Розділи', 'Sections')}>{nav.map(([h, x]) => <a key={h} href={h} aria-current={h === `#${at}` ? 'location' : undefined}>{x}</a>)}</nav>
            <div className="ld-tools">
              {langs}{enter}
              <button type="button" className="ld-burger" aria-label={t('Меню', 'Menu')} aria-expanded={menu} aria-controls="ld-menu" onClick={() => setMenu(v => !v)}><Icon n={menu ? 'close' : 'menu'} /></button>
            </div>
          </div>
          {menu && <nav id="ld-menu" className="ld-sheet" aria-label={t('Меню', 'Menu')}>{nav.map(([h, x]) => <a key={h} href={h} onClick={() => setMenu(false)}>{x}</a>)}</nav>}
        </header>

        <main>
          {fly ? <Flight t={t} box={root} onFail={() => setFly(false)} lupo={<Stage />} cards={near => <Cards t={t} onOpen={join} stage near={near} />}>{hello}</Flight> : (
            <section id="top" className="ld-hero">
              <picture className="ld-photo" aria-hidden="true">
                <source media="(max-width: 767px)" srcSet={stillM} />
                <img src={still} alt="" decoding="async" fetchPriority="high" />
              </picture>
              <div className="ld-hero-box"><div className="ld-hero-text">{hello}</div><Stage /></div>
            </section>
          )}

          {!fly && <Cards t={t} onOpen={join} />}

          <Smile t={t} />

          <section className="ld-two">
              <Calc t={t} lang={lang} id="deposit" title={t('Депозит', 'Deposit')} rates={DEPOSIT} min={500} max={100000} step={500} start={20000} go={t('Відкрити депозит', 'Open a deposit')} onOpen={join}
                rows={(n, m, r) => { const x = n * r / 100 * termDays(m) / 365; return [[t('Дохід', 'Interest'), x], [t('Наприкінці строку', 'At the end of the term'), n + x]]; }} left={(k, m) => k * Math.sqrt(m / 12)} />
              <Calc t={t} lang={lang} id="loan" title={t('Кредит', 'Loan')} rates={CREDIT} min={1000} max={200000} step={1000} start={30000} go={t('Оформити кредит', 'Get a loan')} onOpen={join}
                rows={(n, m, r) => { const k = r / 1200, x = n * k * (1 + k) ** m / ((1 + k) ** m - 1); return [[t('Платіж на місяць', 'Monthly payment'), x], [t('Усього до сплати', 'Total to pay'), x * m]]; }} left={(k, m, r) => { const q = 1 + r / 1200, d = k - 1 / 12; return (q ** m - q ** (m * d)) / (q ** m - 1); }} />
          </section>

          <Pay t={t} href={APP_STORE} />

          <Board t={t} lang={lang} onOpen={join} />

          <Jar t={t} />

          <section id="apps" className="ld-sec ld-white ld-apps">
            <div className="ld-wrap">
              <div className="ld-head"><h2>{t('У браузері й на iPhone', 'In the browser and on iPhone')}</h2><a href={APP_STORE} target="_blank" rel="noreferrer"><img src="/app-store-black.svg" alt="App Store" width="132" height="44" loading="lazy" /></a></div>
              <div className="ld-screens" data-rv="">
                <img className="web" src={`/landing/bank-${lang}.webp?v=2`} alt={t('Головна сторінка банку в браузері', 'The bank’s home page in a browser')} width="1920" height="1200" loading="lazy" decoding="async" />
                <img className="ios" src="/landing/iphone-home.webp" alt={t('Застосунок TaxTech на iPhone', 'The TaxTech app on an iPhone')} width="780" height="1639" loading="lazy" decoding="async" />
              </div>
            </div>
          </section>

          <Soon t={t} lang={lang} />
          <Present t={t} wear={worn} />
          <Wear t={t} onWear={setWorn} />
          <Rain t={t} wear={worn} />

          <section id="safety" className="ld-safe">
            <div className="ld-photo" aria-hidden="true"><img src={pantheon} alt="" width="1800" height="1193" loading="lazy" decoding="async" /><i className="ld-ray" /></div>
            <div className="ld-safe-in">
              <div>
                <h2>{t('Безпека', 'Security')}</h2>
                <ul className="ld-safety">{safety.map(([icon, name, text]) => <li key={name} data-rv=""><Icon n={icon} size={26} /><b>{name}</b><p>{text}</p></li>)}</ul>
              </div>
              <Secure t={t} />
            </div>
          </section>

          <Shop t={t} />

          <QrRome t={t} />

          {!fly && <section id="city" className="ld-bleed">
              <div className="ld-city">
                <picture>
                  <source media="(max-width: 767px)" srcSet="/landing/roma-live-m.webp" />
                  <img src="/landing/roma-live.webp" alt="" width="2400" height="1380" loading="lazy" decoding="async" />
                </picture>
                <div>
                  <h2>Roma Live</h2>
                  <RomaNow t={t} />
                  <a className="ld-btn main" href="/roma">{t('Відкрити карту', 'Open the map')}</a>
                </div>
              </div>
          </section>}

          <Questions t={t} lang={lang} />

          <section className="ld-end">
            <div className="ld-end-text" data-rv="">
              <h2>{t('Відкрийте рахунок сьогодні', 'Open an account today')}</h2>
              <div className="ld-go">
                <button type="button" className="ld-btn ink" onClick={join}>{authed ? t('Кабінет', 'My account') : t('Відкрити рахунок', 'Open an account')}</button>
                <a href={APP_STORE} target="_blank" rel="noreferrer"><img src="/app-store-black.svg" alt="App Store" width="168" height="56" loading="lazy" /></a>
              </div>
            </div>
            <Lupo pose="coin" dusk className="ld-end-lupo" />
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
            <p>{t('Фото', 'Photos')}: <a href="https://unsplash.com/photos/payment-is-being-made-with-a-credit-card-AAYpF9Vx7Ek" target="_blank" rel="noreferrer">SumUp / Unsplash</a> · <a href="https://commons.wikimedia.org/wiki/File:Early_morning_Colosseo_-_Flickr_-_radkuch.13.jpg" target="_blank" rel="noreferrer">Radek Kucharski</a> (<a href="https://creativecommons.org/licenses/by/2.0/" target="_blank" rel="noreferrer">CC BY 2.0</a>) · Unsplash · Wilfredor (CC0) · John Samuel, Nhartmannphotos, Nicholas Hartmann, Mario2912, Solarence (<a href="https://creativecommons.org/licenses/by-sa/4.0/" target="_blank" rel="noreferrer">CC BY-SA 4.0</a>) · {t('Карта', 'Map')}: <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noreferrer">© OpenStreetMap</a></p>
            <p>© {new Date().getFullYear()} TaxTech &amp; Munister</p>
            <div className="ld-foot-word" aria-hidden="true">TaxTech</div>
          </div>
        </footer>
      </div>
    </LandingLangContext.Provider>
  );
}
