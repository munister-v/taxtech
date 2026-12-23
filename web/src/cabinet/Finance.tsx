import { termDays } from '../termDays';
import React, { useCallback, useEffect, useRef, useState } from 'react';
import { apiRequest, useApp, useBankData, useLayout, usePreferences } from '../core';
import { tr } from '../appI18n';
import { CATS, catName, longDay, monthStart, spendByCat, type Cat } from './data';
import { Bar, Field, Icon, Money, Months, Row, Section, Sheet, Switch, idem, toAmount, type IconName } from './ui';
import { AmountSheet } from './Cards';
import Coins from './Coins';

const TABS: [string, string, string][] = [
  ['savings', 'Заощадження', 'Savings'], ['loans', 'Кредити', 'Loans'], ['budget', 'Бюджет', 'Budget'],
  ['regular', 'Регулярні платежі', 'Recurring payments'], ['exchange', 'Обмін валют', 'Currency exchange'],
];

export default function Finance() {
  const { sub, goTo } = useApp();
  const phone = useLayout() !== 'desktop';
  const open = TABS.find(x => x[0] === sub) ?? TABS[0];
  const tab = open[0];
  const bar = useRef<HTMLElement>(null);
  // On a phone the tabs scroll sideways: the open one has to be in view.
  useEffect(() => {
    const el = bar.current, on = el?.querySelector<HTMLElement>('[aria-current]');
    if (el && on) el.scrollTo({ left: on.offsetLeft - (el.clientWidth - on.offsetWidth) / 2 });
  }, [tab]);
  return (
    <div className="cb-page">
      <div className="cb-head"><h1>{phone ? tr('Фінанси', 'Finance') : tr(open[1], open[2])}</h1></div>
      {phone && <nav ref={bar} className="cb-subs" aria-label={tr('Фінанси', 'Finance')}>
        {TABS.map(([k, uk, en]) => <button key={k} type="button" aria-current={k === tab ? 'page' : undefined} onClick={() => goTo('finance', k)}>{tr(uk, en)}</button>)}
      </nav>}
      {tab === 'savings' && <Savings />}
      {tab === 'loans' && <Loans />}
      {tab === 'budget' && <Budget />}
      {tab === 'regular' && <Regular />}
      {tab === 'exchange' && <Exchange />}
    </div>
  );
}

const day = longDay;
/** Loads a list and gives a way to run an action on it with one error path. */
function useList<X>(url: string) {
  const { toast, refreshDashboard } = useApp();
  const [rows, setRows] = useState<X[] | null>(null);
  const [busy, setBusy] = useState(false);
  const load = useCallback(() => apiRequest<X[]>(url).then(d => setRows(Array.isArray(d) ? d : [])).catch(() => setRows(r => r ?? [])), [url]);
  useEffect(() => { load(); }, [load]);
  const act = async (path: string, method: string, body: Record<string, unknown> | null, done: string): Promise<boolean> => {
    setBusy(true);
    try {
      const key = idem('web');
      await apiRequest(path, { method, headers: { 'Idempotency-Key': key }, ...(body ? { body: JSON.stringify({ ...body, idempotency_key: key }) } : {}) });
      if (done) toast(done);
      await load(); refreshDashboard();
      return true;
    } catch (e) { toast((e as Error).message); return false; } finally { setBusy(false); }
  };
  return { rows, busy, act };
}
const Add = ({ onClick, label }: { onClick: () => void; label: string }) => <button type="button" className="cb-btn sm" onClick={onClick}><Icon n="plus" size={18} />{label}</button>;
/** Nothing here yet: an icon, one line, and on a phone the way to start. */
const Empty = ({ rows, label, icon, hint, go }: { rows: unknown[] | null; label: string; icon?: IconName; hint?: string; go?: [string, () => void] }) => (rows?.length ? null : (
  <div className="cb-panel cb-empty">
    {!rows ? '…' : <>
      {icon && <span className="cb-empty-ico" aria-hidden="true"><Icon n={icon} size={26} /></span>}
      <b>{label}</b>
      {hint && <small>{hint}</small>}
      {go && <button type="button" className="cb-btn main" onClick={go[1]}><Icon n="plus" size={18} />{go[0]}</button>}
    </>}
  </div>
));
/** A deposit, a loan or a goal: how much is there, how far it has come, and the same as a stack of coins. */
function Pot({ title, sub, sum, of, pct, dark, onClick }: { key?: React.Key; title: string; sub?: React.ReactNode; sum: number; of?: number; pct: number; dark?: boolean; onClick: () => void }) {
  return (
    <button type="button" className={`cb-pot${dark ? ' dark' : ''}`} onClick={onClick}>
      <span className="cb-pot-txt"><small>{title}</small><b><Money v={sum} /></b>{of !== undefined && <span className="cb-pot-of">{tr('з', 'of')} <Money v={of} /></span>}{sub && <span className="cb-pot-of">{sub}</span>}</span>
      <Coins pct={pct} />
    </button>
  );
}
/** The list on the left and the form to add to it on the right; a phone keeps the form behind a button. */
function Split({ children, title, form }: { children: React.ReactNode; title: string; form: React.ReactNode }) {
  return (
    <div className="cb-cols">
      <div className="cb-stack">{children}</div>
      {useLayout() === 'desktop' && <Section title={title}><div className="cb-panel cb-pad">{form}</div></Section>}
    </div>
  );
}
function Terms({ rates, value, onChange }: { rates: Record<number, number>; value: number; onChange: (n: number) => void }) {
  return (
    <div className={`cb-terms${Object.keys(rates).length > 4 ? ' many' : ''}`} role="group" aria-label={tr('Строк', 'Term')}>
      {Object.entries(rates).map(([m, r]) => <button key={m} type="button" aria-pressed={Number(m) === value} onClick={() => onChange(Number(m))}>{m} {tr('міс.', 'mo.')}<small>{r}%</small></button>)}
    </div>
  );
}

