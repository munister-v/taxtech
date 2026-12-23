/** Calendar days from today to the same day `m` months on: the bank counts a deposit by them, not by months of thirty days. */
export function termDays(m: number): number {
  const a = new Date(), last = new Date(a.getFullYear(), a.getMonth() + m + 1, 0).getDate();
  return Math.round((Date.UTC(a.getFullYear(), a.getMonth() + m, Math.min(a.getDate(), last)) - Date.UTC(a.getFullYear(), a.getMonth(), a.getDate())) / 864e5);
}
