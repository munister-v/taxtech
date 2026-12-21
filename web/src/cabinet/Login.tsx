import './cabinet.css';
import React, { useEffect, useState } from 'react';
import { startAuthentication } from '@simplewebauthn/browser';
import markSvg from '../assets/mark.svg?raw';
import { usePreferences } from '../core';
import { tr } from '../appI18n';
import { Field, Icon, Money } from './ui';
import { readPayLink } from './Receive';
import { useLight } from './Shell';

async function post<X>(url: string, body: unknown): Promise<X> {
  const r = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
  const j = await r.json().catch(() => ({}));
  if (!r.ok || !j.ok) throw new Error(j.error_local || j.error || j.message || tr('Помилка', 'Error'));
  return j.data as X;
}

export default function Login({ onLogin, initialMode, onBack }: { onLogin: () => void; initialMode: 'login' | 'register'; onBack: () => void }) {
  const { t } = usePreferences();
  const [mode, setMode] = useState(initialMode);
  const [f, setF] = useState({ identity: '', full_name: '', phone: '', email: '', password: '' });
  const [show, setShow] = useState(false);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const [face, setFace] = useState(false);
  useEffect(() => { window.PublicKeyCredential?.isUserVerifyingPlatformAuthenticatorAvailable().then(setFace).catch(() => {}); }, []);
  const set = (k: keyof typeof f) => (e: React.ChangeEvent<HTMLInputElement>) => setF({ ...f, [k]: e.target.value });
  const enter = (token?: string) => { if (!token) throw new Error(t('verification_error')); localStorage.setItem('army_bank_token', token); onLogin(); };
  const guard = async (fn: () => Promise<void>) => {
    setBusy(true); setErr('');
    try { await fn(); } catch (e) { const m = (e as Error).message; if (!/cancel|abort|not allowed/i.test(m)) setErr(m); } finally { setBusy(false); }
  };
  const submit = (e: React.FormEvent) => {
    e.preventDefault();
    guard(async () => enter((await (mode === 'register'
      ? post<{ token: string }>('/api/auth/register', { full_name: f.full_name.trim(), phone: f.phone.trim(), email: f.email.trim(), password: f.password })
      : post<{ token: string }>('/api/auth/login', { identity: f.identity.trim(), password: f.password }))).token));
  };
  const byFace = () => guard(async () => {
    const optionsJSON = await post<Parameters<typeof startAuthentication>[0]['optionsJSON']>('/api/auth/passkey/login-options', {});
    enter((await post<{ token: string }>('/api/auth/passkey/login', await startAuthentication({ optionsJSON }))).token);
  });
  const reg = mode === 'register';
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
          {([['login', tr('Увійти', 'Sign in')], ['register', tr('Новий рахунок', 'New account')]] as const).map(([k, label]) => <button key={k} type="button" aria-current={k === mode ? 'page' : undefined} onClick={() => { setMode(k); setErr(''); }}>{label}</button>)}
        </nav>
        {payTo && <p className="cb-login-pay"><Icon n="send" size={18} /><span>{tr('Переказ на', 'Payment to')} <b className="cb-num">{payTo.to}</b>{payTo.amount ? <> · <Money v={payTo.amount} unit="TAX" /></> : null}</span></p>}
        <form className="cb-form" onSubmit={submit}>
          {reg ? <>
            <Field label={t('full_name_label')}><input className="cb-in" autoComplete="name" required value={f.full_name} onChange={set('full_name')} /></Field>
            <Field label={t('profile_phone')}><input className="cb-in" type="tel" autoComplete="tel" placeholder="+380" required value={f.phone} onChange={set('phone')} /></Field>
            <Field label={t('email_label')}><input className="cb-in" type="email" autoComplete="email" required value={f.email} onChange={set('email')} /></Field>
          </> : <Field label={t('phone_or_email')}><input className="cb-in" autoComplete="username" required value={f.identity} onChange={set('identity')} /></Field>}
          <div className="cb-f">
            <label htmlFor="cb-pass">{t('password_label')}</label>
            <div style={{ position: 'relative' }}>
              <input id="cb-pass" className="cb-in" style={{ paddingRight: 52 }} type={show ? 'text' : 'password'} autoComplete={reg ? 'new-password' : 'current-password'} required value={f.password} onChange={set('password')} />
              <button type="button" className="cb-ico" style={{ position: 'absolute', right: 0, top: 0 }} aria-pressed={show} aria-label={show ? tr('Сховати пароль', 'Hide the password') : tr('Показати пароль', 'Show the password')} onClick={() => setShow(s => !s)}><Icon n={show ? 'eyeOff' : 'eye'} /></button>
            </div>
          </div>
          {err && <p className="cb-err" role="alert">{err}</p>}
          <button className="cb-btn main full" disabled={busy}>{busy ? t('wait_processing') : reg ? t('create_account') : t('sign_in')}</button>
          {!reg && face && <button type="button" className="cb-btn full" disabled={busy} onClick={byFace}><Icon n="face" />{t('login_with_face_id')}</button>}
          {!reg && <button type="button" className="cb-link" style={{ justifySelf: 'center' }} onClick={() => setErr(t('forgot_password_contact_support'))}>{t('forgot_password')}</button>}
        </form>
      </div>
      <div className="cb-enter-pic" aria-hidden="true" />
      </div>
    </div>
  );
}
