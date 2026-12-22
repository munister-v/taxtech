import React, { useEffect, useRef, useState } from 'react';
import { BOX, PIVOT } from './lupoBoxes';
import './lupo.css';

// Lupo, the bank's wolf cub. He is a paper puppet of rendered layers (tail, body, head, eyes, paw), so he can sway,
// wave and look around on plain CSS transforms. Every layer is placed by its box inside one square frame.

const W = 5, H = 3, HALF = 15, SHUT = 16, TILES = 17;
const place = (k: keyof typeof BOX): React.CSSProperties => { const [l, t, w, h] = BOX[k]; return { left: `${l}%`, top: `${t}%`, width: `${w}%`, height: `${h}%` }; };

export default function Lupo({ pose, className = '' }: { pose: 'card' | 'coin'; className?: string }) {
  const box = useRef<HTMLDivElement | null>(null);
  const [eye, setEye] = useState(7);   // the middle tile: looking at you
  const [head, setHead] = useState(false);   // no eyes hanging in the air before the head has loaded
  const gaze = useRef(7);

  useEffect(() => {
    const el = box.current;
    if (!el || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    let timers: number[] = [], raf = 0, seen = false, shut = false, lastMove = 0;
    const later = (f: () => void, ms: number) => { const id = window.setTimeout(() => { timers = timers.filter(x => x !== id); f(); }, ms); timers.push(id); };
    const look = (gx: number, gy: number) => {
      gaze.current = Math.round((gy + 1) / 2 * (H - 1)) * W + Math.round((gx + 1) / 2 * (W - 1));
      el.style.setProperty('--lx', gx.toFixed(2)); el.style.setProperty('--ly', gy.toFixed(2));
      if (!shut) setEye(gaze.current);
    };
    const move = (e: PointerEvent) => {
      if (!seen || e.pointerType === 'touch') return;
      lastMove = Date.now();
      cancelAnimationFrame(raf);
      raf = requestAnimationFrame(() => {
        const r = el.getBoundingClientRect(), dx = e.clientX - (r.left + r.width * .46), dy = e.clientY - (r.top + r.height * .4), k = Math.max(260, r.width * .75);
        look(Math.max(-1, Math.min(1, dx / k)), Math.max(-1, Math.min(1, dy / k)));
      });
    };
    const blink = () => {
      if (seen) { shut = true; setEye(HALF); later(() => setEye(SHUT), 45); later(() => setEye(HALF), 130); later(() => { shut = false; setEye(gaze.current); }, 180); }
      later(blink, 2600 + Math.random() * 3200);
    };
    // Nobody moves a pointer over a phone: there he looks around by himself.
    const wander = () => {
      if (seen && Date.now() - lastMove > 5000) { const at = [[0, 0], [-.5, .4], [0, 0], [.5, 0], [0, 0], [-1, 1]][Math.floor(Math.random() * 6)]; look(at[0], at[1]); }
      later(wander, 1800 + Math.random() * 2200);
    };
    const io = new IntersectionObserver(es => { seen = es[es.length - 1].isIntersecting; el.classList.toggle('on', seen); }, { threshold: .15 });
    io.observe(el);
    later(blink, 1800); later(wander, 3000);
    window.addEventListener('pointermove', move, { passive: true });
    return () => { io.disconnect(); timers.forEach(id => window.clearTimeout(id)); cancelAnimationFrame(raf); window.removeEventListener('pointermove', move); };
  }, []);

  const load = pose === 'card' ? 'eager' : 'lazy';
  const img = (k: 'tail' | 'arm' | 'body' | 'coin') => <img src={`/landing/lupo/${k}.webp`} alt="" loading={load} decoding="async" draggable={false} />;
  return (
    <div ref={box} className={`lupo lupo-${pose} ${className}`} aria-hidden="true">
      <div className="lupo-l lupo-tail" style={{ ...place('tail'), transformOrigin: PIVOT.tail }}>{img('tail')}</div>
      <div className="lupo-l" style={place(pose === 'card' ? 'body' : 'coin')}>{img(pose === 'card' ? 'body' : 'coin')}</div>
      <div className="lupo-head" style={{ transformOrigin: PIVOT.head }}>
        <div className="lupo-l" style={place('head')}><img src="/landing/lupo/head.webp" alt="" loading={load} decoding="async" draggable={false} ref={n => { if (n?.complete && n.naturalWidth) setHead(true); }} onLoad={() => setHead(true)} /></div>
        {head && <div className="lupo-l lupo-eyes" style={{ ...place('eyes'), backgroundPosition: `0 ${eye / (TILES - 1) * 100}%` }} />}
      </div>
      {pose === 'card' && <div className="lupo-l lupo-arm" style={{ ...place('arm'), transformOrigin: PIVOT.arm }}>{img('arm')}</div>}
    </div>
  );
}
