import React, { useCallback, useEffect, useRef, useState } from 'react';
import markSvg from '../assets/mark.svg?raw';
import Lupo from './Lupo';
import './jar.css';

// Spare change: buy something, the price is rounded up and the difference falls into the jar as coins.
// The coins are a small physics of circles on a canvas (positions only, no library); it sleeps when they lie still.

type T = (uk: string, en: string) => string;
const BUYS: { uk: string; en: string; price: number }[] = [
  { uk: 'Кава', en: 'Coffee', price: 38 }, { uk: 'Джелато', en: 'Gelato', price: 62 }, { uk: 'Піца', en: 'Pizza', price: 135 }, { uk: 'Таксі', en: 'Taxi', price: 213 },
];
const STEPS = [10, 50, 100];
const up = (v: number, by: number) => (by - (v % by)) % by;
/** The inside of the jar in parts of the stage: the body is a rounded box, the neck is narrower. */
const IN = { l: .118, r: .672, t: .3, b: .955, c: .105, nl: .2, nr: .59, top: .19 };
const R = .0405, FULL = 74, SKY = .18;   // the canvas is taller than the stage by SKY, a coin comes out of nothing up there and is never cut
type Coin = { x: number; y: number; px: number; py: number; a: number; va: number; s: number; gone?: boolean };

function drawCoin(r: number, mark: Path2D) {
  const c = document.createElement('canvas'), n = Math.ceil(r * 2 + 6); c.width = c.height = n;
  const g = c.getContext('2d')!; g.translate(n / 2, n / 2);
  g.fillStyle = '#5d681c'; g.beginPath(); g.arc(0, 0, r, 0, 7); g.fill();
  const f = g.createLinearGradient(-r, -r, r, r); f.addColorStop(0, '#e6f47e'); f.addColorStop(.42, '#c9da4f'); f.addColorStop(1, '#9fb032');
  g.fillStyle = f; g.beginPath(); g.arc(0, 0, r * .955, 0, 7); g.fill();
  g.lineWidth = r * .055; g.strokeStyle = 'rgba(74,86,18,.55)'; g.beginPath(); g.arc(0, 0, r * .78, 0, 7); g.stroke();
  g.strokeStyle = 'rgba(255,255,230,.5)'; g.beginPath(); g.arc(0, r * .03, r * .775, .4, 2.7); g.stroke();
  const k = r * .92 / 1938; g.save(); g.scale(k, k); g.translate(-825, -969); g.fillStyle = 'rgba(52,62,12,.9)'; g.fill(mark, 'evenodd'); g.restore();
  return c;
}

