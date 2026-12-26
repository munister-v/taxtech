import React, { useEffect, useRef, useState } from 'react';
import { startRegistration } from '@simplewebauthn/browser';
import { achTitle, apiRequest, initials, setProfilePhoto, useApp, useLayout, usePreferences, type Achievement, type AppLang, type TabKey } from '../core';
import { tr } from '../appI18n';
import { Field, Icon, Row, Section, Sheet, Switch, type IconName } from './ui';
import { LinkedIdentities, type IdentityStatus } from './Identity';

type Page = 'profile' | 'security' | 'language' | 'friends' | 'about';

export default function Settings() {
  const { sub, goTo, logout, user, account } = useApp();
  const { t, lang, profilePhoto } = usePreferences();
  const phone = useLayout() !== 'desktop';
  const pages: { k: Page; label: string; icon: IconName }[] = [
    { k: 'profile', label: tr('Профіль', 'Profile'), icon: 'user' },
    { k: 'security', label: t('profile_security'), icon: 'lock' },
    { k: 'language', label: t('settings_language'), icon: 'globe' },
    { k: 'friends', label: tr('Друзі й досягнення', 'Friends and achievements'), icon: 'gift' },
    { k: 'about', label: tr('Про застосунок', 'About the app'), icon: 'info' },
  ];
  const open = pages.find(p => p.k === sub) ?? (phone ? null : pages[0]);
  const body = open && (open.k === 'profile' ? <Profile /> : open.k === 'security' ? <Security /> : open.k === 'language' ? <Language /> : open.k === 'friends' ? <Friends /> : <About />);

  if (phone) {
    if (open) return (
      <div className="cb-page">
        <button type="button" className="cb-back" onClick={() => goTo('profile')}><Icon n="left" />{tr('Більше', 'More')}</button>
        <div className="cb-head"><h1>{open.label}</h1></div>
        {body}
      </div>
    );
    const go = (tab: TabKey, s?: string) => () => goTo(tab, s);
    return (
      <div className="cb-page">
        <div className="cb-head"><h1>{tr('Більше', 'More')}</h1></div>
        <div className="cb-stack" style={{ gap: 16 }}>
          <button type="button" className="ph-me" onClick={go('profile', 'profile')}>
            {profilePhoto ? <img src={profilePhoto} alt="" /> : <span className="ph-me-ava" aria-hidden="true">{initials(user?.full_name || '')}</span>}
            <span className="ph-me-txt"><b>{user?.full_name ?? ''}</b><small>{account?.account_number}</small></span>
            <Icon n="right" size={20} />
          </button>
          <div className="ph-tiles">
            <button type="button" onClick={go('market')}><i><Icon n="bag" size={22} /></i><b>{tr('Магазин', 'Shop')}</b><small>Saint Agnes</small></button>
            <a href="/roma"><i><Icon n="pin" size={22} /></i><b>Roma Live</b><small>{tr('Карта міста', 'City map')}</small></a>
          </div>
          <div className="cb-panel">
            {pages.slice(1).map(p => <Row key={p.k} icon={p.icon} title={p.label} end={p.k === 'language' ? <small>{t(`lang_${lang}` as 'lang_uk')}</small> : undefined} go onClick={go('profile', p.k)} />)}
          </div>
          <div className="cb-panel"><Row icon="out" bad title={tr('Вийти', 'Sign out')} onClick={logout} /></div>
        </div>
      </div>
    );
  }
  return (
    <div className="cb-page">
      <div className="cb-head"><h1>{tr('Налаштування', 'Settings')}</h1></div>
      <div className="cb-set">
        <nav className="cb-side" aria-label={tr('Налаштування', 'Settings')}>
          {pages.map(p => <button key={p.k} type="button" aria-current={p.k === open?.k ? 'page' : undefined} onClick={() => goTo('profile', p.k)}><Icon n={p.icon} />{p.label}</button>)}
        </nav>
        <div className="cb-set-body">{body}</div>
      </div>
    </div>
  );
}

