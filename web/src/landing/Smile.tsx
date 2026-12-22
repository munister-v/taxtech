import React, { useCallback, useEffect, useRef, useState } from 'react';
import Lupo from './Lupo';
import './smile.css';

// Pay with a smile: Lupo looks into the frame, a line of light reads his face, he laughs, the light comes on and the payment is through.
// It is Face ID that confirms it on the phone; the smile is Lupo's. Plays when it comes into view and on the button.

type T = (uk: string, en: string) => string;
type Step = 'wait' | 'look' | 'smile' | 'paid';
const still = () => window.matchMedia('(prefers-reduced-motion: reduce)').matches;

export default function Smile({ t }: { t: T }) {
  const box = useRef<HTMLElement | null>(null), timers = useRef<number[]>([]), busy = useRef(false);
  const [step, setStep] = useState<Step>(() => still() ? 'paid' : 'wait');
  const [said, setSaid] = useState(false);   // a screen reader hears the result of a press, not of the film that plays by itself

  const play = useCallback((pressed: boolean) => {
    if (busy.current) return;
    busy.current = true; setSaid(pressed);
    const at = (ms: number, f: () => void) => timers.current.push(window.setTimeout(f, ms));
    if (still()) { setStep('wait'); at(350, () => { setStep('paid'); busy.current = false; }); return; }
    setStep('look'); at(1150, () => setStep('smile')); at(1500, () => setStep('paid')); at(5200, () => { setStep('wait'); busy.current = false; });
  }, []);
  useEffect(() => {
    const el = box.current; if (!el || still()) return;
    let id = 0;
    const io = new IntersectionObserver(es => { window.clearTimeout(id); if (es[es.length - 1].isIntersecting) id = window.setTimeout(() => play(false), 700); }, { threshold: .55 });
    io.observe(el);
    return () => { io.disconnect(); window.clearTimeout(id); };
  }, [play]);
  useEffect(() => () => { timers.current.forEach(x => window.clearTimeout(x)); busy.current = false; }, []);

  const happy = step === 'smile' || step === 'paid';
  return (
    <section id="smile" ref={box} className={`ld-smile ${step}`}>
      <div className="ld-smile-stage" aria-hidden="true">
        <i className="ld-smile-glow" />
        <svg className="ld-smile-ring" viewBox="0 0 100 100"><circle cx="50" cy="50" r="47" pathLength="1" /></svg>
        <Lupo pose="bust" dusk grin={happy} lit={step === 'paid'} />
        <div className="ld-smile-frame"><svg viewBox="0 0 100 100"><path d="M3 25V17A14 14 0 0 1 17 3H25M75 3H83A14 14 0 0 1 97 17V25M97 75V83A14 14 0 0 1 83 97H75M25 97H17A14 14 0 0 1 3 83V75" /></svg><i /></div>
      </div>
      <div className="ld-smile-text">
        <h2>{t('Оплата усмішкою', 'Pay with a smile')}</h2>
        <div className="ld-smile-sum">
          <span><b>12,00</b> TAX<small>Giolitti</small></span>
          <span className="ld-smile-ok"><svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5" pathLength="1" /></svg></span>
        </div>
        <button type="button" className="ld-btn main" onClick={() => play(true)}>{t('Усміхнутися', 'Smile')}</button>
        <p>{t('Підтверджує Face ID. Скоро в застосунку.', 'Confirmed by Face ID. Coming to the app.')}</p>
        <span className="ld-smile-said" role="status">{said && step === 'paid' ? t('Сплачено', 'Paid') : ''}</span>
      </div>
    </section>
  );
}
