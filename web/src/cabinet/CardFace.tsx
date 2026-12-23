import React from 'react';
import markSvg from '../assets/mark.svg?raw';
import { CARD_ROSETTE, CARD_VARIANTS, DESIGN_TO_VARIANT, type CardInfo } from '../core';
import { tr } from '../appI18n';

// A card looks the same here as in the iPhone app (ios/Kopiyka/Views/CardLook.swift): the look put together there
// (material, colour, pattern, emblem, name) comes with the card; older cards without one get it from their design.
// The photographs of Rome are the website's own and stay photographs.

export interface CardLook { material: 'solid' | 'gradient' | 'metal' | 'glass'; color: string; pattern: string; emblem: string; name: string }
type RGB = [number, number, number];
/** Base colour, its partner for the gradients, dark text on it or not. The same figures as in the app. */
export const COLORS: Record<string, { base: RGB; partner: RGB; light?: boolean; title: [string, string] }> = {
  olive: { base: [44, 52, 36], partner: [61, 74, 48], title: ['Оливковий', 'Olive'] },
  lime: { base: [201, 218, 79], partner: [217, 230, 120], light: true, title: ['Лаймовий', 'Lime'] },
  graphite: { base: [48, 51, 56], partner: [69, 71, 82], title: ['Графіт', 'Graphite'] },
  black: { base: [10, 10, 10], partner: [28, 26, 31], title: ['Чорний', 'Black'] },
  white: { base: [242, 242, 237], partner: [204, 214, 230], light: true, title: ['Білий', 'White'] },
  gold: { base: [204, 163, 89], partner: [140, 97, 41], light: true, title: ['Золотий', 'Gold'] },
  navy: { base: [26, 41, 82], partner: [56, 97, 173], title: ['Синій', 'Navy'] },
  emerald: { base: [10, 94, 74], partner: [26, 158, 133], title: ['Смарагд', 'Emerald'] },
  burgundy: { base: [107, 26, 43], partner: [191, 56, 77], title: ['Бордо', 'Burgundy'] },
  violet: { base: [82, 51, 133], partner: [179, 92, 179], title: ['Фіалковий', 'Violet'] },
  sky: { base: [128, 186, 232], partner: [158, 140, 235], light: true, title: ['Небесний', 'Sky'] },
  sand: { base: [217, 199, 166], partner: [235, 158, 122], light: true, title: ['Пісок', 'Sand'] },
};
const solid = (color: string, pattern = 'none'): CardLook => ({ material: 'solid', color, pattern, emblem: 'none', name: '' });
const LEGACY: Record<string, CardLook> = {
  gold: solid('olive', 'mark'), dark: solid('black'), slate: solid('graphite'), navy: solid('navy'), forest: solid('white'), camo: solid('white'), rose: solid('burgundy'),
  florence: solid('graphite'), tuscany_hills: solid('black'), venice: solid('graphite'), tuscany_villa: solid('white'),
};
type Dressed = Pick<CardInfo, 'design' | 'style'>;
export const lookOf = (c: Dressed): CardLook => (c.style && COLORS[c.style.color] ? c.style : LEGACY[String(c.design || 'gold').toLowerCase()] ?? LEGACY.dark);
/** The photograph on the card, when it has one. */
export const photoOf = (c: Dressed): { image: string; light: boolean } | null => {
  if (c.style && COLORS[c.style.color]) return null;
  const v = CARD_VARIANTS[DESIGN_TO_VARIANT[String(c.design || '').toLowerCase()]];
  return v?.image ? { image: v.image, light: v.text !== '#ffffff' } : null;
};

const css = (c: RGB, a = 1) => `rgba(${c.map(Math.round).join(',')},${a})`;
const mix = (a: RGB, b: RGB, k: number): RGB => [0, 1, 2].map(i => a[i] + (b[i] - a[i]) * k) as RGB;
function fill(l: CardLook): string {
  const { base, partner } = COLORS[l.color];
  if (l.material === 'gradient') return `radial-gradient(90% 120% at 100% 100%, ${css(partner, .7)}, ${css(partner, 0)}), linear-gradient(to bottom left, ${css(partner)}, ${css(base)})`;
  if (l.material === 'glass') return `linear-gradient(135deg, ${css(base, .98)}, ${css(mix(base, partner, .75))})`;
  if (l.material === 'metal') {
    const hi = css(mix([255, 255, 255], base, l.color === 'black' ? .8 : .58)), lo = css(mix(base, [0, 0, 0], .4)), p = css(partner), b = css(base);
    return `repeating-linear-gradient(0deg, rgba(255,255,255,.05) 0 1px, rgba(255,255,255,0) 1px 3px), conic-gradient(from 90deg at 30% 145%, ${b}, ${p} 9%, ${hi} 19%, ${p} 30%, ${lo} 46%, ${p} 58%, ${hi} 69%, ${p} 82%, ${b})`;
  }
  return css(base);
}
/** The back is always dark enough for white figures: the card's colour with the light turned down. */
export const backOf = (c: Dressed): { bg: string; image?: string } => {
  const p = photoOf(c), k = COLORS[lookOf(c).color];
  return p ? { bg: '#1a120c', image: p.image } : { bg: css(k.light ? mix(k.base, [16, 20, 10], .74) : mix(k.partner, [16, 20, 10], .25)) };
};

