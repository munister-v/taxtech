import React, { useEffect, useRef, useState } from 'react';
import { apiRequest, fmtDateLabel, fmtTime, useApp, useBankData, useLayout, usePreferences, type TxItem } from '../core';
import { tr } from '../appI18n';
import { CATS, catName, catOf, longDay, monthStart, spendByCat, txDate, txTitle } from './data';
import Mosaic from './Mosaic';
import { BigSum, Deck, NightCity } from './Night';
import Receive from './Receive';
import { Icon, Money, Months, Row, Section } from './ui';

export function TxRow({ tx, onClick, day }: { key?: React.Key; tx: TxItem; onClick?: () => void; day?: boolean }) {
  const { lang } = usePreferences();
  const time = fmtTime(tx.created_at, lang);
  return (
    <Row
      icon={CATS[catOf(tx)].icon} title={txTitle(tx)} onClick={onClick} plus={tx.direction === 'in'}
      sub={[day ? fmtDateLabel(tx.created_at, lang) : time, tx.note || (catName(catOf(tx)) === txTitle(tx) ? '' : catName(catOf(tx)))].filter(Boolean).join(' · ')}
      end={<Money v={tx.amount} sign={tx.direction === 'in' ? 'in' : 'out'} />}
    />
  );
}

interface Wallet { currency: string; balance: number; iban_pretty: string }
interface Deposit { id: number; amount: number; interest_rate: number; status: string }
interface Loan { id: number; balance_remaining: number; monthly_payment: number; next_payment_date: string; status: string }
interface Goal { id: number; title: string; target_amount: number; current_amount: number }
interface Regular { id: number; title: string; amount: number; next_run_date?: string; is_active: boolean | number }
const list = <X,>(url: string, set: (x: X[]) => void) => apiRequest<X[] | { accounts: X[] }>(url).then(d => set(Array.isArray(d) ? d : d.accounts)).catch(() => {});