// ── Savings ──
interface Deposit { id: number; amount: number; interest_rate: number; term_months: number; maturity_date: string; interest_accrued: number; auto_renew: boolean; status: string; days_left: number; progress: number }
interface Goal { id: number; title: string; target_amount: number; current_amount: number }
const DEPOSIT_RATES: Record<number, number> = { 1: 8, 3: 10, 6: 12, 12: 14 };

function Savings() {
  const { t } = usePreferences();
  const dep = useList<Deposit>('/api/deposits');
  const goals = useList<Goal>('/api/savings-goals');
  const [sheet, setSheet] = useState<'deposit' | 'goal' | null>(null);
  const [open, setOpen] = useState<Deposit | null>(null);
  const [goal, setGoal] = useState<Goal | null>(null);
  const live = dep.rows?.filter(d => d.status === 'active' || d.status === 'matured') ?? null;
  const phone = useLayout() !== 'desktop';
  const open1 = (b: Record<string, unknown>) => dep.act('/api/deposits', 'POST', b, tr('Депозит відкрито', 'Deposit opened'));
  return (
    <Split title={t('dep_open')} form={<DepositForm busy={dep.busy} onSave={open1} />}>
      <Section open title={t('dep_title')} action={phone && !!live?.length && <Add label={tr('Відкрити', 'Open')} onClick={() => setSheet('deposit')} />}>
        <Empty rows={live} label={t('dep_no_items')} icon="deposit" hint={tr('до 14% річних', 'up to 14% a year')} go={phone ? [tr('Відкрити депозит', 'Open a deposit'), () => setSheet('deposit')] : undefined} />
        {!!live?.length && <div className="cb-pots">{live.map(d => (
          <Pot dark key={d.id} title={`${String(d.interest_rate).replace('.', ',')}% · ${d.term_months} ${t('dep_monthly')}`} sub={d.status === 'matured' ? tr('Строк минув, можна забрати', 'Matured, ready to collect') : `${tr('до', 'until')} ${day(d.maturity_date)}`} sum={d.amount} pct={100} onClick={() => setOpen(d)} />
        ))}</div>}
      </Section>
      <Section open title={tr('Цілі', 'Goals')} action={!!goals.rows?.length && <Add label={tr('Нова ціль', 'New goal')} onClick={() => setSheet('goal')} />}>
        <Empty rows={goals.rows} label={tr('Цілей поки немає', 'No goals yet')} icon="goal" hint={tr('Відкладайте на подорож чи подарунок', 'Put money aside for a trip or a gift')} go={[tr('Нова ціль', 'New goal'), () => setSheet('goal')]} />
        {!!goals.rows?.length && <div className="cb-pots">{goals.rows.map(g => <Pot key={g.id} title={g.title} sum={g.current_amount} of={g.target_amount} pct={g.current_amount / (g.target_amount || 1) * 100} onClick={() => setGoal(g)} />)}</div>}
      </Section>
      {sheet === 'deposit' && <Sheet title={t('dep_open')} onClose={() => setSheet(null)}><DepositForm focus busy={dep.busy} onSave={async b => { const ok = await open1(b); if (ok) setSheet(null); return ok; }} /></Sheet>}
      {sheet === 'goal' && <NewGoal busy={goals.busy} onClose={() => setSheet(null)} onSave={async b => { if (await goals.act('/api/savings-goals', 'POST', b, tr('Ціль створено ✓', 'Goal created ✓'))) setSheet(null); }} />}
      {goal && <AmountSheet title={goal.title} action={tr('Поповнити', 'Top up')} busy={goals.busy} onClose={() => setGoal(null)}
        onSave={async amount => { if (await goals.act(`/api/savings-goals/${goal.id}/contribute`, 'POST', { amount }, tr('Внесок зараховано ✓', 'Contribution added ✓'))) setGoal(null); }}
        extra={<button type="button" className="cb-link" style={{ color: 'var(--bad)', justifySelf: 'start' }} onClick={async () => { if (await goals.act(`/api/savings-goals/${goal.id}`, 'DELETE', null, tr('Ціль видалено', 'Goal removed'))) setGoal(null); }}>{tr('Видалити ціль', 'Delete the goal')}</button>} />}
      {open && (
        <Sheet title={t('dep_title')} onClose={() => setOpen(null)}>
          <div className="cb-sum"><Money v={open.amount} unit="TAX" /></div>
          <Bar pct={open.progress} />
          <dl className="cb-kv" style={{ margin: '12px 0 18px' }}>
            <div><dt>{t('dep_rate')}</dt><dd>{open.interest_rate}%</dd></div>
            <div><dt>{t('dep_accrued')}</dt><dd><Money v={open.interest_accrued} /></dd></div>
            <div><dt>{t('dep_maturity')}</dt><dd>{day(open.maturity_date)}</dd></div>
            <div><dt>{t('dep_auto_renew')}</dt><dd>{open.auto_renew ? tr('Так', 'Yes') : tr('Ні', 'No')}</dd></div>
          </dl>
          <button type="button" className={`cb-btn full${open.status === 'matured' ? ' main' : ' bad'}`} disabled={dep.busy}
            onClick={async () => { if (await dep.act(`/api/deposits/${open.id}/close`, 'POST', { early: open.status !== 'matured' }, tr('Депозит закрито', 'Deposit closed'))) setOpen(null); }}>
            {open.status === 'matured' ? t('dep_close') : t('dep_close_early')}
          </button>
        </Sheet>
      )}
    </Split>
  );
}