const Mark = ({ className }: { className: string }) => <i className={className} dangerouslySetInnerHTML={{ __html: markSvg }} />;
const wave = (k: number) => Array.from({ length: 41 }, (_, i) => `${i ? 'L' : 'M'}${(i * 3.965).toFixed(1)} ${(100 * (.25 + k * .055) + Math.sin(i / 40 * Math.PI * 2.4 + k * .35) * 8).toFixed(1)}`).join('');
const WAVES = Array.from({ length: 14 }, (_, k) => wave(k)).join('');
function Pattern({ kind }: { kind: string }) {
  if (kind === 'mark') return <Mark className="tc-big" />;
  if (kind === 'lines') return <i className="tc-lines" />;
  if (kind === 'waves') return <svg className="tc-art" viewBox="0 0 158.6 100" preserveAspectRatio="none"><path d={WAVES} opacity=".12" strokeWidth=".5" /></svg>;
  if (kind === 'guilloche') return <svg className="tc-art" viewBox="0 0 158.6 100"><g strokeWidth=".18" opacity=".2"><path d={CARD_ROSETTE} transform="translate(56 -8) scale(1.36)" /><path d={CARD_ROSETTE} transform="translate(-15 -16) scale(.68)" /></g></svg>;
  if (kind === 'microprint') return <svg className="tc-art tc-micro" viewBox="0 0 158.6 100">{Array.from({ length: 33 }, (_, i) => <text key={i} x={i % 2 ? -8 : 0} y={3 + i * 3.1} opacity=".09">{'TAXTECH · VIRTUAL · '.repeat(8)}</text>)}</svg>;
  return null;
}

type Shown = Dressed & Pick<CardInfo, 'masked_number' | 'expiry_display' | 'card_type' | 'status'>;
const ink = (c: Dressed) => { const p = photoOf(c), l = lookOf(c); return p ? p.light : !!COLORS[l.color].light && l.material !== 'glass'; };

/** The front of a card. `mini`: only the plastic and the last digits. */
export default function CardFace({ card, holder, mini = false, digits = true, className = '' }: { card: Shown; holder?: string; mini?: boolean; digits?: boolean; className?: string }) {
  const photo = photoOf(card), look = lookOf(card), light = ink(card), last4 = (card.masked_number || '').slice(-4);
  const rich = !photo && look.material !== 'solid', frozen = card.status === 'blocked';
  return (
    <span className={`tc${mini ? ' mini' : ''}${light ? ' light' : ''}${photo ? ' photo' : ''}${rich ? ' rich' : ''} ${className}`} style={{ background: photo ? '#1a120c' : fill(look) }}>
      {photo ? <img className="tc-photo" src={photo.image} alt="" decoding="async" /> : <Pattern kind={look.pattern} />}
      <i className="tc-edge" />
      {mini ? <><i className="tc-chip" />{digits && <em className="cb-num">{last4}</em>}</> : (
        <span className="tc-in">
          <span className="tc-top">
            <span><b>{!photo && look.name ? look.name : 'TaxTech'}</b>{!photo && look.name && <small>TAXTECH</small>}</span>
            {!photo && look.emblem !== 'none' && <Mark className={`tc-emblem ${look.emblem}`} />}
          </span>
          <span className="tc-mid"><i className="tc-chip" /><svg viewBox="0 0 22 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round"><path d="M5.900 9.100a4.300 4.300 0 010 5.800M9.400 5.900a9.100 9.100 0 010 12.200M13 2.700a13.900 13.900 0 010 18.600" /></svg></span>
          <span className="tc-num cb-num">•••• •••• •••• {last4 || '••••'}</span>
          <span className="tc-end">
            {holder && <span>{holder}</span>}<span className="cb-num">{card.expiry_display}</span>
            {card.card_type !== 'physical' && <small>{tr('ВІРТУАЛЬНА', 'VIRTUAL')}</small>}
            {(photo || look.pattern !== 'mark') && <Mark className="tc-net" />}
          </span>
        </span>
      )}
      {frozen && <span className="tc-ice">{!mini && <><svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round"><path d="M12 3v18M4.200 7.500l15.600 9M19.800 7.500l-15.600 9" /></svg>{tr('Заморожена', 'Frozen')}</>}</span>}
    </span>
  );
}
