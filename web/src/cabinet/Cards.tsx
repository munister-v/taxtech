import React, { useEffect, useState } from 'react';
import { CARD_DESIGN_OPTIONS, CARD_VARIANTS, DESIGN_TITLE_EN, apiRequest, persistSelectedCardIndex, readSelectedCardIndex, useApp, useBankData, useLayout, usePreferences, type CardInfo } from '../core';
import { tr } from '../appI18n';
import CardFace, { COLORS, backOf, lookOf, photoOf } from './CardFace';
import { Deck, NightCity } from './Night';
import { Field, Icon, Money, Row, Sheet, idem, toAmount } from './ui';

type Modal = 'pin' | 'design' | 'new' | 'topup' | 'close' | null;

export default function Cards() {
  const { t } = usePreferences();
  const { cards: all, account, user, toast, refreshDashboard, sub, goTo } = useApp();
  const { refresh } = useBankData();
  const cards = all.filter(c => c.status !== 'closed');
  const [at, setAt] = useState(readSelectedCardIndex);
  const idx = Math.min(at, Math.max(0, cards.length - 1));
  const card: CardInfo | undefined = cards[idx];
  const [modal, setModal] = useState<Modal>(null);
  const phone = useLayout() !== 'desktop';
  const [flipped, setFlipped] = useState(false);
  const [secret, setSecret] = useState<{ card_number: string; cvv: string } | null>(null);
  const [busy, setBusy] = useState(false);
  useEffect(() => { setFlipped(false); setSecret(null); persistSelectedCardIndex(idx); }, [idx, card?.id]);
  useEffect(() => { if (sub === 'new') setModal('new'); }, [sub]);
  const shut = () => { setModal(null); if (sub) goTo('cards'); };

  const run = async (path: string, init: RequestInit, done: string) => {
    if (!card) return;
    setBusy(true);
    try { await apiRequest(`/api/cards/${card.id}/${path}`, init); toast(done); shut(); refreshDashboard(); }
    catch (e) { toast((e as Error).message); } finally { setBusy(false); }
  };
  const flip = async () => {
    if (!card) return;
    if (flipped) { setFlipped(false); return; }
    setBusy(true);
    try { setSecret(await apiRequest(`/api/cards/${card.id}/reveal`)); setFlipped(true); }
    catch (e) { toast((e as Error).message); } finally { setBusy(false); }
  };

  const holder = (user?.full_name || 'TAXTECH').toUpperCase();
  const frozen = card?.status === 'blocked';
  const back = card ? backOf(card) : { bg: '#2c3424' };
  const last4 = (c: CardInfo) => (c.masked_number || '').slice(-4);

  return (
    <div className="cb-page">
      <div className="cb-head">
        <h1>{tr('Картки', 'Cards')}</h1>
        {card && <button type="button" className="cb-btn sm" onClick={() => setModal('new')}><Icon n="plus" size={18} />{tr('Нова картка', 'New card')}</button>}
      </div>
      {!card ? <div className="cb-bay none"><NightCity /><Deck cards={[]} holder="" balance={0} hidden={false} onOpen={() => setModal('new')} onNew={() => setModal('new')} /></div> : (
        <div className="cb-cards">
          <div style={{ minWidth: 0 }}>
            <div className="cb-bay">
              <NightCity />
              <div className="cb-flip">
                <div className={flipped ? 'on' : ''}>
                  <CardFace card={card} holder={holder} />
                  <CardBack bg={back.bg} image={back.image} expiry={card.expiry_display || ''} name={holder} last4={last4(card)} revealed={secret} toast={toast} />
                </div>
              </div>
              {cards.length > 1 && (
                <div className="cb-thumbs">
                  {cards.map((c, i) => <button key={c.id} type="button" aria-pressed={i === idx} aria-label={`•• ${last4(c)}`} onClick={() => setAt(i)}><CardFace card={c} mini /></button>)}
                </div>
              )}
            </div>
            <dl className="cb-kv cb-cardkv">
              <div><dt>{tr('Номер картки', 'Card number')}</dt><dd className="cb-num">•••• {last4(card)}</dd></div>
              <div><dt>{tr('Діє до', 'Valid until')}</dt><dd className="cb-num">{card.expiry_display || '—'}</dd></div>
              {account?.account_number && <div><dt>{tr('Рахунок', 'Account')}</dt><dd className="cb-num">{account.account_number}</dd></div>}
            </dl>
          </div>
          <div style={{ minWidth: 0 }}>
            <div className="cb-cardhead">
              <small>{card.card_type === 'physical' ? t('card_physical') : t('card_virtual')} •• {last4(card)}{card.is_primary ? ` · ${tr('головна', 'main')}` : ''}{frozen ? ` · ${t('card_frozen_status').toLowerCase()}` : ''}</small>
              <Money v={card.display_balance ?? 0} unit="TAX" />
            </div>
            {phone && <nav className="ph-cardacts" aria-label={tr('Дії з карткою', 'Card actions')}>
              <button type="button" aria-pressed={flipped} disabled={busy} onClick={flip}><i><Icon n={flipped ? 'eyeOff' : 'eye'} size={22} /></i><span>{flipped ? tr('Сховати', 'Hide') : tr('Реквізити', 'Details')}</span></button>
              <button type="button" onClick={() => setModal('topup')}><i><Icon n="topup" size={22} /></i><span>{tr('Поповнити', 'Top up')}</span></button>
              <button type="button" aria-pressed={frozen} disabled={busy} onClick={() => run('block', { method: 'PATCH' }, `${frozen ? t('card_unblocked') : t('card_blocked')} •• ${last4(card)}`)}><i><Icon n="snow" size={22} /></i><span>{frozen ? tr('Розморозити', 'Unfreeze') : tr('Заморозити', 'Freeze')}</span></button>
              <button type="button" onClick={() => setModal('design')}><i><Icon n="brush" size={22} /></i><span>{tr('Дизайн', 'Design')}</span></button>
            </nav>}
            <div className="cb-panel">
              {!phone && <Row icon="eye" title={flipped ? tr('Сховати номер і CVV', 'Hide the number and CVV') : tr('Показати номер і CVV', 'Show the number and CVV')} onClick={busy ? undefined : flip} />}
              {!phone && <Row icon="topup" title={tr('Поповнити картку', 'Top up card')} go onClick={() => setModal('topup')} />}
              <Row icon="lock" title={t('change_pin')} go onClick={() => setModal('pin')} />
              {!phone && <Row icon="brush" title={tr('Дизайн', 'Design')} go onClick={() => setModal('design')} />}
              {!card.is_primary && <Row icon="star" title={tr('Зробити головною', 'Make it the main card')} onClick={() => run('set_primary', { method: 'PATCH' }, tr('Головну картку змінено ✓', 'Main card changed ✓'))} />}
            </div>
            <div className="cb-panel" style={{ marginTop: 16 }}>
              {!phone && <Row icon="snow" title={frozen ? t('unfreeze_card') : t('freeze_card')} onClick={() => run('block', { method: 'PATCH' }, `${frozen ? t('card_unblocked') : t('card_blocked')} •• ${last4(card)}`)} />}
              <Row icon="close" bad title={tr('Закрити картку', 'Close the card')} onClick={() => setModal('close')} />
            </div>
          </div>
        </div>
      )}
      {modal === 'close' && card && (
        <Sheet title={`${tr('Закрити картку', 'Close the card')} •• ${last4(card)}?`} onClose={shut}>
          <div className="cb-form">
            <button type="button" className="cb-btn bad full" disabled={busy} onClick={() => { setAt(0); run('close', { method: 'PATCH' }, `${t('card_closed')} •• ${last4(card)}`); }}>{tr('Закрити картку', 'Close the card')}</button>
            <button type="button" className="cb-btn full" onClick={shut}>{t('cancel_label')}</button>
          </div>
        </Sheet>
      )}
      {modal === 'pin' && <PinSheet busy={busy} onClose={shut} onSave={pin => run('pin', { method: 'PUT', body: JSON.stringify({ pin }) }, t('pin_saved'))} />}
      {modal === 'topup' && <AmountSheet title={tr('Поповнити картку', 'Top up card')} busy={busy} onClose={shut} onSave={amount => {
        const key = idem('topup');
        run('topup', { method: 'POST', headers: { 'Idempotency-Key': key }, body: JSON.stringify({ amount, idempotency_key: key }) }, tr('Картку поповнено', 'Card topped up'));
      }} />}
      {(modal === 'design' || modal === 'new') && (
        <DesignSheet card={modal === 'design' ? card : undefined} title={modal === 'new' ? tr('Нова картка', 'New card') : tr('Дизайн', 'Design')} action={modal === 'new' ? t('issue_card') : t('profile_save')} busy={busy} onClose={shut}
          onSave={async pick => {
            setBusy(true);
            try {
              // a plain colour is saved as the card's own look, the way the iPhone app does it; a photograph of Rome is a design and clears that look
              const dress = (id: number, style: object | null) => apiRequest(`/api/cards/${id}/style`, { method: 'PATCH', body: JSON.stringify({ style }) });
              const plain = pick.color ? { material: 'solid', color: pick.color, pattern: 'mark', emblem: 'none', name: modal === 'design' ? card?.style?.name ?? '' : '' } : null;
              if (modal === 'design' && card) {
                if (!plain) await apiRequest(`/api/cards/${card.id}/design`, { method: 'PATCH', body: JSON.stringify({ design: pick.design }) });
                if (plain || card.style) await dress(card.id, plain);
                toast(t('card_design_updated'));
              } else {
                const key = idem('card-issue');
                const made = await apiRequest<{ id: number }>('/api/cards', { method: 'POST', headers: { 'Idempotency-Key': key }, body: JSON.stringify({ card_type: 'virtual', design: pick.design ?? 'gold', idempotency_key: key }) });
                if (plain) await dress(made.id, plain);
                toast(t('new_card_issued')); setAt(0);
              }
              await refresh(); shut();
            } catch (e) { toast((e as Error).message); } finally { setBusy(false); }
          }} />
      )}
    </div>
  );
}