type Save = (b: Record<string, unknown>) => Promise<boolean>;
function DepositForm({ busy, onSave, focus }: { busy: boolean; onSave: Save; focus?: boolean }) {
  const { t } = usePreferences();
  const [v, setV] = useState(''); const [term, setTerm] = useState(12); const [renew, setRenew] = useState(false);
  const n = toAmount(v);
  return (
    <form className="cb-form" onSubmit={async e => { e.preventDefault(); if (await onSave({ amount: n, term_months: term, auto_renew: renew })) setV(''); }}>
      <Field label={tr('Сума, від 500 TAX', 'Amount, from 500 TAX')}><input className="cb-in cb-num" inputMode="decimal" autoFocus={focus} placeholder="500" value={v} onChange={e => setV(e.target.value)} /></Field>
      <Terms rates={DEPOSIT_RATES} value={term} onChange={setTerm} />
      <div className="cb-between" style={{ alignItems: 'center' }}><span>{t('dep_auto_renew')}</span><Switch on={renew} label={t('dep_auto_renew')} onChange={setRenew} /></div>
      <dl className="cb-kv"><div><dt>{t('dep_interest')}</dt><dd><Money v={n * DEPOSIT_RATES[term] / 100 * termDays(term) / 365} unit="TAX" /></dd></div></dl>
      <button className="cb-btn main full" disabled={busy || n < 500}>{t('dep_open')}</button>
    </form>
  );
}
function NewGoal({ busy, onClose, onSave }: { busy: boolean; onClose: () => void; onSave: (b: Record<string, unknown>) => void }) {
  const [title, setTitle] = useState(''); const [v, setV] = useState('');
  return (
    <Sheet title={tr('Нова ціль', 'New goal')} onClose={onClose}>
      <form className="cb-form" onSubmit={e => { e.preventDefault(); onSave({ title: title.trim(), target_amount: toAmount(v) }); }}>
        <Field label={tr('Назва', 'Name')}><input className="cb-in" autoFocus value={title} maxLength={80} onChange={e => setTitle(e.target.value)} /></Field>
        <Field label={tr('Сума, TAX', 'Amount, TAX')}><input className="cb-in" inputMode="decimal" value={v} onChange={e => setV(e.target.value)} /></Field>
        <button className="cb-btn main full" disabled={busy || !title.trim() || !(toAmount(v) > 0)}>{tr('Створити', 'Create')}</button>
      </form>
    </Sheet>
  );
}

