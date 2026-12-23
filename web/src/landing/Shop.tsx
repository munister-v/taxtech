import React, { useEffect, useRef, useState } from 'react';
import { canFly } from './flight/Flight';
import type { ShopApi } from './shop/scene';
import still from './shop/still.webp';
import './shop.css';

// A place of your own in Roma Live: type a name and it lights up over the door. The street is three.js (shop/scene.ts);
// without it a still of the same street stands there and there is nothing to type.

type T = (uk: string, en: string) => string;

export default function Shop({ t }: { t: T }) {
  const box = useRef<HTMLElement | null>(null), cv = useRef<HTMLCanvasElement | null>(null), api = useRef<ShopApi | null>(null);
  const [name, setName] = useState('Caffè Lupo'), [ready, setReady] = useState(false), [live, setLive] = useState(canFly);
  const [pops, setPops] = useState<{ id: number; n: number; x: number; y: number }[]>([]);
  const now = useRef(name); now.current = name;
  useEffect(() => {
    const el = box.current, c = cv.current; if (!el || !c || !live) return;
    let dead = false, seen = false, started = false, id = 0;
    const start = () => {
      started = true;
      import('./shop/scene').then(m => m.createShop(c, { touch: window.matchMedia('(pointer: coarse)').matches, calm: false })).then(x => {
        if (dead) { x.dispose(); return; }
        api.current = x; x.name(now.current); x.visible(seen); setReady(true);
        const sell = () => { id = window.setTimeout(() => { if (seen && !document.hidden) { const [px, py] = x.door(), k = Date.now(); x.sale(); setPops(p => [...p.slice(-3), { id: k, n: [40, 60, 70, 110, 120][k % 5], x: px, y: py }]); } sell(); }, 2600 + Math.random() * 2600); };
        sell();
      }).catch(() => { if (!dead) setLive(false); });
    };
    const near = new IntersectionObserver(es => { if (!started && es.some(e => e.isIntersecting)) { start(); near.disconnect(); } }, { rootMargin: '90% 0px' });
    const io = new IntersectionObserver(es => { seen = es[es.length - 1].isIntersecting; api.current?.visible(seen); });
    near.observe(el); io.observe(c);
    const ro = new ResizeObserver(() => api.current?.resize()); ro.observe(c);
    const move = (e: PointerEvent) => { if (e.pointerType !== 'mouse') return; const r = c.getBoundingClientRect(); api.current?.pointer((e.clientX - r.left) / r.width * 2 - 1, (e.clientY - r.top) / r.height * 2 - 1); };
    const lost = (e: Event) => { e.preventDefault(); setReady(false); setLive(false); };
    el.addEventListener('pointermove', move); c.addEventListener('webglcontextlost', lost);
    return () => { dead = true; window.clearTimeout(id); near.disconnect(); io.disconnect(); ro.disconnect(); el.removeEventListener('pointermove', move); c.removeEventListener('webglcontextlost', lost); api.current?.dispose(); api.current = null; };
  }, [live]);
  return (
    <section id="place" ref={box} className={`ld-shop${ready ? ' on' : ''}`}>
      <div className="ld-shop-view" aria-hidden="true">
        <img src={still} alt="" width="1600" height="939" loading="lazy" decoding="async" draggable={false} />
        {live && <canvas ref={cv} />}
        {pops.map(p => <b key={p.id} style={{ left: `${p.x * 100}%`, top: `${p.y * 100}%` }}>+{p.n} TAX</b>)}
      </div>
      <div className="ld-shop-text">
        <h2>{t('Ваше місце в Римі', 'Your own place in Rome')}</h2>
        {live && <label><span>{t('Назва', 'Name')}</span>
          <input type="text" value={name} maxLength={24} autoComplete="off" spellCheck={false} onChange={e => { setName(e.target.value); api.current?.name(e.target.value); }} />
        </label>}
        <a className="ld-btn main" href="/roma">{t('Вибрати будинок', 'Pick a building')}</a>
      </div>
    </section>
  );
}
