'use strict';

// Abonelik limit doluluğu. Claude Code'un oturum anahtarı yalnız okunur ve
// yalnız api.anthropic.com'a gönderilir; saklanmaz, yazdırılmaz, yenilenmez
// (yenilemek Claude Code'un oturumunu bozabilir). Uç nokta resmî değildir.
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFile } = require('child_process');

const URL = 'https://api.anthropic.com/api/oauth/usage';

const LABELS = {
  five_hour: '5 saatlik',
  seven_day: 'Haftalık (tüm modeller)',
  seven_day_opus: 'Haftalık Opus',
  seven_day_sonnet: 'Haftalık Sonnet',
};

class LimitError extends Error {
  constructor(message, retryAfter = 0) {
    super(message);
    this.retryAfter = retryAfter;
  }
}

function keychain() {
  return new Promise((resolve) => {
    execFile(
      '/usr/bin/security',
      ['find-generic-password', '-s', 'Claude Code-credentials', '-w'],
      { timeout: 30_000 },
      (err, stdout) => resolve(err ? null : stdout),
    );
  });
}

async function readCredentials() {
  const sources = [];
  if (process.platform === 'darwin') sources.push(await keychain());
  const dir = process.env.CLAUDE_CONFIG_DIR || path.join(os.homedir(), '.claude');
  try {
    sources.push(fs.readFileSync(path.join(dir, '.credentials.json'), 'utf8'));
  } catch {
    // dosya yoksa sorun değil
  }
  const found = [];
  for (const raw of sources) {
    try {
      const o = JSON.parse(raw).claudeAiOauth;
      if (o && o.accessToken) found.push(o);
    } catch {
      // okunamayan kaynak atlanır
    }
  }
  // Birden çok kaynak varsa en geç biteni kullan.
  return found.sort((a, b) => (b.expiresAt || 0) - (a.expiresAt || 0))[0] || null;
}

const clamp = (n) => Math.max(0, Math.min(100, n));

/** Yeni biçim: limits[] · her limit için { kind, percent, resets_at, scope } */
function parseList(list) {
  return list
    .filter((l) => l && typeof l.percent === 'number')
    .map((l) => {
      const model = l.scope && l.scope.model && l.scope.model.display_name;
      let key = l.kind;
      if (l.group === 'session' || l.kind === 'session') key = 'five_hour';
      else if (l.kind === 'weekly_all') key = 'seven_day';
      else if (model) key = `${l.kind}:${model}`;
      const label = LABELS[key] || (model ? `Haftalık ${model}` : String(l.kind));
      return { key, label, percent: clamp(l.percent), resetsAt: l.resets_at || null };
    })
    .sort((a, b) => rank(a.key) - rank(b.key));
}

function rank(key) {
  const order = Object.keys(LABELS);
  return order.indexOf(key) === -1 ? order.length : order.indexOf(key);
}

/** Eski biçim: { five_hour: { utilization, resets_at }, ... } */
function parseWindows(body) {
  if (body && Array.isArray(body.limits)) {
    const fromList = parseList(body.limits);
    if (fromList.length) return fromList;
  }
  return Object.entries(body || {})
    .filter(([k, v]) => LABELS[k] && v && typeof v.utilization === 'number')
    .sort(([a], [b]) => rank(a) - rank(b))
    .map(([key, v]) => ({
      key,
      label: LABELS[key],
      percent: clamp(v.utilization),
      resetsAt: v.resets_at || null,
    }));
}

async function fetchLimits() {
  const cred = await readCredentials();
  if (!cred) throw new LimitError('Claude Code oturumu bulunamadı. Terminalde "claude" ile giriş yap.');
  if (cred.expiresAt && cred.expiresAt < Date.now()) {
    throw new LimitError('Oturum anahtarının süresi dolmuş. Terminalde "claude" açıp bir mesaj gönderince yenilenir.');
  }
  let res;
  try {
    res = await fetch(URL, {
      headers: {
        Authorization: `Bearer ${cred.accessToken}`,
        'anthropic-beta': 'oauth-2025-04-20',
      },
      redirect: 'error',
      signal: AbortSignal.timeout(15_000),
    });
  } catch {
    throw new LimitError('Anthropic\'e ulaşılamadı.');
  }
  if (res.status === 429) {
    throw new LimitError('Limit sorgusu çok sık yapıldı, biraz sonra yeniden denenecek.', Number(res.headers.get('retry-after')) || 600);
  }
  if (res.status === 401 || res.status === 403) {
    throw new LimitError('Oturum anahtarı kabul edilmedi. Claude Code\'da yeniden giriş yap.');
  }
  if (!res.ok) throw new LimitError(`Limit sorgusu başarısız (${res.status}).`);
  const windows = parseWindows(await res.json());
  if (!windows.length) throw new LimitError('Limit bilgisi beklenen biçimde gelmedi.');
  return { plan: cred.subscriptionType || null, windows };
}

module.exports = { fetchLimits, parseWindows };
