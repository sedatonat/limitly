'use strict';

// Widget'ların okuduğu küçük özet: yalnız yüzdeler, zamanlar ve bugünkü token
// toplamı. Proje adı, sohbet veya anahtar yazılmaz.
const fs = require('fs');
const path = require('path');
const { folder } = require('./limits');

const WINDOWS = { five_hour: ['Claude 5 saatlik', 5 * 3600], seven_day: ['Claude haftalık', 7 * 86400] };

function build(limits, todayTokens) {
  const at = limits ? Math.round(limits.at / 1000) : null;
  return {
    v: 1,
    rows: (limits ? limits.windows : [])
      .filter((w) => WINDOWS[w.key])
      .map((w) => ({
        id: w.key,
        title: WINDOWS[w.key][0],
        used: w.percent,
        resetsAt: w.resetsAt ? Math.round(Date.parse(w.resetsAt) / 1000) : null,
        window: WINDOWS[w.key][1],
      })),
    measuredAt: at,
    todayTokens: todayTokens ?? null,
  };
}

let last = '';

/** İçerik değiştiyse yazar. Klasör yoksa (durum satırı kurulmamış) oluşturur. */
function write(snapshot, dir = folder()) {
  const text = JSON.stringify(snapshot);
  const file = path.join(dir, 'snapshot.json');
  if (file + text === last) return false;
  const tmp = `${file}.${process.pid}.${Math.random().toString(36).slice(2, 10)}.tmp`;
  try {
    fs.mkdirSync(dir, { recursive: true });
    fs.writeFileSync(tmp, text, { mode: 0o600 });
    fs.renameSync(tmp, file);
  } catch {
    fs.rmSync(tmp, { force: true });
    return false; // yazılamazsa uygulama çalışmaya devam etsin
  }
  last = file + text;
  return true;
}

module.exports = { build, write };
