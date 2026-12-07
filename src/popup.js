'use strict';

const nf = (d) => new Intl.NumberFormat('tr-TR', { maximumFractionDigits: d });
const tokens = (n) =>
  n >= 1e9 ? `${nf(1).format(n / 1e9)} Mr` : n >= 1e6 ? `${nf(1).format(n / 1e6)} Mn` : n >= 1e3 ? `${nf(0).format(n / 1e3)} B` : nf(0).format(n);
const money = (n) => `$${nf(n >= 100 ? 0 : 2).format(n)}`;

let period = 'today';
let last = null;

function el(tag, props = {}, ...children) {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...children);
  return node;
}

function resetText(iso) {
  if (!iso) return '';
  const left = Date.parse(iso) - Date.now();
  if (!(left > 0)) return 'sıfırlanıyor';
  const min = Math.round(left / 60_000);
  const d = Math.floor(min / 1440);
  const h = Math.floor((min % 1440) / 60);
  const m = min % 60;
  return `${d ? `${d} gün ${h} sa` : h ? `${h} sa ${m} dk` : `${m} dk`} sonra sıfırlanır`;
}

function whenText(ms) {
  return new Date(ms).toLocaleString('tr-TR', { weekday: 'short', hour: '2-digit', minute: '2-digit' });
}

function renderLimits(data) {
  const nodes = [];
  const stale = Boolean(data.limitsError);
  for (const w of data.limits ? data.limits.windows : []) {
    if (stale && w.resetsAt && Date.parse(w.resetsAt) < Date.now()) continue;
    const bar = el('progress', { max: 100, value: w.percent, className: w.percent >= 90 ? 'bad' : w.percent >= 70 ? 'warn' : '' });
    bar.setAttribute('aria-label', w.label);
    nodes.push(
      el(
        'div',
        { className: 'limit' },
        el('div', { className: 'row' }, el('span', {}, w.label), el('strong', { className: 'num' }, `%${Math.round(w.percent)}`)),
        bar,
        el('div', { className: 'muted' }, resetText(w.resetsAt)),
      ),
    );
  }
  if (stale && nodes.length) {
    nodes.push(el('p', { className: 'muted' }, `Yüzdeler ${whenText(data.limits.at)} itibarıyla.`));
  }
  if (data.limitsError) nodes.push(el('p', { className: 'muted limit' }, data.limitsError));
  if (!nodes.length) nodes.push(el('p', { className: 'muted limit' }, 'Limitler sorgulanıyor…'));
  document.getElementById('limits').replaceChildren(...nodes);
}

function table(rows) {
  return el('table', {}, ...rows.map((cells) => el('tr', {}, ...cells.map((c) => el('td', {}, c)))));
}

function renderUsage(data) {
  const box = document.getElementById('usage');
  const u = data.usage && data.usage[period];
  if (!u) {
    const pct = data.progress === null ? '' : ` %${Math.round(data.progress * 100)}`;
    box.replaceChildren(el('p', { className: 'muted big' }, data.usageError || `Kayıtlar okunuyor…${pct}`));
    return;
  }
  const nodes = [
    el('div', { className: 'big num' }, `${tokens(u.total)} token`),
    el('div', { className: 'muted' }, `API liste fiyatıyla yaklaşık ${money(u.cost)} · ${nf(0).format(u.requests)} istek`),
    table([
      ['Girdi', tokens(u.input)],
      ['Çıktı', tokens(u.output)],
      ['Önbelleğe yazma', tokens(u.write)],
      ['Önbellekten okuma', tokens(u.read)],
    ]),
  ];
  if (u.models.length) {
    nodes.push(
      el('h2', {}, 'Modele göre'),
      table(u.models.slice(0, 5).map((m) => [m.model.replace(/^claude-/, ''), tokens(m.total), m.unpriced ? '?' : money(m.cost)])),
    );
  }
  if (u.unpriced) nodes.push(el('p', { className: 'muted' }, 'Fiyatı bilinmeyen model maliyete dahil değil.'));
  box.replaceChildren(...nodes);
}

/** Yalnız Mac: Windows tepsisinde yazı gösterilemez, simgede yüzde durur. */
function renderShow(data) {
  document.getElementById('show').hidden = !data.isMac;
  for (const b of document.querySelectorAll('[data-show]')) {
    const on = b.dataset.show === data.show;
    b.classList.toggle('on', on);
    b.setAttribute('aria-pressed', String(on));
  }
  const hasPercent = Boolean(
    data.limits &&
      data.limits.windows.some(
        (w) =>
          (w.key === 'five_hour' || w.key === 'seven_day') &&
          !(data.limitsError && w.resetsAt && Date.parse(w.resetsAt) < Date.now()),
      ),
  );
  document.getElementById('show-note').hidden = hasPercent || data.show === 'tokens';
}

function render() {
  for (const b of document.querySelectorAll('nav button')) {
    b.classList.toggle('on', b.dataset.period === period);
  }
  if (!last) return;
  renderLimits(last);
  renderUsage(last);
  renderShow(last);
  document.getElementById('status').className = 'muted';
  document.getElementById('status').textContent = last.updatedAt
    ? `Güncellendi ${new Date(last.updatedAt).toLocaleTimeString('tr-TR', { hour: '2-digit', minute: '2-digit' })}`
    : '';
  window.meter.height(document.getElementById('app').offsetHeight);
}

document.getElementById('tabs').addEventListener('click', (e) => {
  if (!e.target.dataset.period) return;
  period = e.target.dataset.period;
  render();
});
document.getElementById('show').addEventListener('click', (e) => {
  if (e.target.dataset.show) window.meter.show(e.target.dataset.show);
});
document.getElementById('refresh').addEventListener('click', () => window.meter.refresh());
document.getElementById('quit').addEventListener('click', () => window.meter.quit());

window.meter.onData((data) => {
  last = data;
  render();
});
render();
window.meter.ready();