function PinSheet({ busy, onClose, onSave }: { busy: boolean; onClose: () => void; onSave: (pin: string) => void }) {
  const { t } = usePreferences();
  const [a, setA] = useState(''); const [b, setB] = useState('');
  const digits = (s: string) => s.replace(/\D/g, '').slice(0, 4);
  const bad = b.length === 4 && a !== b;
  const inp = { className: 'cb-in', type: 'password', inputMode: 'numeric' as const, autoComplete: 'off' };
  return (
    <Sheet title={t('change_pin')} onClose={onClose}>
      <form className="cb-form" onSubmit={e => { e.preventDefault(); if (a.length === 4 && a === b) onSave(a); }}>
        <Field label={tr('Новий PIN, 4 цифри', 'New PIN, 4 digits')}><input {...inp} autoFocus value={a} onChange={e => setA(digits(e.target.value))} /></Field>
        <Field label={tr('Ще раз', 'Once more')}><input {...inp} value={b} onChange={e => setB(digits(e.target.value))} aria-invalid={bad} /></Field>
        {bad && <p className="cb-err" role="alert">{t('pin_mismatch')}</p>}
        <button className="cb-btn main full" disabled={busy || a.length < 4 || a !== b}>{t('profile_save')}</button>
      </form>
    </Sheet>
  );
}

