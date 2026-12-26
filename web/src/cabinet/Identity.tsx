import React, { useEffect, useRef, useState } from 'react';
import markSvg from '../assets/mark.svg?raw';
import { apiRequest, useApp } from '../core';
import { tr, trLang } from '../appI18n';
import { Icon, Row, Section } from './ui';
import { useLight } from './Shell';
import { NightCity } from './Night';
import Lupo from '../landing/Lupo';

// Google and Apple. The browser goes to /auth/go, from there to the provider and back; the signed token waits in
// sessionStorage and the server checks it (see server/backend/routes/identity_pages.py).

export type Provider = 'google' | 'apple';
export type Purpose = 'login' | 'gate' | 'settings';
export const TITLE: Record<Provider, string> = { google: 'Google', apple: 'Apple' };
export interface Proof { provider: Provider; purpose: Purpose; identity_token: string; nonce: string; full_name: string; error: string; at: number }
export interface Providers { google: boolean; apple: boolean; policy: 'off' | 'register' | 'all' }
export interface IdentityStatus { linked: { provider: Provider; email: string }[]; has_password: boolean; link_required: boolean }

const KEY = 'tt-identity';

export function goIdentity(provider: Provider, purpose: Purpose, back: string) {
  location.assign(`/auth/go?${new URLSearchParams({ provider, purpose, back, lang: trLang() })}`);
}

/** What came back for this screen, once. A result older than ten minutes is of no use to anyone. */
export function useProof(purpose: Purpose, use: (p: Proof) => void) {
  const done = useRef(false);
  useEffect(() => {
    if (done.current) return;
    done.current = true;
    let p: Proof | null = null;
    try { p = JSON.parse(sessionStorage.getItem(KEY) || 'null'); } catch { /* storage can be blocked */ }
    if (!p || p.purpose !== purpose) return;
    sessionStorage.removeItem(KEY);
    if (Date.now() - p.at < 600_000) use(p);
  }, []);
}
export const hasProof = (purpose: Purpose) => { try { return JSON.parse(sessionStorage.getItem(KEY) || 'null')?.purpose === purpose; } catch { return false; } };

/** null while loading. A server without the keys answers with empty client ids: then there are no buttons. */
export function useProviders(): Providers | null {
  const [p, setP] = useState<Providers | null>(null);
  useEffect(() => {
    fetch('/api/auth/providers').then(r => r.json())
      .then(j => setP({ google: !!j.data.google.web, apple: !!j.data.apple.web, policy: j.data.policy }))
      .catch(() => setP({ google: false, apple: false, policy: 'off' }));
  }, []);
  return p;
}

export const linkIdentity = (p: Proof) => apiRequest<IdentityStatus>(`/api/auth/identities/${p.provider}`, { method: 'POST', body: JSON.stringify({ identity_token: p.identity_token, nonce: p.nonce }) });

export const proofError = (p: Proof) => p.error === 'cancelled' ? '' : tr('Вхід перервався. Спробуйте ще раз.', 'Sign-in was interrupted. Try again.');

export function ProviderMark({ p, size = 20 }: { p: Provider; size?: number }) {
  if (p === 'apple') return <svg width={size} height={size} viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M17.05 12.54c-.03-2.85 2.33-4.22 2.43-4.29-1.32-1.94-3.38-2.2-4.12-2.23-1.75-.18-3.42 1.03-4.31 1.03-.89 0-2.26-1.01-3.72-.98-1.91.03-3.68 1.11-4.66 2.83-1.99 3.45-.51 8.55 1.43 11.35.95 1.37 2.08 2.91 3.56 2.85 1.43-.06 1.97-.92 3.69-.92 1.73 0 2.21.92 3.72.89 1.54-.03 2.51-1.4 3.45-2.78 1.09-1.59 1.53-3.13 1.56-3.21-.03-.02-2.99-1.15-3.03-4.54zM14.21 4.17c.79-.95 1.32-2.28 1.17-3.6-1.13.05-2.5.76-3.32 1.71-.73.85-1.37 2.2-1.2 3.49 1.27.1 2.56-.64 3.35-1.6z" /></svg>;
  return <svg width={size} height={size} viewBox="0 0 48 48" aria-hidden="true"><path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.600l6.850-6.850C35.900 2.380 30.470 0 24 0 14.620 0 6.510 5.380 2.560 13.220l7.980 6.190C12.430 13.720 17.740 9.500 24 9.500z" /><path fill="#4285F4" d="M46.980 24.550c0-1.570-.150-3.090-.380-4.550H24v9.020h12.940c-.580 2.960-2.260 5.480-4.780 7.180l7.730 6c4.510-4.180 7.090-10.360 7.090-17.650z" /><path fill="#FBBC05" d="M10.530 28.590c-.480-1.450-.760-2.990-.760-4.590s.270-3.140.760-4.590l-7.980-6.190C.920 16.460 0 20.120 0 24c0 3.880.920 7.540 2.560 10.780l7.970-6.190z" /><path fill="#34A853" d="M24 48c6.480 0 11.930-2.130 15.890-5.810l-7.730-6c-2.150 1.450-4.920 2.300-8.160 2.300-6.260 0-11.570-4.220-13.470-9.910l-7.980 6.190C6.510 42.620 14.620 48 24 48z" /></svg>;
}

