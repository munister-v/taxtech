import React, { useEffect, useRef, useState } from 'react';
import type { CardInfo } from '../core';
import { tr } from '../appI18n';
import Lupo from '../landing/Lupo';
import grip from '../landing/lupo/dusk/grip.webp';
import wide from './night/rome-wide.webp';
import square from './night/rome-square.webp';
import CardFace from './CardFace';
import { Icon } from './ui';

// The top of the home screen: night Rome from the landing, payments flying over the roofs, and Lupo behind the cards.
// Points are fractions of the picture (x, y ×100): from, top of the flight, to; then seconds in the air and the wait.
type Way = [number, number, number, number, number, number, number, number];
const WIDE: Way[] = [[40, 60, 54, 6, 70, 57, 1.9, .6], [71, 60, 60, 20, 47, 64, 2.1, 2.6], [57, 55, 78, 8, 98, 58, 2, 4.5], [36, 57, 42, 30, 50, 56, 1.4, 6]];
const SQUARE: Way[] = [[2, 57, 24, 17, 50, 51, 1.7, .6], [76, 55, 55, 25, 28, 60, 1.9, 2.5], [66, 52, 86, 20, 104, 50, 1.5, 4.2], [12, 64, 24, 36, 40, 53, 1.3, 5.6]];

export function NightCity({ phone = false }: { phone?: boolean }) {
  return (
    <span className={`nt-city${phone ? ' sq' : ''}`} aria-hidden="true">
      <img src={phone ? square : wide} alt="" decoding="async" draggable={false} />
      <svg viewBox="0 0 100 100" preserveAspectRatio="none">
        {(phone ? SQUARE : WIDE).map(([x0, y0, cx, cy, x1, y1, fly, wait], i) => (
          <path key={i} d={`M${x0} ${y0}Q${cx} ${cy} ${x1} ${y1}`} pathLength={1} vectorEffect="non-scaling-stroke" style={{ '--fly': `${fly}s`, '--wait': `${wait}s` } as React.CSSProperties} />
        ))}
      </svg>
    </span>
  );
}

/** Lupo behind the cards: he holds the first one, covers his eyes while the balance is hidden and is glad when money comes in. */
export function Deck({ cards, holder, balance, hidden, onOpen, onNew }: { cards: CardInfo[]; holder: string; balance: number; hidden: boolean; onOpen: () => void; onNew: () => void }) {
  const [joy, setJoy] = useState(false);
  const seen = useRef(balance);
  useEffect(() => {
    const came = balance > seen.current + .005 && seen.current > 0;
    seen.current = balance;
    if (!came || hidden) return;
    setJoy(true);
    const id = window.setTimeout(() => setJoy(false), 2400);
    return () => window.clearTimeout(id);
  }, [balance, hidden]);
  const [first, ...rest] = cards.slice(0, 3);
  return (
    <div className={`nt-deck${hidden ? ' hush' : ''}`}>
      {rest.map((c, i) => <span key={c.id} className="nt-back" style={{ '--i': i + 1 } as React.CSSProperties} aria-hidden="true"><CardFace card={c} mini digits={false} /></span>).reverse()}
      <Lupo pose="bust" dusk hide={hidden} glad={joy} className="nt-lupo" />
      {first
        ? <button type="button" className="nt-front" onClick={onOpen} aria-label={`${tr('Картка', 'Card')} •• ${(first.masked_number || '').slice(-4)}`}><CardFace card={first} holder={holder} /></button>
        : <button type="button" className="nt-front nt-new" onClick={onNew}><Icon n="plus" size={26} /><b>{tr('Випустіть картку', 'Issue a card')}</b></button>}
      <span className="nt-paws" aria-hidden="true"><img src={grip} alt="" draggable={false} /><img src={grip} alt="" draggable={false} /></span>
    </div>
  );
}

/** 113 666,00: the whole part speaks, the decimals stay small. */
export function BigSum({ v }: { v: number }) {
  const cents = Math.round(Math.abs(v) * 100);
  return <>{v < 0 ? '−' : ''}{Math.floor(cents / 100).toString().replace(/\B(?=(\d{3})+(?!\d))/g, '\u202f')}<i>,{String(cents % 100).padStart(2, '0')}</i></>;
}
