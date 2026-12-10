import React from 'react';
import './spreads.css';

// The landing as a catalogue: two-page spreads, a paper page with the words and facts, a picture page next to it.
// Spread pages carry a running foot (mark · section · page), like a printed issue.

type T = (uk: string, en: string) => string;

function Foot({ name, n, light = false }: { name: string; n: number; light?: boolean }) {
  return (
    <div className={`sp-pf${light ? ' l' : ''}`} aria-hidden>
      <span className="a"><img src={light ? '/icons/mark-white.svg' : '/icons/mark-ink.svg'} alt="" width="12" height="14" />TaxTech</span>
      <span className="c">{name}</span>
      <span className="n">{String(n).padStart(2, '0')}</span>
    </div>
  );
}

/** The opening spread: a short letter on paper, the contents as pictures on a black page. */
export function SpreadLetter({ t }: { t: T }) {
  const parts: [string, string, string, string][] = [
    ['#account', t('Рахунок', 'Account'), '/landing/app-s-home.webp', '50% 0%'],
    ['#account', t('Картки', 'Cards'), '/landing/app-s-card-designs.webp', '50% 6%'],
    ['#pay', t('Оплата', 'Pay'), '/landing/pay-tap.webp', '50% 58%'],
    ['#qr', t('QR у Римі', 'QR in Rome'), '/landing/app-s-qr-paid.webp', '50% 10%'],
    ['#city', 'Roma Live', '/landing/roma-live-m.webp', '50% 40%'],
    ['#inside', t('Під капотом', 'Under the hood'), '/landing/cine-dome.webp', '50% 46%'],
  ];
  return (
    <section className="sp sp-hello" id="letter" aria-labelledby="sp-letter-h">
      <div className="sp-pg sp-txt">
        <div className="sp-in">
          <p className="sp-k bl-rv">TaxTech · Roma</p>
          <h2 className="sp-h bl-rv" id="sp-letter-h">{t('Банк, який видно наскрізь.', 'A bank you can see through.')}</h2>
          <p className="sp-body bl-rv">{t('TaxTech — навчальний банк із відкритою будовою. Рахунок, картка, перекази, антифрод, облік і квитанції працюють як у справжньому банку, лише гроші тут — токен TAX.', 'TaxTech is a training bank with an open build. The account, the card, transfers, fraud checks, the ledger and the receipts work as in a real bank; only the money is the TAX token.')}</p>
          <p className="sp-body bl-rv">{t('Далі — частина за частиною.', 'Here it is, part by part.')}</p>
          <p className="sp-sign bl-rv"><img src="/landing/taxtech-general.webp" alt="" width="44" height="44" loading="lazy" decoding="async" /><span><b>{t('В’ячеслав Муністер', 'Viacheslav Munister')}</b>{t('Архітектор продукту', 'Product architect')}</span></p>
        </div>
        <Foot name="TaxTech" n={2} />
      </div>
      <div className="sp-pg sp-dark">
        <div className="sp-in">
          <p className="sp-k bl-rv">{t('Усередині', 'Inside')}</p>
          <ul className="sp-tiles bl-rv">
            {parts.map(([href, name, src, pos], i) => (
              <li key={name}><a href={href}>
                <img src={src} alt="" loading="lazy" decoding="async" style={{ objectPosition: pos }} />
                <span><small>{String(i + 1).padStart(2, '0')}</small>{name}</span>
              </a></li>
            ))}
          </ul>
        </div>
        <Foot name={t('Усередині', 'Inside')} n={3} light />
      </div>
    </section>
  );
}

