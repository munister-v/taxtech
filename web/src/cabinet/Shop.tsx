import React, { useCallback, useEffect, useRef, useState } from 'react';
import { apiRequest, apiUrl, fmtDateLabel, getStoredLanguage, getToken, openPdfBlobInNewTab, useApp, usePreferences } from '../core';
import { tr } from '../appI18n';
import { Icon, Money, Row, Sheet } from './ui';

interface Product { id: number; title: string; description?: string; price: number; image_emoji?: string; image_url?: string; badge?: string; stock?: number; slug?: string }
interface Order { id: number; total_amount: number; status: string; invoice_number?: string; created_at?: string; items_count?: number }
interface Invoice { invoice_number: string; amount: number; status: string; due_at?: string; created_at?: string; order_id?: number }
interface Line { product: Product; qty: number; size?: string }
const keyOf = (i: Line) => `${i.product.id}|${i.size || ''}`;
const live = (p: Product) => String(p.slug || '').startsWith('munister-');
const brandOf = (p: Product) => String(p.description || '').split(' · ')[0].trim();
function nameOf(p: Product): string {
  const name = String(p.title || '').replace(/\s*\([^)]*\)\s*$/, '').trim(), brand = brandOf(p);
  return brand && name.toLowerCase().endsWith(brand.toLowerCase()) ? name.slice(0, name.length - brand.length).trim() || name : name;
}
const CATEGORIES: [string, string, string][] = [['', 'Усе', 'All'], ['women', 'Жінкам', 'Women'], ['men', 'Чоловікам', 'Men'], ['shoes', 'Взуття', 'Shoes'], ['bags', 'Сумки', 'Bags'], ['accessories', 'Аксесуари', 'Accessories']];
const STATUS: Record<string, [string, string]> = { paid: ['Оплачено', 'Paid'], issued: ['Виставлено', 'Issued'], pending: ['Очікує', 'Pending'], active: ['Активний', 'Active'], overdue: ['Прострочено', 'Overdue'], cancelled: ['Скасовано', 'Cancelled'], expired: ['Минув строк', 'Expired'] };
const statusOf = (s: string) => { const x = STATUS[String(s || '').toLowerCase()]; return x ? tr(...x) : s; };