// ── Loans ──
interface Credit { id: number; principal: number; interest_rate: number; term_months: number; monthly_payment: number; balance_remaining: number; next_payment_date: string; status: string; progress: number; days_to_payment: number | null }
const CREDIT_RATES: Record<number, number> = { 3: 18, 6: 20, 12: 22, 24: 24, 36: 26 };

function Loans() {
  const { rows, busy, act } = useList<Credit>('/api/credits');
  const [make, setMake] = useState(false);
  const [openId, setOpenId] = useState<number | null>(null);
  const live = rows?.filter(c => c.status !== 'closed') ?? null;
  const open = live?.find(c => c.id === openId);
  const pay = (full: boolean) => open && act(`/api/credits/${open.id}/repay`, 'POST', full ? { amount: open.balance_remaining } : {}, full ? tr('Кредит погашено', 'Loan repaid') : tr('Платіж зараховано', 'Payment received'));
  const phone = useLayout() !== 'desktop';
  const take: Save = b => act('/api/credits', 'POST', b, tr('Кредит оформлено', 'Loan issued'));
  return (
    <Split title={tr('Взяти кредит', 'Get a loan')} form={<LoanForm busy={busy} onSave={take} />}>
    <Section open title={tr('Мої кредити', 'My loans')} action={phone && !!live?.length && <Add label={tr('Взяти кредит', 'Get a loan')} onClick={() => setMake(true)} />}>
      <Empty rows={live} label={tr('Активних кредитів немає', 'No active loans')} icon="loan" hint={tr('від 18% річних', 'from 18% a year')} go={phone ? [tr('Взяти кредит', 'Get a loan'), () => setMake(true)] : undefined} />
      {!!live?.length && <div className="cb-pots">{live.map(c => (
        <Pot dark key={c.id} title={`${String(c.interest_rate).replace('.', ',')}% · ${c.term_months} ${tr('міс.', 'mo.')}`} onClick={() => setOpenId(c.id)} of={c.principal} pct={c.balance_remaining / (c.principal || 1) * 100}
          sub={c.days_to_payment != null && c.days_to_payment < 0 ? <span style={{ color: 'var(--bad)' }}>{tr('Платіж прострочено', 'Payment overdue')}</span> : <><Money v={c.monthly_payment} /> · {day(c.next_payment_date)}</>}
          sum={c.balance_remaining} />
      ))}</div>}
      {open && (
        <Sheet title={tr('Кредит', 'Loan')} onClose={() => setOpenId(null)}>
          <p className="cb-note">{tr('Залишок', 'Remaining')}</p>
          <div className="cb-sum"><Money v={open.balance_remaining} unit="TAX" /></div>
          <Bar pct={open.progress} />
          <dl className="cb-kv" style={{ margin: '12px 0 18px' }}>
            <div><dt>{tr('Сума кредиту', 'Loan amount')}</dt><dd><Money v={open.principal} /></dd></div>
            <div><dt>{tr('Ставка', 'Rate')}</dt><dd>{open.interest_rate}%</dd></div>
            <div><dt>{tr('Платіж на місяць', 'Monthly payment')}</dt><dd><Money v={open.monthly_payment} /></dd></div>
            <div><dt>{tr('Наступний платіж', 'Next payment')}</dt><dd>{day(open.next_payment_date)}</dd></div>
          </dl>
          <div className="cb-form">
            <button type="button" className="cb-btn main full" disabled={busy} onClick={() => pay(false)}>{tr('Сплатити платіж', 'Pay this month')}</button>
            <button type="button" className="cb-btn full" disabled={busy} onClick={() => pay(true)}>{tr('Погасити повністю', 'Repay in full')}</button>
          </div>
        </Sheet>
      )}
      {make && <Sheet title={tr('Взяти кредит', 'Get a loan')} onClose={() => setMake(false)}><LoanForm focus busy={busy} onSave={async b => { const ok = await take(b); if (ok) setMake(false); return ok; }} /></Sheet>}
    </Section>
    </Split>
  );
}
function LoanForm({ busy, onSave, focus }: { busy: boolean; onSave: Save; focus?: boolean }) {
  const [v, setV] = useState(''); const [term, setTerm] = useState(12); const [desc, setDesc] = useState('');
  const n = toAmount(v), r = CREDIT_RATES[term] / 1200;
  const month = n > 0 ? n * r * (1 + r) ** term / ((1 + r) ** term - 1) : 0;
  return (
    <form className="cb-form" onSubmit={async e => { e.preventDefault(); if (await onSave({ amount: n, term_months: term, description: desc.trim() })) { setV(''); setDesc(''); } }}>
      <Field label={tr('Сума, 1 000–500 000 TAX', 'Amount, 1,000–500,000 TAX')}><input className="cb-in cb-num" inputMode="decimal" autoFocus={focus} placeholder={'1\u00a0000'} value={v} onChange={e => setV(e.target.value)} /></Field>
      <Terms rates={CREDIT_RATES} value={term} onChange={setTerm} />
      <Field label={tr('На що', 'What for')}><input className="cb-in" value={desc} maxLength={120} onChange={e => setDesc(e.target.value)} /></Field>
      <dl className="cb-kv">
        <div><dt>{tr('Платіж на місяць', 'Monthly payment')}</dt><dd><Money v={month} unit="TAX" /></dd></div>
        <div><dt>{tr('Усього до сплати', 'Total to pay')}</dt><dd><Money v={month * term} unit="TAX" /></dd></div>
      </dl>
      <button className="cb-btn main full" disabled={busy || n < 1000 || n > 500000}>{tr('Взяти кредит', 'Get a loan')}</button>
    </form>
  );
}