/** Account and cards: the facts, and the app itself in two iPhones. */
export function SpreadAccount({ t, onOpen }: { t: T; onOpen: () => void }) {
  return (
    <section className="sp" id="account" aria-labelledby="sp-acc-h">
      <div className="sp-pg sp-txt">
        <div className="sp-in">
          <p className="sp-k bl-rv"><span>01</span>{t('Рахунок', 'Account')}</p>
          <h2 className="sp-h bl-rv" id="sp-acc-h">{t('Рахунок за хвилину.', 'An account in a minute.')}</h2>
          <p className="sp-body bl-rv">{t('Телефон або пошта й пароль, і рахунок відкривається разом із першою карткою. Далі замість пароля — Face ID або Apple. Картки віртуальні: суцільний колір чи фото Рима. Перекази, депозити й кредит живуть на тому самому рахунку, а кожна квитанція — PDF, який можна перевірити.', 'A phone number or an email and a password, and the account opens with its first card. After that, Face ID or Apple instead of the password. Cards are virtual: a solid colour or a photograph of Rome. Transfers, deposits and credit live in the same account, and every receipt is a PDF anyone can check.')}</p>
          <div className="sp-go bl-rv">
            <button type="button" className="bl-pill" onClick={onOpen}>{t('Відкрити рахунок', 'Open an account')}</button>
            <a href="https://apps.apple.com/ua/app/tax-tech-digital-finance-lab/id6830268604" target="_blank" rel="noreferrer"><img src="/app-store-black.svg" alt="App Store" width="132" height="44" loading="lazy" decoding="async" /></a>
          </div>
        </div>
        <Foot name={t('Рахунок', 'Account')} n={4} />
      </div>
      <div className="sp-pg sp-dark sp-phones" aria-hidden>
        <div className="sp-ph bl-rv">
          <img src="/landing/ph-home.webp" alt="" width="780" height="1611" loading="lazy" decoding="async" />
          <img src="/landing/ph-card-designs.webp" alt="" width="780" height="1611" loading="lazy" decoding="async" />
        </div>
        <Foot name={t('Застосунок для iPhone', 'The iPhone app')} n={5} light />
      </div>
    </section>
  );
}

/** Payments: the one payment path, and the tap. */
export function SpreadPay({ t }: { t: T }) {
  return (
    <section className="sp sp-flip" id="pay" aria-labelledby="sp-pay-h">
      <div className="sp-pg sp-txt">
        <div className="sp-in">
          <p className="sp-k bl-rv"><span>02</span>{t('Оплата', 'Pay')}</p>
          <h2 className="sp-h bl-rv" id="sp-pay-h">{t('Дотик. Оплачено.', 'Tap. Paid.')}</h2>
          <p className="sp-body bl-rv">{t('Кожен платіж іде одним шляхом з одинадцятьма перевірками. Двадцять вісім правил антифроду оцінюють його, перш ніж гроші рушать, платежі від 1 000 TAX просять код 3-D Secure, а другий дотик ніколи не списує двічі. Повернення приходить через банк, один раз.', 'Every payment takes one path with eleven checkpoints. Twenty-eight fraud rules score it before any money moves, payments from 1,000 TAX ask for a 3-D Secure code, and a second tap never charges twice. A refund comes back through the bank, once.')}</p>
        </div>
        <Foot name={t('Оплата', 'Pay')} n={7} />
      </div>
      <div className="sp-pg sp-photo" aria-hidden>
        <img src="/landing/pay-tap.webp" alt="" width="1600" height="2400" loading="lazy" decoding="async" style={{ objectPosition: '50% 58%' }} />
        <Foot name={t('Оплата', 'Pay')} n={6} light />
      </div>
    </section>
  );
}

/** Roma Live: the city model and a still of it at night. */
export function SpreadCity({ t }: { t: T }) {
  return (
    <section className="sp" id="city" aria-labelledby="sp-city-h">
      <div className="sp-pg sp-txt">
        <div className="sp-in">
          <p className="sp-k bl-rv"><span>04</span>Roma Live</p>
          <h2 className="sp-h bl-rv" id="sp-city-h">{t('Рим платить цілий день.', 'Rome pays all day.')}</h2>
          <p className="sp-body bl-rv">{t('Модель центру Рима, вісімнадцять тисяч будинків, де кожне кафе й крамниця приймають TAX. Платежі йдуть цілодобово, погода справжня, римська, а порожній будинок може стати вашим місцем.', 'A model of central Rome, eighteen thousand buildings, where every café and shop takes TAX. Payments run around the clock, the weather is Rome’s own, and an empty building can become your place.')}</p>
          <div className="sp-go bl-rv"><a className="bl-pill" href="/roma">{t('Відкрити Roma Live', 'Open Roma Live')}</a></div>
        </div>
        <Foot name="Roma Live" n={10} />
      </div>
      <div className="sp-pg sp-photo" aria-hidden>
        <picture>
          <source media="(max-width: 820px)" srcSet="/landing/roma-live-m.webp" />
          <img src="/landing/roma-live.webp" alt="" width="2400" height="1380" loading="lazy" decoding="async" />
        </picture>
        <Foot name="Roma Live" n={11} light />
      </div>
    </section>
  );
}

