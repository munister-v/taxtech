import React from 'react';
import type { LandingLang } from '../landingLang';
import './soon.css';

// What is coming to the iPhone app: five of its screens at full height, each under its own name.
// The pictures are the app itself (public/landing/soon/<screen>-<language>.webp).

type T = (uk: string, en: string) => string;
const SCREENS: { id: string; uk: string; en: string }[] = [
  { id: 'roma', uk: 'Рим', en: 'Rome' },
  { id: 'month', uk: 'Мій місяць', en: 'My month' },
  { id: 'lens', uk: 'Ціна в камері', en: 'Prices on camera' },
  { id: 'split', uk: 'Чек на всіх', en: 'Split a bill' },
  { id: 'pass', uk: 'Паспорт районів', en: 'District passport' },
];

export default function Soon({ t, lang }: { t: T; lang: LandingLang }) {
  return (
    <section id="soon" className="ld-soon">
      <h2>{t('Скоро на iPhone', 'Coming to iPhone')}</h2>
      <ul tabIndex={0} aria-label={t('Скоро на iPhone', 'Coming to iPhone')}>
        {SCREENS.map(s => (
          <li key={s.id}>
            <h3>{t(s.uk, s.en)}</h3>
            <div className="ld-ph"><img src={`/landing/soon/${s.id}-${lang}.webp`} alt="" width="585" height="1266" loading="lazy" decoding="async" /></div>
          </li>
        ))}
      </ul>
    </section>
  );
}
