import React, { useEffect, useId, useRef, useState } from 'react';
import Lupo, { type Worn } from './Lupo';
import { drawCoin, markPath } from './coin';
import './present.css';

// Money as a present, the same box as in the app: pick the paper, write the words, take the lid off and Lupo jumps out
// with the coins. The whole section takes the colour the paper is seen on.

type T = (uk: string, en: string) => string;
type Paper = 'lime' | 'pine' | 'cake' | 'heart';
const PAPERS: { id: Paper; uk: string; en: string; saysUk: string; saysEn: string }[] = [
  { id: 'lime', uk: 'Подарунок', en: 'Gift', saysUk: 'Дякую!', saysEn: 'Thank you!' },
  { id: 'pine', uk: 'Свято', en: 'Holidays', saysUk: 'Зі святами!', saysEn: 'Happy holidays!' },
  { id: 'cake', uk: 'День народження', en: 'Birthday', saysUk: 'З днем народження!', saysEn: 'Happy birthday!' },
  { id: 'heart', uk: 'З любов’ю', en: 'With love', saysUk: 'З любов’ю', saysEn: 'With love' },
];
const BASE: Record<Paper, string> = { lime: '#c9da4f', pine: '#3a472d', cake: '#fffef9', heart: '#fffef9' };
const TAPE: Record<Paper, string> = { lime: '#2a3222', pine: '#c9da4f', cake: '#c9da4f', heart: '#2a3222' };

/** What is printed on the paper. */
function Print({ p, id }: { p: Paper; id: string }) {
  if (p === 'pine') return <pattern id={id} width="16" height="13" patternUnits="userSpaceOnUse"><rect width="16" height="13" fill={BASE.pine} /><circle cx="3" cy="3" r="1.15" fill="#fff" opacity=".92" /><circle cx="10.5" cy="1.8" r=".7" fill="#fff" opacity=".6" /><circle cx="7" cy="8.6" r=".7" fill="#fff" opacity=".6" /><circle cx="14" cy="9.6" r="1.15" fill="#fff" opacity=".92" /></pattern>;
  if (p === 'cake') return <pattern id={id} width="17" height="15" patternUnits="userSpaceOnUse"><rect width="17" height="15" fill={BASE.cake} />
    {[[3, 3, 20, '#c9da4f'], [11, 2, 118, '#5e7033'], [7, 8.6, 66, '#b9a24a'], [14.4, 8, 150, '#c9da4f'], [2.6, 12, 96, '#5e7033'], [11.4, 13, 10, '#b9a24a']].map(([x, y, a, c], i) => <rect key={i} x={-1.6} y={-.6} width="3.2" height="1.2" rx=".6" fill={String(c)} transform={`translate(${x} ${y}) rotate(${a})`} />)}</pattern>;
  if (p === 'heart') return <pattern id={id} width="8.6" height="8.6" patternUnits="userSpaceOnUse" patternTransform="rotate(45)"><rect width="8.6" height="8.6" fill={BASE.heart} /><rect width="3.1" height="8.6" fill="#c9da4f" /></pattern>;
  return <pattern id={id} width="10" height="10" patternUnits="userSpaceOnUse"><rect width="10" height="10" fill={BASE.lime} /></pattern>;
}

const LOOP = 'M50 31.4C54.6 22.6 66.4 17 72.6 24.8 76.6 34.6 59 41 50 33.6Z', TAIL = 'M50 33 54.6 33 66 43.6 61.4 43.2 59.8 46.4Z';

function Box({ p, open, children }: { p: Paper; open: boolean; children: React.ReactNode }) {
  const id = useId().replace(/:/g, ''), print = `url(#p${id})`, tape = TAPE[p];
  return (
    <span className={`ld-box${open ? ' open' : ''}`}>
      <svg viewBox="0 0 100 100" className="back"><ellipse cx="50" cy="96.2" rx="43" ry="3.4" fill="#000" opacity=".17" /><rect x="16" y="47.6" width="68" height="9" rx="1.6" fill="#0c100b" /></svg>
      {children}
      <svg viewBox="0 0 100 100" className="front">
        <defs><Print p={p} id={`p${id}`} />
          <linearGradient id={`s${id}`}><stop offset="0" stopColor="#fff" stopOpacity=".12" /><stop offset=".5" stopColor="#fff" stopOpacity="0" /><stop offset="1" stopColor="#000" stopOpacity=".14" /></linearGradient></defs>
        <path id={`f${id}`} d="M14 52H86V93.4A2.8 2.8 0 0 1 83.2 96.2H16.8A2.8 2.8 0 0 1 14 93.4Z" fill={print} />
        <path d="M44.4 52H55.6V96.2H44.4Z" fill={tape} /><path d="M45.4 52h.8V96.2h-.8Z" fill="#fff" opacity=".18" /><path d="M53.8 52h.8V96.2h-.8Z" fill="#000" opacity=".16" />
        <path d="M14 52H86V93.4A2.8 2.8 0 0 1 83.2 96.2H16.8A2.8 2.8 0 0 1 14 93.4Z" fill={`url(#s${id})`} />
        <rect className="under" x="14" y="52" width="72" height="2.4" fill="#000" opacity=".18" />
      </svg>
      <svg viewBox="0 0 100 100" className="lid">
        <rect x="10" y="39.6" width="80" height="13.4" rx="2.2" fill={print} />
        <path d="M44.2 39.6H55.8V53H44.2Z" fill={tape} /><path d="M45.2 39.6h.8V53h-.8Z" fill="#fff" opacity=".18" /><path d="M54 39.6h.8V53H54Z" fill="#000" opacity=".16" />
        <rect x="10" y="39.6" width="80" height="13.4" rx="2.2" fill={`url(#s${id})`} />
        {['', 'matrix(-1 0 0 1 100 0)'].map(m => <g key={m} transform={m || undefined}><path d={TAIL} fill={tape} /><path d={LOOP} fill={tape} /><path d={LOOP} fill="#000" opacity=".24" transform="translate(27.6 14) scale(.55)" /></g>)}
        <rect x="45.6" y="27.6" width="8.8" height="9.6" rx="2.2" fill={tape} /><rect x="45.6" y="27.6" width="8.8" height="9.6" rx="2.2" fill="#fff" opacity=".07" stroke="#000" strokeOpacity=".5" strokeWidth=".35" />
      </svg>
    </span>
  );
}

