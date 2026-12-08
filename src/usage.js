'use strict';

// Claude Code'un JSONL kayıtlarından token sayımı.
// Dosyalar bir kez okunur; sonraki taramalar yalnız eklenen satırları okur.
const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const pricing = require('./pricing');

const KEEP_DAYS = 31;
const HOUR = 3_600_000;
const DAY = 24 * HOUR;
const CACHE_VERSION = 1;
const NEEDLE = Buffer.from('"usage"');

function logRoots() {
  const env = process.env.CLAUDE_CONFIG_DIR;
  const bases = env
    ? env.split(',')
    : [path.join(os.homedir(), '.claude'), path.join(os.homedir(), '.config', 'claude')];
  return bases.map((b) => path.join(b.trim(), 'projects'));
}

function listLogs(dir, out = []) {
  let entries;
  try {
    entries = fs.readdirSync(dir, { withFileTypes: true });
  } catch {
    return out;
  }
  for (const e of entries) {
    const full = path.join(dir, e.name);
    if (e.isDirectory()) listLogs(full, out);
    else if (e.name.endsWith('.jsonl')) out.push(full);
  }
  return out;
}

function emptyState() {
  return { version: CACHE_VERSION, pricing: pricing.VERSION, files: {}, buckets: {}, seen: {} };
}

function loadState(file) {
  try {
    const s = JSON.parse(fs.readFileSync(file, 'utf8'));
    if (s.version !== CACHE_VERSION || s.pricing !== pricing.VERSION) return emptyState();
    return s;
  } catch {
    return emptyState();
  }
}

function saveState(file, state) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  // Geçici dosya adı her yazışta farklı: aynı anda yazan iki süreç çakışmasın.
  const tmp = `${file}.${process.pid}.${crypto.randomBytes(4).toString('hex')}.tmp`;
  try {
    fs.writeFileSync(tmp, JSON.stringify(state));
    fs.renameSync(tmp, file);
  } catch (err) {
    fs.rmSync(tmp, { force: true });
    throw err;
  }
}

class Scanner {
  constructor({ cacheFile = null, roots = logRoots(), now = Date.now } = {}) {
    this.cacheFile = cacheFile;
    this.roots = roots;
    this.now = now;
    this.state = cacheFile ? loadState(cacheFile) : emptyState();
    // Aynı yanıt birkaç satırda ve devam ettirilen oturumlarda tekrar eder.
    this.seen = new Set();
    for (const list of Object.values(this.state.seen)) for (const h of list) this.seen.add(h);
    this.dirty = false;
  }

  scan(onProgress) {
    const cutoff = this.now() - KEEP_DAYS * DAY;
    this.prune(cutoff);

    const todo = [];
    const alive = new Set();
    for (const root of this.roots) {
      for (const file of listLogs(root)) {
        let st;
        try {
          st = fs.statSync(file);
        } catch {
          continue;
        }
        if (st.mtimeMs < cutoff) continue;
        alive.add(file);
        let offset = this.state.files[file] || 0;
        if (st.size < offset) offset = 0; // dosya yeniden yazılmış
        if (st.size > offset) todo.push({ file, offset, size: st.size });
      }
    }
    for (const file of Object.keys(this.state.files)) {
      if (!alive.has(file)) delete this.state.files[file];
    }

    const total = todo.reduce((n, t) => n + t.size - t.offset, 0);
    let done = 0;
    for (const t of todo) {
      try {
        this.state.files[t.file] = this.readFrom(t.file, t.offset, t.size, cutoff);
        this.dirty = true;
      } catch {
        // Silinmiş ya da kilitli dosya: sonraki taramada yeniden denenir.
      }
      done += t.size - t.offset;
      if (onProgress) onProgress(total ? done / total : 1);
    }
  }

  /** Tamamlanmış satırları işler, son tam satırın bittiği konumu döndürür. */
  readFrom(file, offset, size, cutoff) {
    const fd = fs.openSync(file, 'r');
    try {
      const chunk = Buffer.allocUnsafe(1 << 20);
      let rest = [];
      let pos = offset;
      let consumed = offset;
      while (pos < size) {
        const n = fs.readSync(fd, chunk, 0, Math.min(chunk.length, size - pos), pos);
        if (!n) break;
        pos += n;
        let start = 0;
        let nl;
        while ((nl = chunk.indexOf(10, start)) !== -1 && nl < n) {
          let line = chunk.subarray(start, nl);
          if (rest.length) {
            line = Buffer.concat([...rest, line]);
            rest = [];
          }
          if (line.includes(NEEDLE)) this.addLine(line.toString('utf8'), cutoff);
          start = nl + 1;
          consumed = pos - n + start;
        }
        if (start < n) rest.push(Buffer.from(chunk.subarray(start, n)));
      }
      return consumed;
    } finally {
      fs.closeSync(fd);
    }
  }

