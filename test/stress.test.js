'use strict';

// Çakışma testleri: aynı anda yazan ve okuyan süreçler.
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawn, execFile } = require('child_process');
const { Worker } = require('worker_threads');
const { Scanner } = require('../src/usage');
const { readLimits } = require('../src/limits');
const snapshot = require('../src/snapshot');

const NOW = Date.now();

function line(id, extra = '') {
  return `${JSON.stringify({
    timestamp: new Date(NOW - 60_000).toISOString(),
    requestId: `req_${id}`,
    message: { id: `msg_${id}`, model: 'claude-sonnet-5-5', usage: { input_tokens: 10, output_tokens: 5 }, note: extra },
  })}\n`;
}

function setup() {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'limitjar-stress-'));
  const root = path.join(dir, 'projects', 'p');
  fs.mkdirSync(root, { recursive: true });
  return { dir, root, options: { roots: [path.join(dir, 'projects')], cacheFile: path.join(dir, 'cache.json') } };
}

const run = (cmd, args, input) =>
  new Promise((resolve, reject) => {
    const p = execFile(cmd, args, (err, out) => (err ? reject(err) : resolve(out)));
    p.stdin.end(input);
  });

test('Claude Code yazarken okunan kayıt: her yanıt tam bir kez sayılır', async () => {
  const { root, options } = setup();
  const files = [0, 1, 2].map((i) => path.join(root, `s${i}.jsonl`));
  const PER_FILE = 3000;
  // Ayrı süreç: üç dosyaya rastgele parçalar halinde (yarım satırlar dahil) yazar.
  const writer = spawn(process.execPath, [
    '-e',
    `
    const fs = require('fs');
    const files = ${JSON.stringify(files)};
    const line = ${line.toString()};
    const NOW = ${NOW};
    const fds = files.map((f) => fs.openSync(f, 'a'));
    const pending = files.map((_, i) => {
      let s = '';
      for (let n = 0; n < ${PER_FILE}; n++) s += line(i + '_' + n, n % 97 === 0 ? 'ş'.repeat(3000) : '');
      return Buffer.from(s);
    });
    const pos = files.map(() => 0);
    (function step() {
      let left = false;
      pending.forEach((buf, i) => {
        if (pos[i] >= buf.length) return;
        left = true;
        const size = 1 + Math.floor(Math.random() * 4000);
        fs.writeSync(fds[i], buf.subarray(pos[i], pos[i] + size));
        pos[i] += size;
      });
      if (left) setImmediate(step);
    })();
    `,
  ]);
  const done = new Promise((r) => writer.on('exit', r));
  const s = new Scanner(options);
  let scans = 0;
  let finished = false;
  done.then(() => (finished = true));
  while (!finished) {
    s.scan();
    scans++;
    if (scans % 20 === 0) s.save(); // ara ara önbelleğe de yazılsın
    await new Promise((r) => setImmediate(r));
  }
  s.scan();
  assert.ok(scans > 20, `yazma sürerken ${scans} tarama yapıldı`);
  assert.strictEqual(s.summary().today.requests, 3 * PER_FILE);

  // Önbellekten açılan yeni tarayıcı da aynı sonucu verir, fazla saymaz.
  s.save();
  const again = new Scanner(options);
  again.scan();
  assert.strictEqual(again.summary().today.requests, 3 * PER_FILE);
});

test('1 MB okuma parçasından uzun satır ve parça sınırında Türkçe harf', () => {
  const { root, options } = setup();
  const file = path.join(root, 'a.jsonl');
  // 2,5 MB'lık tek satır: üç okuma parçasına bölünür.
  fs.writeFileSync(file, line(1, 'ğ'.repeat(1_300_000)) + line(2));
  const s = new Scanner(options);
  s.scan();
  assert.strictEqual(s.summary().today.requests, 2);
  assert.strictEqual(s.state.files[file], fs.statSync(file).size);
});

test('dosya silinip daha büyük haliyle yeniden yazılırsa yeni satırlar kaçmaz', () => {
  const { root, options } = setup();
  const file = path.join(root, 'a.jsonl');
  fs.writeFileSync(file, line(1) + line(2));
  const s = new Scanner(options);
  s.scan();
  // Başka bir program dosyayı geçici dosya + yeniden adlandırma ile baştan yazar.
  fs.writeFileSync(`${file}.new`, line(1) + line(2) + line(3) + line(4) + line(5));
  fs.renameSync(`${file}.new`, file);
  s.scan();
  assert.strictEqual(s.summary().today.requests, 5);
});

test('tarama sırasında dosya silinirse uygulama düşmez', () => {
  const { root, options } = setup();
  for (let i = 0; i < 200; i++) fs.writeFileSync(path.join(root, `f${i}.jsonl`), line(i));
  const s = new Scanner(options);
  const origOpen = fs.openSync;
  let n = 0;
  fs.openSync = (f, ...rest) => {
    // Her 10 dosyadan birini okunmadan hemen önce sil.
    if (String(f).endsWith('.jsonl') && n++ % 10 === 0) fs.rmSync(f);
    return origOpen(f, ...rest);
  };
  try {
    s.scan();
  } finally {
    fs.openSync = origOpen;
  }
  assert.strictEqual(s.summary().today.requests, 180);
  s.scan();
  assert.strictEqual(s.summary().today.requests, 180);
});

