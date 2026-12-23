import React, { useEffect, useMemo, useRef, useState } from 'react';
import { apiRequest, useApp, useLayout, usePreferences } from '../core';
import { tr } from '../appI18n';
import { longDay } from './data';
import { readPayLink } from './Receive';
import { Field, Icon, Money, Row, Section, idem, toAmount, type IconName } from './ui';

/** A payment to fill in on the next visit to Payments: «Repeat» on an operation, or a template. */
export interface Draft { to: string; amount?: number; note?: string }
let draft: Draft | null = null;
export function prefillTransfer(d: Draft) { draft = d; }
interface Template { id: number; name: string; recipient_account: string; amount: number | null; description: string; is_system?: boolean | number; user_id?: number }

interface Challenge { challenge_id: string; demo_otp: string; masked_phone: string; expires_in: number }
type Mode = 'by_account' | 'by_card' | 'topup';

/** Payments: to an account, to a card, or a top-up. A transfer is confirmed on the same page: by code, or on the phone. */
export default function Transfer() {
  const { sub, goTo } = useApp();
  const { t } = usePreferences();
  const link = readPayLink(sub);
  const mode: Mode = sub === 'by_card' || sub === 'topup' ? sub : 'by_account';
  const phone = useLayout() !== 'desktop';
  const kinds: [string, string, IconName, (() => void)?][] = [
    ['by_account', tr('На рахунок', 'To an account'), 'user'], ['by_card', tr('На картку', 'To a card'), 'card'], ['topup', t('quick_topup'), 'topup'],
    ...(phone ? [] : [['regular', tr('Регулярні платежі', 'Recurring payments'), 'repeat', () => goTo('finance', 'regular')], ['exchange', tr('Обмін валют', 'Currency exchange'), 'exchange', () => goTo('finance', 'exchange')]] as [string, string, IconName, () => void][]),
  ];
  return (
    <div className="cb-page">
      <div className="cb-head"><h1>{tr('Платежі', 'Payments')}</h1></div>
      <nav className="cb-kinds" aria-label={tr('Платежі', 'Payments')}>{kinds.map(([k, label, icon, go]) => <button key={k} type="button" aria-current={k === mode ? 'page' : undefined} onClick={go ?? (() => goTo('transfer', k))}><Icon n={icon} size={22} /><span>{label}</span></button>)}</nav>
      <Pay key={link ? sub : mode} mode={mode} link={link} />
    </div>
  );
}