export default function Home() {
  const { account, cards, transactions, openTransfer, goTo, toast, user } = useApp();
  const { analytics } = useBankData();
  const { t } = usePreferences();
  const phone = useLayout() !== 'desktop';
  const [hidden, setHidden] = useState(() => localStorage.getItem('tt-balance-hidden') === '1');
  const hide = () => setHidden(h => { localStorage.setItem('tt-balance-hidden', h ? '0' : '1'); return !h; });
  const [wallets, setWallets] = useState<Wallet[]>([]);
  const [deposits, setDeposits] = useState<Deposit[]>([]);
  const [loans, setLoans] = useState<Loan[]>([]);
  const [goals, setGoals] = useState<Goal[]>([]);
  const [regular, setRegular] = useState<Regular[]>([]);
  const [trend, setTrend] = useState<{ day: string; balance: number }[]>([]);
  const [recv, setRecv] = useState(false);
  const balance = Number(account?.balance ?? 0);
  useEffect(() => {
    list('/api/fx/accounts', setWallets); list('/api/deposits', setDeposits); list('/api/credits', setLoans);
    list('/api/savings-goals', setGoals); list('/api/recurring-transactions', setRegular);
    apiRequest<{ day: string; balance: number }[]>('/api/analytics/balance-history?days=30').then(d => {
      const rows = Array.isArray(d) ? d : [];
      const first = rows.findIndex(x => Number(x.balance) !== 0);   // a new account: start a day before the first money
      setTrend(first > 0 ? rows.slice(first - 1) : rows);
    }).catch(() => {});
  }, [balance]);

  const open = cards.filter(c => c.status !== 'closed').sort((a, b) => Number(!!b.is_primary) - Number(!!a.is_primary));
  const recent = [...transactions].sort((a, b) => b.created_at.localeCompare(a.created_at)).slice(0, phone ? 5 : 8);
  const sum = (v: number, sign?: 'in' | 'out') => (hidden ? '••••' : <Money v={v} sign={sign} />);
  const saved = deposits.filter(d => d.status === 'active' || d.status === 'matured'), owed = loans.filter(c => c.status !== 'closed');
  const add = (xs: number[]) => xs.reduce((s, x) => s + Number(x || 0), 0);
  const many = (title: string, n: number) => (n > 1 ? `${title} · ${n}` : title);

  const copy = () => {
    if (account?.account_number) navigator.clipboard?.writeText(account.account_number).then(() => toast(tr('Номер рахунку скопійовано', 'Account number copied'))).catch(() => {});
  };

  const operations = recent.length ? (
    <Section title={tr('Останні операції', 'Recent operations')}>
      <div className="cb-panel">{recent.map(tx => <TxRow key={tx.id} tx={tx} day onClick={() => goTo('operations', String(tx.id))} />)}</div>
      <button type="button" className="cb-foot" onClick={() => goTo('operations')}>{tr('Усі операції', 'All operations')}</button>
    </Section>
  ) : (
    <Section title={tr('З чого почати', 'Where to start')}>
      <div className="cb-panel">
        <Row icon="topup" title={tr('Поповніть рахунок', 'Top up the account')} go onClick={() => openTransfer('topup')} />
        <Row icon="card" title={tr('Випустіть картку', 'Issue a card')} go onClick={() => goTo('cards', 'new')} />
        <Row icon="send" title={tr('Зробіть переказ', 'Make a transfer')} go onClick={() => openTransfer('by_account')} />
      </div>
    </Section>
  );

  const others = wallets.filter(w => w.currency !== 'TAX');
  const products = (
    <Section title={tr('Мої продукти', 'My products')}>
      <div className="cb-panel">
        {others.map(w => <Row key={w.currency} lead={<span className="cb-row-ico">{w.currency}</span>} title={`${tr('Рахунок', 'Account')} ${w.currency}`} end={sum(w.balance)} onClick={() => goTo('finance', 'exchange')} />)}
        {saved.length > 0
          ? <Row icon="deposit" title={many(t('dep_title'), saved.length)} end={sum(add(saved.map(d => d.amount)))} onClick={() => goTo('finance', 'savings')} />
          : <Row icon="deposit" title={tr('Відкрити депозит', 'Open a deposit')} sub={tr('до 14% річних', 'up to 14% a year')} go onClick={() => goTo('finance', 'savings')} />}
        {goals.length > 0 && <Row icon="goal" title={many(tr('Цілі', 'Goals'), goals.length)} end={sum(add(goals.map(g => g.current_amount)))} onClick={() => goTo('finance', 'savings')} />}
        {owed.length > 0 && <Row icon="loan" title={many(tr('Кредити', 'Loans'), owed.length)} end={sum(-add(owed.map(c => c.balance_remaining)))} onClick={() => goTo('finance', 'loans')} />}
      </div>
    </Section>
  );

  // What leaves the account next: loan instalments and recurring payments, nearest first.
  const due = [
    ...owed.map(c => ({ key: `c${c.id}`, title: tr('Платіж за кредитом', 'Loan payment'), date: c.next_payment_date, amount: c.monthly_payment, icon: 'loan' as const, page: 'loans' })),
    ...regular.filter(r => r.is_active && r.next_run_date).map(r => ({ key: `r${r.id}`, title: r.title, date: String(r.next_run_date), amount: r.amount, icon: 'repeat' as const, page: 'regular' })),
  ].sort((a, b) => a.date.localeCompare(b.date)).slice(0, 4);
  const upcoming = due.length > 0 && (
    <Section title={tr('Найближчі платежі', 'Upcoming payments')}>
      <div className="cb-panel">{due.map(x => <Row key={x.key} icon={x.icon} title={x.title} sub={longDay(x.date, false)} end={sum(x.amount)} onClick={() => goTo('finance', x.page)} />)}</div>
    </Section>
  );
  // The balance over the last 30 days: one line, the first and the last figure, the change.
  const moved = trend.some(x => Number(x.balance) !== Number(trend[0]?.balance));
  const chart = trend.length > 1 && moved && (
    <Section title={tr('Баланс, 30 днів', 'Balance, 30 days')}>
      <div className="cb-panel cb-pad"><Trend rows={trend} hidden={hidden} /></div>
    </Section>
  );
  // Where the money went this month: one bar split by category, the biggest four named.
  const cats = spendByCat(transactions, monthStart());
  const net = transactions.filter(x => txDate(x) >= monthStart()).reduce((s, x) => s + (x.direction === 'in' ? x.amount : -x.amount), 0);
  const spentAll = cats.reduce((s, x) => s + x.sum, 0);
  const spent = spentAll > 0 && (
    <Section title={tr('Витрати цього місяця', 'Spent this month')} action={<b className="cb-num">{hidden ? '••••' : <Money v={spentAll} />}</b>}>
      <div className="cb-panel cb-spent">
        <Mosaic spend={cats} hidden={hidden} ratio={phone ? 1.12 : 1.02} onPick={() => goTo('operations')} />
      </div>
    </Section>
  );
  const months = analytics?.monthly ?? [];
  const flow = months.length > 0 && (
    <Section title={tr('Рух коштів', 'Money in and out')}>
      <div className="cb-panel cb-pad"><Months rows={months} hidden={hidden} /></div>
      <button type="button" className="cb-foot" onClick={() => goTo('finance', 'budget')}>{tr('Бюджет', 'Budget')}</button>
    </Section>
  );
  const hour = new Date().getHours();
  const hello = t(hour < 5 ? 'greeting_night' : hour < 12 ? 'greeting_morning' : hour < 18 ? 'greeting_day' : 'greeting_evening');
  const first = (user?.full_name || '').trim().split(/\s+/)[0];
  type Quick = { icon: Parameters<typeof Icon>[0]['n']; label: string; run: () => void };
  const quick: Quick[] = [
    { icon: 'topup', label: t('quick_topup'), run: () => openTransfer('topup') },
    { icon: 'qr', label: tr('Отримати', 'Get paid'), run: () => setRecv(true) },
    { icon: 'exchange', label: tr('Обміняти', 'Exchange'), run: () => goTo('finance', 'exchange') },
    { icon: 'pin', label: 'Roma Live', run: () => { location.href = '/roma'; } },
  ];
  const send = <button type="button" className="cb-btn main" onClick={() => openTransfer('by_account')}><Icon n="send" />{tr('Переказати', 'Transfer')}</button>;
  const eye = <button type="button" className="nt-eye" onClick={hide} aria-pressed={hidden} aria-label={hidden ? tr('Показати баланс', 'Show the balance') : tr('Сховати баланс', 'Hide the balance')}><Icon n={hidden ? 'eyeOff' : 'eye'} /></button>;
  const hero = (
    <section className="nt">
      <NightCity phone={phone} />
      <div className="nt-in">
        <div className="nt-say">
          <h1 className="nt-hi">{hello}{first ? `, ${first}` : ''}</h1>
          <div className="nt-bal"><span className="cb-num">{hidden ? '••••••' : <CountUp v={balance} />}</span><small>TAX</small>{eye}</div>
          <div className="nt-facts">
            {!hidden && net !== 0 && <button type="button" onClick={() => goTo('operations')}><span className="cb-num">{net > 0 ? '+' : '−'}<Money v={Math.abs(net)} /></span> {tr('за місяць', 'this month')}</button>}
            {account?.account_number && <button type="button" onClick={copy} aria-label={`${t('dk_copy_account')} ${account.account_number}`}><span className="cb-num">{account.account_number}</span><Icon n="copy" size={15} /></button>}
          </div>
          {!phone && <div className="nt-acts">{send}{quick.map(q => <button key={q.label} type="button" className="nt-btn" onClick={q.run}><Icon n={q.icon} />{q.label}</button>)}</div>}
        </div>
        <Deck cards={open} holder={(user?.full_name || 'TAXTECH').toUpperCase()} balance={balance} hidden={hidden} onOpen={() => goTo('cards')} onNew={() => goTo('cards', 'new')} />
      </div>
    </section>
  );
  return (
    <>
      {hero}
      <div className={`cb-page nt-page${phone ? ' ph-home' : ''}`}>
        {phone
          ? <><div className="nt-under">{send}<nav className="nt-quick" aria-label={tr('Швидкі дії', 'Quick actions')}>{quick.map(q => <button key={q.label} type="button" onClick={q.run}><i><Icon n={q.icon} size={22} /></i><span>{q.label}</span></button>)}</nav></div>
            <div className="cb-stack ph-flow">{operations}{spent}{chart}{upcoming}{products}{flow}</div></>
          : <div className="cb-cols"><div className="cb-stack">{operations}{chart}{flow}</div><div className="cb-stack">{spent}{upcoming}{products}</div></div>}
      </div>
      {recv && <Receive onClose={() => setRecv(false)} />}
    </>
  );
}