test('iki süreç aynı anda önbelleği yazarsa dosya bozulmaz', async () => {
  const { root, options } = setup();
  for (let i = 0; i < 300; i++) fs.writeFileSync(path.join(root, `f${i}.jsonl`), line(i));
  const script = `
    const { Scanner } = require(${JSON.stringify(path.join(__dirname, '..', 'src', 'usage'))});
    const s = new Scanner(${JSON.stringify(options)});
    s.scan();
    let errors = 0;
    for (let i = 0; i < 200; i++) { s.dirty = true; try { s.save(); } catch { errors++; } }
    console.log(errors);
  `;
  const outs = await Promise.all([1, 2, 3, 4].map(() => run(process.execPath, ['-e', script], '')));
  const errors = outs.reduce((n, o) => n + Number(o.trim()), 0);
  const cache = JSON.parse(fs.readFileSync(options.cacheFile, 'utf8'));
  assert.strictEqual(Object.keys(cache.files).length, 300);
  assert.strictEqual(errors, 0, 'aynı anda yazmada hata çıkmamalı');
  const left = fs.readdirSync(path.dirname(options.cacheFile)).filter((f) => f.includes('.tmp'));
  assert.deepStrictEqual(left, [], 'geride geçici dosya kalmamalı');
});

test('widget okurken özet yazılıyor: widget hiç yarım dosya görmez', async () => {
  const { dir } = setup();
  const snapDir = path.join(dir, 'limitjar');
  snapshot.write({ v: 1, n: -1 }, snapDir);
  const file = path.join(snapDir, 'snapshot.json');
  const reader = spawn(process.execPath, [
    '-e',
    `
    const fs = require('fs');
    let bad = 0, reads = 0;
    const end = Date.now() + 1500;
    while (Date.now() < end) {
      try { JSON.parse(fs.readFileSync(${JSON.stringify(file)}, 'utf8')); reads++; } catch (e) { bad++; }
    }
    console.log(JSON.stringify({ bad, reads }));
    `,
  ]);
  let out = '';
  reader.stdout.on('data', (d) => (out += d));
  const done = new Promise((r) => reader.on('exit', r));
  let n = 0;
  let finished = false;
  done.then(() => (finished = true));
  while (!finished) {
    snapshot.write({ v: 1, n: n++, pad: 'x'.repeat(n % 5000) }, snapDir);
    if (n % 50 === 0) await new Promise((r) => setImmediate(r));
  }
  const { bad, reads } = JSON.parse(out);
  assert.ok(reads > 100 && n > 100, `${reads} okuma, ${n} yazma`);
  assert.strictEqual(bad, 0);
});

test('birkaç Claude Code oturumu durum satırını aynı anda çalıştırır', { skip: process.platform !== 'darwin' }, async () => {
  const { dir } = setup();
  const limDir = path.join(dir, 'limitjar');
  fs.mkdirSync(limDir);
  const script = path.join(limDir, 'statusline.sh');
  fs.copyFileSync(path.join(__dirname, '..', 'scripts', 'statusline.sh'), script);
  const input = (p) =>
    JSON.stringify({ rate_limits: { seven_day: { used_percentage: p, resets_at: Math.round(NOW / 1000) + 86400 } } });

  let stop = false;
  let badReads = 0;
  let reads = 0;
  const reading = (async () => {
    while (!stop) {
      const raw = fs.existsSync(path.join(limDir, 'limits.json')) && fs.readFileSync(path.join(limDir, 'limits.json'), 'utf8');
      if (raw) {
        reads++;
        try {
          JSON.parse(raw);
        } catch {
          badReads++;
        }
      }
      await new Promise((r) => setImmediate(r));
    }
  })();
  const outs = await Promise.all(Array.from({ length: 40 }, (_, i) => run('/bin/sh', [script], input(i + 1))));
  stop = true;
  await reading;

  assert.ok(outs.every((o, i) => o.includes(`hafta %${i + 1}`)), 'her oturum kendi satırını görür');
  assert.strictEqual(badReads, 0, `${reads} okumada yarım dosya görülmemeli`);
  const w = readLimits(limDir).windows[0];
  assert.ok(w.percent >= 1 && w.percent <= 40);
  assert.deepStrictEqual(fs.readdirSync(limDir).filter((f) => f.includes('tmp')), []);

  // Limit bilgisi olmayan ya da bozuk girdi son iyi veriyi silmez.
  await run('/bin/sh', [script], '{"model":{}}');
  await run('/bin/sh', [script], 'bozuk {');
  await run('/bin/sh', [script], '');
  assert.strictEqual(readLimits(limDir).windows[0].percent, w.percent);
});

test('üst üste gelen tarama istekleri sırayla işlenir, iş parçacığı düşmez', async () => {
  const { root, dir } = setup();
  for (let i = 0; i < 500; i++) fs.writeFileSync(path.join(root, `f${i}.jsonl`), line(i));
  const worker = new Worker(path.join(__dirname, '..', 'src', 'worker.js'), {
    workerData: { cacheFile: path.join(dir, 'cache.json') },
    env: { ...process.env, CLAUDE_CONFIG_DIR: dir },
  });
  const summaries = [];
  const got = new Promise((resolve, reject) => {
    worker.on('error', reject);
    worker.on('message', (m) => {
      if (m.type === 'error') reject(new Error(m.message));
      if (m.type === 'summary') summaries.push(m.summary.today.requests);
      if (summaries.length === 25) resolve();
    });
  });
  for (let i = 0; i < 25; i++) worker.postMessage('scan');
  await got;
  await worker.terminate();
  assert.deepStrictEqual(new Set(summaries), new Set([500]));
});
