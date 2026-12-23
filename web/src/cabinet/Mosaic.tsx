import React from 'react';
import { tr } from '../appI18n';
import { CATS, catName, type Cat } from './data';
import { Icon, Money } from './ui';

interface Tile { key: string; sum: number }
interface Box { key: string; x: number; y: number; w: number; h: number }
/** Squarified treemap: every next row takes the shorter side of what is left. */
function layout(tiles: Tile[], W: number, H: number): Box[] {
  const total = tiles.reduce((s, p) => s + p.sum, 0) || 1;
  // a tiny slice would not hold its own name: nobody gets less than 7.5 %
  const raw = tiles.map(p => Math.max(.075, p.sum / total)), all = raw.reduce((a, b) => a + b, 0);
  let left = tiles.map((p, i) => ({ key: p.key, a: raw[i] / all * W * H })), x = 0, y = 0, w = W, h = H;
  const out: Box[] = [];
  const worst = (row: number[], side: number) => { const s = row.reduce((a, b) => a + b, 0); return Math.max(...row.map(a => Math.max(side * side * a / (s * s), s * s / (side * side * a)))); };
  while (left.length) {
    const side = Math.min(w, h);
    let i = 1;
    while (i < left.length && worst(left.slice(0, i + 1).map(r => r.a), side) <= worst(left.slice(0, i).map(r => r.a), side)) i++;
    const row = left.slice(0, i), thick = row.reduce((a, r) => a + r.a, 0) / side;
    let at = 0;
    for (const r of row) {
      const len = r.a / thick;
      out.push(w >= h ? { key: r.key, x, y: y + at, w: thick, h: len } : { key: r.key, x: x + at, y, w: len, h: thick });
      at += len;
    }
    if (w >= h) { x += thick; w -= thick; } else { y += thick; h -= thick; }
    left = left.slice(i);
  }
  return out;
}

const TONE: [string, string][] = [['#2c3424', '#fff'], ['#c9da4f', '#23291f'], ['#7f9a3a', '#161b0f'], ['#dfe6b4', '#23291f'], ['#5a6841', '#fff'], ['#e8e6d8', '#23291f'], ['#cfd4bb', '#23291f']];

/** Where the money went: tiles sized by the sums. The smallest ones fold into "The rest" when there are more than `max`. */
export default function Mosaic({ spend, max = 5, ratio, hidden = false, on, onPick }: { spend: { cat: Cat; sum: number }[]; max?: number; ratio: number; hidden?: boolean; on?: Cat | null; onPick: (cat: Cat | null) => void }) {
  const total = spend.reduce((s, x) => s + x.sum, 0);
  const top = spend.length > max ? spend.slice(0, max - 1) : spend, rest = total - top.reduce((s, x) => s + x.sum, 0);
  const tiles: (Tile & { cat: Cat | null })[] = [...top.map(x => ({ key: x.cat as string, cat: x.cat, sum: x.sum })), ...(rest > .005 ? [{ key: 'rest', cat: null, sum: rest }] : [])];
  const W = 100 * ratio, H = 100;
  return (
    <div className={`cb-mosaic${on ? ' picked' : ''}`} style={{ aspectRatio: ratio }}>
      {layout(tiles, W, H).map((b, i) => {
        const x = tiles[i], name = x.cat ? catName(x.cat) : tr('Решта', 'The rest'), sum = hidden ? '••••' : <Money v={Math.round(x.sum)} whole />;
        return (
          <button key={x.key} type="button" onClick={() => onPick(x.cat)} aria-pressed={on === undefined || !x.cat ? undefined : on === x.cat} aria-label={`${name}: ${hidden ? '••••' : Math.round(x.sum)}, ${Math.round(x.sum / total * 100)}%`}
            className={`${b.w < W * .4 || b.h < 26 ? 'tight' : ''}${b.h < 27 ? ' low' : ''}`} style={{ left: `${b.x / W * 100}%`, top: `${b.y}%`, width: `${b.w / W * 100}%`, height: `${b.h}%`, animationDelay: `${i * .05}s` }}>
            <span style={{ background: TONE[i % 7][0], color: TONE[i % 7][1] }}><Icon n={x.cat ? CATS[x.cat].icon : 'more'} size={20} /><small>{name}</small><b className="cb-num">{sum}</b></span>
          </button>
        );
      })}
    </div>
  );
}