function Profile() {
  const { user, account, toast } = useApp();
  const { t, profilePhoto, setProfilePhotoValue } = usePreferences();
  const file = useRef<HTMLInputElement | null>(null);
  const digits = (user?.phone || '').replace(/\D/g, '');
  const phone = digits ? `+${digits}`.replace(/^\+(\d{3})(\d{2})(\d{3})(\d{2})(\d{2})$/, '+$1 $2 $3 $4 $5') : '—';
  const put = (v: string, msg: string) => { setProfilePhoto(v); setProfilePhotoValue(v); toast(msg); };
  const pick = (e: React.ChangeEvent<HTMLInputElement>) => {
    const f = e.target.files?.[0]; e.target.value = '';
    if (!f) return;
    if (!f.type.startsWith('image/')) { toast(t('pick_image')); return; }
    if (f.size > 25 * 1024 * 1024) { toast(t('photo_too_large')); return; }
    const url = URL.createObjectURL(f), img = new Image();
    img.onerror = () => { URL.revokeObjectURL(url); toast(t('photo_read_error')); };
    img.onload = () => {
      // A 320x320 centre square: any photo fits the storage and sits well in the circle.
      const side = Math.min(img.naturalWidth, img.naturalHeight), c = document.createElement('canvas');
      c.width = c.height = 320;
      c.getContext('2d')?.drawImage(img, (img.naturalWidth - side) / 2, (img.naturalHeight - side) / 2, side, side, 0, 0, 320, 320);
      URL.revokeObjectURL(url);
      put(c.toDataURL('image/jpeg', 0.88), t('photo_updated'));
    };
    img.src = url;
  };
  const copy = (v?: string) => v && navigator.clipboard?.writeText(v).then(() => toast(tr('Скопійовано', 'Copied'))).catch(() => {});
  return (
    <div className="cb-panel cb-facts">
      <div className="cb-who">
        <input ref={file} type="file" accept="image/*" hidden onChange={pick} />
        <button type="button" className="pic" onClick={() => file.current?.click()} aria-label={profilePhoto ? t('profile_change_photo') : t('profile_add_photo')}>
          {profilePhoto ? <img src={profilePhoto} alt="" /> : <span style={{ fontSize: 22 }}>{initials(user?.full_name)}</span>}
        </button>
        <div>
          <b>{user?.full_name}</b>
          <button type="button" className="cb-link" onClick={() => file.current?.click()}>{profilePhoto ? t('profile_change_photo') : t('profile_add_photo')}</button>
          {profilePhoto && <button type="button" className="cb-link" style={{ marginLeft: 16, color: 'var(--mut)' }} onClick={() => put('', t('photo_removed'))}>{t('profile_remove_photo')}</button>}
        </div>
      </div>
      <Row title={t('profile_phone')} end={phone} />
      <Row title={t('profile_email')} end={user?.email ?? '—'} />
      <Row title={t('profile_account')} end={<>{account?.account_number ?? '—'} <Icon n="copy" size={16} /></>} onClick={() => copy(account?.account_number)} />
    </div>
  );
}

