import React, { useEffect, useRef, useState } from 'react';
import type { LandingLang } from '../landingLang';
import './board.css';

// The bank's own exchange rates on a station board: every figure is a pair of flaps that rattles to its place.
// The rates are the ones the exchange inside the bank uses (GET /api/fx/rates, no sign-in).

type T = (uk: string, en: string) => string;
type Rate = { currency: string; bid: number; ask: number };
const LOCALE: Record<LandingLang, string> = { uk: 'uk-UA', en: 'en-GB', it: 'it-IT', de: 'de-DE', ru: 'ru-RU' };
const ORDER = ['EUR', 'USD', 'GBP', 'CHF', 'PLN'];
const SUMS = [1, 10, 100, 1000];
const CELLS = 9, STEP = 85;
const calm = () => window.matchMedia('(prefers-reduced-motion: reduce)').matches;

/** Thousands and the point the way each language writes them. */
const MARKS: Record<LandingLang, [string, string]> = { uk: [' ', ','], en: [',', '.'], it: ['.', ','], de: ['.', ','], ru: [' ', ','] };
const figure = (v: number, [k, p]: [string, string]) => { const [a, b] = v.toFixed(2).split('.'); return `${a.replace(/\B(?=(\d{3})+$)/g, k)}${p}${b}`; };

/** One pair of flaps; the comma and the gap between thousands stand in a narrow place without them.
 *  It never jumps to a figure, it turns through a few others first. */
export function Flap({ ch, wait, thin }: { ch: string; wait: number; thin: boolean }) {
  const [s, set] = useState({ from: ' ', to: ' ', n: 0 });
  const now = useRef(' ');
  useEffect(() => {
    if (now.current === ch) return;
    if (calm()) { now.current = ch; set(x => ({ from: ch, to: ch, n: x.n })); return; }
    const mid = /\d/.test(ch) ? Array.from({ length: 2 + Math.floor(Math.random() * 3) }, () => String(Math.floor(Math.random() * 10))) : [];
    const way = [...mid, ch], ids = way.map((c, i) => window.setTimeout(() => { const was = now.current; now.current = c; set(x => ({ from: was, to: c, n: x.n + 1 })); }, wait + i * STEP));
    return () => ids.forEach(x => window.clearTimeout(x));
  }, [ch, wait]);
  return (
    <i className={thin ? 'fl thin' : 'fl'}>
      <b className="t">{s.to}</b><b className="b">{s.from}</b>
      {s.n > 0 && <React.Fragment key={s.n}><b className="t turn">{s.from}</b><b className="b turn">{s.to}</b></React.Fragment>}
    </i>
  );
}

const Word = ({ text, size, row }: { text: string; size: number; row: number }) => <span className="fl-word" aria-hidden="true">{text.padStart(size, ' ').slice(-size).split('').map((c, i) => <Flap key={i} ch={c} wait={row * 90 + i * 34} thin={size === CELLS && (i === 2 || i === 6)} />)}</span>;

export default function Board({ t, lang, onOpen }: { t: T; lang: LandingLang; onOpen: () => void }) {
  const box = useRef<HTMLElement | null>(null);
  const [rates, setRates] = useState<Rate[] | null>(null);
  const [off, setOff] = useState(false);
  const [seen, setSeen] = useState(false);
  const [sum, setSum] = useState(100);
  const [buy, setBuy] = useState(false);
  useEffect(() => {
    let dead = false;
    fetch('/api/fx/rates').then(r => r.json()).then(j => {
      const all: Rate[] = j?.data?.rates ?? [], list = ORDER.map(c => all.find(r => r.currency === c)).filter((r): r is Rate => !!r && r.bid > 0 && r.ask > 0);
      if (!dead) { if (list.length) setRates(list); else setOff(true); }
    }).catch(() => { if (!dead) setOff(true); });
    return () => { dead = true; };
  }, []);
  useEffect(() => {
    const el = box.current; if (!el) return;
    const io = new IntersectionObserver(es => { if (es.some(e => e.isIntersecting)) { setSeen(true); io.disconnect(); } }, { threshold: .3 });
    io.observe(el); return () => io.disconnect();
  }, [off]);
  if (off) return null;
  const names = new Intl.DisplayNames([LOCALE[lang]], { type: 'currency' });
  return (
    <section id="exchange" ref={box} className="ld-board">
      <div className="ld-board-top">
        <h2>{t('Обмін валют', 'Currency exchange')}</h2>
        <div className="ld-board-set">
          <div className="ld-terms" role="group" aria-label={t('Напрям', 'Direction')}>
            <button type="button" aria-pressed={!buy} onClick={() => setBuy(false)}>{t('Продаю', 'I sell')}</button>
            <button type="button" aria-pressed={buy} onClick={() => setBuy(true)}>{t('Купую', 'I buy')}</button>
          </div>
          <div className="ld-terms" role="group" aria-label={t('Сума', 'Amount')}>
            {SUMS.map(n => <button key={n} type="button" aria-pressed={n === sum} onClick={() => setSum(n)}>{String(n).replace(/(\d)(\d{3})$/, `$1${MARKS[lang][0].replace(' ', '\u00a0')}$2`)}</button>)}
          </div>
        </div>
      </div>
      <ul>
        {(rates ?? ORDER.map(currency => ({ currency, bid: 0, ask: 0 }))).map((r, i) => {
          const v = r.bid ? figure(sum * (buy ? r.ask : r.bid), MARKS[lang]) : '', name = names.of(r.currency) ?? r.currency;
          return (
            <li key={r.currency}>
              <span className="sr">{`${sum} ${r.currency}, ${name}: ${v} TAX`}</span>
              <Word text={seen ? r.currency : ''} size={3} row={i} />
              <em aria-hidden="true">{name[0].toLocaleUpperCase(LOCALE[lang]) + name.slice(1)}</em>
              <Word text={seen ? v : ''} size={CELLS} row={i} />
              <small aria-hidden="true">TAX</small>
            </li>
          );
        })}
      </ul>
      <button type="button" className="ld-btn" onClick={onOpen}>{t('Обміняти', 'Exchange')}</button>
    </section>
  );
}