/** A square of the paper with its tape across. */
function Swatch({ p }: { p: Paper }) {
  const id = useId().replace(/:/g, '');
  return <svg viewBox="0 0 30 30" aria-hidden="true"><defs><Print p={p} id={id} /></defs><rect width="30" height="30" fill={`url(#${id})`} /><path d="M12.9 0h4.2v30h-4.2ZM0 12.9h30v4.2H0Z" fill={TAPE[p]} /></svg>;
}

export default function Present({ t, wear }: { t: T; wear: Worn[] }) {
  const [paper, setPaper] = useState<Paper>('pine'), [open, setOpen] = useState(false), [own, setOwn] = useState<string | null>(null);
  const box = useRef<HTMLElement | null>(null), cv = useRef<HTMLCanvasElement | null>(null), touched = useRef(false);
  const now = PAPERS.find(x => x.id === paper)!, says = own ?? t(now.saysUk, now.saysEn);
  const wrap = (p: Paper) => { touched.current = true; setPaper(p); setOpen(false); };
  const flip = () => { touched.current = true; setOpen(v => !v); };

  // nobody touched it: the first time it is seen the box opens on its own
  useEffect(() => {
    const el = box.current; if (!el) return;
    let id = 0;
    const io = new IntersectionObserver(es => { if (!es[es.length - 1].isIntersecting) return; io.disconnect(); id = window.setTimeout(() => { if (!touched.current) setOpen(true); }, 2100); }, { threshold: .6 });
    io.observe(el);
    return () => { io.disconnect(); window.clearTimeout(id); };
  }, []);

  // the coins jump out and fall
  useEffect(() => {
    const c = cv.current, g = c?.getContext('2d');
    if (!open || !c || !g || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    const dpr = Math.min(2, window.devicePixelRatio || 1), W = c.clientWidth, H = c.clientHeight, k = W / 900;
    c.width = Math.round(W * dpr); c.height = Math.round(H * dpr);
    const mark = markPath(), arts = [15, 21, 28].map(r => drawCoin(r * Math.max(.7, k) * dpr, mark));
    const all = Array.from({ length: 30 }, (_, i) => ({ art: arts[i % 3], vx: (Math.random() - .5) * 580 * k, vy: -(620 + Math.random() * 520) * Math.max(.72, k), a: Math.random() * 7, w: 5 + Math.random() * 4, late: Math.random() * .22 }));
    const start = performance.now(); let raf = 0;
    const draw = (at: number) => {
      const s = (at - start) / 1000 - .16; g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, c.width, c.height);
      let live = s < 0;
      for (const p of all) {
        const q = s - p.late; if (q < 0) { live = true; continue; }
        const x = W / 2 + p.vx * q, y = H * .62 + p.vy * q + 760 * Math.max(.72, k) * q * q; if (y > H + 40) continue;
        live = true; g.setTransform(Math.max(.16, Math.abs(Math.cos(p.a + q * p.w))), 0, 0, 1, x * dpr, y * dpr); g.drawImage(p.art, -p.art.width / 2, -p.art.height / 2);
      }
      if (live) raf = requestAnimationFrame(draw);
    };
    raf = requestAnimationFrame(draw);
    return () => { cancelAnimationFrame(raf); g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, c.width, c.height); };
  }, [open]);

  return (
    <section id="gift" ref={box} className={`ld-gift on-${paper}${open ? ' open' : ''}`}>
      <div className="ld-gift-in">
        <div className="ld-gift-text">
          <h2>{t('Гроші в подарунок', 'Money as a gift')}</h2>
          <div className="ld-papers" role="group" aria-label={t('Папір', 'Paper')}>
            {PAPERS.map(p => <button key={p.id} type="button" aria-pressed={p.id === paper} aria-label={t(p.uk, p.en)} title={t(p.uk, p.en)} onClick={() => wrap(p.id)}><Swatch p={p.id} /></button>)}
          </div>
          <label className="ld-says"><span>{t('Слова', 'Words')}</span><input value={says} maxLength={48} onChange={e => { touched.current = true; setOwn(e.target.value); }} /></label>
          <button type="button" className={`ld-btn ${paper === 'cake' ? 'main' : 'ink'}`} onClick={flip}>{open ? t('Загорнути', 'Wrap it') : t('Відкрити', 'Open it')}</button>
          <p>{t('Скоро в застосунку', 'Coming to the app')}</p>
        </div>
        <div className="ld-gift-stage">
          <div className="ld-gift-sum" aria-live="polite">{open && <><b>250<i>TAX</i></b><span>{says}</span></>}</div>
          <button type="button" className="ld-gift-box" tabIndex={-1} aria-hidden="true" onClick={flip}>
            <Box p={paper} open={open}><span className="pup"><Lupo pose="bust" grin={open} wear={wear} /></span></Box>
          </button>
          <canvas ref={cv} aria-hidden="true" />
        </div>
      </div>
    </section>
  );
}
