import { tr } from '../appI18n';
import type { TxItem } from '../core';
import type { IconName } from './ui';

export type Cat = 'income' | 'transfer' | 'exchange' | 'food' | 'transport' | 'shopping' | 'utilities' | 'entertainment' | 'health' | 'other';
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
  other: { name: ['Інше', 'Other'], icon: 'other' },
};
export const catName = (c: Cat) => tr(...CATS[c].name);

// The server translates descriptions into the app language, so the words come in every language we ship.
const WORDS: [Cat, string[]][] = [
  ['food', ['їж', 'продукт', 'супермаркет', 'кафе', "кав'яр", 'ресторан', 'кофейн', 'food', 'supermarket', 'grocer', 'café', 'cafe', 'supermercato', 'alimentari', 'caffè', 'supermarkt', 'lebensmittel']],
  ['health', ['аптек', 'лікар', 'клінік', 'health', 'pharmacy', 'farmacia', 'apotheke']],
  ['entertainment', ['кіно', 'кино', 'netflix', 'gaming', 'cinema', 'kino']],
  ['transport', ['таксі', 'такси', 'транспорт', 'азс', 'uber', 'bolt', 'metro', 'автобус', 'transport', 'trasport', 'verkehr', 'petrol', 'distributore', 'tankstelle']],
  ['shopping', ['шопінг', 'магаз', 'amazon', 'rozetka', 'store', 'shop', 'negozio', 'saint agnes']],
  ['utilities', ['комунал', 'коммунал', 'електрик', 'utilit', 'utenze', 'nebenkosten', "зв'яз", 'связь', 'mobile plan', 'mobilfunk', 'telefonia']],
];
export function catOf(tx: TxItem): Cat {
  if (tx.direction === 'in') return tx.tx_type === 'exchange' ? 'exchange' : 'income';
  if (tx.tx_type === 'exchange') return 'exchange';
  const d = (tx.description || '').toLowerCase();
  const hit = WORDS.find(([, ws]) => ws.some(w => d.includes(w)));
  if (hit) return hit[0];
  return /transfer|переказ|перевод|bonifico|überweisung/.test(`${tx.tx_type} ${d}`) ? 'transfer' : 'other';
}

/** "Supermarket (virtual purchase)" repeats the same words on every row; the list shows just the place. */
export const txTitle = (tx: TxItem) =>
  (tx.description || '').replace(/\s*\((?:virtual|віртуальн|виртуальн|virtuell|acquisto virtual|pagamento virtual)[^)]*\)\s*$/i, '') || catName(catOf(tx));

/** Server times come without a zone and are UTC; the rest of the app reads them as they are, so does this. */
export const txDate = (tx: TxItem) => new Date(tx.created_at);

export function spendByCat(txs: TxItem[], since: Date) {
  const map = new Map<Cat, number>();
  for (const tx of txs) if (tx.direction === 'out' && txDate(tx) >= since) map.set(catOf(tx), (map.get(catOf(tx)) || 0) + tx.amount);
  return [...map].map(([cat, sum]) => ({ cat, sum })).sort((a, b) => b.sum - a.sum);
}
export const monthStart = () => { const d = new Date(); return new Date(d.getFullYear(), d.getMonth(), 1); };
