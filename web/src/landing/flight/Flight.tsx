import React, { useEffect, useRef, useState } from 'react';
import type { FlightApi } from './scene';
import first from './first.webp';
import firstM from './first-m.webp';

// The first screens of the landing: a pinned stage over a long section, the scroll position flies the camera over Rome.
// Everything in front of the city (the title, Lupo, the paid note, the light with the cards in it) is plain DOM moved by
// the same number. The payment at the end opens as a circle of light, and the cards are already standing inside it.

type T = (uk: string, en: string) => string;
const clamp = (v: number) => Math.min(1, Math.max(0, v));
const ss = (a: number, b: number, x: number) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
/** Where the chapters stand on the flight, 0..1: the header links and the keyboard focus go there. */
const ROMA = .485, CARDS = .955;

/** No flight for those who asked for less motion or less data, for very small devices and without WebGL 2: a still picture instead. */
export function canFly() {
  const nav = navigator as Navigator & { deviceMemory?: number; connection?: { saveData?: boolean; effectiveType?: string } };
  if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return false;
  if (nav.connection?.saveData || /(^|-)2g$/.test(nav.connection?.effectiveType ?? '') || (nav.deviceMemory ?? 8) <= 1) return false;
  try { const gl = document.createElement('canvas').getContext('webgl2'); gl?.getExtension('WEBGL_lose_context')?.loseContext(); return !!gl; } catch { return false; }
}

type Now = { rome: string; t: number | null; vol: number };
const group = (n: number) => Math.round(n).toString().replace(/\B(?=(\d{3})+(?!\d))/g, '\u00a0');

/** The hour, the weather and today's turnover of Roma Live, as they are now. Until the server answers: what the map is. */
export function RomaNow({ t, on }: { t: T; on?: React.RefObject<boolean> }) {
  const [now, setNow] = useState<Now | null>(null);
  const out = useRef<HTMLElement | null>(null), shown = useRef(0);
  useEffect(() => {
    let dead = false, at = 0;   // asked once in advance, then only while it is on the screen
    const ask = async () => {
      if (document.hidden || (at && on && !on.current) || Date.now() - at < 5500) return;
      at = Date.now();
      try {
        const d = (await (await fetch('/api/city/live?since=999999999')).json()).data;
        if (!dead && d?.rome && d.stats?.vol > 0) setNow({ rome: d.rome, t: typeof d.weather?.t === 'number' ? Math.round(d.weather.t) : null, vol: d.stats.vol });
      } catch { /* the sentence stays */ }
    };
    const id = window.setInterval(ask, 900);
    return () => { dead = true; window.clearInterval(id); };
  }, [on]);
  // the sum runs up to its new value
  useEffect(() => {
    const el = out.current; if (!el || !now) return;
    const from = shown.current || now.vol, to = now.vol, t0 = performance.now(); let raf = 0;
    const step = (ts: number) => { const k = clamp((ts - t0) / 1400), v = from + (to - from) * (1 - (1 - k) ** 3); el.textContent = `${group(v)}\u00a0TAX`; shown.current = v; if (k < 1) raf = requestAnimationFrame(step); };
    el.textContent = `${group(from)}\u00a0TAX`; if (from !== to) raf = requestAnimationFrame(step); else shown.current = to;
    return () => cancelAnimationFrame(raf);
  }, [now]);
  if (!now) return <p>{t('Центр Рима, де кожне кафе приймає TAX, а погода справжня.', 'Central Rome, where every café takes TAX and the weather is real.')}</p>;
  const [a, b] = t('Сьогодні місто витратило {n}.', 'The city has spent {n} today.').split('{n}');
  return <p>{t('У Римі', 'In Rome it is')} {now.rome}{now.t === null ? '' : `, ${now.t > 0 ? '+' : now.t < 0 ? '−' : ''}${Math.abs(now.t)}°`}. {a}<b ref={out} />{b}</p>;
}

