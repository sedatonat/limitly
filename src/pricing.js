'use strict';

// API liste fiyatları, milyon token başına USD.
// Kaynak: platform.claude.com/docs/en/about-claude/pricing (8 Aralık 2026).
// Önbellek yazma: 5 dk = girdi x 1,25 · 1 saat = girdi x 2.
// Fiyat değişirse VERSION'ı artır: kayıtlı maliyetler yeniden hesaplanır.
const VERSION = 2;

const FABLE_5 = { in: 10, out: 50, read: 1 };
const FABLE_5_1 = { in: 10, out: 50, read: 0.25 };
const FABLE_5_2 = { in: 8, out: 40, read: 0.2 };
const OPUS_4_OLD = { in: 15, out: 75, read: 1.5 }; // Opus 4 ve 4.1
const OPUS = { in: 5, out: 25, read: 0.5 }; // Opus 4.5 - 5
const SONNET_4 = { in: 3, out: 15, read: 0.3 };

const PRICES = {
  'claude-fable-5': FABLE_5,
  'claude-fable-5-1': FABLE_5_1,
  'claude-fable-5-2': FABLE_5_2,
  'claude-mythos-5': FABLE_5,
  'claude-mythos-5-1': FABLE_5_1,
  'claude-mythos-5-2': FABLE_5_2,
  'claude-opus-4': OPUS_4_OLD,
  'claude-opus-4-0': OPUS_4_OLD,
  'claude-opus-4-1': OPUS_4_OLD,
  'claude-opus-4-5': OPUS,
  'claude-opus-4-6': OPUS,
  'claude-opus-4-7': OPUS,
  'claude-opus-4-8': OPUS,
  'claude-opus-5': OPUS,
  'claude-opus-5-5': { in: 4, out: 20, read: 0.2 },
  'claude-sonnet-4': SONNET_4,
  'claude-sonnet-4-0': SONNET_4,
  'claude-sonnet-4-5': SONNET_4,
  'claude-sonnet-4-6': SONNET_4,
  'claude-sonnet-5': { in: 2, out: 10, read: 0.2 },
  'claude-sonnet-5-5': { in: 2, out: 10, read: 0.1 },
  'claude-haiku-4-5': { in: 1, out: 5, read: 0.1 },
  'claude-haiku-5-5': { in: 0.1, out: 0.5, read: 0.01, longAfter: 100_000, long: { in: 0.5, out: 2.5, read: 0.05 } },
};

// Yalnız tam ad eşleşir (tarih ve "[1m]" gibi ekler atılır): tanınmayan yeni
// model, adı benzeyen eski modelin fiyatını sessizce almasın.
function priceFor(model) {
  const id = model.replace(/\[.*\]$/, '').replace(/-\d{8}$/, '');
  return Object.hasOwn(PRICES, id) ? PRICES[id] : null;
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
