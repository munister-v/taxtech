import React, { useEffect, useRef, useState } from 'react';
import { CARD_VARIANTS, DESIGN_TO_VARIANT, PremiumCard, apiCardToData, apiRequest, type CardInfo, fmtDateLabel, fmtTime, useApp, useBankData, useLayout, usePreferences, type TxItem } from '../core';
import { tr } from '../appI18n';
import { CATS, catName, catOf, longDay, monthStart, spendByCat, txDate, txTitle } from './data';
import Receive from './Receive';
import { Icon, Money, Months, Row, Section } from './ui';

export function TxRow({ tx, onClick, day }: { key?: React.Key; tx: TxItem; onClick?: () => void; day?: boolean }) {
  const { lang } = usePreferences();
  const time = fmtTime(tx.created_at, lang);
  return (
    <Row
      icon={CATS[catOf(tx)].icon} title={txTitle(tx)} onClick={onClick}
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
  const recent = [...transactions].sort((a, b) => b.created_at.localeCompare(a.created_at)).slice(0, phone ? 5 : 7);
  const sum = (v: number, sign?: 'in' | 'out') => (hidden ? '••••' : <Money v={v} sign={sign} />);
  const saved = deposits.filter(d => d.status === 'active' || d.status === 'matured'), owed = loans.filter(c => c.status !== 'closed');
  const add = (xs: number[]) => xs.reduce((s, x) => s + Number(x || 0), 0);
  const many = (title: string, n: number) => (n > 1 ? `${title} · ${n}` : title);

  const copy = () => {
    if (account?.account_number) navigator.clipboard?.writeText(account.account_number).then(() => toast(tr('Номер рахунку скопійовано', 'Account number copied'))).catch(() => {});
  };

  const accountTile = (
    <section className="cb-panel cb-acct">
      <div className="cb-acct-top">
        <div>
          <small>{tr('Рахунок', 'Account')}</small>
          {account?.account_number && <button type="button" className="cb-acc" onClick={copy} aria-label={`${t('dk_copy_account')} ${account.account_number}`}><span className="cb-num">{account.account_number}</span><Icon n="copy" size={16} /></button>}
        </div>
        <button type="button" className="cb-ico" style={{ margin: '-6px -8px 0 0' }} onClick={hide} aria-pressed={hidden} aria-label={hidden ? tr('Показати баланс', 'Show the balance') : tr('Сховати баланс', 'Hide the balance')}><Icon n={hidden ? 'eyeOff' : 'eye'} /></button>
      </div>
      <div className="cb-bal cb-num">{hidden ? '••••••' : <Money v={balance} />}<small>TAX</small></div>
      <div className="cb-acts">
        <button type="button" className="cb-btn main" onClick={() => openTransfer('by_account')}><Icon n="send" />{tr('Переказати', 'Transfer')}</button>
        <button type="button" className="cb-btn" onClick={() => openTransfer('topup')}><Icon n="topup" />{t('quick_topup')}</button>
        {!phone && <button type="button" className="cb-btn" onClick={() => setRecv(true)}><Icon n="qr" />{tr('Отримати', 'Get paid')}</button>}
      </div>
      {open.length > 0 && (
        <div className="cb-acct-cards">
          {open.slice(0, phone ? 1 : 3).map(c => (
            <button key={c.id} type="button" onClick={() => goTo('cards')}>
              <CardThumb design={c.design} /><span><b className="cb-num">•• {(c.masked_number || '').slice(-4)}</b><small>{c.status === 'blocked' ? t('card_frozen_status') : c.is_primary ? tr('Головна картка', 'Main card') : t('card_virtual')}</small></span>
            </button>
          ))}
        </div>
      )}
    </section>
  );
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
  const top = cats.slice(0, 4), rest = spentAll - top.reduce((s, x) => s + x.sum, 0);
  const tone = ['#2c3424', '#7f9a24', '#c9da4f', '#a9b48a', '#dfe3c8'];
  const spent = spentAll > 0 && (
    <Section title={tr('Витрати цього місяця', 'Spent this month')}>
      <div className="cb-panel cb-pad cb-spent">
        <div className="cb-spent-top"><b className="cb-num">{sum(spentAll)}</b><small>TAX</small></div>
        <div className="cb-spent-bar" aria-hidden="true">
          {top.map((x, i) => <i key={x.cat} style={{ flexGrow: x.sum, background: tone[i] }} />)}
          {rest > 0 && <i style={{ flexGrow: rest, background: tone[4] }} />}
        </div>
        <ul>
          {top.map((x, i) => (
            <li key={x.cat}><button type="button" onClick={() => goTo('operations')}>
              <span className="cb-spent-dot" style={{ background: tone[i] }} /><Icon n={CATS[x.cat].icon} size={18} />
              <span>{catName(x.cat)}</span><small>{Math.round(x.sum / spentAll * 100)}%</small><b className="cb-num">{sum(x.sum)}</b>
            </button></li>
          ))}
        </ul>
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
  // Phone: the lime top runs on from the header, the main card sits across its edge, sections follow as soft tiles.
  const hour = new Date().getHours();
  const hello = t(hour < 5 ? 'greeting_night' : hour < 12 ? 'greeting_morning' : hour < 18 ? 'greeting_day' : 'greeting_evening');
  const first = (user?.full_name || '').trim().split(/\s+/)[0];
  const main = open[0];
  const quick: { icon: Parameters<typeof Icon>[0]['n']; label: string; run: () => void }[] = [
    { icon: 'qr', label: tr('Отримати', 'Get paid'), run: () => setRecv(true) },
    { icon: 'exchange', label: tr('Обміняти', 'Exchange'), run: () => goTo('finance', 'exchange') },
    { icon: 'deposit', label: tr('Заощадження', 'Savings'), run: () => goTo('finance', 'savings') },
    { icon: 'pin', label: 'Roma Live', run: () => { location.href = '/roma'; } },
  ];
  const phoneHome = (
    <>
      <section className="ph-hero">
        <button type="button" className="ph-hi" onClick={() => goTo('profile')}><small>{hello}</small><b>{first || tr('Профіль', 'Profile')}<Icon n="right" size={18} /></b></button>
        <div className="ph-acc">
          {account?.account_number && <button type="button" onClick={copy} aria-label={`${t('dk_copy_account')} ${account.account_number}`}>{tr('Рахунок', 'Account')} <span className="cb-num">{account.account_number}</span><Icon n="copy" size={15} /></button>}
          <button type="button" className="ph-eye" onClick={hide} aria-pressed={hidden} aria-label={hidden ? tr('Показати баланс', 'Show the balance') : tr('Сховати баланс', 'Hide the balance')}><Icon n={hidden ? 'eyeOff' : 'eye'} size={19} /></button>
        </div>
        <div className="ph-bal cb-num">{hidden ? '••••••' : <CountUp v={balance} />}<small>TAX</small></div>
        {!hidden && net !== 0 && <button type="button" className={`ph-net${net < 0 ? ' down' : ''}`} onClick={() => goTo('operations')}>
          <Icon n={net < 0 ? 'topup' : 'up'} size={14} /><span className="cb-num">{net > 0 ? '+' : '−'}<Money v={Math.abs(net)} /></span>{tr('за місяць', 'this month')}
        </button>}
        <div className="ph-acts">
          <button type="button" className="ph-btn dark" onClick={() => openTransfer('by_account')}><Icon n="send" />{tr('Переказати', 'Transfer')}</button>
          <button type="button" className="ph-btn" onClick={() => openTransfer('topup')}><Icon n="topup" />{t('quick_topup')}</button>
        </div>
      </section>
      <div className="ph-cardbay">
        {main
          ? <BigCard card={main} name={user?.full_name} onClick={() => goTo('cards')} />
          : <button type="button" className="ph-card ph-card-new" onClick={() => goTo('cards', 'new')}><Icon n="plus" size={26} /><b>{tr('Випустіть картку', 'Issue a card')}</b></button>}
      </div>
      <nav className="ph-quick" aria-label={tr('Швидкі дії', 'Quick actions')}>
        {quick.map(q => <button key={q.label} type="button" onClick={q.run}><span><Icon n={q.icon} size={22} /></span>{q.label}</button>)}
      </nav>
      <div className="cb-stack ph-flow">{operations}{spent}{chart}{upcoming}{products}{flow}</div>
    </>
  );
  return (
    <div className={`cb-page${phone ? ' ph-home' : ''}`}>
      {phone
        ? phoneHome
        : <div className="cb-cols"><div className="cb-stack">{accountTile}{operations}</div><div className="cb-stack">{chart}{spent}{flow}{upcoming}{products}</div></div>}
      {recv && <Receive onClose={() => setRecv(false)} />}
    </div>
  );
}

function Trend({ rows, hidden }: { rows: { day: string; balance: number }[]; hidden: boolean }) {
  const { lang } = usePreferences();
  const W = 320, H = 96, P = 4;
  const vals = rows.map(r => Number(r.balance) || 0);
  const lo = Math.min(...vals), hi = Math.max(...vals), span = hi - lo || 1;
  const pts = vals.map((v, i) => [P + (i * (W - 2 * P)) / (vals.length - 1), P + (H - 2 * P) * (1 - (v - lo) / span)] as const);
  const line = pts.map(([x, y], i) => `${i ? 'L' : 'M'}${x.toFixed(1)},${y.toFixed(1)}`).join('');
  const first = vals[0], last = vals[vals.length - 1], diff = last - first;
  const day = (d: string) => fmtDateLabel(d, lang);
  return (
    <figure className="cb-trend">
      <figcaption>
        <span><small>{day(rows[0].day)}</small>{hidden ? '••••' : <Money v={first} />}</span>
        <b className={diff >= 0 ? 'cb-plus' : ''}>{hidden ? '' : <Money v={diff} sign={diff >= 0 ? 'in' : 'out'} />}</b>
        <span style={{ textAlign: 'right' }}><small>{day(rows[rows.length - 1].day)}</small>{hidden ? '••••' : <Money v={last} />}</span>
      </figcaption>
      <svg viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="none" role="img" aria-label={tr('Баланс, 30 днів', 'Balance, 30 days')}>
        <defs><linearGradient id="cb-trend-fill" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#c9da4f" stopOpacity=".55" /><stop offset="1" stopColor="#c9da4f" stopOpacity="0" /></linearGradient></defs>
        <path d={`${line}L${W - P},${H}L${P},${H}Z`} fill="url(#cb-trend-fill)" />
        <path d={line} fill="none" stroke="#4f6a1f" strokeWidth="2" vectorEffect="non-scaling-stroke" strokeLinejoin="round" />
        <circle cx={pts[pts.length - 1][0]} cy={pts[pts.length - 1][1]} r="3.5" fill="#2c3424" />
      </svg>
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
  return <Money v={Math.round(x * 100) / 100} />;
}

/** The main card, drawn exactly as on the Cards screen, lifted onto the lime top. */
function BigCard({ card, name, onClick }: { card: CardInfo; name?: string; onClick: () => void }) {
  return (
    <button type="button" className="ph-card" onClick={onClick} aria-label={`${tr('Картка', 'Card')} •• ${(card.masked_number || '').slice(-4)}`} style={card.status === 'blocked' ? { opacity: .55 } : undefined}>
      <PremiumCard {...apiCardToData(card, (name || 'TAXTECH').toUpperCase())} />
    </button>
  );
}

export function CardThumb({ design, number, small = true }: { design?: string; number?: string; small?: boolean }) {
  const v = cardFace(design);
  return <span className={`cb-mini${small ? ' s' : ''}`} style={{ background: v.image ? `url(${v.image}) center/cover` : v.bg }}>{!small && <i className="cb-mini-chip" />}{number && <em style={{ color: v.text, textShadow: v.image ? undefined : 'none' }}>{number}</em>}</span>;
}
export const cardFace = (design?: string) => CARD_VARIANTS[DESIGN_TO_VARIANT[String(design || 'gold').toLowerCase()] ?? 'gold'];
