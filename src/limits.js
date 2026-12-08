'use strict';

// Abonelik limit doluluğu. Uygulama hiçbir oturum anahtarı okumaz ve internete
// bağlanmaz. Claude Code, durum satırı betiğine limit bilgisini resmî olarak
// verir; scripts/statusline.sh onu bir dosyaya yazar, biz yalnız o dosyayı okuruz.
const fs = require('fs');
const os = require('os');
const path = require('path');

const LABELS = { five_hour: '5 saatlik', seven_day: 'Haftalık (tüm modeller)' };

const folder = () => path.join(process.env.CLAUDE_CONFIG_DIR || path.join(os.homedir(), '.claude'), 'limitjar');

/** { five_hour: { used_percentage, resets_at (saniye) }, seven_day: ... } */
function parseLimits(body) {
  return Object.keys(LABELS)
    .filter((key) => body && body[key] && typeof body[key].used_percentage === 'number')
    .map((key) => {
      const { used_percentage: used, resets_at: resets } = body[key];
      return {
        key,
        label: LABELS[key],
        percent: Math.max(0, Math.min(100, used)),
        resetsAt: Number.isFinite(resets) ? new Date(resets * 1000).toISOString() : null,
      };
    });
}

const mtime = (file) => {
  try {
    return fs.statSync(file).mtimeMs;
  } catch {
    return null;
  }
};

/**
 * windows: sıfırlanma zamanı geçmemiş limitler · at: verinin yazıldığı an
 * calledAt: Claude Code betiği en son ne zaman çalıştırdı (limit vermese de)
 */
function readLimits(dir = folder(), now = Date.now()) {
  const file = path.join(dir, 'limits.json');
  let windows = [];
  try {
    windows = parseLimits(JSON.parse(fs.readFileSync(file, 'utf8'))).filter(
      (w) => !(w.resetsAt && Date.parse(w.resetsAt) < now),
    );
  } catch {
    // dosya yok ya da yarım: veri yok sayılır
  }
  return { windows, at: mtime(file), calledAt: mtime(path.join(dir, 'last-call')) };
}

module.exports = { readLimits, parseLimits, folder };