  addLine(line, cutoff) {
    let o;
    try {
      o = JSON.parse(line);
    } catch {
      return;
    }
    const m = o && o.message;
    const u = m && m.usage;
    if (!u || !m.model || m.model === '<synthetic>') return;
    const ts = Date.parse(o.timestamp);
    if (!(ts >= cutoff)) return;

    if (m.id) {
      const hash = parseInt(
        crypto.createHash('sha1').update(`${m.id}:${o.requestId || ''}`).digest('hex').slice(0, 13),
        16,
      );
      if (this.seen.has(hash)) return;
      this.seen.add(hash);
      const day = Math.floor(ts / DAY);
      (this.state.seen[day] ||= []).push(hash);
    }

    const cc = u.cache_creation || {};
    const write = u.cache_creation_input_tokens || 0;
    const write1h = cc.ephemeral_1h_input_tokens || 0;
    const t = {
      input: u.input_tokens || 0,
      output: u.output_tokens || 0,
      write5m: Math.max(0, write - write1h),
      write1h,
      read: u.cache_read_input_tokens || 0,
    };
    const cost = pricing.costOf(m.model, t);

    const hour = Math.floor(ts / HOUR);
    const models = (this.state.buckets[hour] ||= {});
    // [girdi, çıktı, önbellek yazma, önbellek okuma, maliyet, istek, fiyatsız istek]
    const b = (models[m.model] ||= [0, 0, 0, 0, 0, 0, 0]);
    b[0] += t.input;
    b[1] += t.output;
    b[2] += t.write5m + t.write1h;
    b[3] += t.read;
    b[4] += cost || 0;
    b[5] += 1;
    if (cost === null) b[6] += 1;
  }

  prune(cutoff) {
    for (const hour of Object.keys(this.state.buckets)) {
      if ((Number(hour) + 1) * HOUR < cutoff) delete this.state.buckets[hour];
    }
    for (const day of Object.keys(this.state.seen)) {
      if ((Number(day) + 1) * DAY < cutoff) {
        for (const h of this.state.seen[day]) this.seen.delete(h);
        delete this.state.seen[day];
      }
    }
  }

  save() {
    if (!this.cacheFile || !this.dirty) return;
    saveState(this.cacheFile, this.state);
    this.dirty = false;
  }

  /** Bugün, son 5 saat, son 7 ve 30 gün (yerel saat, saatlik hassasiyet). */
  summary() {
    const now = this.now();
    const midnight = new Date(now);
    midnight.setHours(0, 0, 0, 0);
    const daysAgo = (n) => {
      const d = new Date(midnight);
      d.setDate(d.getDate() - n);
      return d.getTime();
    };
    const periods = {
      today: daysAgo(0),
      last5h: now - 5 * HOUR,
      week: daysAgo(6),
      month: daysAgo(29),
    };
    const blank = () => ({ input: 0, output: 0, write: 0, read: 0, total: 0, cost: 0, requests: 0, unpriced: 0 });
    const result = {};
    for (const [name, since] of Object.entries(periods)) {
      const sum = blank();
      const models = {};
      for (const [hour, byModel] of Object.entries(this.state.buckets)) {
        if ((Number(hour) + 1) * HOUR <= since) continue;
        for (const [model, b] of Object.entries(byModel)) {
          for (const target of [sum, (models[model] ||= blank())]) {
            target.input += b[0];
            target.output += b[1];
            target.write += b[2];
            target.read += b[3];
            target.total += b[0] + b[1] + b[2] + b[3];
            target.cost += b[4];
            target.requests += b[5];
            target.unpriced += b[6];
          }
        }
      }
      sum.models = Object.entries(models)
        .map(([model, v]) => ({ model, ...v }))
        .sort((a, b) => b.cost - a.cost || b.total - a.total);
      result[name] = sum;
    }
    result.days = this.days(daysAgo);
    return result;
  }

  /** Son 7 günün her biri için toplam (eskiden yeniye): paneldeki grafik. */
  days(daysAgo) {
    const days = [6, 5, 4, 3, 2, 1, 0].map((n) => ({ start: daysAgo(n), total: 0, cost: 0 }));
    for (const [hour, byModel] of Object.entries(this.state.buckets)) {
      const time = Number(hour) * HOUR;
      const day = days.findLast((d) => time + HOUR > d.start);
      if (!day) continue;
      for (const b of Object.values(byModel)) {
        day.total += b[0] + b[1] + b[2] + b[3];
        day.cost += b[4];
      }
    }
    return days;
  }
}

module.exports = { Scanner, logRoots };
