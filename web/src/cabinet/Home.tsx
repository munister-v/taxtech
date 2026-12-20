import React, { useEffect, useState } from 'react';
import { CARD_VARIANTS, DESIGN_TO_VARIANT, PremiumCard, apiCardToData, apiRequest, fmtDateLabel, fmtTime, useApp, useBankData, useLayout, usePreferences, type TxItem } from '../core';
import { tr } from '../appI18n';
import { CATS, catName, catOf, txTitle } from './data';
import { Bar, Icon, Money, Row, Section } from './ui';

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
interface Product { id: number; amount?: number; balance_remaining?: number; interest_rate: number; status: string }
const list = <X,>(url: string, set: (x: X[]) => void) => apiRequest<X[] | { accounts: X[] }>(url).then(d => set(Array.isArray(d) ? d : d.accounts)).catch(() => {});

export default function Home() {
  const { account, cards, transactions, user, openTransfer, goTo, toast } = useApp();
  const { analytics } = useBankData();
  const { t } = usePreferences();
  const phone = useLayout() !== 'desktop';
  const [hidden, setHidden] = useState(() => localStorage.getItem('tt-balance-hidden') === '1');
  const hide = () => setHidden(h => { localStorage.setItem('tt-balance-hidden', h ? '0' : '1'); return !h; });
  const [wallets, setWallets] = useState<Wallet[]>([]);
  const [deposits, setDeposits] = useState<Product[]>([]);
  const [loans, setLoans] = useState<Product[]>([]);
  const balance = Number(account?.balance ?? 0);
  useEffect(() => { list('/api/fx/accounts', setWallets); list('/api/deposits', setDeposits); list('/api/credits', setLoans); }, [balance]);

  const open = cards.filter(c => c.status !== 'closed');
  const main = open.find(c => c.is_primary) ?? open[0];
  const last4 = (main?.masked_number || '').slice(-4);
  const month = analytics?.current_month;
  const inn = month?.total_in ?? 0, out = month?.total_out ?? 0, top = Math.max(inn, out, 1);
  const recent = [...transactions].sort((a, b) => b.created_at.localeCompare(a.created_at)).slice(0, phone ? 5 : 8);
  const sum = (v: number, sign?: 'in' | 'out') => (hidden ? '••••' : <Money v={v} sign={sign} />);
  const saved = deposits.filter(d => d.status === 'active' || d.status === 'matured'), owed = loans.filter(c => c.status !== 'closed');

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
        {!phone && <button type="button" className="cb-btn" onClick={() => goTo('finance', 'exchange')}><Icon n="exchange" />{tr('Обміняти', 'Exchange')}</button>}
      </div>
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
  const cardTile = main && (phone
    ? <div className="cb-panel"><Row lead={<CardThumb design={main.design} />} title={tr('Головна картка', 'Main card')} sub={`•• ${last4}`} go onClick={() => goTo('cards')} /></div>
    : <section className="cb-panel" style={{ padding: 20 }}>
        <button type="button" className="cb-cardbtn" onClick={() => goTo('cards')} aria-label={`${tr('Картки', 'Cards')} •• ${last4}`}><PremiumCard {...apiCardToData(main, (user?.full_name || '').toUpperCase())} /></button>
      </section>);
  const others = wallets.filter(w => w.currency !== 'TAX');
  const products = others.length + saved.length + owed.length > 0 && (
    <Section title={tr('Мої продукти', 'My products')}>
      <div className="cb-panel">
        {others.map(w => <Row key={w.currency} title={`${tr('Рахунок', 'Account')} ${w.currency}`} sub={w.iban_pretty} end={sum(w.balance)} onClick={() => goTo('finance', 'exchange')} />)}
        {saved.map(d => <Row key={`d${d.id}`} title={t('dep_title')} sub={`${d.interest_rate}%`} end={sum(d.amount ?? 0)} onClick={() => goTo('finance', 'savings')} />)}
        {owed.map(c => <Row key={`c${c.id}`} title={tr('Кредит', 'Loan')} sub={`${c.interest_rate}%`} end={sum(-(c.balance_remaining ?? 0))} onClick={() => goTo('finance', 'loans')} />)}
      </div>
    </Section>
  );
  const monthTile = (
    <Section title={tr('Цей місяць', 'This month')}>
      <div className="cb-panel cb-pad cb-flow">
        <div className="in"><div><span>{t('filter_income')}</span>{sum(inn, 'in')}</div><Bar pct={inn / top * 100} /></div>
        <div><div><span>{t('filter_outcome')}</span>{sum(out, 'out')}</div><Bar pct={out / top * 100} /></div>
      </div>
      <button type="button" className="cb-foot" onClick={() => goTo('finance', 'budget')}>{tr('Бюджет', 'Budget')}</button>
    </Section>
  );
  return (
    <div className="cb-page">
      {phone
        ? <div className="cb-stack">{accountTile}{cardTile}{operations}{products}{monthTile}</div>
        : <div className="cb-cols"><div className="cb-stack">{accountTile}{operations}</div><div className="cb-stack">{cardTile}{products}{monthTile}</div></div>}
    </div>
  );
}

export function CardThumb({ design, number, small = true }: { design?: string; number?: string; small?: boolean }) {
  const v = cardFace(design);
  return <span className={`cb-mini${small ? ' s' : ''}`} style={{ background: v.image ? `url(${v.image}) center/cover` : v.bg }}>{number && <em style={{ color: v.text, textShadow: v.image ? undefined : 'none' }}>{number}</em>}</span>;
}
export const cardFace = (design?: string) => CARD_VARIANTS[DESIGN_TO_VARIANT[String(design || 'gold').toLowerCase()] ?? 'gold'];