// ── Budget ── category limits live in this browser; the transfer limit is kept by the server.
const BUDGET_KEY = 'army_bank_budget_v1';
const BUDGET_CATS: Cat[] = ['food', 'transport', 'shopping', 'utilities', 'entertainment', 'health', 'other'];
const ROWS: Cat[] = ['transfer', ...BUDGET_CATS];

function Budget() {
  const { transactions, toast } = useApp();
  const { analytics } = useBankData();
  const [local, setLocal] = useState<Partial<Record<Cat, number>>>(() => { try { return JSON.parse(localStorage.getItem(BUDGET_KEY) || '{}'); } catch { return {}; } });
  const server = useList<{ tx_type: string; monthly_limit: number; spent: number }>('/api/budget-limits');
  const [tips, setTips] = useState<string[]>([]);
  const [edit, setEdit] = useState<Cat | null>(null);
  useEffect(() => { apiRequest<{ insights?: { text: string }[] }>('/api/analytics/insights').then(d => setTips((d.insights || []).map(i => i.text))).catch(() => {}); }, []);
  const spent = Object.fromEntries(spendByCat(transactions, monthStart()).map(x => [x.cat, x.sum])) as Partial<Record<Cat, number>>;
  const most = Math.max(1, ...ROWS.map(c => spent[c] || 0));
  const limit = (c: Cat) => (c === 'transfer' ? server.rows?.find(l => l.tx_type === 'transfer')?.monthly_limit : local[c]) || 0;
  const save = async (c: Cat, n: number) => {
    if (c === 'transfer') {
      if (!await (n ? server.act('/api/budget-limits', 'POST', { tx_type: 'transfer', monthly_limit: n }, '') : server.act('/api/budget-limits/transfer', 'DELETE', null, ''))) return;
    } else {
      const next = { ...local, [c]: n || undefined };
      setLocal(next);
      try { localStorage.setItem(BUDGET_KEY, JSON.stringify(next)); } catch { /* storage can be blocked */ }
    }
    toast(n ? tr('✓ Ліміт встановлено', '✓ Limit set') : tr('✓ Ліміт видалено', '✓ Limit removed'));
    setEdit(null);
  };
  return (
    <div className="cb-cols">
      <Section title={tr('Витрати за місяць', 'Spending this month')}>
        <div className="cb-panel">
          {ROWS.map(c => {
            const s = spent[c] || 0, l = limit(c);
            return (
              <button key={c} type="button" className="cb-row has-ico" onClick={() => setEdit(c)}>
                <span className="cb-row-ico"><Icon n={CATS[c].icon} /></span>
                <span className="cb-row-main">
                  <span className="cb-between"><b>{catName(c)}</b><span><Money v={s} />{l > 0 && <small style={{ display: 'inline' }}> / <Money v={l} /></small>}</span></span>
                  {(l > 0 || s > 0) && <Bar pct={l > 0 ? s / l * 100 : s / most * 100} over={l > 0 && s > l} />}
                </span>
                {!l && <span className="cb-limit">{tr('Ліміт', 'Limit')}</span>}
              </button>
            );
          })}
        </div>
      </Section>
      <div className="cb-stack">
        <Section title={tr('Рух коштів', 'Money in and out')}><div className="cb-panel cb-pad"><Months rows={analytics?.monthly ?? []} /></div></Section>
        {tips.length > 0 && <Section title={tr('Цей місяць', 'This month')}><div className="cb-panel">{tips.map(x => <p key={x} className="cb-tip">{x}</p>)}</div></Section>}
      </div>
      {edit && <AmountSheet title={catName(edit)} label={tr('Ліміт на місяць, TAX', 'Monthly limit, TAX')} action={tr('Встановити ліміт', 'Set the limit')} busy={server.busy} onClose={() => setEdit(null)} onSave={n => save(edit, n)}
        extra={limit(edit) > 0 ? <button type="button" className="cb-link" style={{ justifySelf: 'start' }} onClick={() => save(edit, 0)}>{tr('Прибрати ліміт', 'Remove the limit')}</button> : undefined} />}
    </div>
  );
}