/** 30 days of the balance. Pointing at a day (or the arrow keys) shows its figure. */
function Trend({ rows, hidden }: { rows: { day: string; balance: number }[]; hidden: boolean }) {
  const { lang } = usePreferences();
  const [at, setAt] = useState<number | null>(null);
  const vals = rows.map(r => Number(r.balance) || 0), n = vals.length;
  const lo = Math.min(...vals), hi = Math.max(...vals), span = hi - lo || 1;
  const px = (i: number) => i / (n - 1) * 100, py = (v: number) => 6 + 88 * (1 - (v - lo) / span);
  const line = vals.map((v, i) => `${i ? 'L' : 'M'}${px(i).toFixed(2)},${py(v).toFixed(2)}`).join('');
  const cur = at ?? n - 1, diff = vals[n - 1] - vals[0];
  const point = (e: React.PointerEvent<HTMLDivElement>) => { const r = e.currentTarget.getBoundingClientRect(); setAt(Math.max(0, Math.min(n - 1, Math.round((e.clientX - r.left) / r.width * (n - 1))))); };
  return (
    <figure className="cb-trend">
      <figcaption>
        <span><small>{fmtDateLabel(rows[cur].day, lang)}</small><b className="cb-num">{hidden ? '••••' : <Money v={vals[cur]} />}</b></span>
        {!hidden && <Money v={diff} sign={diff >= 0 ? 'in' : 'out'} />}
      </figcaption>
      <div className="cb-trend-plot" tabIndex={0} role="slider" aria-label={tr('Баланс, 30 днів', 'Balance, 30 days')} aria-valuemin={0} aria-valuemax={n - 1} aria-valuenow={cur} aria-valuetext={`${fmtDateLabel(rows[cur].day, lang)}${hidden ? '' : `: ${Math.round(vals[cur])}`}`}
        onPointerMove={point} onPointerDown={point} onPointerLeave={() => setAt(null)} onBlur={() => setAt(null)}
        onKeyDown={e => { const d = e.key === 'ArrowLeft' ? -1 : e.key === 'ArrowRight' ? 1 : 0; if (d) { e.preventDefault(); setAt(Math.max(0, Math.min(n - 1, cur + d))); } }}>
        <svg viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true">
          <path d={`${line}L100,100L0,100Z`} fill="#c9da4f" opacity=".32" />
          <path d={line} fill="none" stroke="#4f6a1f" strokeWidth="2.5" vectorEffect="non-scaling-stroke" strokeLinejoin="round" strokeLinecap="round" />
        </svg>
        <i style={{ left: `${px(cur)}%`, top: `${py(vals[cur])}%` }} />
      </div>
      <div className="cb-trend-ends"><small>{fmtDateLabel(rows[0].day, lang)}</small><small>{fmtDateLabel(rows[n - 1].day, lang)}</small></div>
    </figure>
  );
}

// The balance runs up from zero the first time the home screen opens in a visit, then just shows.
let counted = false;
function CountUp({ v }: { v: number }) {
  const [x, setX] = useState(() => (counted || v <= 0 || matchMedia('(prefers-reduced-motion: reduce)').matches ? v : 0));
  const raf = useRef(0);
  useEffect(() => {
    if (x === v) { counted = true; return; }
    const from = x, t0 = performance.now(), len = 900;
    const step = (now: number) => {
      const k = Math.min(1, Math.max(0, (now - t0) / len)), e = 1 - Math.pow(1 - k, 3);
      setX(k < 1 ? from + (v - from) * e : v);
      if (k < 1) raf.current = requestAnimationFrame(step); else counted = true;
    };
    raf.current = requestAnimationFrame(step);
    // A background tab gets no frames: the real figure must still be there when the visitor looks.
    const done = window.setTimeout(() => { cancelAnimationFrame(raf.current); setX(v); counted = true; }, len + 150);
    return () => { cancelAnimationFrame(raf.current); window.clearTimeout(done); };
  }, [v]);
  return <BigSum v={Math.round(x * 100) / 100} />;
}
