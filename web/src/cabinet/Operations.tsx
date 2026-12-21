import React, { useEffect, useMemo, useState } from 'react';
import { apiRequest, apiUrl, fmtDateLabel, getStoredLanguage, getToken, localeForLang, openPdfBlobInNewTab, useApp, usePreferences, type TxItem } from '../core';
import { tr, trLang } from '../appI18n';
import { catName, catOf, monthStart, spendByCat, txDate, txTitle, type Cat } from './data';
import { Bar, Drop, Field, Icon, Money, Row, Section, Seg, Sheet } from './ui';
import { TxRow } from './Home';
import { prefillTransfer } from './Transfer';

interface DocRecord {
  id: number; kind: 'receipt' | 'statement'; code: string; title: string;
  amount?: number | null; direction?: string | null; created_at: string; verify_url: string;
}
const PAGE = 40;
const verifyHref = (d: DocRecord) => `${d.verify_url}${d.verify_url.includes('?') ? '&' : '?'}lang=${trLang()}`;

async function grab(url: string): Promise<Blob> {
  // the PDF speaks the language of the app, not of the browser
  const r = await fetch(apiUrl(url), { headers: { Authorization: `Bearer ${getToken()}`, 'Accept-Language': getStoredLanguage() } });
  if (!r.ok) throw new Error(tr('Не вдалося завантажити файл', 'The file could not be downloaded'));
  return r.blob();
}

