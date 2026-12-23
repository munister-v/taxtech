import React, { useEffect, useRef, useState } from 'react';
import { BOX, PIVOT } from './lupoBoxes';
import './lupo.css';
// Imported, not linked from public/: the file name carries a hash, so a new drawing never mixes with a cached old one.
import tail from './lupo/tail.webp';
import arm from './lupo/arm.webp';
import body from './lupo/body.webp';
import coin from './lupo/coin.webp';
import cover from './lupo/cover.webp';
import headPic from './lupo/head.webp';
// the same layers in evening light (scripts/lupo-dusk.py): the hero stands over Rome after sunset
import tailD from './lupo/dusk/tail.webp';
import armD from './lupo/dusk/arm.webp';
import bodyD from './lupo/dusk/body.webp';
import headD from './lupo/dusk/head.webp';
import eyesD from './lupo/dusk/eyes.webp';
import coinD from './lupo/dusk/coin.webp';
import coverD from './lupo/dusk/cover.webp';
import grinD from './lupo/dusk/grin.webp';
import grinPic from './lupo/grin.webp';
import laugh from './lupo/laugh.webp';
import { GEAR, type Gear } from './gearBoxes';

const ART = { tail, arm, body, coin, cover };
const DUSK: Partial<typeof ART> = { tail: tailD, arm: armD, body: bodyD, coin: coinD, cover: coverD };

// Lupo, the bank's wolf cub. He is a paper puppet of rendered layers (tail, body, head, eyes, paw), so he can sway,
// wave and look around on plain CSS transforms. He smiles when you reach for the main button or touch him, and he puts
// his paws over his eyes while a password is typed (hide). Every layer is placed by its box inside one square frame.

/** His wardrobe: the pictures come with the section that dresses him. */
export type Worn = { id: Gear; src: string };
const NECK: Gear[] = ['scarf', 'bow', 'medal'];

const W = 5, H = 3, HALF = 15, SHUT = 16, JOY = 17, TILES = 18, GRINS = 3;
const place = (k: keyof typeof BOX): React.CSSProperties => { const [l, t, w, h] = BOX[k]; return { left: `${l}%`, top: `${t}%`, width: `${w}%`, height: `${h}%` }; };

/** `grin`: he can laugh with his mouth open, the screen says when; `glad`: a smile, also from outside; `lit` turns the light on over the evening set. The pictures load only where they are asked for. */
export default function Lupo({ pose, hide = false, dusk = false, grin, lit = false, glad = false, wear = [], className = '' }: { pose: 'card' | 'coin' | 'bust'; hide?: boolean; dusk?: boolean; grin?: boolean; lit?: boolean; glad?: boolean; wear?: Worn[]; className?: string }) {
  const box = useRef<HTMLDivElement | null>(null);
  const [eye, setEye] = useState(7);   // the middle tile: looking at you
  const [joy, setJoy] = useState(false);
  const [head, setHead] = useState(false);   // no eyes hanging in the air before the head has loaded
  const gaze = useRef(7);
  const [mouth, setMouth] = useState(-1);   // -1 shut, then wider and wider
  useEffect(() => {
    if (grin === undefined) return;
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) { setMouth(grin ? GRINS - 1 : -1); return; }
    const id = window.setInterval(() => setMouth(m => { const to = grin ? GRINS - 1 : -1; if (m === to) { window.clearInterval(id); return m; } return m + (grin ? 1 : -1); }), 55);
    return () => window.clearInterval(id);
  }, [grin]);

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
    // A smile: over the main button, on a touch, and once when the payment lands in the hero.
    const smile = (ms: number) => { setJoy(true); later(() => setJoy(false), ms); };
    const over = (e: PointerEvent) => { if (seen && e.pointerType !== 'touch') setJoy(!!(e.target as Element).closest?.('.ld-go .ld-btn, .ld-btn.main, .cb-btn.main')); };
    const down = (e: PointerEvent) => {
      const r = el.getBoundingClientRect(), x = (e.clientX - r.left) / r.width, y = (e.clientY - r.top) / r.height;
      if (seen && x > .18 && x < .8 && y > .05 && y < .7) smile(1100);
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
    later(blink, 3600); later(wander, 4200);
    if (pose === 'card') later(() => smile(1300), 1900);
    window.addEventListener('pointermove', move, { passive: true });
    window.addEventListener('pointerover', over, { passive: true });
    window.addEventListener('pointerdown', down, { passive: true });
    return () => { io.disconnect(); timers.forEach(id => window.clearTimeout(id)); cancelAnimationFrame(raf); window.removeEventListener('pointermove', move); window.removeEventListener('pointerover', over); window.removeEventListener('pointerdown', down); };
  }, [pose]);

  const load = pose === 'card' ? 'eager' : 'lazy';
  const img = (k: keyof typeof ART) => <img src={(dusk && DUSK[k]) || ART[k]} alt="" loading={load} decoding="async" draggable={false} />;
  const light = (src: string) => dusk && grin !== undefined && <img className="lupo-lit" src={src} alt="" loading="lazy" decoding="async" draggable={false} />;
  const gear = (neck: boolean) => wear.filter(w => NECK.includes(w.id) === neck).map(w => { const [l, tp, wd, h] = GEAR[w.id]; return <img key={w.id} data-gear={w.id} className="lupo-gear" style={{ left: `${l}%`, top: `${tp}%`, width: `${wd}%`, height: `${h}%` }} src={w.src} alt="" draggable={false} />; });
  return (
    <div ref={box} className={`lupo lupo-${pose}${joy || grin || glad ? ' joy' : ''}${grin ? ' grin' : ''}${lit ? ' lit' : ''}${hide ? ' hide' : ''} ${className}`} aria-hidden="true">
      <div className="lupo-l lupo-tail" style={{ ...place('tail'), transformOrigin: PIVOT.tail }}>{img('tail')}{light(tail)}</div>
      <div className="lupo-l" style={place(pose === 'coin' ? 'coin' : 'body')}>{img(pose === 'coin' ? 'coin' : 'body')}{pose !== 'coin' && light(body)}</div>
      {gear(true)}
      <div className="lupo-head" style={{ transformOrigin: PIVOT.head }}>
        <div className="lupo-l" style={place('head')}><img src={dusk ? headD : headPic} alt="" loading={load} decoding="async" draggable={false} ref={n => { if (n?.complete && n.naturalWidth) setHead(true); }} onLoad={() => setHead(true)} /></div>
        {head && <div className="lupo-l lupo-eyes" style={{ ...place('eyes'), ...(dusk ? { backgroundImage: `url(${eyesD})` } : null), backgroundPosition: `0 ${((joy || grin || glad) && !hide ? JOY : eye) / (TILES - 1) * 100}%` }} />}
        {head && grin !== undefined && <div className="lupo-l lupo-grin" style={{ ...place('grin'), backgroundImage: `url(${dusk ? grinD : grinPic})`, backgroundPosition: `0 ${Math.max(0, mouth) / (GRINS - 1) * 100}%`, opacity: mouth < 0 ? 0 : 1 }} />}
        {dusk && grin !== undefined && <div className="lupo-l" style={place('laugh')}>{light(laugh)}</div>}
        {gear(false)}
      </div>
      {pose === 'card' && <div className="lupo-l lupo-arm" style={{ ...place('arm'), transformOrigin: PIVOT.arm }}>{img('arm')}</div>}
      {pose === 'bust' && <div className="lupo-l lupo-cover" style={place('cover')}>{img('cover')}</div>}
    </div>
  );
}