function Security() {
  const { t } = usePreferences();
  const [ids, setIds] = useState<IdentityStatus | null>(null);
  useEffect(() => { apiRequest<IdentityStatus>('/api/auth/identities').then(setIds).catch(() => {}); }, []);
  const { toast } = useApp();
  const [face, setFace] = useState<boolean | null>(null); // null: this device has no Face ID / Touch ID
  const [pin, setPin] = useState(false);
  const [sheet, setSheet] = useState<'pin' | 'password' | null>(null);
  const [busy, setBusy] = useState(false);
  const [a, setA] = useState(''); const [b, setB] = useState('');
  useEffect(() => {
    apiRequest<{ has_pin: boolean }>('/api/auth/pin/status').then(d => setPin(!!d.has_pin)).catch(() => {});
    (async () => {
      const ok = await window.PublicKeyCredential?.isUserVerifyingPlatformAuthenticatorAvailable().catch(() => false);
      if (ok) setFace(!!(await apiRequest<{ has_passkey: boolean }>('/api/auth/passkey/status').catch(() => null))?.has_passkey);
    })();
  }, []);
  const open = (s: 'pin' | 'password') => { setA(''); setB(''); setSheet(s); };
  const guard = async (fn: () => Promise<void>) => {
    setBusy(true);
    try { await fn(); } catch (e) { const m = (e as Error).message || ''; if (!/cancel|abort|not allowed/i.test(m)) toast(m); } finally { setBusy(false); }
  };
  const toggleFace = (on: boolean) => guard(async () => {
    if (on) {
      const optionsJSON = await apiRequest<Parameters<typeof startRegistration>[0]['optionsJSON']>('/api/auth/passkey/register-options', { method: 'POST', body: '{}' });
      await apiRequest('/api/auth/passkey/register', { method: 'POST', body: JSON.stringify(await startRegistration({ optionsJSON })) });
    } else await apiRequest('/api/auth/passkey/remove', { method: 'DELETE' });
    setFace(on); toast(on ? t('face_id_on') : t('face_id_off'));
  });
  const savePin = () => guard(async () => { await apiRequest('/api/auth/pin', { method: 'POST', body: JSON.stringify({ pin: a }) }); setPin(true); setSheet(null); toast(tr('✓ PIN встановлено', '✓ PIN set')); });
  const dropPin = () => guard(async () => { await apiRequest('/api/auth/pin', { method: 'DELETE' }); setPin(false); setSheet(null); toast(tr('✓ PIN видалено', '✓ PIN removed')); });
  const savePwd = () => guard(async () => { await apiRequest('/api/auth/password', { method: 'PUT', body: JSON.stringify({ old_password: a, new_password: b }) }); setSheet(null); toast(t('password_changed')); });
  return (
    <div className="cb-stack">
    <div className="cb-panel">
      {face !== null && <Row icon="face" title="Face ID / Touch ID" end={<Switch on={face} label="Face ID / Touch ID" disabled={busy} onChange={toggleFace} />} />}
      <Row icon="lock" title={t('settings_pin')} end={<small>{pin ? tr('Увімкнено', 'On') : tr('Вимкнено', 'Off')}</small>} go onClick={() => open('pin')} />
      {ids?.has_password !== false && <Row icon="user" title={t('profile_change_password')} go onClick={() => open('password')} />}
      {sheet === 'pin' && (
        <Sheet title={pin ? t('settings_pin_change') : t('settings_pin_set')} onClose={() => setSheet(null)}>
          <form className="cb-form" onSubmit={e => { e.preventDefault(); savePin(); }}>
            <Field label={tr('PIN, 4–6 цифр', 'PIN, 4–6 digits')}><input className="cb-in" type="password" inputMode="numeric" autoComplete="off" autoFocus value={a} onChange={e => setA(e.target.value.replace(/\D/g, '').slice(0, 6))} /></Field>
            <button className="cb-btn main full" disabled={busy || a.length < 4}>{t('profile_save')}</button>
            {pin && <button type="button" className="cb-btn full bad" disabled={busy} onClick={dropPin}>{t('settings_pin_clear')}</button>}
          </form>
        </Sheet>
      )}
      {sheet === 'password' && (
        <Sheet title={t('profile_change_password')} onClose={() => setSheet(null)}>
          <form className="cb-form" onSubmit={e => { e.preventDefault(); savePwd(); }}>
            <Field label={t('profile_current_password')}><input className="cb-in" type="password" autoComplete="current-password" autoFocus required value={a} onChange={e => setA(e.target.value)} /></Field>
            <Field label={t('profile_new_password')}><input className="cb-in" type="password" autoComplete="new-password" required value={b} onChange={e => setB(e.target.value)} /></Field>
            <button className="cb-btn main full" disabled={busy || !a || !b}>{t('profile_save')}</button>
          </form>
        </Sheet>
      )}
    </div>
    <LinkedIdentities status={ids} onChange={setIds} />
    <Sessions />
    </div>
  );
}