export default function Operations() {
  const { t, lang } = usePreferences();
  const { transactions, toast, sub, goTo } = useApp();
  const [q, setQ] = useState('');
  const [dir, setDir] = useState<'all' | 'in' | 'out'>('all');
  const [cat, setCat] = useState<Cat | null>(null);
  const [days, setDays] = useState<7 | 30 | 365>(30);
  const [order, setOrder] = useState<'desc' | 'asc' | 'amount'>('desc');
  const [shown, setShown] = useState(PAGE);
  const [menu, setMenu] = useState(false);
  const [sortMenu, setSortMenu] = useState(false);
  const [docs, setDocs] = useState(false);
  const opened = sub ? transactions.find(x => String(x.id) === sub) ?? null : null;
  useEffect(() => { setShown(PAGE); }, [q, dir, cat, order]);

  const list = useMemo(() => {
    const s = q.trim().toLowerCase();
    return transactions
      .filter(x => (dir === 'all' || x.direction === dir) && (!cat || catOf(x) === cat)
        && (!s || `${x.description} ${x.related_account ?? ''} ${x.note ?? ''} ${x.amount}`.toLowerCase().includes(s)))
      .sort((a, b) => order === 'amount' ? b.amount - a.amount : order === 'asc' ? a.created_at.localeCompare(b.created_at) : b.created_at.localeCompare(a.created_at));
  }, [transactions, q, dir, cat, order]);

  const groups: { day: string; items: TxItem[] }[] = [];
  for (const tx of list.slice(0, shown)) {
    const day = order === 'amount' ? '' : tx.created_at.slice(0, 10);
    if (groups[groups.length - 1]?.day !== day || !groups.length) groups.push({ day, items: [] });
    groups[groups.length - 1].items.push(tx);
  }

  const spend = useMemo(() => spendByCat(transactions, new Date(Date.now() - days * 864e5)), [transactions, days]);
  const total = spend.reduce((s, x) => s + x.sum, 0);

  // This month at a glance: what came in, what went out.
  const month = useMemo(() => {
    const since = monthStart(); let inn = 0, out = 0;
    for (const x of transactions) if (txDate(x) >= since) { if (x.direction === 'in') inn += x.amount; else out += x.amount; }
    return { inn, out, name: since.toLocaleDateString(localeForLang(lang), { month: 'long' }) };
  }, [transactions, lang]);
  const statement = async () => { setMenu(false); try { openPdfBlobInNewTab(await grab('/api/transactions/statement'), 'statement.pdf', toast); } catch (e) { toast((e as Error).message); } };
  const csv = async () => {
    setMenu(false);
    try {
      const url = URL.createObjectURL(await grab('/api/transactions/export'));
      const a = document.createElement('a'); a.href = url; a.download = 'taxtech-transactions.csv'; a.click();
      window.setTimeout(() => URL.revokeObjectURL(url), 5000);
    } catch (e) { toast((e as Error).message); }
  };
  const pickCat = (c: Cat) => { setCat(v => (v === c ? null : c)); setDir('all'); };
  const orders = [['desc', tr('Спочатку нові', 'Newest first')], ['asc', tr('Спочатку старі', 'Oldest first')], ['amount', tr('За сумою', 'By amount')]] as const;

  return (
    <div className="cb-page">
      <div className="cb-head">
        <h1>{t('operations_title')}</h1>
        <Drop open={menu} setOpen={setMenu} button={<button type="button" className="cb-btn sm" aria-expanded={menu} onClick={() => setMenu(v => !v)}><Icon n="save" size={18} />{tr('Завантажити', 'Download')}</button>}>
          <div className="cb-menu">
            <button type="button" onClick={statement}><Icon n="doc" />{t('statement_pdf')}</button>
            <button type="button" onClick={csv}><Icon n="list" />{tr('Таблиця CSV', 'CSV table')}</button>
            <hr />
            <button type="button" onClick={() => { setMenu(false); setDocs(true); }}><Icon n="doc" />{tr('Мої документи', 'My documents')}</button>
          </div>
        </Drop>
      </div>
      {(month.inn > 0 || month.out > 0) && (
        <div className="ph-month" aria-label={month.name}>
          <button type="button" aria-pressed={dir === 'in'} onClick={() => { setCat(null); setDir(d => (d === 'in' ? 'all' : 'in')); }}><small>{tr('Надійшло', 'In')} · {month.name}</small><Money v={month.inn} sign="in" /></button>
          <button type="button" aria-pressed={dir === 'out'} onClick={() => { setCat(null); setDir(d => (d === 'out' ? 'all' : 'out')); }}><small>{tr('Витрачено', 'Out')} · {month.name}</small><Money v={month.out} sign="out" /></button>
        </div>
      )}
      <div className="cb-cols">
        <div style={{ minWidth: 0 }}>
          <div className="cb-tools2">
            <div className="cb-search">
              <Icon n="search" />
              <input className="cb-in" type="search" value={q} onChange={e => setQ(e.target.value)} placeholder={tr('Пошук', 'Search')} aria-label={t('search_transactions')} />
            </div>
            <Seg label={t('operations_title')} value={dir} onChange={v => { setDir(v); setCat(null); }} options={[{ v: 'all', label: t('filter_all') }, { v: 'in', label: t('filter_income') }, { v: 'out', label: t('filter_outcome') }]} />
            <Drop open={sortMenu} setOpen={setSortMenu} button={<button type="button" className="cb-ico" aria-expanded={sortMenu} aria-label={tr('Порядок', 'Order')} onClick={() => setSortMenu(v => !v)}><svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" aria-hidden="true"><path d="M4 7h16M4 12h11M4 17h6" /></svg></button>}>
              <div className="cb-menu">
                {orders.map(([k, label]) => <button key={k} type="button" aria-pressed={order === k} style={order === k ? { fontWeight: 700 } : undefined} onClick={() => { setOrder(k); setSortMenu(false); }}>{label}</button>)}
              </div>
            </Drop>
          </div>
          {cat && <button type="button" className="cb-btn sm" style={{ marginBottom: 16 }} onClick={() => setCat(null)}>{catName(cat)}<Icon n="close" size={16} /></button>}
          <div className="cb-panel">
            {!list.length && <div className="cb-empty">{q ? `${t('nothing_found_for')} «${q}»` : t('no_transactions_yet')}</div>}
            {groups.map((g, i) => (
              <React.Fragment key={g.day || i}>
                {g.day && <div className="cb-day"><span>{fmtDateLabel(g.day, lang)}</span><Money v={g.items.reduce((s, x) => s + (x.direction === 'in' ? x.amount : -x.amount), 0)} /></div>}
                {g.items.map(tx => <TxRow key={tx.id} tx={tx} day={!g.day} onClick={() => goTo('operations', String(tx.id))} />)}
              </React.Fragment>
            ))}
          </div>
          {list.length > shown && <button type="button" className="cb-btn full" style={{ marginTop: 16 }} onClick={() => setShown(s => s + PAGE)}>{tr('Показати ще', 'Show more')}</button>}
        </div>
        <Section title={t('filter_outcome')} action={
          <select className="cb-in auto" value={days} onChange={e => setDays(Number(e.target.value) as 7 | 30 | 365)} aria-label={tr('Період', 'Period')}>
            <option value={7}>{tr('7 днів', '7 days')}</option><option value={30}>{tr('30 днів', '30 days')}</option><option value={365}>{tr('Рік', 'Year')}</option>
          </select>}>
          <div className="cb-panel">
            <div className="cb-pad" style={{ borderBottom: '1px solid var(--line)' }}><div className="cb-sum"><Money v={total} /></div></div>
            {spend.map(({ cat: c, sum }) => (
              <button key={c} type="button" className="cb-row" aria-pressed={cat === c} onClick={() => pickCat(c)}>
                <span className="cb-row-main">
                  <span style={{ display: 'flex', justifyContent: 'space-between', gap: 12 }}><b>{catName(c)}</b><Money v={sum} /></span>
                  <Bar pct={sum / (spend[0]?.sum || 1) * 100} />
                </span>
              </button>
            ))}
            {!spend.length && <div className="cb-empty">{t('no_transactions_yet')}</div>}
          </div>
        </Section>
      </div>
      {opened && <TxSheet tx={opened} onClose={() => goTo('operations')} />}
      {docs && <Documents onClose={() => setDocs(false)} />}
    </div>
  );
}

function TxSheet({ tx, onClose }: { tx: TxItem; onClose: () => void }) {
  const { t, lang } = usePreferences();
  const { toast, refreshDashboard, goTo } = useApp();
  const [note, setNote] = useState(tx.note ?? '');
  const [withThem, setWithThem] = useState<TxItem[]>([]);
  const other = tx.tx_type === 'transfer' && tx.related_account && /^KP-/i.test(tx.related_account) ? tx.related_account : '';
  useEffect(() => {
    if (!other) return;
    let live = true;
    apiRequest<TxItem[]>(`/api/transactions/with-contact/${encodeURIComponent(other)}`).then(d => { if (live) setWithThem(Array.isArray(d) ? d : []); }).catch(() => {});
    return () => { live = false; };
  }, [other]);
  const sent = withThem.filter(x => x.direction === 'out').reduce((a, x) => a + Number(x.amount || 0), 0);
  const got = withThem.filter(x => x.direction === 'in').reduce((a, x) => a + Number(x.amount || 0), 0);
  const repeat = () => { prefillTransfer({ to: other, amount: Number(tx.amount), note: tx.description || '' }); onClose(); goTo('transfer', 'by_account'); };
  const [busy, setBusy] = useState('');
  const [doc, setDoc] = useState<DocRecord | null>(null);
  useEffect(() => {
    let live = true;
    apiRequest<DocRecord>(`/api/documents/receipt/${tx.id}`).then(d => { if (live) setDoc(d); }).catch(() => {});
    return () => { live = false; };
  }, [tx.id]);
  const save = async () => {
    setBusy('note');
    try { await apiRequest(`/api/transactions/${tx.id}/note`, { method: 'PATCH', body: JSON.stringify({ note }) }); refreshDashboard(); toast(t('tx_note_saved')); onClose(); }
    catch (e) { toast((e as Error).message); } finally { setBusy(''); }
  };
  const receipt = async () => {
    setBusy('pdf');
    try { openPdfBlobInNewTab(await grab(`/api/transactions/${tx.id}/receipt`), `receipt-${tx.id}.pdf`, toast); }
    catch (e) { toast((e as Error).message); } finally { setBusy(''); }
  };
  const when = txDate(tx).toLocaleString(localeForLang(lang), { day: 'numeric', month: 'long', year: 'numeric', hour: '2-digit', minute: '2-digit' });
  return (
    <Sheet title={txTitle(tx)} onClose={onClose}>
      <div className="cb-sum" style={{ marginBottom: 10 }}><Money v={tx.amount} sign={tx.direction === 'in' ? 'in' : 'out'} unit="TAX" /></div>
      <dl className="cb-kv">
        <div><dt>{tr('Дата', 'Date')}</dt><dd>{when}</dd></div>
        <div><dt>{tr('Категорія', 'Category')}</dt><dd>{catName(catOf(tx))}</dd></div>
        {tx.related_account && <div><dt>{t('profile_account')}</dt><dd>{tx.related_account}</dd></div>}
        <div><dt>{tr('Номер операції', 'Operation no.')}</dt><dd>{String(tx.id).padStart(8, '0')}</dd></div>
        {doc && <div><dt>{tr('Код документа', 'Document code')}</dt><dd><a href={verifyHref(doc)} target="_blank" rel="noreferrer" style={{ color: 'inherit' }}>{doc.code}</a></dd></div>}
      </dl>
      <div className="cb-form" style={{ marginTop: 14 }}>
        {other && tx.direction === 'out' && <button type="button" className="cb-btn main full" onClick={repeat}><Icon n="repeat" />{tr('Повторити', 'Repeat')}</button>}
        <button type="button" className="cb-btn full" onClick={receipt} disabled={!!busy}><Icon n="save" />{t('download_receipt')}</button>
        <Field label={t('tx_note_label')}><input className="cb-in" value={note} onChange={e => setNote(e.target.value)} maxLength={200} /></Field>
        {note !== (tx.note ?? '') && <button type="button" className="cb-btn main full" onClick={save} disabled={!!busy}>{t('profile_save')}</button>}
      </div>
      {withThem.length > 1 && (
        <section className="cb-with" aria-label={tr('З цією людиною', 'With this person')}>
          <h3>{tr('З цією людиною', 'With this person')}</h3>
          <p className="cb-note">
            {sent > 0 && <>{tr('Надіслано', 'Sent')} <Money v={sent} unit="TAX" /> · </>}
            {got > 0 && <>{tr('Отримано', 'Received')} <Money v={got} unit="TAX" /> · </>}
            {tr('Операцій', 'Operations')}: {withThem.length}
          </p>
          <div className="cb-panel">{withThem.filter(x => x.id !== tx.id).slice(0, 5).map(x => <TxRow key={x.id} tx={x} day />)}</div>
        </section>
      )}
    </Sheet>
  );
}

function Documents({ onClose }: { onClose: () => void }) {
  const { lang } = usePreferences();
  const { toast } = useApp();
  const [docs, setDocs] = useState<DocRecord[] | null>(null);
  const [open, setOpen] = useState<DocRecord | null>(null);
  const [shown, setShown] = useState(PAGE);
  useEffect(() => { apiRequest<DocRecord[]>('/api/documents').then(setDocs).catch(() => setDocs([])); }, []);
  const day = (d: DocRecord) => new Date(`${d.created_at.replace(' ', 'T')}Z`).toLocaleDateString(localeForLang(lang), { day: 'numeric', month: 'long', year: 'numeric' });
  return (
    <Sheet title={open ? open.title : tr('Мої документи', 'My documents')} onClose={onClose}>
      {open ? (
        <div className="cb-form" style={{ justifyItems: 'center', textAlign: 'center' }}>
          <img src={apiUrl(`/api/qr/${open.code}.svg`)} alt="QR" width={196} height={196} style={{ background: '#fff', border: '1px solid var(--line)', padding: 12 }} />
          <div><span className="cb-num" style={{ fontSize: 18 }}>{open.code}</span><p className="cb-note">{day(open)}</p></div>
          <a className="cb-btn main full" href={verifyHref(open)} target="_blank" rel="noreferrer">{tr('Перевірити онлайн', 'Verify online')}</a>
          <button type="button" className="cb-btn full" onClick={() => navigator.clipboard?.writeText(open.code).then(() => toast(tr('Скопійовано', 'Copied'))).catch(() => {})}>{tr('Копіювати код', 'Copy the code')}</button>
          <button type="button" className="cb-link" onClick={() => setOpen(null)}>{tr('Усі документи', 'All documents')}</button>
        </div>
      ) : (
        <div style={{ margin: '0 -20px' }}>
          {!docs?.length && <div className="cb-empty">{docs ? tr('Документів поки немає', 'No documents yet') : '…'}</div>}
          {docs?.slice(0, shown).map(d => <Row key={d.id} icon="doc" title={d.title} sub={day(d)} go onClick={() => setOpen(d)} />)}
          {(docs?.length ?? 0) > shown && <div style={{ padding: '12px 20px 0' }}><button type="button" className="cb-btn full" onClick={() => setShown(s => s + PAGE)}>{tr('Показати ще', 'Show more')}</button></div>}
        </div>
      )}
    </Sheet>
  );
}
