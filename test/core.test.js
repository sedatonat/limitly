'use strict';

const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Scanner } = require('../src/usage');
const { execFileSync } = require('child_process');
const { readLimits, parseLimits } = require('../src/limits');
const { costOf } = require('../src/pricing');

const NOW = Date.parse('2026-12-07T12:30:00Z');

function line(id, { input = 100, output = 50, ts = NOW - 60_000, model = 'claude-sonnet-5-5' } = {}) {
  return `${JSON.stringify({
    timestamp: new Date(ts).toISOString(),
    requestId: `req_${id}`,
    message: { id: `msg_${id}`, model, usage: { input_tokens: input, output_tokens: output } },
  })}\n`;
}

function setup() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'meter-'));
  const root = path.join(dir, 'projects', 'p');
  fs.mkdirSync(root, { recursive: true });
  const options = { roots: [path.join(dir, 'projects')], cacheFile: path.join(dir, 'cache.json'), now: () => NOW };
  return { root, options };
}

test('tekrarlanan yanıt bir kez sayılır (aynı dosyada ve başka dosyada)', () => {
  const { root, options } = setup();
  fs.writeFileSync(path.join(root, 'a.jsonl'), line(1) + line(1) + line(2));
  fs.writeFileSync(path.join(root, 'b.jsonl'), line(1));
  const s = new Scanner(options);
  s.scan();
  assert.strictEqual(s.summary().today.requests, 2);
  assert.strictEqual(s.summary().today.total, 300);
});

test('yarım satır sonraki taramada tamamlanır; önbellek yeniden saymaz', () => {
  const { root, options } = setup();
  const file = path.join(root, 'a.jsonl');
  const second = line(2);
  fs.writeFileSync(file, line(1) + second.slice(0, 20));
  const s = new Scanner(options);
  s.scan();
  assert.strictEqual(s.summary().today.requests, 1);
  fs.appendFileSync(file, second.slice(20));
  s.scan();
  assert.strictEqual(s.summary().today.requests, 2);
  s.save();
  const again = new Scanner(options);
  again.scan();
  assert.strictEqual(again.summary().today.requests, 2);
});

test('dönemler ayrılır, 31 günden eskisi atılır', () => {
  const { root, options } = setup();
  const day = 86_400_000;
  fs.writeFileSync(
    path.join(root, 'a.jsonl'),
    line(1) + line(2, { ts: NOW - 3 * day }) + line(3, { ts: NOW - 20 * day }) + line(4, { ts: NOW - 40 * day }),
  );
  const s = new Scanner(options);
  s.scan();
  const sum = s.summary();
  assert.deepStrictEqual([sum.today.requests, sum.week.requests, sum.month.requests], [1, 2, 3]);
});

test('maliyet ve bilinmeyen model', () => {
  const t = { input: 1e6, output: 1e6, write5m: 0, write1h: 1e6, read: 1e6 };
  assert.strictEqual(costOf('claude-opus-5-5', t), 4 + 20 + 8 + 0.2);
  assert.strictEqual(costOf('claude-yeni-9', t), null);
  assert.strictEqual(costOf('claude-fable-5-1', t), 10 + 50 + 20 + 0.25);
  assert.strictEqual(costOf('claude-opus-4-20250514', t), 15 + 75 + 30 + 1.5);
  assert.strictEqual(costOf('claude-opus-4-1-20250805', t), 15 + 75 + 30 + 1.5);
  assert.strictEqual(costOf('claude-haiku-4-5-20251001', t), 1 + 5 + 2 + 0.1);
  assert.strictEqual(costOf('claude-opus-5-9', t), null);
});

test('durum satırı limitleri okunur, eksik pencere atlanır', () => {
  const w = parseLimits({ seven_day: { used_percentage: 12 }, five_hour: { used_percentage: 140, resets_at: NOW / 1000 } });
  assert.deepStrictEqual(w.map((x) => [x.key, x.percent]), [['five_hour', 100], ['seven_day', 12]]);
  assert.strictEqual(w[0].resetsAt, new Date(NOW).toISOString());
  assert.deepStrictEqual(parseLimits(null), []);
});

test('betik yalnız limitleri yazar; süresi geçen pencere gösterilmez', { skip: process.platform !== 'darwin' }, () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'meter-sl-'));
  const script = path.join(dir, 'statusline.sh');
  fs.copyFileSync(path.join(__dirname, '..', 'scripts', 'statusline.sh'), script);
  const run = (input) => execFileSync('/bin/sh', [script], { input: JSON.stringify(input), encoding: 'utf8' });

  run({ cwd: '/gizli/proje' });
  assert.deepStrictEqual(readLimits(dir, NOW).windows, []);
  assert.ok(readLimits(dir, NOW).calledAt);

  const out = run({
    cwd: '/gizli/proje',
    rate_limits: {
      five_hour: { used_percentage: 23.5, resets_at: NOW / 1000 - 60 },
      seven_day: { used_percentage: 41.2, resets_at: NOW / 1000 + 3600 },
    },
  });
  assert.strictEqual(out.trim(), '5 saat %24  hafta %41');
  assert.ok(!fs.readFileSync(path.join(dir, 'limits.json'), 'utf8').includes('gizli'));
  assert.deepStrictEqual(readLimits(dir, NOW).windows.map((w) => w.key), ['seven_day']);
});

test('widget özeti yalnız yüzde, zaman ve token toplamı taşır', () => {
  const snapshot = require('../src/snapshot');
  const s = snapshot.build({ at: NOW, windows: [{ key: 'seven_day', percent: 48, resetsAt: new Date(NOW).toISOString() }] }, 123);
  assert.deepStrictEqual(s.rows, [{ id: 'seven_day', title: 'Claude haftalık', used: 48, resetsAt: NOW / 1000, window: 604800 }]);
  assert.deepStrictEqual(Object.keys(s).sort(), ['measuredAt', 'rows', 'todayTokens', 'v']);
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'meter-snap-'));
  assert.strictEqual(snapshot.write(s, dir), true);
  assert.strictEqual(snapshot.write(s, dir), false);
  assert.deepStrictEqual(snapshot.build(null, null).rows, []);
});

test('tahmin: hız yüksekse ne kadar önce biteceğini, değilse yeteceğini söyler', () => {
  const { pace, span } = require('../src/pace');
  const hour = 3_600_000;
  // Haftalık pencerenin 66. saatinde %48 kullanılmış (102 saat kalmış).
  const base = { key: 'seven_day', resetsAt: NOW + 102 * hour, at: NOW, now: NOW };
  const short = pace({ ...base, used: 48 });
  assert.deepStrictEqual([short.state, span(short.early), short.cut], ['short', '1 gün', 30]);
  assert.strictEqual(pace({ ...base, used: 20 }).state, 'enough');
  assert.strictEqual(pace({ ...base, used: 100 }).state, 'done');
  assert.strictEqual(pace({ ...base, used: 5, resetsAt: NOW + 167 * hour }).state, 'unknown');
});

test('son 7 gün gün gün toplanır', () => {
  const { root, options } = setup();
  const day = 86_400_000;
  fs.writeFileSync(path.join(root, 'a.jsonl'), line(1) + line(2, { ts: NOW - 3 * day }) + line(3, { ts: NOW - 20 * day }));
  const s = new Scanner(options);
  s.scan();
  assert.deepStrictEqual(s.summary().days.map((d) => d.total), [0, 0, 0, 150, 0, 0, 150]);
});