// ── Recurring payments ──
interface Recurring { id: number; title: string; amount: number; frequency: string; next_run_date?: string; is_active: boolean; last?: { status: string; date: string; hint: string } | null }
const FREQ: [string, string, string][] = [['daily', 'Щодня', 'Daily'], ['weekly', 'Щотижня', 'Weekly'], ['biweekly', 'Раз на 2 тижні', 'Every 2 weeks'], ['monthly', 'Щомісяця', 'Monthly'], ['quarterly', 'Щокварталу', 'Quarterly']];

function Regular() {
  const { rows, busy, act } = useList<Recurring>('/api/recurring-transactions');
  const [make, setMake] = useState(false);
  const freq = (k: string) => { const f = FREQ.find(x => x[0] === k); return f ? tr(f[1], f[2]) : k; };
  const phone = useLayout() !== 'desktop';
  const create: Save = b => act('/api/recurring-transactions', 'POST', b, tr('Регулярний платіж створено ✓', 'Recurring payment created ✓'));
  return (
    <Split title={tr('Новий платіж', 'New payment')} form={<RegularForm busy={busy} onSave={create} />}>
    <Section title={tr('Мої платежі', 'My payments')} action={phone && !!rows?.length && <Add label={tr('Новий', 'New')} onClick={() => setMake(true)} />}>
      <Empty rows={rows} label={tr('Регулярних платежів немає', 'No recurring payments')} icon="repeat" hint={tr('Оренда, підписки, зв’язок: списуються самі', 'Rent, subscriptions, phone: paid by themselves')} go={phone ? [tr('Новий платіж', 'New payment'), () => setMake(true)] : undefined} />
      {!!rows?.length && <div className="cb-panel">{rows.map(r => (
        <div key={r.id} className="cb-row has-ico cb-reg">
          <span className="cb-row-ico"><Icon n="repeat" /></span>
          <span className="cb-row-main"><b>{r.title}</b><small>{freq(r.frequency)}{r.is_active && r.next_run_date ? ` · ${tr('далі', 'next')} ${day(r.next_run_date)}` : ''}</small>
            {r.last?.status === 'done' && <small>{tr('Списано', 'Paid')} {day(r.last.date)}</small>}
            {r.last && ['failed', 'pending'].includes(r.last.status) && r.last.hint && <small className="cb-bad">{day(r.last.date)}: {r.last.hint}</small>}</span>
          <span className="cb-row-end"><Money v={r.amount} /></span>
          <Switch on={!!r.is_active} label={r.title} disabled={busy} onChange={v => act(`/api/recurring-transactions/${r.id}/toggle`, 'PATCH', { is_active: v }, '')} />
          <button type="button" className="cb-ico" aria-label={`${tr('Видалити', 'Delete')}: ${r.title}`} disabled={busy} onClick={() => act(`/api/recurring-transactions/${r.id}`, 'DELETE', null, tr('Платіж видалено', 'Payment removed'))}><Icon n="close" size={18} /></button>
        </div>
      ))}</div>}
      {make && <Sheet title={tr('Регулярний платіж', 'Recurring payment')} onClose={() => setMake(false)}><RegularForm focus busy={busy} onSave={async b => { const ok = await create(b); if (ok) setMake(false); return ok; }} /></Sheet>}
    </Section>
    </Split>
  );
}
function RegularForm({ busy, onSave, focus }: { busy: boolean; onSave: Save; focus?: boolean }) {
  const { t } = usePreferences();
  const today = new Date().toLocaleDateString('sv-SE');
  const blank = { title: '', amount: '', to: '', frequency: 'monthly', date: today };
  const [f, setF] = useState(blank);
  const set = (k: keyof typeof f) => (e: React.ChangeEvent<HTMLInputElement | HTMLSelectElement>) => setF({ ...f, [k]: e.target.value });
  return (
    <form className="cb-form" onSubmit={async e => { e.preventDefault(); if (await onSave({ title: f.title.trim(), amount: toAmount(f.amount), tx_type: 'transfer', recipient_account: f.to.trim(), frequency: f.frequency, next_run_date: f.date })) setF(blank); }}>
      <Field label={tr('Назва', 'Name')}><input className="cb-in" autoFocus={focus} value={f.title} maxLength={80} onChange={set('title')} /></Field>
      <Field label={tr('Сума, TAX', 'Amount, TAX')}><input className="cb-in" inputMode="decimal" value={f.amount} onChange={set('amount')} /></Field>
      <Field label={t('transfer_account_number')}><input className="cb-in" value={f.to} autoComplete="off" onChange={set('to')} /></Field>
      <Field label={tr('Як часто', 'How often')}><select className="cb-in" value={f.frequency} onChange={set('frequency')}>{FREQ.map(([k, uk, en]) => <option key={k} value={k}>{tr(uk, en)}</option>)}</select></Field>
      <Field label={tr('Перший платіж', 'First payment')}><input className="cb-in" type="date" min={today} required value={f.date} onChange={set('date')} /></Field>
      <button className="cb-btn main full" disabled={busy || !f.title.trim() || !f.to.trim() || !(toAmount(f.amount) > 0)}>{tr('Створити', 'Create')}</button>
    </form>
  );
}