function Pay({ mode, link }: { key?: React.Key; mode: Mode; link?: Draft | null }) {
  const { refreshDashboard, transactions, account, goTo, toast } = useApp();
  const { t } = usePreferences();
  const topup = mode === 'topup', card = mode === 'by_card';
  const [start] = useState(() => { const d = mode === 'by_account' ? draft ?? link ?? null : null; draft = null; return d; });
  const [v, setV] = useState(start?.amount ? String(start.amount).replace('.', ',') : ''); const [to, setTo] = useState(start?.to ?? ''); const [note, setNote] = useState(start?.note ?? '');
  const [templates, setTemplates] = useState<Template[]>([]);
  const [naming, setNaming] = useState<string | null>(null);
  useEffect(() => { if (mode === 'by_account') apiRequest<Template[]>('/api/payment-templates').then(d => setTemplates(Array.isArray(d) ? d : [])).catch(() => {}); }, [mode]);
  const pick = (x: Template) => { setTo(x.recipient_account); if (x.amount) setV(String(x.amount).replace('.', ',')); setNote(x.description || ''); };
  const saveTemplate = async (e: React.FormEvent) => {
    e.preventDefault();
    const name = (naming || '').trim();
    if (!name) return;
    try {
      const list = await apiRequest<Template[]>('/api/payment-templates', { method: 'POST', body: JSON.stringify({ name: name.slice(0, 60), recipient_account: to.trim(), amount: n, description: note.trim() }) });
      setTemplates(Array.isArray(list) ? list : templates); setNaming(null); toast(tr('Шаблон збережено', 'Template saved'));
    } catch (x) { toast((x as Error).message); }
  };
  const dropTemplate = async (x: Template) => {
    try { const list = await apiRequest<Template[]>(`/api/payment-templates/${x.id}`, { method: 'DELETE' }); setTemplates(Array.isArray(list) ? list : templates.filter(y => y.id !== x.id)); }
    catch (er) { toast((er as Error).message); }
  };
  const [busy, setBusy] = useState(false); const [err, setErr] = useState('');
  const [ask, setAsk] = useState<Challenge | null>(null);
  const [done, setDone] = useState(false);
  const n = toAmount(v);
  const saved = templates.some(x => x.recipient_account === to.trim() && Number(x.amount || 0) === n);
  const recent = useMemo(() => {
    const seen = new Map<string, { acc: string; sub: string; amount: number }>();
    for (const x of transactions) {
      if (topup ? x.tx_type !== 'topup' : x.direction !== 'out' || x.tx_type !== 'transfer' || !x.related_account) continue;
      const key = topup ? String(x.amount) : x.related_account!;
      if (!seen.has(key)) seen.set(key, { acc: key, sub: longDay(x.created_at.slice(0, 10), false), amount: x.amount });
    }
    return [...seen.values()].slice(0, 5);
  }, [transactions, topup]);
  const have = Number(account?.balance ?? 0), after = topup ? have + n : have - n;

  const send = async (session?: string) => {
    setBusy(true); setErr('');
    const key = idem('pay');
    const title = topup ? t('transfer_topup_title') : card ? t('transfer_by_card_title') : t('transfer_by_account_title');
    const body: Record<string, unknown> = { amount: n, description: note.trim() || title, idempotency_key: key, ...(session ? { tds_session: session } : {}) };
    if (!topup) { if (card) body.card_number = to.replace(/\D/g, '').slice(0, 16); else body.recipient_account_number = to.trim(); }
    try {
      await apiRequest(topup ? '/api/transactions/topup' : card ? '/api/transactions/transfer-by-card' : '/api/transactions/transfer', { method: 'POST', headers: { 'Idempotency-Key': key }, body: JSON.stringify(body) });
      setDone(true); refreshDashboard();
    } catch (e) { setErr((e as Error).message); } finally { setAsk(null); setBusy(false); }
  };
  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!(n > 0)) return;
    if (topup) { send(); return; }
    setBusy(true); setErr('');
    try { setAsk(await apiRequest<Challenge>('/api/3ds/challenge', { method: 'POST', body: JSON.stringify({ amount: n, recipient: to.trim() }) })); }
    catch (x) { setErr((x as Error).message); } finally { setBusy(false); }
  };

  const main = done ? (
    <div className="cb-panel cb-done" role="status">
      <b>{topup ? t('topup_success') : t('transfer_success')}</b>
      <div className="cb-sum"><Money v={n} unit="TAX" /></div>
      {to && <p className="cb-note">{to}</p>}
      {mode === 'by_account' && !saved && (naming === null
        ? <button type="button" className="cb-link" onClick={() => setNaming(note.trim() || to.trim())}>{tr('Зберегти як шаблон', 'Save as a template')}</button>
        : <form className="cb-tplname" onSubmit={saveTemplate}>
            <input className="cb-in" aria-label={tr('Назва шаблону', 'Template name')} autoFocus maxLength={60} value={naming} onChange={e => setNaming(e.target.value)} />
            <button className="cb-btn main" disabled={!naming.trim()}>{t('profile_save')}</button>
          </form>)}
      <div className="cb-acts">
        <button type="button" className="cb-btn main" onClick={() => { setDone(false); setV(''); setTo(''); setNote(''); }}>{tr('Новий платіж', 'New payment')}</button>
        <button type="button" className="cb-btn" onClick={() => goTo('operations')}>{t('operations_title')}</button>
      </div>
    </div>
  ) : ask ? (
    <Section title={tr('Підтвердження', 'Confirmation')}><Confirm ask={ask} amount={n} to={to} busy={busy} onDone={send} onBack={() => setAsk(null)} /></Section>
  ) : (
    <form className="cb-panel cb-pay" onSubmit={submit}>
      <label className="cb-amount"><span>{tr('Сума', 'Amount')}</span><span><input className="cb-num" inputMode="decimal" autoFocus={topup} placeholder="0" value={v} size={Math.max(1, v.length)} onChange={e => setV(e.target.value.replace(/[^\d.,\s]/g, '').slice(0, 14))} /><small>TAX</small></span></label>
      {!topup && (
        <Field label={card ? t('transfer_card_number') : t('transfer_account_number')}>
          <input className="cb-in" value={to} autoComplete="off" autoFocus placeholder={card ? undefined : 'KP-100001'} inputMode={card ? 'numeric' : 'text'} onChange={e => setTo(card ? e.target.value.replace(/\D/g, '').slice(0, 16).replace(/(.{4})(?=.)/g, '$1 ') : e.target.value)} />
        </Field>
      )}
      {!topup && <Field label={t('transfer_comment')}><input className="cb-in" value={note} maxLength={140} onChange={e => setNote(e.target.value)} /></Field>}
      <div className="cb-pay-end">
        {topup && <div className="cb-chips">{[500, 1000, 5000, 10000].map(x => <button key={x} type="button" className="cb-btn sm" onClick={() => setV(String(x))}>{x.toLocaleString('uk-UA')}</button>)}</div>}
        {err && <p className="cb-err" role="alert">{err}</p>}
        {after < 0 && <p className="cb-err">{tr('Недостатньо коштів', 'Not enough money')}</p>}
        <button className="cb-btn main" style={{ minWidth: 200 }} disabled={busy || !(n > 0) || after < 0 || (!topup && !to.trim())}>{busy ? '…' : topup ? t('quick_topup') : tr('Переказати', 'Transfer')}</button>
      </div>
    </form>
  );
  return (
    <div className="cb-cols">
      {main}
      <div className="cb-stack">
        <Section title={topup ? tr('Рахунок', 'Account') : tr('З рахунку', 'From account')}>
          <div className="cb-panel"><Row title={account?.account_number ?? ''} sub="TAX" end={<Money v={have} />} />{n > 0 && after >= 0 && !done && <Row title={tr('Після платежу', 'After the payment')} end={<Money v={after} />} />}</div>
        </Section>
        {mode === 'by_account' && templates.length > 0 && !ask && !done && (
          <Section title={tr('Шаблони', 'Templates')}>
            <div className="cb-panel">{templates.map(x => (
              <div key={x.id} className="cb-tpl">
                <Row icon="doc" title={x.name} sub={x.recipient_account} end={x.amount ? <Money v={x.amount} /> : undefined} onClick={() => pick(x)} />
                {!x.is_system && <button type="button" className="cb-ico" onClick={() => dropTemplate(x)} aria-label={`${tr('Видалити шаблон', 'Delete the template')} ${x.name}`}><Icon n="close" size={18} /></button>}
              </div>
            ))}</div>
          </Section>
        )}
        {mode !== 'by_card' && recent.length > 0 && !ask && !done && (
          <Section title={topup ? tr('Останні поповнення', 'Recent top-ups') : tr('Останні отримувачі', 'Recent recipients')}>
            <div className="cb-panel">{recent.map(x => topup
              ? <Row key={x.acc} title={<Money v={x.amount} />} sub={x.sub} go onClick={() => setV(x.acc.replace('.', ','))} />
              : <Row key={x.acc} title={x.acc} sub={x.sub} end={<Money v={x.amount} />} onClick={() => setTo(x.acc)} />)}</div>
          </Section>
        )}
      </div>
    </div>
  );
}

