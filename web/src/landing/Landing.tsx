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

function Cards({ t, onOpen }: { t: T; onOpen: () => void }) {
  const [at, setAt] = useState(0);
  const f = FACES[at];
  return (
    <section id="cards" className="ld-sec">
      <div className="ld-wrap ld-cards">
        <div className={`ld-face ${f.photo ? 'photo' : 'plain'}`} style={{ ...paint(f), color: f.dark ? '#111' : '#fff' }}>
          <span className="ld-face-logo"><Mark />TaxTech</span>
          <svg className="ld-chip" viewBox="0 0 44 34" aria-hidden="true"><rect x=".5" y=".5" width="43" height="33" rx="6" fill="#d9b765" stroke="#8a6a24" /><path d="M0 12h14M0 22h14M30 12h14M30 22h14M14 5v24M30 5v24M14 17h16" stroke="#8a6a24" strokeWidth="1" fill="none" /></svg>
          <span className="ld-face-num">0000 •••• •••• 8632</span>
          <span className="ld-face-end"><span>GIULIA BIANCHI</span><span>10/29</span></span>
        </div>
        <div>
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
    <div id={id} className="ld-tile ld-calc">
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

interface Rate { currency: string; bid: number; ask: number }
function Rates({ t, onOpen }: { t: T; onOpen: () => void }) {
  const [rates, setRates] = useState<Rate[]>([]);
  useEffect(() => { fetch('/api/fx/rates').then(r => r.json()).then(j => { if (j?.ok) setRates(j.data.rates); }).catch(() => {}); }, []);
  if (!rates.length) return <div id="rates" />;
  const f = (x: number) => x.toFixed(2).replace('.', ',');
  return (
    <section id="rates" className="ld-sec">
      <div className="ld-wrap">
        <div className="ld-head"><h2>{t('Курси валют', 'Exchange rates')}</h2><button type="button" className="ld-btn" onClick={onOpen}>{t('Обміняти', 'Exchange')}</button></div>
        <div className="ld-tile ld-rates">
          <table>
            <thead><tr><th scope="col">TAX</th>{rates.map(r => <th key={r.currency} scope="col">{r.currency}</th>)}</tr></thead>
            <tbody>
              <tr><th scope="row">{t('Продаєте', 'You sell')}</th>{rates.map(r => <td key={r.currency}>{f(r.bid)}</td>)}</tr>
              <tr><th scope="row">{t('Купуєте', 'You buy')}</th>{rates.map(r => <td key={r.currency}>{f(r.ask)}</td>)}</tr>
            </tbody>
          </table>
        </div>
      </div>
    </section>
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
  useEffect(() => {
    if (!menu) return;
    const key = (e: KeyboardEvent) => { if (e.key === 'Escape') setMenu(false); };
    window.addEventListener('keydown', key);
    return () => window.removeEventListener('keydown', key);
  }, [menu]);

  const nav: [string, string][] = [['#cards', t('Картки', 'Cards')], ['#deposit', t('Депозити', 'Deposits')], ['#loan', t('Кредити', 'Loans')], ['#rates', t('Курси', 'Rates')], ['#city', 'Roma Live'], ['#faq', t('Питання', 'Questions')], ['/blog', t('Блог', 'Blog')]];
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
    ['#rates', 'exchange', t('Обмін валют', 'Currency exchange'), t('5 валют', '5 currencies')],
    ['#apps', 'send', t('Перекази', 'Transfers'), t('0 TAX комісії', 'no fee')],
    ['#qr', 'qr', t('Оплата за QR', 'Pay by QR'), t('у Римі', 'in Rome')],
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
            <nav className="ld-nav" aria-label={t('Розділи', 'Sections')}>{nav.map(([h, x]) => <a key={h} href={h}>{x}</a>)}</nav>
            <div className="ld-tools">
              {langs}{enter}
              <button type="button" className="ld-burger" aria-label={t('Меню', 'Menu')} aria-expanded={menu} onClick={() => setMenu(v => !v)}><Icon n={menu ? 'close' : 'menu'} /></button>
            </div>
          </div>
          {menu && <nav className="ld-sheet" aria-label={t('Меню', 'Menu')}>{nav.map(([h, x]) => <a key={h} href={h} onClick={() => setMenu(false)}>{x}</a>)}</nav>}
        </header>

        <main>
          <section id="top" className="ld-hero">
            <div className="ld-wrap">
              <div className="ld-hero-box">
                <div className="ld-hero-text">
                  <h1>{t('Рахунок і картка за хвилину', 'An account and a card in a minute')}</h1>
                  <div className="ld-go">
                    <button type="button" className="ld-btn ink" onClick={join}>{authed ? t('Кабінет', 'My account') : t('Відкрити рахунок', 'Open an account')}</button>
                    <a href={APP_STORE} target="_blank" rel="noreferrer"><img src="/app-store-black.svg" alt="App Store" width="144" height="48" /></a>
                  </div>
                </div>
                <div className="ld-hero-pic" aria-hidden="true" />
              </div>
              <nav className="ld-services" aria-label={t('Послуги', 'Services')}>
                {services.map(([h, icon, name, sub]) => <a key={h} href={h}><Icon n={icon} size={28} /><b>{name}</b><small>{sub}</small></a>)}
              </nav>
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

          <Rates t={t} onOpen={join} />

          <section id="apps" className="ld-sec ld-white ld-apps">
            <div className="ld-wrap">
              <div className="ld-head"><h2>{t('У браузері й на iPhone', 'In the browser and on iPhone')}</h2><a href={APP_STORE} target="_blank" rel="noreferrer"><img src="/app-store-black.svg" alt="App Store" width="132" height="44" loading="lazy" /></a></div>
              <div className="ld-screens">
                <img className="web" src={`/landing/web-${lang}.webp`} alt="" width="1920" height="1200" loading="lazy" decoding="async" />
                <img className="ios" src="/landing/ph-home.webp" alt="" width="780" height="1611" loading="lazy" decoding="async" />
              </div>
            </div>
          </section>

          <section className="ld-sec">
            <div className="ld-wrap">
              <h2>{t('Безпека', 'Security')}</h2>
              <ul className="ld-safety">{safety.map(([icon, name, text]) => <li key={name} className="ld-tile"><Icon n={icon} size={28} /><b>{name}</b><p>{text}</p></li>)}</ul>
            </div>
          </section>

          <QrRome t={t} />

          <section id="city" className="ld-sec">
            <div className="ld-wrap">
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
            </div>
          </section>

          <Questions t={t} lang={lang} />

          <section className="ld-sec">
            <div className="ld-wrap">
              <a className="ld-tile ld-story" href="/blog/how-i-built-my-own-bank">
                <img src="/landing/taxtech-general.webp" alt="" width="160" height="160" loading="lazy" decoding="async" />
                <span><b>How I Built My Own Bank</b><small>{t('В’ячеслав Муністер', 'Viacheslav Munister')}</small></span>
                <svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M9 6l6 6-6 6" /></svg>
              </a>
            </div>
          </section>
        </main>

        <footer className="ld-foot">
          <div className="ld-wrap">
            <div className="ld-foot-top">
              <a href="#top" className="ld-logo" aria-label="TaxTech"><Mark /><span>TaxTech</span></a>
              <nav aria-label={t('Розділи', 'Sections')}>{nav.map(([h, x]) => <a key={h} href={h}>{x}</a>)}<a href="https://shop.munister.com.ua/" target="_blank" rel="noreferrer">Saint Agnes</a><a href="/privacy.html">{t('Приватність', 'Privacy')}</a></nav>
            </div>
            <p>{t('TaxTech є навчальним банком лабораторії цифрових фінансів. TAX є віртуальним токеном: він не є грошима чи електронними грошима й не обмінюється на гривню чи іншу валюту. Справжніх платежів, карток і рахунків немає; номери карток починаються з 0000. Платформа не сертифікована EMVCo, PCI DSS чи FIDO. Face ID є торговельною маркою Apple Inc.', 'TaxTech is the training bank of a digital-finance lab. TAX is a virtual token: it is not money or e-money and cannot be exchanged for hryvnia or any other currency. There are no real payments, cards or accounts; card numbers start with 0000. The platform is not certified by EMVCo, PCI DSS or FIDO. Face ID is a trademark of Apple Inc.')}</p>
            <p>{t('Фото', 'Photos')}: <a href="https://unsplash.com/photos/payment-is-being-made-with-a-credit-card-AAYpF9Vx7Ek" target="_blank" rel="noreferrer">SumUp / Unsplash</a> · Wilfredor (CC0) · John Samuel, Nhartmannphotos, Nicholas Hartmann, Mario2912, Solarence (<a href="https://creativecommons.org/licenses/by-sa/4.0/" target="_blank" rel="noreferrer">CC BY-SA 4.0</a>) · {t('Карта', 'Map')}: <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noreferrer">© OpenStreetMap</a></p>
            <p>© {new Date().getFullYear()} TaxTech &amp; Munister</p>
          </div>
        </footer>
      </div>
    </LandingLangContext.Provider>
  );
}