export default function Jar({ t }: { t: T }) {
  const box = useRef<HTMLElement | null>(null), cv = useRef<HTMLCanvasElement | null>(null);
  const drop = useRef<(n: number) => void>(() => {});
  const [by, setBy] = useState(50), [sum, setSum] = useState(0), [joy, setJoy] = useState(false), [last, setLast] = useState(-1);
  const joyId = useRef(0), played = useRef(false);

  const buy = useCallback((i: number, step: number) => {
    const add = up(BUYS[i].price, step); setLast(i);
    if (!add) return;
    setSum(s => s + add); drop.current(Math.max(1, Math.round(add / 2.5)));
    setJoy(true); window.clearTimeout(joyId.current); joyId.current = window.setTimeout(() => setJoy(false), 1500);
  }, []);
  useEffect(() => () => window.clearTimeout(joyId.current), []);

  useEffect(() => {
    const c = cv.current, el = box.current; if (!c || !el) return;
    const g = c.getContext('2d'); if (!g) return;
    const calm = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    const paths = [...markSvg.matchAll(/ d="([^"]+)"/g)].map(m => m[1]), mark = new Path2D();
    const m = new DOMMatrix().translate(0, 1938).scale(.1, -.1); paths.forEach(d => mark.addPath(new Path2D(d), m));
    let coins: Coin[] = [], raf = 0, seen = false, S = 1, dpr = 1, art: HTMLCanvasElement | null = null, still = 0, queue = 0, next = 0, was = 0;
    const size = () => { dpr = Math.min(2, window.devicePixelRatio || 1); S = c.clientWidth || 1; c.width = Math.round(S * dpr); c.height = Math.round(c.clientHeight * dpr); art = drawCoin(R * S * dpr, mark); paint(); };
    const paint = () => {
      g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, c.width, c.height); if (!art) return;
      const k = S * dpr;
      for (const q of coins) { g.globalAlpha = Math.max(0, Math.min(1, (q.y + SKY - R) / .07)); g.setTransform(q.s * Math.cos(q.a), q.s * Math.sin(q.a), -q.s * Math.sin(q.a), q.s * Math.cos(q.a), q.x * k, (q.y + SKY) * k); g.drawImage(art, -art.width / 2, -art.height / 2); }
    };
    const walls = (q: Coin) => {
      const cx = (IN.l + IN.r) / 2, inNeck = q.x > IN.nl + R * .98 && q.x < IN.nr - R * .98;
      if (q.y < IN.t + R * .4) { q.x = Math.min(IN.nr - R, Math.max(IN.nl + R, q.x)); return; }
      const hx = (IN.r - IN.l) / 2, hy = (IN.b - IN.t) / 2, cy = (IN.b + IN.t) / 2;
      const dx = q.x - cx, dy = q.y - cy, sx = Math.sign(dx) || 1, sy = Math.sign(dy) || 1, ax = Math.abs(dx) - hx + IN.c, ay = Math.abs(dy) - hy + IN.c;
      if (sy < 0 && inNeck) return;
      if (ax > 0 && ay > 0) { const d = Math.hypot(ax, ay), over = d - IN.c + R; if (over > 0) { q.x -= sx * ax / d * over; q.y -= sy * ay / d * over; } }
      else { const ox = ax - IN.c + R, oy = ay - IN.c + R; if (ox > 0) q.x -= sx * ox; if (oy > 0) q.y -= sy * oy; }
    };
    const step = (h: number) => {
      for (const q of coins) {
        const vx = (q.x - q.px) * .996, vy = (q.y - q.py) * .996; q.px = q.x; q.py = q.y; q.x += vx; q.y += vy + 2.6 * h * h;
        if (q.gone) q.s = Math.max(0, q.s - h * 3);
      }
      for (let it = 0; it < 5; it++) {
        for (let i = 0; i < coins.length; i++) for (let j = i + 1; j < coins.length; j++) {
          const a = coins[i], b = coins[j], dx = b.x - a.x, dy = b.y - a.y, min = R * (a.s + b.s), d2 = dx * dx + dy * dy;
          if (d2 >= min * min || d2 < 1e-9) continue;
          const d = Math.sqrt(d2), o = (min - d) / d / 2; a.x -= dx * o; a.y -= dy * o; b.x += dx * o; b.y += dy * o;
        }
        coins.forEach(walls);
      }
      for (const q of coins) {   // friction and a dull bounce: what a contact has not used up mostly dies
        let vx = q.x - q.px, vy = q.y - q.py; const v = Math.hypot(vx, vy);
        if (v < .00035) { vx *= .5; vy *= .5; } else { vx *= .985; }
        q.px = q.x - vx; q.py = q.y - vy; q.va += (vx / R - q.va) * .25; q.a += q.va;
      }
      coins = coins.filter(q => q.s > .02);
    };
    const frame = (ts: number) => {
      const dt = Math.min(.034, (ts - was) / 1000 || .016); was = ts;
      next -= dt;
      if (queue > 0 && next <= 0) {
        queue--; next = .055; const x = .395 + (Math.random() - .5) * .13, y = -.13;
        coins.push({ x, y, px: x - (Math.random() - .5) * .002, py: y - .006, a: Math.random() * 6, va: 0, s: 1 });
        const live = coins.filter(q => !q.gone); if (live.length > FULL) live[0].gone = true;   // the jar never overflows: the oldest coin melts away
      }
      for (let i = 0; i < 4; i++) step(dt / 4);
      paint();
      const fast = coins.some(q => Math.hypot(q.x - q.px, q.y - q.py) > .0002 || q.gone); still = fast || queue ? 0 : still + 1;
      raf = seen && still < 30 ? requestAnimationFrame(frame) : 0;
    };
    const wake = () => { still = 0; if (!raf && seen) { was = performance.now(); raf = requestAnimationFrame(frame); } };
    drop.current = n => {
      if (!calm) { queue += n; wake(); return; }
      for (let i = 0; i < n; i++) { coins.push({ x: .3 + Math.random() * .2, y: .34, px: 0, py: 0, a: Math.random() * 6, va: 0, s: 1 }); const q = coins[coins.length - 1]; q.px = q.x; q.py = q.y; for (let k = 0; k < 60; k++) step(1 / 60); }
      while (coins.length > FULL) coins.shift();
      for (let k = 0; k < 120; k++) step(1 / 60);
      paint();
    };
    size();
    const ro = new ResizeObserver(size); ro.observe(c);
    let ids: number[] = [];
    const io = new IntersectionObserver(es => {
      seen = es[es.length - 1].isIntersecting;
      if (seen && !played.current) { played.current = true; [2, 0, 3].forEach((n, i) => ids.push(window.setTimeout(() => buy(n, 50), 500 + i * 1100))); }
      if (seen) wake(); else { cancelAnimationFrame(raf); raf = 0; }
    }, { threshold: .25 });
    io.observe(c);
    return () => { ids.forEach(x => window.clearTimeout(x)); cancelAnimationFrame(raf); ro.disconnect(); io.disconnect(); drop.current = () => {}; };
  }, [buy]);

  return (
    <section id="change" ref={box} className="ld-jar">
      <div className="ld-jar-stage" aria-hidden="true">
        <Lupo pose="bust" dusk grin={joy} lit={joy} className="ld-jar-lupo" />
        <svg className="back" viewBox="0 0 100 100"><path d={GLASS} /></svg>
        <canvas ref={cv} />
        <svg className="glass" viewBox="0 0 100 100">
          <defs><filter id="jar-soft" x="0" y="20" width="100" height="80" filterUnits="userSpaceOnUse"><feGaussianBlur stdDeviation=".45" /></filter></defs>
          <path className="line" d={GLASS} />
          <path d="M14.500 84V43Q14.500 36.500 19.500 34" stroke="#fff" strokeOpacity=".34" strokeWidth="1.700" fill="none" strokeLinecap="round" filter="url(#jar-soft)" />
          <path d="M64.800 80V50" stroke="#e9f3b5" strokeOpacity=".4" strokeWidth="1.300" fill="none" strokeLinecap="round" filter="url(#jar-soft)" />
          <path d="M22 93.600H56" stroke="#dfeb8e" strokeOpacity=".28" strokeWidth="1.200" fill="none" strokeLinecap="round" filter="url(#jar-soft)" />
          <rect className="lip" x="16.800" y="17" width="45.400" height="4.600" rx="2.300" />
        </svg>
      </div>
      <div className="ld-jar-text">
        <h2>{t('Решта', 'Spare change')}</h2>
        <p className="ld-jar-sum" aria-live="polite"><b>{sum.toString().replace(/\B(?=(\d{3})+$)/g, '\u00a0')}</b> TAX</p>
        <div className="ld-jar-buys">
          {BUYS.map((x, i) => <button key={x.en} type="button" className={last === i ? 'last' : ''} onClick={() => buy(i, by)}><span>{t(x.uk, x.en)}</span><small>{x.price}</small><b>+{up(x.price, by)}</b></button>)}
        </div>
        <div className="ld-jar-by"><span id="jar-by">{t('Округлювати до', 'Round up to')}</span><div className="ld-terms" role="group" aria-labelledby="jar-by">{STEPS.map(n => <button key={n} type="button" aria-pressed={n === by} onClick={() => setBy(n)}>{n}</button>)}</div></div>
        <p className="ld-jar-soon">{t('Скоро в застосунку', 'Coming to the app')}</p>
      </div>
    </section>
  );
}

// the outline of the glass, a little outside of IN
const GLASS = 'M19 21.500V25Q19 28 15.500 30.500Q10.500 34 10.500 41V85.500Q10.500 97 22 97H57Q68.500 97 68.500 85.500V41Q68.500 34 63.500 30.500Q60 28 60 25V21.500Z';
