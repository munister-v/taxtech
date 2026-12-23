import { tr, trLang } from '../appI18n';
import { localeForLang, type TxItem } from '../core';
import type { IconName } from './ui';

export type Cat = 'income' | 'transfer' | 'exchange' | 'food' | 'transport' | 'shopping' | 'utilities' | 'entertainment' | 'health' | 'loan' | 'saving' | 'other';
export const CATS: Record<Cat, { name: [string, string]; icon: IconName }> = {
  income: { name: ['Надходження', 'Income'], icon: 'income' },
  transfer: { name: ['Перекази', 'Transfers'], icon: 'transfer' },
  exchange: { name: ['Обмін валют', 'Currency exchange'], icon: 'exchange' },
  food: { name: ['Їжа', 'Food'], icon: 'food' },
  transport: { name: ['Транспорт', 'Transport'], icon: 'transport' },
  shopping: { name: ['Шопінг', 'Shopping'], icon: 'shopping' },
  utilities: { name: ['Комунальні', 'Utilities'], icon: 'utilities' },
  entertainment: { name: ['Розваги', 'Entertainment'], icon: 'entertainment' },
  health: { name: ["Здоров'я", 'Health'], icon: 'health' },
  loan: { name: ['Кредити', 'Loans'], icon: 'loan' },
  saving: { name: ['Заощадження', 'Savings'], icon: 'deposit' },
  other: { name: ['Інше', 'Other'], icon: 'other' },
};
export const catName = (c: Cat) => tr(...CATS[c].name);

// The server translates descriptions into the app language, so the words come in every language we ship.
const WORDS: [Cat, string[]][] = [
  ['food', ['pizza', 'pizzer', 'trattoria', 'osteria', 'ristorant', 'gelat', 'pasticc', 'forno', 'enoteca', 'bar ', 'caffe', 'bistro', 'їж', 'продукт', 'супермаркет', 'кафе', "кав'яр", 'ресторан', 'кофейн', 'food', 'supermarket', 'grocer', 'café', 'cafe', 'supermercato', 'alimentari', 'caffè', 'supermarkt', 'lebensmittel']],
  ['health', ['farmaci', 'аптек', 'лікар', 'клінік', 'health', 'pharmacy', 'farmacia', 'apotheke']],
  ['entertainment', ['кіно', 'кино', 'galleria', 'museo', 'музе', 'museum', 'teatro', 'театр', 'netflix', 'gaming', 'cinema', 'kino']],
  ['transport', ['таксі', 'такси', 'taxi', 'транспорт', 'азс', 'uber', 'bolt', 'metro', 'автобус', 'transport', 'trasport', 'verkehr', 'petrol', 'distributore', 'tankstelle']],
  ['shopping', ['шопінг', 'магаз', 'amazon', 'rozetka', 'store', 'shop', 'negozio', 'saint agnes']],
  ['utilities', ['комунал', 'коммунал', 'електрик', 'utilit', 'utenze', 'nebenkosten', "зв'яз", 'связь', 'mobile plan', 'mobilfunk', 'telefonia']],
];
export function catOf(tx: TxItem): Cat {
  if (/^credit/.test(tx.tx_type)) return 'loan';
  if (/^(deposit|savings)/.test(tx.tx_type)) return 'saving';
  if (tx.tx_type === 'marketplace') return 'shopping';
  if (tx.direction === 'in') return tx.tx_type === 'exchange' ? 'exchange' : 'income';
  if (tx.tx_type === 'exchange') return 'exchange';
  const d = (tx.description || '').toLowerCase();
  const hit = WORDS.find(([, ws]) => ws.some(w => d.includes(w)));
  if (hit) return hit[0];
  return /transfer|переказ|перевод|bonifico|überweisung/.test(`${tx.tx_type} ${d}`) ? 'transfer' : 'other';
}

/** "Supermarket (virtual purchase)" repeats the same words on every row; the list shows just the place. */
export function txTitle(tx: TxItem): string {
  const d = tx.description || '';
  if (tx.tx_type === 'credit') return tr('Кредит отримано', 'Loan received');
  if (tx.tx_type === 'credit_payment') return tr('Платіж за кредитом', 'Loan payment');
  if (tx.tx_type === 'marketplace') return 'Saint Agnes';
  const fx = tx.tx_type === 'exchange' && d.match(/([A-Z]{3})\s*→\s*([A-Z]{3})/);
  if (fx) return `${fx[1]} → ${fx[2]}`;
  // A top-up made without a comment keeps the language it was made in.
  if (tx.tx_type === 'topup' && /^(поповнити рахунок|top up account|ricarica conto|konto aufladen|пополнить сч[её]т)$/i.test(d.trim())) return tr('Поповнення рахунку', 'Account top-up');
  // A payment in Roma Live: just the place, the row's second line says it was in Rome
  const roma = d.match(/^POS\s*·\s*Roma\s*·\s*(.+)$/);
  if (roma) return roma[1];
  return (tx.description || '').replace(/\s*\((?:virtual|віртуальн|виртуальн|virtuell|acquisto virtual|pagamento virtual)[^)]*\)\s*$/i, '') || catName(catOf(tx));
}

/** Server times come without a zone and are UTC; the rest of the app reads them as they are, so does this. */
export const txDate = (tx: TxItem) => new Date(tx.created_at);

export function spendByCat(txs: TxItem[], since: Date) {
  const map = new Map<Cat, number>();
  for (const tx of txs) if (tx.direction === 'out' && txDate(tx) >= since) map.set(catOf(tx), (map.get(catOf(tx)) || 0) + tx.amount);
  return [...map].map(([cat, sum]) => ({ cat, sum })).sort((a, b) => b.sum - a.sum);
}
/** 20 грудня 2027: the date in words, without the trailing «р.» / «г.». */
export const longDay = (iso: string | null | undefined, year = true): string => {
  const d = iso ? new Date(iso.length <= 10 ? `${iso}T00:00:00` : iso) : null;
  return d && !isNaN(d.getTime()) ? d.toLocaleDateString(localeForLang(trLang()), { day: 'numeric', month: 'long', ...(year ? { year: 'numeric' } : {}) }).replace(/\s[рг]\.$/, '') : '';
};
export const monthStart = () => { const d = new Date(); return new Date(d.getFullYear(), d.getMonth(), 1); };
