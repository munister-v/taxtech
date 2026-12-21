import { useMemo, useState } from 'react';
import qrcode from 'qrcode-generator';
import { useApp } from '../core';
import { tr } from '../appI18n';
import { Field, Icon, Money, Sheet, toAmount } from './ui';

/** A link that opens Payments with the account (and the amount) already filled in. */
export const payLink = (acc: string, amount = 0) => `${location.origin}/#transfer/to:${acc}${amount > 0 ? `:${amount}` : ''}`;
/** «to:KP-100045:42.5» from a payment link: whom to pay and how much. */
export function readPayLink(sub: string): { to: string; amount?: number } | null {
  const m = /^to:(KP-[\w-]{1,30})(?::(\d{1,9}(?:\.\d{1,2})?))?$/i.exec(sub || '');
  return m ? { to: m[1].toUpperCase(), amount: m[2] ? Number(m[2]) : undefined } : null;
}

function Qr({ text }: { text: string }) {
  const d = useMemo(() => {
    const q = qrcode(0, 'M'); q.addData(text); q.make();
    const n = q.getModuleCount(); let p = '';
    for (let r = 0; r < n; r++) for (let c = 0; c < n; c++) if (q.isDark(r, c)) p += `M${c} ${r}h1v1h-1z`;
    return { n, p };
  }, [text]);
  return <svg viewBox={`0 0 ${d.n} ${d.n}`} shapeRendering="crispEdges" role="img" aria-label="QR"><path d={d.p} fill="#23291f" /></svg>;
}

/** Get paid: a QR code and a link for the account, with an amount if asked for. */
export default function Receive({ onClose }: { onClose: () => void }) {
  const { account, user, toast } = useApp();
  const acc = account?.account_number || '';
  const [v, setV] = useState('');
  const n = toAmount(v);
  const link = payLink(acc, n);
  const copy = (text: string, done: string) => navigator.clipboard?.writeText(text).then(() => toast(done)).catch(() => {});
  const share = () => {
    const text = (n > 0 ? tr('Переказ {n} TAX на {acc}', 'Send {n} TAX to {acc}') : tr('Мій рахунок TaxTech: {acc}', 'My TaxTech account: {acc}')).replace('{n}', String(n)).replace('{acc}', acc);
    if (navigator.share) navigator.share({ title: 'TaxTech', text, url: link }).catch(() => {});
    else copy(link, tr('Посилання скопійовано', 'Link copied'));
  };
  return (
    <Sheet title={tr('Отримати гроші', 'Get paid')} onClose={onClose}>
      <div className="cb-recv">
        <div className="cb-recv-qr">
          <Qr text={link} />
          <span className="cb-recv-logo" aria-hidden="true">T</span>
        </div>
        <b className="cb-recv-name">{user?.full_name}</b>
        <button type="button" className="cb-recv-acc cb-num" onClick={() => copy(acc, tr('Номер рахунку скопійовано', 'Account number copied'))}>{acc}<Icon n="copy" size={16} /></button>
        {n > 0 && <span className="cb-recv-sum"><Money v={n} unit="TAX" /></span>}
      </div>
      <div className="cb-form">
        <Field label={tr('Сума, необов’язково', 'Amount, optional')}><input className="cb-in cb-num" inputMode="decimal" value={v} onChange={e => setV(e.target.value.replace(/[^\d.,\s]/g, ''))} placeholder="0" /></Field>
        <button type="button" className="cb-btn main full" onClick={share}><Icon n="share" size={18} />{tr('Поділитися посиланням', 'Share the link')}</button>
        <button type="button" className="cb-btn full" onClick={() => copy(link, tr('Посилання скопійовано', 'Link copied'))}><Icon n="copy" size={18} />{tr('Скопіювати посилання', 'Copy the link')}</button>
      </div>
    </Sheet>
  );
}
