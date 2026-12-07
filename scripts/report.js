'use strict';

// Arayüz olmadan hızlı kontrol: npm run report  (--limits: limit doluluğu)
const { Scanner } = require('../src/usage');
const { fetchLimits } = require('../src/limits');
const format = require('../src/format');

(async () => {
  const started = Date.now();
  const scanner = new Scanner();
  scanner.scan();
  console.log(`İlk tarama: ${((Date.now() - started) / 1000).toFixed(1)} sn`);
  for (const [name, p] of Object.entries(scanner.summary())) {
    console.log(name.padEnd(8), format.tokens(p.total).padStart(10), format.money(p.cost).padStart(10), `${p.requests} istek`);
  }
  const again = Date.now();
  scanner.scan();
  console.log(`İkinci tarama: ${Date.now() - again} ms`);

  if (process.argv.includes('--limits')) {
    try {
      const { plan, windows } = await fetchLimits();
      console.log('Plan:', plan);
      for (const w of windows) console.log(w.label, `%${w.percent}`, w.resetsAt);
    } catch (err) {
      console.log('Limit:', err.message);
    }
  }
})();
