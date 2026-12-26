import './cabinet.css';
import React, { useEffect, useState } from 'react';
import { startAuthentication } from '@simplewebauthn/browser';
import markSvg from '../assets/mark.svg?raw';
import { usePreferences } from '../core';
import { tr } from '../appI18n';
import { Field, Icon, Money } from './ui';
import { readPayLink } from './Receive';
import { useLight } from './Shell';
import Lupo from '../landing/Lupo';
import CardFace from './CardFace';
import { NightCity } from './Night';
import { goIdentity, hasProof, linkIdentity, proofError, ProviderButtons, TITLE, ProviderMark, useProof, useProviders, type Proof } from './Identity';

async function post<X>(url: string, body: unknown): Promise<X> {
  const r = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  const j = await r.json().catch(() => ({}));
  if (!r.ok || !j.ok) throw Object.assign(new Error(j.error_local || j.error || j.message || tr('Помилка', 'Error')), { code: j.code, data: j.data });
  return j.data as X;
}

export default function Login({ onLogin, initialMode, onBack }: { onLogin: () => void; initialMode: 'login' | 'register'; onBack: () => void }) {
  const { t } = usePreferences();
  const [mode, setMode] = useState(initialMode);
  const [f, setF] = useState({ identity: '', full_name: '', phone: '', email: '', password: '' });
  const [show, setShow] = useState(false);
  const [busy, setBusy] = useState(() => hasProof('login'));
  const [err, setErr] = useState('');
  const provs = useProviders();
  // Google or Apple said yes, but this e-mail already has an account with a password: it is linked right after that password
  const [twin, setTwin] = useState<{ proof: Proof; email: string; canClaim: boolean } | null>(null);
  const [face, setFace] = useState(false);
  const [typing, setTyping] = useState(false);   // in the password: Lupo covers his eyes until it is shown
  useEffect(() => { window.PublicKeyCredential?.isUserVerifyingPlatformAuthenticatorAvailable().then(setFace).catch(() => {}); }, []);
  const set = (k: keyof typeof f) => (e: React.ChangeEvent<HTMLInputElement>) => setF({ ...f, [k]: e.target.value });
  const enter = (token?: string) => { if (!token) throw new Error(t('verification_error')); localStorage.setItem('army_bank_token', token); onLogin(); };
  const guard = async (fn: () => Promise<void>) => {
    setBusy(true); setErr('');
    try { await fn(); } catch (e) { const m = (e as Error).message; if (!/cancel|abort|not allowed/i.test(m)) setErr(m); } finally { setBusy(false); }
  };
  const submit = (e: React.FormEvent) => {
    e.preventDefault();
    guard(async () => {
      const { token } = await (mode === 'register'
        ? post<{ token: string }>('/api/auth/register', { full_name: f.full_name.trim(), phone: f.phone.trim(), email: f.email.trim(), password: f.password })
        : post<{ token: string }>('/api/auth/login', { identity: f.identity.trim(), password: f.password }));
      if (twin && token) {
        localStorage.setItem('army_bank_token', token);
        // the password was right: a failed link must not keep the person out, Settings can link later
        await linkIdentity(twin.proof).catch(() => {});
      }
      enter(token);
    });
  };
  const byProof = (proof: Proof, claim = false) => guard(async () => {
    try {
      enter((await post<{ token: string }>(`/api/auth/${proof.provider}`, { identity_token: proof.identity_token, nonce: proof.nonce, full_name: proof.full_name, can_link: true, claim })).token);
    } catch (e) {
      const x = e as Error & { code?: string; data?: { email: string; can_claim: boolean } };
      if (x.code !== 'link_existing' || !x.data) throw e;
      setTwin({ proof, email: x.data.email, canClaim: x.data.can_claim });
      setMode('login'); setF(v => ({ ...v, identity: x.data!.email }));
    }
  });
  useProof('login', p => { if (p.error) { setErr(proofError(p)); setBusy(false); } else byProof(p); });
  const byFace = () => guard(async () => {
    const optionsJSON = await post<Parameters<typeof startAuthentication>[0]['optionsJSON']>('/api/auth/passkey/login-options', {});
    enter((await post<{ token: string }>('/api/auth/passkey/login', await startAuthentication({ optionsJSON }))).token);
  });
  const reg = mode === 'register';
  const idp = !!provs && (provs.google || provs.apple);
  const onlyIdp = reg && !!provs && provs.policy !== 'off';   // a new account is opened only with Google or Apple
  const [payTo] = useState(() => { try { return readPayLink((sessionStorage.getItem('tt-after-login') || '').replace(/^#transfer\//, '')); } catch { return null; } });
  useLight();
  return (
    <div className="cb" style={{ overflowY: 'auto' }}>
      <header className="cb-top">
        <button type="button" className="cb-logo" onClick={onBack} aria-label={tr('На головну', 'To the main page')}>
          <i aria-hidden="true" style={{ display: 'contents' }} dangerouslySetInnerHTML={{ __html: markSvg }} /><span>TaxTech</span>
        </button>
      </header>
      <div className="cb-enter">
      <div className="cb-login">
        <h1>{reg ? tr('Відкрийте рахунок', 'Open an account') : tr('Вхід', 'Sign in')}</h1>
        <nav className="cb-subs" aria-label="TaxTech">
          {([['login', tr('Увійти', 'Sign in')], ['register', tr('Новий рахунок', 'New account')]] as const).map(([k, label]) => <button key={k} type="button" aria-current={k === mode ? 'page' : undefined} onClick={() => { setMode(k); setErr(''); setTwin(null); }}>{label}</button>)}
        </nav>
        {payTo && <p className="cb-login-pay"><Icon n="send" size={18} /><span>{tr('Переказ на', 'Payment to')} <b className="cb-num">{payTo.to}</b>{payTo.amount ? <> · <Money v={payTo.amount} unit="TAX" /></> : null}</span></p>}
        {twin && <div className="cb-login-pay"><ProviderMark p={twin.proof.provider} /><span><b>{twin.email}</b><br />{tr('На цю пошту вже відкрито рахунок. Введіть його пароль один раз, а далі входьте через', 'This e-mail already has an account. Enter its password once, and from then on sign in with')} {TITLE[twin.proof.provider]}.</span></div>}
        {!twin && idp && <div className="cb-form">
          {onlyIdp && <p className="cb-login-p">{tr('Підтвердьте, що це ви. Імʼя й пошту візьмемо звідти, пароль вигадувати не треба.', 'Confirm that it is you. Your name and e-mail come from there, and there is no password to make up.')}</p>}
          <ProviderButtons on={provs!} busy={busy} pick={p => { setBusy(true); setErr(''); goIdentity(p, 'login', reg ? '/#register' : '/#login'); }} />
          {onlyIdp ? err && <p className="cb-err" role="alert">{err}</p> : <p className="cb-or"><span>{tr('або з паролем', 'or with a password')}</span></p>}
        </div>}
        {!onlyIdp && <form className="cb-form" onSubmit={submit}>
          {reg ? <>
            <Field label={t('full_name_label')}><input className="cb-in" autoComplete="name" required value={f.full_name} onChange={set('full_name')} /></Field>
            <Field label={t('profile_phone')}><input className="cb-in" type="tel" autoComplete="tel" placeholder="+380" required value={f.phone} onChange={set('phone')} /></Field>
            <Field label={t('email_label')}><input className="cb-in" type="email" autoComplete="email" required value={f.email} onChange={set('email')} /></Field>
          </> : <Field label={t('phone_or_email')}><input className="cb-in" autoComplete="username" required value={f.identity} onChange={set('identity')} /></Field>}
          <div className="cb-f">
            <label htmlFor="cb-pass">{t('password_label')}</label>
            <div style={{ position: 'relative' }}>
              <input id="cb-pass" className="cb-in" style={{ paddingRight: 52 }} type={show ? 'text' : 'password'} autoComplete={reg ? 'new-password' : 'current-password'} required value={f.password} onChange={set('password')} onFocus={() => setTyping(true)} onBlur={() => setTyping(false)} />
              <button type="button" className="cb-ico" style={{ position: 'absolute', right: 0, top: 0 }} aria-pressed={show} aria-label={show ? tr('Сховати пароль', 'Hide the password') : tr('Показати пароль', 'Show the password')} onClick={() => setShow(s => !s)}><Icon n={show ? 'eyeOff' : 'eye'} /></button>
            </div>
          </div>
          {reg && f.password && <Strength pass={f.password} />}
          {err && <p className="cb-err" role="alert">{err}</p>}
          <button className="cb-btn main full" disabled={busy}>{busy ? t('wait_processing') : reg ? t('create_account') : twin ? tr('Увійти й прив’язати', 'Sign in and link') : t('sign_in')}</button>
          {twin?.canClaim && <button type="button" className="cb-btn full" disabled={busy} onClick={() => byProof(twin.proof, true)}>{tr('Не памʼятаю пароль, увійти через', 'I forgot the password, sign in with')} {TITLE[twin.proof.provider]}</button>}
          {twin?.canClaim && <p className="cb-note">{tr('Старий пароль перестане діяти, а на інших пристроях відбудеться вихід.', 'The old password will stop working and other devices will be signed out.')}</p>}
          {!reg && !twin && face && <button type="button" className="cb-btn full" disabled={busy} onClick={byFace}><Icon n="face" />{t('login_with_face_id')}</button>}
          {!reg && !twin && <button type="button" className="cb-link" style={{ justifySelf: 'center' }} onClick={() => setErr(provs?.google
            ? tr('Натисніть «Продовжити з Google» і виберіть ту саму пошту: рахунок повернеться без пароля.', 'Press “Continue with Google” and choose the same e-mail: you get the account back without the password.')
            : t('forgot_password_contact_support'))}>{t('forgot_password')}</button>}
        </form>}
      </div>
      <div className="cb-enter-pic" aria-hidden="true"><NightCity phone /><Lupo pose="bust" dusk hide={typing && !show} className="cb-enter-lupo" /></div>
      <EnterSide name={reg ? f.full_name : ''} hide={typing && !show} />
      </div>
    </div>
  );
}

const ROMA = ['roma_colosseum_night', 'roma_pantheon', 'roma_forum', 'roma_aqueduct'];

/** The right side on a computer: a card that shows the name as it is typed, over a slowly changing Rome. */
function EnterSide({ name, hide }: { name: string; hide: boolean }) {
  const [i, setI] = useState(0);
  useEffect(() => {
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    const id = window.setInterval(() => setI(n => (n + 1) % ROMA.length), 4200);
    return () => window.clearInterval(id);
  }, []);
  const d = new Date();
  const exp = `${String(d.getMonth() + 1).padStart(2, '0')}/${String((d.getFullYear() + 4) % 100).padStart(2, '0')}`;
  const shown = name.trim().toUpperCase().slice(0, 26) || 'TAXTECH';
  return (
    <div className="cb-enter-side" aria-hidden="true">
      <NightCity />
      <div className="cb-enter-duo">
      <Lupo pose="bust" dusk hide={hide} />
      <div className="cb-enter-card">
        {ROMA.map((design, n) => <span key={design} className={n === i ? 'on' : ''}><CardFace card={{ design, style: null, masked_number: '', expiry_display: exp, card_type: 'virtual', status: 'active' }} holder={shown} /></span>)}
      </div>
      </div>
      <ul className="cb-enter-facts">
        <li><b>0 TAX</b>{tr('комісії', 'fee')}</li>
        <li><b>{tr('до 14%', 'up to 14%')}</b>{tr('депозити', 'deposits')}</li>
        <li><b>Face ID</b>{tr('вхід', 'sign-in')}</li>
      </ul>
    </div>
  );
}

/** Four bars for the password being made up. */
function Strength({ pass }: { pass: string }) {
  const score = Math.min(4, [pass.length >= 8, /\d/.test(pass) && /\D/.test(pass), /[a-zа-яії]/.test(pass) && /[A-ZА-ЯІЇ]/.test(pass), /[^\w\s]/.test(pass) || pass.length >= 14].filter(Boolean).length);
  const word = [tr('Закороткий пароль', 'Password too short'), tr('Слабкий пароль', 'Weak password'), tr('Слабкий пароль', 'Weak password'), tr('Непоганий пароль', 'Fair password'), tr('Надійний пароль', 'Strong password')][score];
  return (
    <div className={`cb-strength s${score}`} role="status">
      <span className="cb-strength-bars" aria-hidden="true"><i /><i /><i /><i /></span>
      <small>{word}</small>
    </div>
  );
}