function Confirm({ ask, amount, to, busy, onDone, onBack }: { ask: Challenge; amount: number; to: string; busy: boolean; onDone: (session: string) => void; onBack: () => void }) {
  const [code, setCode] = useState(''); const [err, setErr] = useState(''); const [left, setLeft] = useState(ask.expires_in); const [checking, setChecking] = useState(false);
  const done = useRef(false);
  const finish = (s: string) => { if (!done.current) { done.current = true; onDone(s); } };
  useEffect(() => {
    let live = true;
    const tick = window.setInterval(() => setLeft(x => Math.max(0, x - 1)), 1000);
    // The account owner can approve the payment in the iPhone app instead of typing the code.
    const poll = window.setInterval(() => {
      if (done.current) return;
      apiRequest<{ status: string; session_token?: string }>(`/api/3ds/challenge/${ask.challenge_id}`).then(d => {
        if (!live) return;
        if (d.session_token) finish(d.session_token);
        else if (d.status === 'declined') setErr(tr('Платіж відхилено на телефоні', 'Payment declined on the phone'));
      }).catch(() => {});
    }, 2500);
    return () => { live = false; window.clearInterval(tick); window.clearInterval(poll); };
  }, [ask.challenge_id]);
  const verify = async (e: React.FormEvent) => {
    e.preventDefault(); setChecking(true); setErr('');
    try { finish((await apiRequest<{ session_token: string }>('/api/3ds/verify', { method: 'POST', body: JSON.stringify({ challenge_id: ask.challenge_id, otp_code: code }) })).session_token); }
    catch (x) { setErr((x as Error).message); } finally { setChecking(false); }
  };
  return (
    <form className="cb-pay one" onSubmit={verify}>
      <div className="cb-f"><span>{tr('Отримувач', 'Recipient')}</span><span style={{ color: 'inherit' }}>{to}</span></div>
      <div className="cb-f"><span>{tr('Сума', 'Amount')}</span><div className="cb-sum"><Money v={amount} unit="TAX" /></div></div>
      <Field label={`${tr('Код', 'Code')}, ${tr('діє', 'valid for')} ${Math.floor(left / 60)}:${String(left % 60).padStart(2, '0')}`}>
        <span style={{ display: 'flex', flexWrap: 'wrap', gap: 10 }}>
          <input className="cb-in cb-num" style={{ width: 160, fontSize: 20, letterSpacing: '.2em' }} inputMode="numeric" autoComplete="one-time-code" autoFocus maxLength={6} value={code} onChange={e => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))} />
          <button type="button" className="cb-btn" onClick={() => setCode(ask.demo_otp)}>{tr('Вставити код', 'Fill in the code')} {ask.demo_otp}</button>
        </span>
      </Field>
      <div className="cb-pay-end">
        {err && <p className="cb-err" role="alert">{err}</p>}
        <div className="cb-acts" style={{ marginTop: 0 }}>
          <button className="cb-btn main" disabled={busy || checking || code.length !== 6 || !left}>{busy || checking ? '…' : tr('Підтвердити', 'Confirm')}</button>
          <button type="button" className="cb-btn" onClick={onBack}>{tr('Назад', 'Back')}</button>
        </div>
      </div>
    </form>
  );
}
