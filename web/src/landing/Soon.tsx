import React from 'react';
import type { LandingLang } from '../landingLang';
import './soon.css';

// What is coming to the iPhone app: ten of its screens at full height, each under its own name. On a wide screen the row
// is pinned and passes by as you scroll, elsewhere it is a strip to swipe.
// The pictures are the app itself (public/landing/soon/<screen>-<language>.webp).

type T = (uk: string, en: string) => string;
const SCREENS: { id: string; uk: string; en: string }[] = [
  { id: 'roma', uk: 'Рим', en: 'Rome' },
  { id: 'balance', uk: 'Лінія балансу', en: 'Balance over time' },
  { id: 'month', uk: 'Мій місяць', en: 'My month' },
  { id: 'dark', uk: 'Темний вигляд', en: 'Dark look' },
  { id: 'spend', uk: 'Витрати', en: 'Spending' },
  { id: 'goal', uk: 'Цілі', en: 'Goals' },
  { id: 'lens', uk: 'Ціна в камері', en: 'Prices on camera' },
  { id: 'year', uk: 'Мій рік', en: 'My year' },
  { id: 'split', uk: 'Чек на всіх', en: 'Split a bill' },
  { id: 'pass', uk: 'Паспорт районів', en: 'District passport' },
];

export default function Soon({ t, lang }: { t: T; lang: LandingLang }) {
  return (
    <section id="soon" className="ld-soon"><div className="ld-soon-in">
      <h2>{t('Скоро на iPhone', 'Coming to iPhone')}</h2>
      <ul tabIndex={0} aria-label={t('Скоро на iPhone', 'Coming to iPhone')}>
        {SCREENS.map(s => (
          <li key={s.id}>
            <h3>{t(s.uk, s.en)}</h3>
            <div className="ld-ph"><img src={`/landing/soon/${s.id}-${lang}.webp`} alt="" width="585" height="1266" loading="lazy" decoding="async" /></div>
          </li>
        ))}
      </ul>
    </div></section>
  );
}
