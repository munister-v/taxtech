import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import Lupo, { type Worn } from './Lupo';
import { type Gear } from './gearBoxes';
import scarf from './lupo/gear/scarf.webp';
import boater from './lupo/gear/boater.webp';
import phones from './lupo/gear/phones.webp';
import glasses from './lupo/gear/glasses.webp';
import bow from './lupo/gear/bow.webp';
import medal from './lupo/gear/medal.webp';
import chef from './lupo/gear/chef.webp';
import wreath from './lupo/gear/wreath.webp';
import './wear.css';

// Lupo's wardrobe: a thing taken from the shelf flies over and stays on him. One thing for one place: a new hat takes the old one off.

type T = (uk: string, en: string) => string;
type Slot = 'hat' | 'eyes' | 'neck';
const THINGS: { id: Gear; src: string; slot: Slot; uk: string; en: string; forUk: string; forEn: string }[] = [
  { id: 'scarf', src: scarf, slot: 'neck', uk: 'Шарф', en: 'Scarf', forUk: 'Перша оплата', forEn: 'First payment' },
  { id: 'boater', src: boater, slot: 'hat', uk: 'Канотьє', en: 'Boater', forUk: 'Оплата в Римі', forEn: 'A payment in Rome' },
  { id: 'phones', src: phones, slot: 'hat', uk: 'Навушники', en: 'Headphones', forUk: 'Регулярний платіж', forEn: 'Recurring payment' },
  { id: 'glasses', src: glasses, slot: 'eyes', uk: 'Окуляри', en: 'Sunglasses', forUk: '5 районів Рима', forEn: '5 districts of Rome' },
  { id: 'bow', src: bow, slot: 'neck', uk: 'Метелик', en: 'Bow tie', forUk: 'Відкритий депозит', forEn: 'An open deposit' },
  { id: 'medal', src: medal, slot: 'neck', uk: 'Медаль', en: 'Medal', forUk: 'Досягнута ціль', forEn: 'A goal reached' },
  { id: 'chef', src: chef, slot: 'hat', uk: 'Ковпак', en: "Chef's hat", forUk: 'Свій заклад у Римі', forEn: 'Your own place in Rome' },
  { id: 'wreath', src: wreath, slot: 'hat', uk: 'Лавр', en: 'Laurel', forUk: '12 районів Рима', forEn: '12 districts of Rome' },
];

export default function Wear({ t, onWear }: { t: T; onWear?: (w: Worn[]) => void }) {
  const box = useRef<HTMLElement | null>(null);
  const [on, setOn] = useState<Gear[]>([]), [joy, setJoy] = useState(false);
  const joyId = useRef(0), from = useRef<{ id: Gear; r: DOMRect } | null>(null), touched = useRef(false);

  const toggle = useCallback((id: Gear) => {
    const it = THINGS.find(x => x.id === id)!, pic = box.current?.querySelector(`[data-thing=${id}] img`);
    setOn(was => {
      if (was.includes(id)) return was.filter(x => x !== id);
      if (pic) from.current = { id, r: pic.getBoundingClientRect() };
      return [...was.filter(x => THINGS.find(y => y.id === x)!.slot !== it.slot), id];
    });
    setJoy(true); window.clearTimeout(joyId.current); joyId.current = window.setTimeout(() => setJoy(false), 1400);
  }, []);
  useEffect(() => () => window.clearTimeout(joyId.current), []);

  // the flight from the shelf: the picture already sits on him and is thrown back to where it came from
  useEffect(() => {
    const f = from.current; from.current = null;
    if (!f || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    const el = box.current?.querySelector<HTMLElement>(`[data-gear=${f.id}]`); if (!el) return;
    const r = el.getBoundingClientRect(), k = Math.min(f.r.width / r.width, f.r.height / r.height);
    const dx = f.r.left + f.r.width / 2 - r.left - r.width / 2, dy = f.r.top + f.r.height / 2 - r.top - r.height / 2;
    el.animate([
      { transform: `translate(${dx}px, ${dy}px) scale(${k})` },
      { transform: `translate(${dx * .12}px, ${dy * .12 - 46}px) scale(1.06)`, offset: .72, easing: 'cubic-bezier(.4,0,.9,.6)' },
      { transform: 'translate(0, 5px) scale(1.02,.97)', offset: .9 },
      { transform: 'none' },
    ], { duration: 560, easing: 'cubic-bezier(.2,.7,.3,1)' });
  }, [on]);

  // the first time he is seen he puts the glasses and the scarf on himself
  useEffect(() => {
    const el = box.current; if (!el) return;
    const ids: number[] = [];
    const io = new IntersectionObserver(es => {
      if (!es[es.length - 1].isIntersecting) return;
      io.disconnect();
      (['scarf', 'glasses'] as Gear[]).forEach((g, i) => ids.push(window.setTimeout(() => { if (!touched.current) toggle(g); }, 700 + i * 620)));
    }, { threshold: .45 });
    io.observe(el);
    return () => { io.disconnect(); ids.forEach(id => window.clearTimeout(id)); };
  }, [toggle]);

  const worn = useMemo<Worn[]>(() => on.map(id => ({ id, src: THINGS.find(x => x.id === id)!.src })), [on]);
  useEffect(() => onWear?.(worn), [worn, onWear]);
  return (
    <section className="ld-wear" id="wardrobe" ref={box}>
      <h2>{t('Гардероб Лупо', "Lupo's wardrobe")}</h2>
      <div className="ld-wear-lupo"><Lupo pose="bust" glad={joy} wear={worn} /></div>
      <ul>
        {THINGS.map(x => (
          <li key={x.id}>
            <button type="button" data-thing={x.id} aria-pressed={on.includes(x.id)} onClick={() => { touched.current = true; toggle(x.id); }}>
              <span><img src={x.src} alt="" loading="lazy" decoding="async" draggable={false} /></span>
              <b>{t(x.uk, x.en)}</b><small>{t(x.forUk, x.forEn)}</small>
            </button>
          </li>
        ))}
      </ul>
      <p>{t('Скоро в застосунку', 'Coming to the app')}</p>
    </section>
  );
}