export default function Flight({ t, box, onFail, children, lupo, cards }: { t: T; box: React.RefObject<HTMLDivElement | null>; onFail: () => void; children: React.ReactNode; lupo: React.ReactNode; cards: (near: boolean) => React.ReactNode }) {
  const sec = useRef<HTMLElement | null>(null), cv = useRef<HTMLCanvasElement | null>(null);
  const text = useRef<HTMLDivElement | null>(null), wolf = useRef<HTMLDivElement | null>(null), roma = useRef<HTMLDivElement | null>(null), paid = useRef<HTMLDivElement | null>(null), light = useRef<HTMLDivElement | null>(null);
  const romaOn = useRef(false);
  const [ready, setReady] = useState(false);
  const [near, setNear] = useState(false);   // the card photographs load once the visitor is on the way to them
  useEffect(() => {
    const s = sec.current, c = cv.current, scroller = box.current;
    if (!s || !c || !scroller) return;
    let api: FlightApi | null = null, dead = false, vh = 1, len = 1, w = 1;
    const measure = () => { vh = c.clientHeight || 1; w = c.clientWidth || 1; len = Math.max(1, s.offsetHeight - vh); };
    // Out of sight, but still there for the keyboard and a screen reader: the focus brings its chapter (see onFocus).
    const put = (el: HTMLElement | null, o: number, tr = '', keep = false) => { if (!el) return; el.style.opacity = o.toFixed(3); if (keep) el.classList.toggle('off', o < .5); else el.style.visibility = o < .01 ? 'hidden' : ''; el.style.transform = tr; };
    const paint = (p: number) => {
      const a = ss(.02, .12, p), k = clamp((p - .02) / .2), z = k * k;
      put(text.current, 1 - a, `translate3d(0,${(-a * 70).toFixed(1)}px,0)`, true);
      put(wolf.current, 1 - ss(.13, .19, p), `translate3d(${(z * 16).toFixed(2)}%,${(-z * 58 + Math.sin(k * Math.PI) * 5).toFixed(2)}%,0) scale(${(1 + z * 2.1).toFixed(3)}) rotate(${(z * 9).toFixed(2)}deg)`);
      const r = ss(.36, .43, p), r2 = ss(.55, .60, p);
      put(roma.current, r * (1 - r2), `translate3d(0,${((1 - r) * 60 - r2 * 60).toFixed(1)}px,0)`, true);
      romaOn.current = p > .3 && p < .6;
      const [x, y] = api ? api.place() : [.5, .5], note = w < 768 ? Math.min(w - 230, x * w) : Math.min(w - 460, x * w), q = ss(.67, .695, p) * (1 - ss(.80, .826, p));
      put(paid.current, q, `translate3d(${note.toFixed(1)}px,${(y * vh).toFixed(1)}px,0) scale(${(.8 + .2 * ss(.67, .705, p)).toFixed(3)})`);
      const f = clamp((p - .825) / .065), el = light.current;
      scroller.classList.toggle('ld-flood', f > .55);   // the glass header turns solid before the lime gets under it
      if (el) {
        el.style.clipPath = f >= 1 ? 'none' : `circle(${(Math.pow(f, 2.2) * Math.hypot(w, vh) * 1.02).toFixed(1)}px at ${(x * 100).toFixed(2)}% ${(y * 100).toFixed(2)}%)`;
        el.style.setProperty('--c', ss(.835, .905, p).toFixed(4));
      }
    };
    const progress = () => clamp(scroller.scrollTop / len);
    const scroll = () => { const p = progress(); if (p > .3) setNear(true); if (api) api.set(p); else paint(p); };
    const size = () => { measure(); api?.resize(); scroll(); };
    const move = (e: PointerEvent) => { if (e.pointerType === 'mouse') api?.pointer(e.clientX / w * 2 - 1, e.clientY / vh * 2 - 1); };
    measure(); paint(progress());
    const ro = new ResizeObserver(size); ro.observe(c);
    const io = new IntersectionObserver(es => api?.visible(es[es.length - 1].isIntersecting), { root: scroller });
    const lost = (e: Event) => { e.preventDefault(); onFail(); };
    scroller.addEventListener('scroll', scroll, { passive: true }); s.addEventListener('pointermove', move); c.addEventListener('webglcontextlost', lost);
    // after the page has painted: the picture of the same view stands in until the city is built
    const id = window.setTimeout(() => {
      import('./scene').then(m => m.createFlight(c, { bloom: window.matchMedia('(hover: hover) and (min-width: 1000px)').matches, touch: window.matchMedia('(pointer: coarse)').matches, onFrame: p => { if (api) paint(p); } })).then(x => {
        if (dead) { x.dispose(); return; }
        api = x; x.set(progress()); io.observe(s); setReady(true);
      }).catch(() => { if (!dead) onFail(); });
    }, 60);
    return () => { dead = true; window.clearTimeout(id); ro.disconnect(); io.disconnect(); scroller.removeEventListener('scroll', scroll); s.removeEventListener('pointermove', move); c.removeEventListener('webglcontextlost', lost); scroller.classList.remove('ld-flood'); api?.dispose(); };
  }, []);
  /** Tab reaches a link of a chapter that is not on the screen yet: fly there. A click or a tap focuses too, but only on what is seen. */
  const onFocus = (e: React.FocusEvent) => {
    const s = sec.current, b = box.current, el = e.target as HTMLElement; if (!s || !b) return;
    const len = s.offsetHeight - (cv.current?.clientHeight ?? 0), p = b.scrollTop / len;
    const to = light.current?.contains(el) ? (p < .9 ? CARDS : p) : roma.current?.contains(el) ? (p < .4 || p > .56 ? ROMA : p) : text.current?.contains(el) ? (p > .08 ? 0 : p) : p;
    if (to !== p) { setNear(true); b.scrollTo({ top: to * len, behavior: 'instant' }); }
  };
  return (
    <section id="top" className="ld-fly" ref={sec} onFocus={onFocus}>
      <div className="ld-fly-in">
        <picture aria-hidden="true"><source media="(max-width: 767px)" srcSet={firstM} /><img src={first} alt="" decoding="async" fetchPriority="high" /></picture>
        <canvas ref={cv} className={ready ? 'on' : ''} aria-hidden="true" />
        <div className="ld-fly-shade" aria-hidden="true" />
        <div className="ld-hero-box">
          <div ref={text} className="ld-hero-text">{children}</div>
          <div ref={wolf} className="ld-fly-wolf">{lupo}</div>
        </div>
        <div ref={roma} className="ld-fly-roma off" style={{ opacity: 0 }}>
          <h2>Roma Live</h2>
          <RomaNow t={t} on={romaOn} />
          <a className="ld-btn main" href="/roma">{t('Відкрити карту', 'Open the map')}</a>
        </div>
        <div ref={paid} className="ld-fly-paid" style={{ opacity: 0, visibility: 'hidden' }} aria-hidden="true">
          <div><b>160,00 <i>TAX</i></b><small>Sant’Eustachio Il Caffè</small></div>
        </div>
        <div ref={light} className="ld-fly-light" style={{ clipPath: 'circle(0px at 50% 50%)' }}>{cards(near)}</div>
      </div>
      <i id="city" className="ld-fly-at" style={{ ['--at' as string]: ROMA }} />
      <i id="cards" className="ld-fly-at" style={{ ['--at' as string]: CARDS }} />
    </section>
  );
}