export function AmountSheet({ title, label, action, busy, onClose, onSave, extra }: { title: string; label?: string; action?: string; busy?: boolean; onClose: () => void; onSave: (n: number) => void; extra?: React.ReactNode }) {
  const [v, setV] = useState('');
  const n = toAmount(v);
  return (
    <Sheet title={title} onClose={onClose}>
      <form className="cb-form" onSubmit={e => { e.preventDefault(); if (n > 0) onSave(n); }}>
        <Field label={label ?? tr('Сума, TAX', 'Amount, TAX')}><input className="cb-in cb-num" style={{ fontSize: 20, height: 52 }} inputMode="decimal" autoFocus value={v} onChange={e => setV(e.target.value.replace(/[^\d.,\s]/g, ''))} placeholder="0" /></Field>
        {extra}
        <button className="cb-btn main full" disabled={busy || !(n > 0)}>{action ?? title}</button>
      </form>
    </Sheet>
  );
}

type Pick = { design?: string; color?: string };
/** The photographs of Rome first, then the plain colours: the same twelve as in the iPhone app. */
function DesignSheet({ card, title, action, busy, onClose, onSave }: { card?: CardInfo; title: string; action: string; busy: boolean; onClose: () => void; onSave: (p: Pick) => void }) {
  const now: Pick | undefined = card && (photoOf(card) ? { design: String(card.design) } : lookOf(card).material === 'solid' ? { color: lookOf(card).color } : {});
  const [pick, setPick] = useState<Pick>(now ?? { design: 'roma_colosseum' });
  const same = !!now && now.design === pick.design && now.color === pick.color;
  const name = (s: string) => tr(s, DESIGN_TITLE_EN[s] ?? s);
  const base = { masked_number: card?.masked_number ?? '', status: 'active' };
  return (
    <Sheet title={title} onClose={onClose} wide>
      <div className="cb-designs" role="group" aria-label={tr('Рим', 'Rome')}>
        {CARD_DESIGN_OPTIONS.filter(o => CARD_VARIANTS[o.variant].image).map(o => {
          const credit = o.subtitle?.match(/[Фф]ото: (.+)$/)?.[1];
          return (
            <button key={o.design} type="button" aria-pressed={pick.design === o.design} onClick={() => setPick({ design: o.design })}>
              <CardFace card={{ ...base, design: o.design, style: null }} mini digits={false} />
              <span>{name(o.title)}</span>{credit && <small>{credit}</small>}
            </button>
          );
        })}
      </div>
      <div className="cb-designs small" role="group" aria-label={tr('Кольори', 'Colours')}>
        {Object.entries(COLORS).map(([k, c]) => (
          <button key={k} type="button" aria-pressed={pick.color === k} onClick={() => setPick({ color: k })}>
            <CardFace card={{ ...base, style: { material: 'solid', color: k, pattern: 'mark', emblem: 'none', name: '' } }} mini digits={false} />
            <span>{tr(...c.title)}</span>
          </button>
        ))}
      </div>
      <div className="cb-sheet-end"><button type="button" className="cb-btn main full" disabled={busy || same || (!pick.design && !pick.color)} onClick={() => onSave(pick)}>{action}</button></div>
    </Sheet>
  );
}

