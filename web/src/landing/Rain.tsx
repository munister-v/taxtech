import React, { useCallback, useEffect, useRef, useState } from 'react';
import Lupo, { type Worn } from './Lupo';
import { drawCoin, markPath } from './coin';
import night from './flight/first.webp';
import './rain.css';

// Coin rain, the same game as in the app: forty seconds over night Rome, Lupo runs after the pointer, catches coins and
// keeps away from the tax. Until somebody plays he plays by himself, quietly. He comes in what he was given in the wardrobe.

type T = (uk: string, en: string) => string;
type Kind = 'small' | 'big' | 'star' | 'tax';
type Drop = { k: Kind; x: number; y: number; v: number; a: number };
type Pop = { text: string; x: number; y: number; at: number; bad: boolean };
type Phase = 'ready' | 'on' | 'over';
const LENGTH = 40, KEY = 'lupo.rain', WORTH: Record<Kind, number> = { small: 10, big: 25, star: 100, tax: 0 };
const nice = (n: number) => String(n).replace(/\B(?=(\d{3})+$)/g, '\u00a0');
const saved = () => { try { return Number(localStorage.getItem(KEY)) || 0; } catch { return 0; } };

function drawStar(r: number) {
  const c = document.createElement('canvas'); c.width = c.height = Math.ceil(r * 2 + 4);
  const g = c.getContext('2d')!; g.translate(c.width / 2, c.height / 2);
  g.fillStyle = '#c9da4f'; g.beginPath(); g.arc(0, 0, r, 0, 7); g.fill();
  g.fillStyle = '#fff'; g.beginPath(); g.arc(0, 0, r * .8, 0, 7); g.fill();
  g.fillStyle = '#1b2012'; g.font = `700 ${r * .68}px Nunito, sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText('100', 0, r * .05);
  return c;
}
function drawTax(r: number) {
  const w = r * 1.9, h = r * 2.15, c = document.createElement('canvas'); c.width = Math.ceil(w + 4); c.height = Math.ceil(h + 4);
  const g = c.getContext('2d')!; g.translate(2, 2); g.fillStyle = '#fafaf4';
  const n = 9, t = w / n, q = r * .16; g.beginPath(); g.moveTo(0, q); g.quadraticCurveTo(0, 0, q, 0); g.lineTo(w - q, 0); g.quadraticCurveTo(w, 0, w, q); g.lineTo(w, h - t * .7);
  for (let i = 0; i < n; i++) { g.lineTo(w - t * (i + .5), h); g.lineTo(w - t * (i + 1), h - t * .7); }
  g.closePath(); g.fill();
  g.fillStyle = '#b3261e'; g.font = `700 ${r * .58}px Nunito, sans-serif`; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText('\u221220%', w / 2, h * .46);
  return c;
}

/** One of the four, for the line under the title. */
function Piece({ k }: { k: Kind }) {
  const cv = useRef<HTMLCanvasElement | null>(null);
  useEffect(() => {
    const draw = () => {
      const c = cv.current; if (!c) return;
      const r = (k === 'small' ? 24 : k === 'big' ? 33 : k === 'star' ? 30 : 31) * 2, art = k === 'star' ? drawStar(r) : k === 'tax' ? drawTax(r) : drawCoin(r, markPath());
      c.width = art.width; c.height = art.height; c.style.width = `${art.width / 2}px`; c.getContext('2d')!.drawImage(art, 0, 0);
    };
    draw(); document.fonts?.ready.then(draw);
  }, [k]);
  return <canvas ref={cv} aria-hidden="true" />;
}

export default function Rain({ t, wear }: { t: T; wear: Worn[] }) {
  const box = useRef<HTMLElement | null>(null), cv = useRef<HTMLCanvasElement | null>(null), wolf = useRef<HTMLDivElement | null>(null), line = useRef<HTMLElement | null>(null);
  const [phase, setPhase] = useState<Phase>('ready'), [score, setScore] = useState(0), [times, setTimes] = useState(1);
  const [best, setBest] = useState(saved), [won, setWon] = useState(false), [joy, setJoy] = useState(false), [scared, setScared] = useState(false);
  const go = useRef<() => void>(() => {}), stop = useRef<() => void>(() => {});
  const again = useRef<HTMLButtonElement | null>(null);

  useEffect(() => {
    const c = cv.current, el = box.current; if (!c || !el) return;
    const g = c.getContext('2d'); if (!g) return;
    const calm = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    let W = 1, H = 1, dpr = 1, U = 1, seen = false, raf = 0, was = 0, arts: Partial<Record<Kind, HTMLCanvasElement>> = {};
    let on = false, clock = 0, next = 0, points = 0, streak = 0, drops: Drop[] = [], pops: Pop[] = [], at = .5, to = .5, keys = 0, joyId = 0, fearId = 0, tilt = 0;
    const mark = markPath();
    const R: Record<Kind, number> = { small: 22, big: 32, star: 29, tax: 32 };
    const field = () => { const w = Math.min(W * .9, 1320); return { l: (W - w) / 2, w }; };
    const size = () => {
      dpr = Math.min(2, window.devicePixelRatio || 1); W = c.clientWidth || 1; H = c.clientHeight || 1; c.width = Math.round(W * dpr); c.height = Math.round(H * dpr);
      U = Math.max(.86, Math.min(1.35, H / 720)) * dpr;
      arts = { small: drawCoin(R.small * U, mark), big: drawCoin(R.big * U, mark), star: drawStar(R.star * U), tax: drawTax(R.tax * U) };
      stand(); paint();
    };
    const stand = () => { const f = field(); if (wolf.current) wolf.current.style.transform = `translateX(${(f.l + at * f.w - W / 2).toFixed(1)}px) rotate(${tilt.toFixed(2)}deg)`; };
    const paint = () => {
      const f = field(); g.setTransform(1, 0, 0, 1, 0, 0); g.clearRect(0, 0, c.width, c.height);
      for (const d of drops) {
        const art = arts[d.k]!, x = (f.l + d.x * f.w) * dpr, y = d.y * H * dpr;
        g.globalAlpha = on ? 1 : W > 900 ? .8 : Math.max(0, Math.min(.8, (d.y - .56) * 8));   // while nobody plays the coins stay off the title
        if (d.k === 'tax') { const a = Math.sin(d.a + clock * 3) * .28; g.setTransform(Math.cos(a), Math.sin(a), -Math.sin(a), Math.cos(a), x, y); }
        else g.setTransform(calm ? 1 : Math.max(.16, Math.abs(Math.cos(d.a + clock * 4.2))), 0, 0, 1, x, y);
        g.drawImage(art, -art.width / 2, -art.height / 2);
      }
      g.textAlign = 'center'; g.font = `700 ${Math.round(28 * U)}px Nunito, sans-serif`;
      for (const p of pops) { const a = (clock - p.at) / .8; g.setTransform(1, 0, 0, 1, 0, 0); g.globalAlpha = 1 - a * a; g.fillStyle = p.bad ? '#fff' : '#d6e85a'; g.fillText(p.text, p.x * dpr, (p.y - 30 - 70 * a) * dpr); }
      g.globalAlpha = 1;
    };
    const take = (d: Drop, x: number) => {
      if (d.k === 'tax') {
        const cut = Math.round(points * .2); points -= cut; streak = 0; pops.push({ text: `\u2212${cut}`, x, y: d.y * H, at: clock, bad: true });
        setScared(true); window.clearTimeout(fearId); fearId = window.setTimeout(() => setScared(false), 700);
      } else {
        streak++; const k = streak >= 24 ? 3 : streak >= 10 ? 2 : 1, plus = WORTH[d.k] * k; points += on ? plus : 0;
        if (on) { pops.push({ text: `+${plus}`, x, y: d.y * H, at: clock, bad: false }); setTimes(k); }
        setJoy(true); window.clearTimeout(joyId); joyId = window.setTimeout(() => setJoy(false), 420);
      }
      if (on) { setScore(points); if (!streak) setTimes(1); }
    };
    const end = (done: boolean) => {
      on = false; drops = []; pops = []; keys = 0; streak = 0; next = .6;
      if (!done) { setPhase('ready'); return; }
      const old = saved(); setWon(points > old); if (points > old) { try { localStorage.setItem(KEY, String(points)); } catch { /* a private window keeps no record */ } setBest(points); }
      setPhase('over');
    };
    const tick = (now: number) => {
      raf = seen && !document.hidden ? requestAnimationFrame(tick) : 0;
      const dt = Math.min(.05, (now - was) / 1000); was = now; clock += dt; next -= dt;
      const heat = on ? clock / LENGTH : 0, f = field();
      if (next <= 0 && (!on || clock < LENGTH - 1.2)) {
        next = on ? .56 - .34 * heat : .95;
        const r = Math.random(), tax = on && clock > 5 ? .16 : 0, k: Kind = r < tax ? 'tax' : r < tax + .04 ? 'star' : r < tax + .24 ? 'big' : 'small';
        const u = Math.random(); drops.push({ k, x: on || W <= 900 ? u : u < .5 ? u * .52 : .48 + u * .52, y: -.06, v: on ? (.27 + .31 * heat) * (k === 'star' ? 1.35 : .9 + Math.random() * .25) : .2, a: Math.random() * 6 });
      }
      if (!on) { const d = drops.filter(x => x.y > .12).sort((a, b) => b.y - a.y)[0]; if (d) to = d.x; }   // on his own he walks to the nearest coin
      if (keys) to = Math.max(0, Math.min(1, to + keys * dt * 1.15));
      const old = at; at += (to - at) * (1 - Math.exp(-dt * (on ? 16 : 3.2))); tilt += (Math.max(-9, Math.min(9, (at - old) / Math.max(dt, .001) * f.w * .012)) - tilt) * .25; stand();
      const s = wolf.current?.offsetWidth || 260, half = s * .33, hi = H - s * .84, lo = H - s * .36, me = f.l + at * f.w;
      drops = drops.filter(d => {
        d.y += d.v * dt; const x = f.l + d.x * f.w, y = d.y * H;
        if (y > hi && y < lo && Math.abs(x - me) < half) { take(d, x); return false; }
        if (d.y > 1.08) { if (d.k !== 'tax') { streak = 0; if (on) setTimes(1); } return false; }
        return true;
      });
      pops = pops.filter(p => clock - p.at < .8);
      if (on && line.current) line.current.style.transform = `scaleX(${Math.max(0, 1 - clock / LENGTH)})`;
      if (on && clock >= LENGTH && !drops.length) end(true);
      paint();
    };
    const wake = () => { if (!raf && seen && !document.hidden && (!calm || on)) { was = performance.now(); raf = requestAnimationFrame(tick); } };
    go.current = () => { on = true; clock = 0; next = .2; points = 0; streak = 0; drops = []; pops = []; at = to = .5; setScore(0); setTimes(1); setWon(false); setPhase('on'); wake(); };
    stop.current = () => { if (on) end(false); };
    const point = (e: PointerEvent) => { if (!on) return; const f = field(), r = c.getBoundingClientRect(); to = Math.max(0, Math.min(1, (e.clientX - r.left - f.l) / f.w)); };
    const key = (e: KeyboardEvent) => {
      if (!on) return;
      const d = e.key === 'ArrowLeft' ? -1 : e.key === 'ArrowRight' ? 1 : 0;
      if (d) { e.preventDefault(); keys = e.type === 'keydown' ? d : keys === d ? 0 : keys; }
      else if (e.key === 'Escape' && e.type === 'keydown') end(false);
    };
    size();
    const ro = new ResizeObserver(size); ro.observe(c);
    const io = new IntersectionObserver(es => { seen = es[es.length - 1].isIntersecting; if (seen) wake(); else { cancelAnimationFrame(raf); raf = 0; } }, { threshold: .2 });
    io.observe(el);
    document.fonts?.ready.then(size);
    el.addEventListener('pointermove', point); el.addEventListener('pointerdown', point);
    window.addEventListener('keydown', key); window.addEventListener('keyup', key); document.addEventListener('visibilitychange', wake);
    return () => { cancelAnimationFrame(raf); ro.disconnect(); io.disconnect(); window.clearTimeout(joyId); window.clearTimeout(fearId); el.removeEventListener('pointermove', point); el.removeEventListener('pointerdown', point); window.removeEventListener('keydown', key); window.removeEventListener('keyup', key); document.removeEventListener('visibilitychange', wake); };
  }, []);
  const play = useCallback(() => { go.current(); box.current?.scrollIntoView({ block: 'end', behavior: 'smooth' }); }, []);
  useEffect(() => { if (phase === 'over') again.current?.focus({ preventScroll: true }); }, [phase]);

  return (
    <section id="rain" ref={box} className={`ld-rain ${phase}`}>
      <img className="ld-rain-sky" src={night} alt="" loading="lazy" decoding="async" />
      <canvas ref={cv} aria-hidden="true" />
      <div ref={wolf} className="ld-rain-lupo"><Lupo pose="bust" dusk grin={joy && !scared} lit hide={scared} wear={scared ? wear.filter(w => w.id !== 'glasses') : wear} /></div>
      {phase === 'on' ? (
        <div className="ld-rain-hud">
          <button type="button" className="ld-btn dark sm" onClick={() => stop.current()}>{t('Закрити', 'Close')}</button>
          <p aria-label={t('очок', 'points')}>{nice(score)}</p>
          <b className={times > 1 ? 'on' : ''} aria-hidden="true">×{Math.max(2, times)}</b>
          <span className="ld-rain-time" aria-hidden="true"><i ref={line} /></span>
        </div>
      ) : (
        <div className="ld-rain-card">
          <h2>{t('Дощ із монет', 'Coin rain')}</h2>
          {phase === 'over' ? <p className="ld-rain-sum" aria-live="polite"><b>{nice(score)}</b> {t('очок', 'points')}</p> : (
            <ul>
              <li><Piece k="small" /><b>+10</b></li><li><Piece k="big" /><b>+25</b></li><li><Piece k="star" /><b>+100</b></li><li><Piece k="tax" /><b>{t('Податок', 'Tax')}</b></li>
            </ul>
          )}
          {best > 0 && <p className="ld-rain-best">{won && phase === 'over' ? t('Новий рекорд', 'New record') : `${t('Рекорд', 'Record')} ${nice(best)}`}</p>}
          <button ref={again} type="button" className="ld-btn main" aria-keyshortcuts="ArrowLeft ArrowRight Escape" onClick={play}>{phase === 'over' ? t('Ще раз', 'Again') : t('Грати', 'Play')}</button>
          <p className="ld-rain-soon">{t('Скоро в застосунку', 'Coming to the app')}</p>
        </div>
      )}
    </section>
  );
}
