'use strict';

// API liste fiyatları, milyon token başına USD (Kasım 2026).
// Önbellek yazma: 5 dk = girdi x 1,25 · 1 saat = girdi x 2.
// Fiyat değişirse VERSION'ı artır: kayıtlı maliyetler yeniden hesaplanır.
const VERSION = 1;

const PRICES = [
  ['claude-fable-5-2', { in: 8, out: 40, read: 0.2 }],
  ['claude-fable-5', { in: 10, out: 50, read: 1 }],
  ['claude-opus-5-5', { in: 4, out: 20, read: 0.2 }],
  ['claude-opus-5', { in: 5, out: 25, read: 0.5 }],
  ['claude-opus-4', { in: 5, out: 25, read: 0.5 }],
  ['claude-sonnet-5-5', { in: 2, out: 10, read: 0.1 }],
  ['claude-sonnet-5', { in: 2, out: 10, read: 0.2 }],
  ['claude-sonnet-4', { in: 3, out: 15, read: 0.3 }],
  ['claude-haiku-5-5', { in: 0.1, out: 0.5, read: 0.01, longAfter: 100_000, long: { in: 0.5, out: 2.5, read: 0.05 } }],
  ['claude-haiku-4', { in: 1, out: 5, read: 0.1 }],
];

function priceFor(model) {
  const hit = PRICES.find(([prefix]) => model.startsWith(prefix));
  return hit ? hit[1] : null;
}

/** t: { input, output, write5m, write1h, read } · bilinmeyen modelde null */
function costOf(model, t) {
  let p = priceFor(model);
  if (!p) return null;
  if (p.longAfter && t.input + t.write5m + t.write1h + t.read > p.longAfter) p = p.long;
  return (
    (t.input * p.in +
      t.output * p.out +
      t.write5m * p.in * 1.25 +
      t.write1h * p.in * 2 +
      t.read * p.read) /
    1_000_000
  );
}

module.exports = { VERSION, costOf, priceFor };