/** The back of the card: the number, the date and the CVV, large enough to read, each copied with one press. */
function CardBack({ bg, image, expiry, name, last4, revealed, toast }: {
  bg: string; image?: string; expiry: string; name: string; last4: string;
  revealed: { cvv: string; card_number: string } | null | undefined; toast: (m: string) => void;
}) {
  const copy = (value: string | undefined, msg: string) => (e: React.MouseEvent) => {
    e.stopPropagation();
    if (value) navigator.clipboard?.writeText(value).then(() => toast(msg)).catch(() => {});
  };
  const number = revealed ? revealed.card_number.replace(/\s/g, '').replace(/(.{4})/g, '$1 ').trim() : `•••• •••• •••• ${last4}`;
  const cp = <Icon n="copy" size={16} />;
  return (
    <div className="cb-back" style={{ background: bg }}>
      {image && <span className="cb-back-pic" style={{ backgroundImage: `url(${image})` }} />}
      <span className="cb-back-stripe" />
      <div className="cb-back-body">
        <span className="cb-back-cap">{tr('Номер картки', 'Card number')}</span>
        <button type="button" className="cb-back-num cb-num" disabled={!revealed} onClick={copy(revealed?.card_number.replace(/\s/g, ''), tr('Номер скопійовано ✓', 'Number copied ✓'))}
          aria-label={revealed ? `${tr('Скопіювати номер', 'Copy the number')} ${number}` : undefined}>{number}{revealed && cp}</button>
        <div className="cb-back-row">
          <div><span className="cb-back-cap">{tr('Діє до', 'Valid until')}</span><b className="cb-num">{expiry}</b></div>
          <div><span className="cb-back-cap">CVV</span>
            <button type="button" className="cb-back-cvv cb-num" disabled={!revealed} onClick={copy(revealed?.cvv, tr('CVV скопійовано ✓', 'CVV copied ✓'))}
              aria-label={revealed ? `${tr('Скопіювати CVV', 'Copy the CVV')} ${revealed.cvv}` : undefined}>{revealed?.cvv || '•••'}{revealed && cp}</button></div>
          <div className="cb-back-name"><span className="cb-back-cap">{tr('Власник', 'Holder')}</span><b>{name}</b></div>
        </div>
      </div>
    </div>
  );
}