// ── Currency exchange: the same wallets and rates the iPhone app uses ──
interface Wallet { id: number; currency: string; balance: number; iban: string; iban_pretty: string }
interface Rate { currency: string; bid: number; ask: number }
interface Quote { from: string; to: string; from_amount: number; to_amount: number; rate: number }

function Exchange() {
  const { toast, refreshDashboard } = useApp();
  const [wallets, setWallets] = useState<Wallet[]>([]);
  const [rates, setRates] = useState<Rate[]>([]);
  const [from, setFrom] = useState('TAX'); const [to, setTo] = useState('EUR');
  const [v, setV] = useState(''); const [quote, setQuote] = useState<Quote | null>(null); const [busy, setBusy] = useState(false); const [err, setErr] = useState('');
  const load = useCallback(() => apiRequest<{ accounts: Wallet[] }>('/api/fx/accounts').then(d => setWallets(d.accounts)).catch(e => toast((e as Error).message)), []);
  useEffect(() => { load(); apiRequest<{ rates: Rate[] }>('/api/fx/rates').then(d => setRates(d.rates)).catch(() => {}); }, [load]);
  const n = toAmount(v);
  useEffect(() => {
    setQuote(null); setErr('');
    if (!(n > 0)) return;
    let live = true;
    const id = window.setTimeout(() => {
      apiRequest<Quote>(`/api/fx/quote?from=${from}&to=${to}&amount=${n}`).then(q => { if (live) setQuote(q); }).catch(e => { if (live) setErr((e as Error).message); });
    }, 250);
    return () => { live = false; window.clearTimeout(id); };
  }, [from, to, n]);
  const have = wallets.find(w => w.currency === from)?.balance ?? 0;
  const codes = ['TAX', ...rates.map(r => r.currency)];
  const pickFrom = (c: string) => { setFrom(c); if (c === to) setTo(from); };
  const pickTo = (c: string) => { setTo(c); if (c === from) setFrom(to); };
  const swap = async (e: React.FormEvent) => {
    e.preventDefault(); setBusy(true); setErr('');
    try {
      const r = await apiRequest<Quote>('/api/fx/exchange', { method: 'POST', body: JSON.stringify({ from, to, amount: n }) });
      toast(`+ ${r.to_amount.toFixed(2).replace('.', ',')} ${r.to}`); setV(''); await load(); refreshDashboard();
    } catch (x) { setErr((x as Error).message); } finally { setBusy(false); }
  };
  const tax = quote?.from === 'TAX' && quote.to_amount > 0;   // a rate reads as TAX for one unit of the currency
  const copy = (w: Wallet) => navigator.clipboard?.writeText(w.iban).then(() => toast(tr('IBAN скопійовано', 'IBAN copied'))).catch(() => {});
  const select = (value: string, on: (c: string) => void, label: string) => <select className="cb-in auto" value={value} onChange={e => on(e.target.value)} aria-label={label}>{codes.map(c => <option key={c}>{c}</option>)}</select>;
  return (
    <div className="cb-cols">
      <div className="cb-stack">
        <form className="cb-panel cb-fx" onSubmit={swap}>
          <div className="cb-fx-side">
            <div className="cb-between"><label htmlFor="fx-sum">{tr('Віддаєте', 'You give')}</label><button type="button" className="cb-link" onClick={() => setV(String(have).replace('.', ','))}>{tr('є', 'you have')} <Money v={have} /></button></div>
            <div className="cb-fx-row"><input id="fx-sum" className="cb-num" inputMode="decimal" value={v} placeholder="0" onChange={e => setV(e.target.value.replace(/[^\d.,\s]/g, ''))} />{select(from, pickFrom, tr('Віддаєте', 'You give'))}</div>
          </div>
          <button type="button" className="cb-fx-swap" aria-label={tr('Поміняти місцями', 'Swap the currencies')} onClick={() => pickFrom(to)}><Icon n="transfer" /></button>
          <div className="cb-fx-side">
            <div className="cb-between"><span>{tr('Отримуєте', 'You get')}</span>{quote && quote.from_amount > 0 && <span className="cb-num">1 {tax ? quote.to : quote.from} = {(tax ? quote.from_amount / quote.to_amount : quote.to_amount / quote.from_amount).toFixed(2).replace('.', ',')} {tax ? quote.from : quote.to}</span>}</div>
            <div className="cb-fx-row"><output htmlFor="fx-sum" className="cb-num">{quote ? <Money v={quote.to_amount} /> : '0'}</output>{select(to, pickTo, tr('Отримуєте', 'You get'))}</div>
          </div>
          {err && <p className="cb-err" role="alert">{err}</p>}
          <button className="cb-btn main full" disabled={busy || !quote || n > have}>{n > have ? tr('Недостатньо коштів', 'Not enough money') : tr('Обміняти', 'Exchange')}</button>
        </form>
        <Section title={tr('Рахунки', 'Accounts')}>
          <div className="cb-panel">{wallets.map(w => <Row key={w.currency} lead={<span className="cb-row-ico">{w.currency}</span>} title={<Money v={w.balance} />} sub={w.iban_pretty} end={<button type="button" className="cb-ico" onClick={() => copy(w)} aria-label={`${tr('Копіювати IBAN', 'Copy the IBAN')} ${w.currency}`}><Icon n="copy" size={18} /></button>} />)}</div>
        </Section>
      </div>
      <Section title={tr('Курси', 'Rates')}>
        <div className="cb-panel cb-pad" style={{ paddingTop: 8, paddingBottom: 8 }}>
          <table style={{ width: '100%', borderCollapse: 'collapse' }}>
            <thead><tr style={{ fontSize: 14, color: 'var(--mut)' }}>{['', tr('Продаєте', 'You sell'), tr('Купуєте', 'You buy')].map((h, i) => <th key={i} style={{ fontWeight: 400, textAlign: i ? 'right' : 'left', padding: '8px 0' }}>{h}</th>)}</tr></thead>
            <tbody>{rates.map(r => <tr key={r.currency} style={{ borderTop: '1px solid var(--line)' }}><th scope="row" style={{ textAlign: 'left', padding: '11px 0' }}>{r.currency}</th>{[r.bid, r.ask].map((x, i) => <td key={i} className="cb-num" style={{ textAlign: 'right' }}>{x.toFixed(2).replace('.', ',')}</td>)}</tr>)}</tbody>
          </table>
        </div>
      </Section>
    </div>
  );
}
