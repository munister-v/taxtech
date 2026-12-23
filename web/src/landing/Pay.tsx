import React, { useEffect, useRef, useState } from 'react';
import markSvg from '../assets/mark.svg?raw';
import './pay.css';

// Take-home pay: a payslip comes out of the slot and counts as you move the salary.
// Rates of Ukraine for 2026, the same as in the app (ios/Kopiyka/App/TaxKit.swift): income tax 18%, military levy 5%, the employer's social contribution 22% up to 20 minimum wages.

type T = (uk: string, en: string) => string;
const TAX = .18, MIL = .05, ESV = .22, CAP = 20 * 8647;
const MIN = 9000, MAX = 150000, STEP = 1000;
const uah = (v: number) => Math.round(v).toString().replace(/\B(?=(\d{3})+$)/g, '\u00a0');

export default function Pay({ t, href }: { t: T; href: string }) {
  const box = useRef<HTMLElement | null>(null);
  const [gross, setGross] = useState(40000), [out, setOut] = useState(false);
  useEffect(() => {
    const el = box.current; if (!el) return;
    const io = new IntersectionObserver(es => { if (es.some(e => e.isIntersecting)) { setOut(true); io.disconnect(); } }, { threshold: .35 });
    io.observe(el); return () => io.disconnect();
  }, []);
  const tax = gross * TAX, mil = gross * MIL, net = gross - tax - mil, esv = Math.min(gross, CAP) * ESV;
  const rows: [string, string][] = [[t('Нараховано', 'Gross'), uah(gross)], [t('ПДФО 18%', 'Income tax 18%'), `−${uah(tax)}`], [t('Військовий збір 5%', 'Military levy 5%'), `−${uah(mil)}`]];
  return (
    <section id="salary" ref={box} className={`ld-pay${out ? ' out' : ''}`}>
      <div className="ld-pay-text">
        <h2>{t('Зарплата на руки', 'Take-home pay')}</h2>
        <label><span>{t('Зарплата до податків', 'Salary before tax')}</span><output>{uah(gross)} ₴</output>
          <input type="range" min={MIN} max={MAX} step={STEP} value={gross} aria-valuetext={`${uah(gross)} ₴`} onChange={e => setGross(Number(e.target.value))} style={{ ['--p' as string]: `${(gross - MIN) / (MAX - MIN) * 100}%` }} />
        </label>
        <a className="ld-btn" href={href} target="_blank" rel="noreferrer">{t('Податки в застосунку', 'Taxes in the app')}</a>
      </div>
      <div className="ld-pay-slot">
        <i className="mouth" aria-hidden="true" />
        <div className="ld-pay-clip"><div className="ld-pay-paper">
          <div className="top"><i aria-hidden="true" dangerouslySetInnerHTML={{ __html: markSvg }} /><span>TaxTech</span><small>{t('Україна, 2026', 'Ukraine, 2026')}</small></div>
          <dl>{rows.map(([k, v]) => <div key={k}><dt>{k}</dt><dd>{v}</dd></div>)}</dl>
          <div className="bar" aria-hidden="true">{Array.from({ length: 50 }, (_, i) => <i key={i} className={i < 38.5 ? 'net' : i < 47.5 ? 'tax' : 'mil'} />)}</div>
          <p><span>{t('На руки', 'You get')}</span><b aria-live="polite">{uah(net)}<small>₴</small></b></p>
          <dl className="firm"><div><dt>{t('ЄСВ платить роботодавець', 'Social contribution, paid by the employer')}</dt><dd>{uah(esv)}</dd></div><div><dt>{t('Роботодавцю коштує', 'Costs the employer')}</dt><dd>{uah(gross + esv)}</dd></div></dl>
        </div></div>
      </div>
    </section>
  );
}
