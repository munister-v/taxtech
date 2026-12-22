import React, { useEffect, useRef, useState } from 'react';
import type { FlightApi } from './scene';
import first from './first.webp';
import firstM from './first-m.webp';

// The first screens of the landing: a pinned stage over a long section, the scroll position flies the camera over Rome.
// Everything in front of the city (the title, Lupo, the paid note, the lime light) is plain DOM moved by the same number.

type T = (uk: string, en: string) => string;
const clamp = (v: number) => Math.min(1, Math.max(0, v));
const ss = (a: number, b: number, x: number) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };

/** No flight for those who asked for less motion or have no WebGL 2: a still picture instead. */
export function canFly() {
  if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return false;
  try { const gl = document.createElement('canvas').getContext('webgl2'); gl?.getExtension('WEBGL_lose_context')?.loseContext(); return !!gl; } catch { return false; }
}

export default function Flight({ t, box, onFail, children, lupo }: { t: T; box: React.RefObject<HTMLDivElement | null>; onFail: () => void; children: React.ReactNode; lupo: React.ReactNode }) {
  const sec = useRef<HTMLElement | null>(null), cv = useRef<HTMLCanvasElement | null>(null);
  const text = useRef<HTMLDivElement | null>(null), wolf = useRef<HTMLDivElement | null>(null), roma = useRef<HTMLDivElement | null>(null), paid = useRef<HTMLDivElement | null>(null), light = useRef<HTMLDivElement | null>(null);
  const [ready, setReady] = useState(false);
  useEffect(() => {
    const s = sec.current, c = cv.current, scroller = box.current;
    if (!s || !c || !scroller) return;
    let api: FlightApi | null = null, dead = false, vh = 1, len = 1, w = 1;
    const measure = () => { vh = c.clientHeight || 1; w = c.clientWidth || 1; len = Math.max(1, s.offsetHeight - vh); };
    const put = (el: HTMLElement | null, o: number, tr = '') => { if (!el) return; el.style.opacity = o.toFixed(3); el.style.visibility = o < .01 ? 'hidden' : ''; el.style.transform = tr; };
    const paint = (p: number) => {
      const a = ss(.02, .12, p), k = clamp((p - .02) / .2), z = k * k;
      put(text.current, 1 - a, `translate3d(0,${(-a * 70).toFixed(1)}px,0)`);
      put(wolf.current, 1 - ss(.15, .215, p), `translate3d(${(z * 16).toFixed(2)}%,${(-z * 58 + Math.sin(k * Math.PI) * 5).toFixed(2)}%,0) scale(${(1 + z * 2.1).toFixed(3)}) rotate(${(z * 9).toFixed(2)}deg)`);
      const r = ss(.36, .43, p), r2 = ss(.57, .63, p);
      put(roma.current, r * (1 - r2), `translate3d(0,${((1 - r) * 60 - r2 * 60).toFixed(1)}px,0)`);
      const [x, y] = api ? api.place() : [.5, .5], note = w < 768 ? Math.min(w - 230, x * w) : Math.min(w - 460, x * w), q = ss(.70, .725, p) * (1 - ss(.84, .868, p));
      put(paid.current, q, `translate3d(${note.toFixed(1)}px,${(y * vh).toFixed(1)}px,0) scale(${(.8 + .2 * ss(.70, .735, p)).toFixed(3)})`);
      const f = clamp((p - .865) / .05), el = light.current;
      scroller.classList.toggle('ld-flood', f > .5);   // the glass header turns solid before the lime gets under it
      if (el) { el.style.visibility = f > 0 ? 'visible' : 'hidden'; el.style.clipPath = `circle(${(Math.pow(f, 2.2) * Math.hypot(w, vh) * 1.02).toFixed(1)}px at ${(x * 100).toFixed(2)}% ${(y * 100).toFixed(2)}%)`; }
    };
    const progress = () => clamp(scroller.scrollTop / len);
    const scroll = () => { if (api) api.set(progress()); else paint(progress()); };
    const size = () => { measure(); api?.resize(); scroll(); };
    const move = (e: PointerEvent) => { if (e.pointerType === 'mouse') api?.pointer(e.clientX / w * 2 - 1, e.clientY / vh * 2 - 1); };
    measure(); paint(progress());
    const ro = new ResizeObserver(size); ro.observe(c);
    const io = new IntersectionObserver(es => api?.visible(es[es.length - 1].isIntersecting), { root: scroller });
    const lost = (e: Event) => { e.preventDefault(); onFail(); };
    scroller.addEventListener('scroll', scroll, { passive: true }); s.addEventListener('pointermove', move); c.addEventListener('webglcontextlost', lost);
    // after the page has painted: the picture of the same view stands in until the city is built
    const id = window.setTimeout(() => {
      import('./scene').then(m => m.createFlight(c, { bloom: window.matchMedia('(hover: hover) and (min-width: 1000px)').matches, onFrame: p => { if (api) paint(p); } })).then(x => {
        if (dead) { x.dispose(); return; }
        api = x; x.set(progress()); io.observe(s); setReady(true);
      }).catch(() => { if (!dead) onFail(); });
    }, 60);
    return () => { dead = true; window.clearTimeout(id); ro.disconnect(); io.disconnect(); scroller.removeEventListener('scroll', scroll); s.removeEventListener('pointermove', move); c.removeEventListener('webglcontextlost', lost); api?.dispose(); };
  }, []);
  return (
    <section id="top" className="ld-fly" ref={sec}>
      <div className="ld-fly-in">
        <picture aria-hidden="true"><source media="(max-width: 767px)" srcSet={firstM} /><img src={first} alt="" decoding="async" fetchPriority="high" /></picture>
        <canvas ref={cv} className={ready ? 'on' : ''} aria-hidden="true" />
        <div className="ld-fly-shade" aria-hidden="true" />
        <div className="ld-hero-box">
          <div ref={text} className="ld-hero-text">{children}</div>
          <div ref={wolf} className="ld-fly-wolf">{lupo}</div>
        </div>
        <div ref={roma} className="ld-fly-roma" style={{ opacity: 0, visibility: 'hidden' }}>
          <h2>Roma Live</h2>
          <p>{t('Центр Рима, де кожне кафе приймає TAX, а погода справжня.', 'Central Rome, where every café takes TAX and the weather is real.')}</p>
          <a className="ld-btn main" href="/roma">{t('Відкрити карту', 'Open the map')}</a>
        </div>
        <div ref={paid} className="ld-fly-paid" style={{ opacity: 0, visibility: 'hidden' }} aria-hidden="true">
          <div><b>160,00 <i>TAX</i></b><small>Sant’Eustachio Il Caffè</small></div>
        </div>
        <div ref={light} className="ld-fly-light" style={{ visibility: 'hidden' }} aria-hidden="true" />
      </div>
      <i id="city" className="ld-fly-city" />
    </section>
  );
}
