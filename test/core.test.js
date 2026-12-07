'use strict';

const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { Scanner } = require('../src/usage');
const { parseWindows } = require('../src/limits');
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
});

test('limit yanıtı okunur, boş pencereler atlanır', () => {
  const w = parseWindows({
    seven_day: { utilization: 12, resets_at: '2026-12-10T00:00:00Z' },
    five_hour: { utilization: 140, resets_at: null },
    seven_day_opus: null,
    extra_usage: { is_enabled: false },
  });
  assert.deepStrictEqual(w.map((x) => [x.key, x.percent]), [['five_hour', 100], ['seven_day', 12]]);
});

test('yeni limits listesi biçimi okunur', () => {
  const w = parseWindows({
    five_hour: null,
    limits: [
      { kind: 'weekly_scoped', group: 'weekly', percent: 0, scope: { model: { display_name: 'Fable' } } },
      { kind: 'weekly_all', group: 'weekly', percent: 39, scope: null },
      { kind: 'session', group: 'session', percent: 7, scope: null },
    ],
  });
  assert.deepStrictEqual(w.map((x) => [x.label, x.percent]), [
    ['5 saatlik', 7],
    ['Haftalık (tüm modeller)', 39],
    ['Haftalık Fable', 0],
  ]);
});