export function ProviderButtons({ on, busy, link, pick }: { on: { google: boolean; apple: boolean }; busy?: boolean; link?: boolean; pick: (p: Provider) => void }) {
  return (
    <div className="cb-idps">
      {(['google', 'apple'] as Provider[]).filter(p => on[p]).map(p => (
        <button key={p} type="button" className={`cb-btn full cb-idp ${p}`} disabled={busy} onClick={() => pick(p)}>
          <ProviderMark p={p} />
          {link ? `${tr('Прив’язати', 'Link')} ${TITLE[p]}` : `${tr('Продовжити з', 'Continue with')} ${TITLE[p]}`}
        </button>
      ))}
    </div>
  );
}

/** Instead of the cabinet until an old account has Google or Apple linked: the server keeps the rest closed anyway. */
export function LinkGate({ onDone, onLogout }: { onDone: () => void; onLogout: () => void }) {
  const provs = useProviders();
  const [me, setMe] = useState<{ full_name: string; email: string } | null>(null);
  const [busy, setBusy] = useState(() => hasProof('gate'));
  const [err, setErr] = useState('');
  useLight();
  useEffect(() => { apiRequest<{ full_name: string; email: string }>('/api/auth/me').then(setMe).catch(() => {}); }, []);
  useProof('gate', p => {
    if (p.error) { setErr(proofError(p)); setBusy(false); return; }
    linkIdentity(p).then(onDone).catch(e => { setErr((e as Error).message); setBusy(false); });
  });
  return (
    <div className="cb" style={{ overflowY: 'auto' }}>
      <header className="cb-top"><span className="cb-logo"><i aria-hidden="true" style={{ display: 'contents' }} dangerouslySetInnerHTML={{ __html: markSvg }} /><span>TaxTech</span></span></header>
      <div className="cb-enter">
        <div className="cb-login">
          <h1>{tr('Підтвердьте свій рахунок', 'Confirm your account')}</h1>
          <p className="cb-login-p">{tr('Тепер кожен рахунок підтверджують через Google або Apple. Прив’яжіть один із них: гроші, картки й історія лишаються на місці, а входити стане швидше.', 'Every account is now confirmed with Google or Apple. Link one of them: your money, cards and history stay where they are, and signing in gets quicker.')}</p>
          {me && <p className="cb-login-pay"><Icon n="user" size={18} /><span>{me.full_name}<br /><small>{me.email}</small></span></p>}
          <div className="cb-form">
            {provs && <ProviderButtons on={provs} busy={busy} link pick={p => { setBusy(true); goIdentity(p, 'gate', `/${location.hash}`); }} />}
            {err && <p className="cb-err" role="alert">{err}</p>}
            <button type="button" className="cb-link" style={{ justifySelf: 'center' }} onClick={onLogout}>{tr('Увійти в інший рахунок', 'Use another account')}</button>
          </div>
        </div>
        <div className="cb-enter-pic" aria-hidden="true"><NightCity phone /><Lupo pose="bust" dusk className="cb-enter-lupo" /></div>
        <div className="cb-enter-side" aria-hidden="true"><NightCity /><div className="cb-enter-duo"><Lupo pose="bust" dusk /></div></div>
      </div>
    </div>
  );
}

/** Settings, Security: what is linked, with a way to add the second one or take one away. */
export function LinkedIdentities({ status, onChange }: { status: IdentityStatus | null; onChange: (s: IdentityStatus) => void }) {
  const provs = useProviders();
  const { toast } = useApp();
  const [busy, setBusy] = useState(false);
  const run = async (fn: () => Promise<IdentityStatus>, msg: string) => {
    setBusy(true);
    try { onChange(await fn()); toast(msg); } catch (e) { toast((e as Error).message); } finally { setBusy(false); }
  };
  useProof('settings', p => {
    if (p.error) { if (proofError(p)) toast(proofError(p)); return; }
    run(() => linkIdentity(p), `✓ ${TITLE[p.provider]}`);
  });
  if (!provs || !status) return null;
  const rows = (['google', 'apple'] as Provider[]).map(p => ({ p, link: status.linked.find(l => l.provider === p) })).filter(r => r.link || provs[r.p]);
  if (!rows.length) return null;
  return (
    <Section title={tr('Підтвердження рахунку', 'Account confirmation')}>
      <div className="cb-panel">
        {rows.map(({ p, link }) => (
          <Row key={p} lead={<span className="cb-row-ico"><ProviderMark p={p} /></span>} title={TITLE[p]}
            sub={link ? link.email || tr('Прив’язано', 'Linked') : tr('Не прив’язано', 'Not linked')}
            end={link
              ? (status.linked.length > 1 || (status.has_password && provs.policy !== 'all')) && <button type="button" className="cb-btn sm" disabled={busy} onClick={() => run(() => apiRequest<IdentityStatus>(`/api/auth/identities/${p}`, { method: 'DELETE' }), tr('Відв’язано', 'Unlinked'))}>{tr('Відв’язати', 'Unlink')}</button>
              : <button type="button" className="cb-btn sm" disabled={busy} onClick={() => goIdentity(p, 'settings', '/#profile/security')}>{tr('Прив’язати', 'Link')}</button>} />
        ))}
      </div>
    </Section>
  );
}
