'use strict';

// Arayüz olmadan hızlı kontrol: npm run report  (--limits: limit doluluğu)
const { Scanner } = require('../src/usage');
const { readLimits } = require('../src/limits');
const format = require('../src/format');

(() => {
  const started = Date.now();
  const scanner = new Scanner();
  scanner.scan();
  console.log(`İlk tarama: ${((Date.now() - started) / 1000).toFixed(1)} sn`);
  for (const [name, p] of Object.entries(scanner.summary())) {
    if (name === 'days') continue;
    console.log(name.padEnd(8), format.tokens(p.total).padStart(10), format.money(p.cost).padStart(10), `${p.requests} istek`);
  }
  const again = Date.now();
  scanner.scan();
  console.log(`İkinci tarama: ${Date.now() - again} ms`);

  if (process.argv.includes('--limits')) {
    const { windows, at, calledAt } = readLimits();
    console.log('Durum satırı son çağrı:', calledAt ? new Date(calledAt).toLocaleString('tr-TR') : 'hiç');
    console.log('Limit verisi:', at ? new Date(at).toLocaleString('tr-TR') : 'yok');
    for (const w of windows) console.log(w.label, `%${w.percent}`, w.resetsAt);
  }
})();