/** Delivery form rules; the backend wants a name and an address of 8+ characters. */
function check(name: string, phone: string, addr: string) {
  const e: { name?: string; phone?: string; address?: string } = {};
  const n = name.trim();
  if (!n) e.name = tr('Вкажіть імʼя та прізвище одержувача', 'Enter the recipient\u2019s full name');
  else if (n.length < 2 || !/^[\p{L}][\p{L}\s'’.\-]*$/u.test(n)) e.name = tr('Лише літери, щонайменше 2', 'Letters only, at least 2');
  const p = (phone.trim().startsWith('+') ? '+' : '') + phone.replace(/\D/g, '');
  if (!phone.trim()) e.phone = tr('Вкажіть номер телефону', 'Enter a phone number');
  else if (!/^\+?\d{9,15}$/.test(p) || (p.startsWith('0') && p.length !== 10)) e.phone = tr('Невірний номер, приклад: +380 50 123 45 67', 'Invalid number, e.g. +380 50 123 45 67');
  if (!addr.trim()) e.address = tr('Вкажіть адресу або відділення Нової пошти', 'Enter an address or a Nova Poshta branch');
  else if (addr.trim().length < 8) e.address = tr('Додайте місто, вулицю й номер (мінімум 8 символів)', 'Add the city, street and number (8+ characters)');
  return e;
}

function Photo({ p }: { p: Product }) {
  const [bad, setBad] = useState(false);
  useEffect(() => setBad(false), [p.image_url]);
  return <span className={`cb-photo${live(p) ? '' : ' whole'}`}>{p.image_url && !bad ? <img src={p.image_url} alt="" loading="lazy" onError={() => setBad(true)} /> : <Icon n="bag" size={32} />}</span>;
}

export default function Shop() {
  const { t, lang } = usePreferences();
  const { toast, refreshDashboard, sub, goTo } = useApp();
  const tab = sub === 'orders' || sub === 'invoices' ? sub : 'catalog';
  const [cat, setCat] = useState('');
  const [q, setQ] = useState('');
  const [items, setItems] = useState<Product[] | null>(null);
  const [page, setPage] = useState(1);
  const [more, setMore] = useState(false);
  const [busy, setBusy] = useState(false);
  const [orders, setOrders] = useState<Order[] | null>(null);
  const [invoices, setInvoices] = useState<Invoice[] | null>(null);
  const [open, setOpen] = useState<Product | null>(null);
  const [bag, setBag] = useState(false);
  const [cart, setCart] = useState<Line[]>(() => { try { return JSON.parse(localStorage.getItem('arm_cart') || '[]'); } catch { return []; } });
  useEffect(() => { try { localStorage.setItem('arm_cart', JSON.stringify(cart)); } catch { /* storage can be blocked */ } }, [cart]);

  const asked = useRef(0);
  const load = useCallback(async (n: number) => {
    const id = ++asked.current;
    const query = new URLSearchParams({ per_page: '48', page: String(n), sort: 'newest', ...(cat ? { category: cat } : {}), ...(q.trim() ? { search: q.trim() } : {}) });
    setBusy(true);
    try {
      const d = await apiRequest<{ items?: Product[]; has_more?: boolean }>(`/api/marketplace/catalog?${query}`);
      if (id !== asked.current) return;
      const got = d.items ?? [];
      setItems(prev => n === 1 ? got : [...(prev ?? []), ...got.filter(x => !prev?.some(y => y.id === x.id))]);
      setMore(!!d.has_more); setPage(n);
    } catch (e) { if (id === asked.current) { setItems(x => x ?? []); toast((e as Error).message); } } finally { if (id === asked.current) setBusy(false); }
  }, [cat, q]);
  useEffect(() => {
    if (tab !== 'catalog') return;
    const id = window.setTimeout(() => load(1), q ? 300 : 0);
    return () => window.clearTimeout(id);
  }, [load, tab]);
  useEffect(() => {
    if (tab === 'orders') apiRequest<{ orders?: Order[] }>('/api/marketplace/orders').then(d => setOrders(d.orders ?? [])).catch(() => setOrders([]));
    if (tab === 'invoices') apiRequest<{ invoices?: Invoice[] }>('/api/marketplace/invoices').then(d => setInvoices(d.invoices ?? [])).catch(() => setInvoices([]));
  }, [tab]);

  const receipt = async (id?: number) => {
    if (!id) return;
    try {
      const r = await fetch(apiUrl(`/api/marketplace/order/${id}/receipt`), { headers: { Authorization: `Bearer ${getToken()}`, 'Accept-Language': getStoredLanguage() } });
      if (!r.ok) throw new Error(t('receipt_download_error'));
      openPdfBlobInNewTab(await r.blob(), `receipt-${id}.pdf`, toast);
    } catch (e) { toast((e as Error).message); }
  };
  const add = (product: Product, size: string, qty: number) => {
    const line: Line = { product, qty, size: size || undefined };
    setCart(prev => prev.some(i => keyOf(i) === keyOf(line)) ? prev.map(i => keyOf(i) === keyOf(line) ? { ...i, qty: Math.min(50, i.qty + qty) } : i) : [...prev, line]);
    setOpen(null);
    toast(`${nameOf(product)}: ${t('added_to_cart')}`);
  };
  const count = cart.reduce((s, i) => s + i.qty, 0);
  const tabs = [['catalog', t('catalog_tab')], ['orders', t('orders_tab')], ['invoices', t('invoices_tab')]] as const;
  const when = (iso?: string) => (iso ? fmtDateLabel(iso, lang) : '');

  return (
    <div className="cb-page">
      <div className="cb-head">
        <h1>Saint Agnes</h1>
        <button type="button" className={`cb-btn sm${count ? ' main' : ''}`} onClick={() => setBag(true)}><Icon n="bag" size={18} />{t('cart_title')}{count ? ` · ${count}` : ''}</button>
      </div>
      <nav className="cb-subs" aria-label="Saint Agnes">{tabs.map(([k, label]) => <button key={k} type="button" aria-current={k === tab ? 'page' : undefined} onClick={() => goTo('market', k === 'catalog' ? '' : k)}>{label}</button>)}</nav>

      {tab === 'catalog' && (
        <>
          <div className="cb-tools2">
            <div className="cb-search"><Icon n="search" /><input className="cb-in" type="search" value={q} onChange={e => setQ(e.target.value)} placeholder={tr('Пошук', 'Search')} aria-label={t('product_search')} /></div>
            <select className="cb-in auto" value={cat} onChange={e => setCat(e.target.value)} aria-label={tr('Категорія', 'Category')}>{CATEGORIES.map(([k, uk, en]) => <option key={k} value={k}>{tr(uk, en)}</option>)}</select>
          </div>
          {!items?.length && <div className="cb-panel cb-empty">{items && !busy ? t('no_results') : '…'}</div>}
          <div className="cb-goods">
            {items?.map(p => (
              <button key={p.id} type="button" onClick={() => setOpen(p)}>
                <Photo p={p} />
                <b>{nameOf(p)}</b><small>{brandOf(p)}</small>
                <Money v={p.price} />
              </button>
            ))}
          </div>
          {more && <button type="button" className="cb-btn full" style={{ marginTop: 28 }} disabled={busy} onClick={() => load(page + 1)}>{tr('Показати ще', 'Show more')}</button>}
        </>
      )}
      {tab === 'orders' && (orders?.length ? (
        <div className="cb-panel">{orders.map(o => <Row key={o.id} icon="bag" title={`${t('order_label')} ${o.id}`} sub={`${when(o.created_at)} · ${o.items_count || 0} ${t('order_items_suffix')}`} end={<><Money v={o.total_amount} /><small>{statusOf(o.status)}</small></>} onClick={() => receipt(o.id)} />)}</div>
      ) : <div className="cb-panel cb-empty">{orders ? t('orders_empty') : '…'}</div>)}
      {tab === 'invoices' && (invoices?.length ? (
        <div className="cb-panel">{invoices.map(i => <Row key={i.invoice_number} icon="doc" title={i.invoice_number} sub={[when(i.created_at), i.due_at && `${t('due_prefix')} ${when(i.due_at)}`].filter(Boolean).join(' · ')} end={<><Money v={i.amount} /><small>{statusOf(i.status)}</small></>} onClick={i.order_id ? () => receipt(i.order_id) : undefined} />)}</div>
      ) : <div className="cb-panel cb-empty">{invoices ? t('invoices_empty') : '…'}</div>)}

      {open && <ProductSheet p={open} onClose={() => setOpen(null)} onAdd={add} />}
      {bag && <Cart cart={cart} setCart={setCart} onClose={() => setBag(false)} onPaid={() => { setCart([]); setBag(false); refreshDashboard(); toast(t('checkout_success')); goTo('market', 'orders'); }} />}
    </div>
  );
}

function Qty({ n, max, onChange, label }: { n: number; max: number; onChange: (n: number) => void; label: string }) {
  return (
    <span className="cb-qty" role="group" aria-label={label}>
      <button type="button" aria-label="−" disabled={n <= 1} onClick={() => onChange(n - 1)}>−</button><span className="cb-num">{n}</span><button type="button" aria-label="+" disabled={n >= max} onClick={() => onChange(n + 1)}>+</button>
    </span>
  );
}

function ProductSheet({ p, onClose, onAdd }: { p: Product; onClose: () => void; onAdd: (p: Product, size: string, qty: number) => void }) {
  const { t } = usePreferences();
  const out = p.stock !== undefined && p.stock <= 0;
  // Sizes come live from the shop: a product with none is one-size, nothing to pick.
  const [sizes, setSizes] = useState<{ size: string; available: number }[] | null>(live(p) ? null : []);
  const [failed, setFailed] = useState(false);
  const [size, setSize] = useState('');
  const [qty, setQty] = useState(1);
  const load = () => { setFailed(false); apiRequest<{ sizes?: { size: string; available: number }[] }>(`/api/marketplace/catalog/${p.id}/sizes`).then(d => setSizes(d.sizes ?? [])).catch(() => setFailed(true)); };
  useEffect(() => { if (live(p)) load(); }, [p.id]);
  const left = size ? sizes?.find(x => x.size === size)?.available ?? 0 : p.stock ?? 10;
  const max = Math.max(1, Math.min(10, left || 1));
  const n = Math.min(qty, max);
  const need = !!sizes?.length && !size;
  return (
    <Sheet title={nameOf(p)} onClose={onClose} wide>
      <div className="cb-product">
        <Photo p={p} />
        <div className="cb-form" style={{ alignContent: 'start' }}>
          <div>
            <p className="cb-note">{brandOf(p)}</p>
            <div className="cb-sum"><Money v={p.price} unit="TAX" /></div>
            {out && <p className="cb-err">{t('market_out_of_stock')}</p>}
          </div>
          {failed && <button type="button" className="cb-btn sm" onClick={load}>{tr('Спробувати ще', 'Try again')}</button>}
          {!!sizes?.length && (
            <div className="cb-f"><span>{tr('Розмір', 'Size')}</span>
              <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                {sizes.map(x => <button key={x.size} type="button" className="cb-size" aria-pressed={x.size === size} disabled={x.available <= 0} onClick={() => { setSize(x.size); setQty(1); }}>{x.size}</button>)}
              </div>
              {size && left > 0 && left <= 2 && <p className="cb-note">{left === 1 ? tr('Остання одиниця в розмірі {size}', 'Last piece in {size}').replace('{size}', size) : tr('Лишилось {n} шт. у розмірі {size}', 'Only {n} left in {size}').replace('{n}', String(left)).replace('{size}', size)}</p>}
            </div>
          )}
          {!out && <div style={{ display: 'flex', gap: 10 }}>
            <Qty n={n} max={max} onChange={setQty} label={tr('Кількість', 'Quantity')} />
            <button type="button" className="cb-btn main" style={{ flex: 1, minWidth: 0, padding: '0 12px' }} disabled={sizes === null || need} onClick={() => onAdd(p, size, n)}>{need ? tr('Оберіть розмір', 'Select a size') : t('add_to_cart')}</button>
          </div>}
          <p className="cb-note">{tr('Тестове замовлення: нічого не відправляється', 'A test order: nothing is shipped')}</p>
          {live(p) && <a className="cb-link" href={`https://shop.munister.com.ua/product/${String(p.slug).slice(9)}`} target="_blank" rel="noreferrer">{tr('Відкрити на сайті магазину', 'Open on the shop website')}</a>}
        </div>
      </div>
    </Sheet>
  );
}

function Cart({ cart, setCart, onClose, onPaid }: { cart: Line[]; setCart: React.Dispatch<React.SetStateAction<Line[]>>; onClose: () => void; onPaid: () => void }) {
  const { t } = usePreferences();
  const { user } = useApp();
  const [step, setStep] = useState<'cart' | 'ship'>('cart');
  const [f, setF] = useState({ name: user?.full_name || '', phone: user?.phone || '', address: '' });
  const [tried, setTried] = useState(false);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState('');
  const key = useRef(`cart-${Date.now()}-${Math.random().toString(36).slice(2)}`);
  const total = cart.reduce((s, i) => s + i.product.price * i.qty, 0);
  const bad = check(f.name, f.phone, f.address);
  const pay = async (e: React.FormEvent) => {
    e.preventDefault(); setTried(true);
    if (Object.keys(bad).length) return;
    setBusy(true); setErr('');
    try {
      await apiRequest('/api/marketplace/checkout', { method: 'POST', headers: { 'Idempotency-Key': key.current }, body: JSON.stringify({
        items: cart.map(i => ({ product_id: i.product.id, qty: i.qty, size: i.size || '' })),
        shipping_name: f.name.trim(), shipping_phone: f.phone.trim(), shipping_address: f.address.trim(), payment_mode: 'pay_now', idempotency_key: key.current,
      }) });
      onPaid();
    } catch (x) { setErr((x as Error).message); key.current = `cart-${Date.now()}-${Math.random().toString(36).slice(2)}`; } finally { setBusy(false); }
  };
  const input = (k: keyof typeof f, label: string, type = 'text', auto = '') => (
    <div className="cb-f"><label htmlFor={`ship-${k}`}>{label}</label>
      <input id={`ship-${k}`} className="cb-in" type={type} autoComplete={auto} value={f[k]} aria-invalid={tried && !!bad[k]} onChange={e => setF({ ...f, [k]: e.target.value })} />
      {tried && bad[k] && <p className="cb-err" role="alert">{bad[k]}</p>}
    </div>
  );
  const sum = <dl className="cb-kv"><div><dt>{t('total_label')}</dt><dd style={{ fontSize: 22 }}><Money v={total} unit="TAX" /></dd></div></dl>;
  return (
    <Sheet title={step === 'cart' ? t('cart_title') : t('delivery_title')} onClose={onClose}>
      {!cart.length ? <div className="cb-empty">{t('cart_empty')}</div> : step === 'cart' ? (
        <>
          {cart.map(i => (
            <div key={keyOf(i)} className="cb-line">
              <Photo p={i.product} />
              <div style={{ flex: 1, minWidth: 0 }}>
                <b>{nameOf(i.product)}</b><p className="cb-note">{[brandOf(i.product), i.size].filter(Boolean).join(' · ')}</p>
                <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8, marginTop: 8 }}>
                  <Qty n={i.qty} max={50} label={nameOf(i.product)} onChange={n => setCart(c => c.map(x => keyOf(x) === keyOf(i) ? { ...x, qty: n } : x))} /><Money v={i.product.price * i.qty} />
                </div>
              </div>
              <button type="button" className="cb-ico" aria-label={`${tr('Видалити', 'Delete')}: ${nameOf(i.product)}`} onClick={() => setCart(c => c.filter(x => keyOf(x) !== keyOf(i)))}><Icon n="close" size={18} /></button>
            </div>
          ))}
          {sum}
          <button type="button" className="cb-btn main full" onClick={() => setStep('ship')}>{tr('Далі', 'Next')}</button>
        </>
      ) : (
        <form className="cb-form" noValidate onSubmit={pay}>
          {input('name', t('recipient_label'), 'text', 'name')}
          {input('phone', t('delivery_phone'), 'tel', 'tel')}
          {input('address', t('delivery_address'), 'text', 'street-address')}
          {sum}
          {err && <p className="cb-err" role="alert">{err}</p>}
          <button className="cb-btn main full" disabled={busy}>{busy ? t('checkout_processing') : t('place_order')}</button>
          <button type="button" className="cb-link" onClick={() => setStep('cart')}>{tr('Назад', 'Back')}</button>
        </form>
      )}
    </Sheet>
  );
}
