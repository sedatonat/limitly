'use strict';

// Tarama ayrı iş parçacığında: büyük kayıtlar arayüzü dondurmasın.
const { parentPort, workerData } = require('worker_threads');
const { Scanner } = require('./usage');

const scanner = new Scanner({ cacheFile: workerData.cacheFile });
let lastSave = 0;

parentPort.on('message', (msg) => {
  if (msg !== 'scan') return;
  try {
    let lastReport = 0;
    scanner.scan((ratio) => {
      if (Date.now() - lastReport < 500) return;
      lastReport = Date.now();
      parentPort.postMessage({ type: 'progress', ratio });
    });
    if (Date.now() - lastSave > 60_000) {
      scanner.save();
      lastSave = Date.now();
    }
    parentPort.postMessage({ type: 'summary', summary: scanner.summary() });
  } catch (err) {
    parentPort.postMessage({ type: 'error', message: String(err && err.message) });
  }
});
