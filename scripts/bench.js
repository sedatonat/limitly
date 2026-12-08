'use strict';

// Hız ölçümü: npm run bench
// Gerçek Claude Code kayıtlarını yalnız OKUR; önbelleği geçici bir klasöre yazar.
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');
const { Scanner, logRoots } = require('../src/usage');
const { readLimits } = require('../src/limits');
const snapshot = require('../src/snapshot');

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'limitjar-bench-'));
const cacheFile = path.join(tmp, 'usage-cache.json');
const mb = (n) => `${(n / 1048576).toFixed(1)} MB`;
const rows = [];

function time(label, fn, repeat = 1) {
  const runs = [];
  let result;
  for (let i = 0; i < repeat; i++) {
    const t = process.hrtime.bigint();
    result = fn();
    runs.push(Number(process.hrtime.bigint() - t) / 1e6);
  }
  runs.sort((a, b) => a - b);
  const median = runs[Math.floor(runs.length / 2)];
  rows.push([label, repeat > 1 ? `${median.toFixed(1)} ms (orta, ${repeat} kez)` : `${median.toFixed(0)} ms`]);
  return result;
}

// Kayıt boyutu
let files = 0;
let bytes = 0;
const cutoff = Date.now() - 31 * 86_400_000;
let recentBytes = 0;
const walk = (dir) => {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, e.name);
    if (e.isDirectory()) walk(full);
    else if (e.name.endsWith('.jsonl')) {
      const st = fs.statSync(full);
      files++;
      bytes += st.size;
      if (st.mtimeMs >= cutoff) recentBytes += st.size;
    }
  }
};
for (const root of logRoots()) if (fs.existsSync(root)) walk(root);
rows.push(['Kayıt dosyası', `${files} (${mb(bytes)}; son 31 gün ${mb(recentBytes)})`]);

// 1) İlk tarama (önbellek yok): uygulama ilk açıldığında
const rssBefore = process.memoryUsage().rss;
let peak = rssBefore;
const watch = setInterval(() => (peak = Math.max(peak, process.memoryUsage().rss)), 20);
const cold = new Scanner({ cacheFile });
const t0 = Date.now();
time('İlk tarama (önbelleksiz)', () => cold.scan(() => (peak = Math.max(peak, process.memoryUsage().rss))));
const secs = (Date.now() - t0) / 1000;
clearInterval(watch);
rows.push(['  okuma hızı', `${(recentBytes / 1048576 / secs).toFixed(0)} MB/sn`]);
rows.push(['  bellek artışı (en çok)', mb(peak - rssBefore)]);

// 2) Değişiklik yokken tarama: her 30 sn'de bir
time('Sonraki tarama (değişiklik yok)', () => cold.scan(), 10);

// 3) Önbellek
time('Önbelleği diske yazma', () => {
  cold.dirty = true;
  cold.save();
}, 5);
rows.push(['  önbellek boyutu', mb(fs.statSync(cacheFile).size)]);
time('Önbellekle açılış (okuma + tarama)', () => new Scanner({ cacheFile }).scan(), 5);

// 4) Özet: panel her açıldığında
time('Özet hesaplama', () => cold.summary(), 50);
rows.push(['  panele giden veri', `${(JSON.stringify(cold.summary()).length / 1024).toFixed(1)} KB`]);

// 5) Limit dosyası ve widget özeti
time('Limit dosyasını okuma', () => readLimits(), 200);
const snapDir = path.join(tmp, 'snap');
let n = 0;
time('Widget özetini yazma (değişince)', () => snapshot.write({ v: 1, n: n++ }, snapDir), 200);
time('Widget özetini yazma (aynıysa)', () => snapshot.write({ v: 1, n }, snapDir), 200);

// 6) Durum satırı betiği: Claude Code her güncellemede çalıştırır
if (process.platform === 'darwin') {
  const dir = path.join(tmp, 'limitjar');
  fs.mkdirSync(dir);
  fs.copyFileSync(path.join(__dirname, 'statusline.sh'), path.join(dir, 'statusline.sh'));
  const input = JSON.stringify({
    model: { display_name: 'Sonnet' },
    rate_limits: {
      five_hour: { used_percentage: 23.4, resets_at: 1765000000 },
      seven_day: { used_percentage: 48, resets_at: 1765500000 },
    },
  });
  time('Durum satırı betiği (bir çalışma)', () => execFileSync('/bin/sh', [path.join(dir, 'statusline.sh')], { input }), 20);
}

fs.rmSync(tmp, { recursive: true, force: true });
const width = Math.max(...rows.map((r) => r[0].length));
for (const [k, v] of rows) console.log(`${k.padEnd(width)}  ${v}`);