interface Session { id: number; user_agent?: string; ip_address?: string; created_at?: string; last_seen_at?: string; is_current?: boolean; auth_method?: string }
/** «iPhone · Safari», «Mac · Chrome», «TaxTech for iPhone»: enough to recognise one's own device. */
function deviceName(ua = '') {
  const os = /iPhone/.test(ua) ? 'iPhone' : /iPad/.test(ua) ? 'iPad' : /Android/.test(ua) ? 'Android' : /Mac OS X|Macintosh/.test(ua) ? 'Mac' : /Windows/.test(ua) ? 'Windows' : /Linux/.test(ua) ? 'Linux' : '';
  if (/CFNetwork|Kopiyka|TaxTech/i.test(ua) && !/Mozilla/.test(ua)) return `TaxTech · ${os || 'iPhone'}`;
  const br = /Edg\//.test(ua) ? 'Edge' : /Firefox\//.test(ua) ? 'Firefox' : /Chrome\//.test(ua) ? 'Chrome' : /Safari\//.test(ua) ? 'Safari' : '';
  return [os, br].filter(Boolean).join(' · ') || tr('Невідомий пристрій', 'Unknown device');
}
function Sessions() {
  const { toast } = useApp();
  const { lang } = usePreferences();
  const [list, setList] = useState<Session[] | null>(null);
  const [busy, setBusy] = useState(false);
  const load = () => apiRequest<Session[]>('/api/auth/sessions').then(d => setList(Array.isArray(d) ? d : [])).catch(() => setList([]));
  useEffect(() => { load(); }, []);
  const when = (s?: string) => {
    if (!s) return '';
    const d = new Date(s.replace(' ', 'T') + (/[zZ+]/.test(s.slice(10)) ? '' : 'Z'));
    return isNaN(+d) ? '' : d.toLocaleString(lang === 'uk' ? 'uk-UA' : lang, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });
  };
  const end = async (s: Session) => {
    setBusy(true);
    try { await apiRequest(`/api/auth/sessions/${s.id}`, { method: 'DELETE' }); await load(); } catch (e) { toast((e as Error).message); } finally { setBusy(false); }
  };
  const endOthers = async () => {
    setBusy(true);
    try { await apiRequest('/api/auth/sessions', { method: 'DELETE' }); await load(); toast(tr('Вихід на інших пристроях виконано', 'Signed out on other devices')); }
    catch (e) { toast((e as Error).message); } finally { setBusy(false); }
  };
  if (!list) return null;
  const sorted = [...list].sort((a, b) => Number(!!b.is_current) - Number(!!a.is_current) || String(b.last_seen_at).localeCompare(String(a.last_seen_at)));
  const others = sorted.filter(s => !s.is_current).length;
  return (
    <Section title={tr('Активні сеанси', 'Active sessions')}>
      <div className="cb-panel">
        {sorted.map(s => (
          <Row key={s.id} icon={/iPhone|Android|iPad/.test(s.user_agent || '') ? 'card' : 'globe'}
            title={<>{deviceName(s.user_agent)}{s.is_current && <span className="cb-sess-me">{tr('Цей пристрій', 'This device')}</span>}</>}
            sub={[when(s.last_seen_at || s.created_at), s.ip_address].filter(Boolean).join(' · ')}
            end={s.is_current ? undefined : <button type="button" className="cb-btn sm" disabled={busy} onClick={() => end(s)}>{tr('Вийти', 'Sign out')}</button>} />
        ))}
      </div>
      {others > 0 && <button type="button" className="cb-foot" disabled={busy} onClick={endOthers}>{tr('Вийти на інших пристроях', 'Sign out on other devices')}</button>}
    </Section>
  );
}

function Language() {
  const { t, lang, setLang } = usePreferences();
  return (
    <div className="cb-panel" role="radiogroup" aria-label={t('settings_language')}>
      {(['uk', 'en', 'it', 'de', 'ru'] as AppLang[]).map(l => (
        <button key={l} type="button" role="radio" aria-checked={l === lang} className="cb-row" onClick={() => setLang(l)}>
          <span className="cb-row-main"><b lang={l}>{t(`lang_${l}` as 'lang_uk')}</b></span>
          {l === lang && <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M5 12.5l4.500 4.500L19 7.500" /></svg>}
        </button>
      ))}
    </div>
  );
}

function Friends() {
  const { user, toast } = useApp();
  const { t } = usePreferences();
  const [ach, setAch] = useState<{ achievements: Achievement[]; done: number; total: number } | null>(null);
  useEffect(() => { apiRequest<{ achievements: Achievement[]; done: number; total: number }>('/api/achievements').then(setAch).catch(() => {}); }, []);
  const code = `TT${(user?.phone || '').replace(/\D/g, '').slice(-6)}`;
  const link = `https://bank.munister.com/?ref=${code}`;
  const share = () => {
    if (navigator.share) { navigator.share({ title: 'TaxTech', url: link }).catch(() => {}); return; }
    navigator.clipboard?.writeText(link).then(() => toast(tr('Посилання скопійовано', 'Link copied'))).catch(() => {});
  };
  return (
    <div className="cb-stack">
      <Section title={tr('Запросити друга', 'Invite a friend')}>
        <div className="cb-panel"><Row title={<span className="cb-num">{code}</span>} end={<button type="button" className="cb-btn sm" onClick={share}>{tr('Поділитися', 'Share')}</button>} /></div>
      </Section>
      {ach && (
        <Section title={t('achievements_title')} action={<span style={{ color: 'var(--mut)' }}>{ach.done} / {ach.total}</span>}>
          <div className="cb-panel">{ach.achievements.map(x => <div key={x.id} className="cb-row" style={{ minHeight: 50, opacity: x.done ? 1 : 0.7 }}><span className="cb-row-main"><b>{achTitle(x)}</b></span>{x.done && <Icon n="star" size={18} />}</div>)}</div>
        </Section>
      )}
    </div>
  );
}

function About() {
  const { t } = usePreferences();
  return (
    <div className="cb-panel">
      <Row title={tr('Сайт TaxTech', 'TaxTech website')} go href="/?home=1" />
      <Row title="Roma Live" go href="/roma" />
      <Row title={t('settings_api_status')} go href="/api-status" external />
    </div>
  );
}
