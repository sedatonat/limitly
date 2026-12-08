'use strict';

const nf = (d) => new Intl.NumberFormat('tr-TR', { maximumFractionDigits: d });
const tokens = (n) =>
  n >= 1e9 ? `${nf(1).format(n / 1e9)} Mr` : n >= 1e6 ? `${nf(1).format(n / 1e6)} Mn` : n >= 1e3 ? `${nf(0).format(n / 1e3)} bin` : nf(0).format(n);
const money = (n) => `$${nf(n >= 100 ? 0 : 2).format(n)}`;
const $ = (id) => document.getElementById(id);

const NAMES = { five_hour: '5 saatlik', seven_day: 'haftalık' };
const { pace, span } = window.limitPace;

let period = 'today';
let last = null;

function el(tag, props = {}, ...children) {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...children);
  return node;
}
const row = (left, right) => el('div', { className: 'row' }, el('span', {}, left), el('b', {}, right));

/** "4g 6sa" · "2sa 15dk" */
function shortLeft(ms) {
  const min = Math.max(0, Math.round(ms / 60_000));
  const d = Math.floor(min / 1440);
  const h = Math.floor((min % 1440) / 60);
  return d ? `${d}g ${h}sa` : h ? `${h}sa ${min % 60}dk` : `${min}dk`;
}

function ageText(ms) {
  const min = Math.round((Date.now() - ms) / 60_000);
  if (min < 1) return 'az önce';
  if (min < 60) return `${min} dk önce`;
  return new Date(ms).toLocaleString('tr-TR', { weekday: 'short', hour: '2-digit', minute: '2-digit' });
}

/** Dolgu çubuğu (satır içi stil CSP'ye takılmasın diye genişlik betikten verilir). */
function bar(percent, className) {
  const fill = el('i', { className });
  fill.style.width = `${percent}%`;
  return el('div', { className: 'thick' }, fill);
}

function forecast(result) {
  const answer = (...content) => el('div', { className: `answer ${result.state}` }, ...content);
  switch (result.state) {
    case 'short':
      return answer('Bu hızla limit, yenilenmeden yaklaşık ', el('b', {}, `${span(result.early)} önce`), ' biter.');
    case 'enough':
      return answer('Bu hızla limit, yenilenene kadar ', el('b', {}, 'yeter'), '.');
    case 'done':
      return answer('Limit ', el('b', {}, 'doldu'), '. Yenilenmesini bekle.');
    default:
      return null;
  }
}

function limitBlock(data) {
  if (!data.limits) return [el('p', { className: 'note' }, data.limitsNote || 'Limit verisi yok.')];

  const windows = data.limits.windows;
  const main = windows.find((w) => w.key === 'five_hour') || windows[0];
  const left = 100 - Math.round(main.percent);
  const resetsAt = main.resetsAt ? Date.parse(main.resetsAt) : null;
  const result = pace({ key: main.key, used: main.percent, resetsAt, at: data.limits.at });
  const level = left <= 10 ? 'bad' : left <= 30 || result.state === 'short' ? 'warn' : 'ok';

  const nodes = [
    el('div', { className: 'giant' }, `${data.limits.stale ? '~' : ''}%${left}`),
    el('div', { className: 'row' }, el('b', {}, `kaldı · ${NAMES[main.key]}`), el('b', { title: 'Yenilenmeye kalan süre' }, resetsAt ? shortLeft(resetsAt - Date.now()) : '')),
  ];
  const sentence = forecast(result);
  if (sentence) nodes.push(sentence);
  nodes.push(row('Kalan limit', `%${left}`), bar(left, level));
  if (result.timeLeft !== null) {
    const time = Math.round(result.timeLeft * 100);
    nodes.push(row('Kalan süre', `%${time}`), bar(time, 'time'));
  }
  if (result.state === 'short') {
    const what = main.key === 'seven_day' ? 'günlük harcamayı' : 'harcamayı';
    nodes.push(el('p', {}, `Yetmesi için ${what} yaklaşık %${result.cut} azalt.`));
  }
  for (const w of windows) {
    if (w === main) continue;
    nodes.push(row(`${NAMES[w.key]} limit`, `%${100 - Math.round(w.percent)} kaldı`));
  }
  return nodes;
}

function modelBlock(u) {
  const list = u.models.slice(0, 4);
  const rest = u.models.slice(4);
  if (rest.length) {
    list.push({ model: 'Diğer', total: rest.reduce((n, m) => n + m.total, 0), cost: rest.reduce((n, m) => n + m.cost, 0) });
  }
  if (!list.length) return [el('p', {}, 'Bu dönemde kullanım yok.')];

  const share = (m) => (u.total ? (m.total / u.total) * 100 : 0);
  const percent = (n) => `%${nf(n < 10 ? 1 : 0).format(n)}`;
  const name = (id) => id.replace(/^claude-/, '').replace(/-\d{8}$/, '').replace(/^([a-z]+)-(\d+)-(\d+)$/, (_, f, a, b) => `${f[0].toUpperCase()}${f.slice(1)} ${a}.${b}`);

  const stack = el('div', { className: 'stack' }, ...list.map((m, i) => {
    const part = el('i', { className: `m${i}` });
    part.style.width = `${share(m)}%`;
    return part;
  }));
  const table = el('table', {}, ...list.map((m, i) =>
    el('tr', { title: `${tokens(m.total)} token` },
      el('td', {}, el('i', { className: `dot m${i}` }), name(m.model)),
      el('td', {}, percent(share(m))),
      el('td', {}, m.unpriced ? '?' : money(m.cost)))));
  const nodes = [stack, table];
  if (u.unpriced) nodes.push(el('p', {}, 'Fiyatı bilinmeyen model tutara dahil değil.'));
  return nodes;
}

function chartBlock(days) {
  const max = Math.max(1, ...days.map((d) => d.total));
  return days.map((d, i) => {
    const date = new Date(d.start);
    const column = el('i');
    column.style.height = `${Math.max(1.5, (d.total / max) * 100)}%`;
    return el('div', {
      className: i === days.length - 1 ? 'day today' : 'day',
      title: `${date.toLocaleDateString('tr-TR', { day: 'numeric', month: 'long' })}: ${tokens(d.total)} token · ${money(d.cost)}`,
    }, el('div', { className: 'column' }, column), el('span', {}, date.toLocaleDateString('tr-TR', { weekday: 'short' })));
  });
}

function usageBlock(data) {
  const u = data.usage && data.usage[period];
  const total = $('total');
  if (!u) {
    const pct = data.progress === null ? '' : ` %${Math.round(data.progress * 100)}`;
    total.textContent = '';
    $('models').replaceChildren(el('p', {}, data.usageError || `Kayıtlar okunuyor…${pct}`));
    $('chart').replaceChildren();
    return;
  }
  total.textContent = `${tokens(u.total)} token · ${money(u.cost)}`;
  total.title = [
    `Girdi ${tokens(u.input)}`, `Çıktı ${tokens(u.output)}`, `Önbelleğe yazma ${tokens(u.write)}`,
    `Önbellekten okuma ${tokens(u.read)}`, `${nf(0).format(u.requests)} istek`, 'Tutar API liste fiyatıyla tahmindir.',
  ].join('\n');
  $('models').replaceChildren(...modelBlock(u));
  $('chart').replaceChildren(...chartBlock(data.usage.days));
}

function pressed(selector, key, value) {
  for (const b of document.querySelectorAll(selector)) {
    const on = b.dataset[key] === value;
    b.classList.toggle('on', on);
    b.setAttribute('aria-pressed', String(on));
  }
}

const resize = () => window.meter.height($('app').offsetHeight);

function render() {
  if (!last) return;
  $('limit').replaceChildren(...limitBlock(last));
  usageBlock(last);
  pressed('[data-theme]', 'theme', last.theme);
  pressed('[data-show]', 'show', last.show);
  // Windows tepsisinde yazı gösterilemez, simgede yüzde durur.
  $('show').hidden = !last.isMac;

  const time = last.updatedAt ? new Date(last.updatedAt).toLocaleTimeString('tr-TR', { hour: '2-digit', minute: '2-digit' }) : '';
  const measured = last.limits ? ` · limit ${ageText(last.limits.at)}` : '';
  $('status').textContent = time ? `Güncellendi ${time}${measured}` : '';
  resize();
}

$('period').addEventListener('change', (e) => {
  period = e.target.value;
  render();
});
$('theme').addEventListener('click', (e) => {
  if (e.target.dataset.theme) window.meter.theme(e.target.dataset.theme);
});
$('show').addEventListener('click', (e) => {
  if (e.target.dataset.show) window.meter.show(e.target.dataset.show);
});
$('gear').addEventListener('click', () => {
  const settings = $('settings');
  settings.hidden = !settings.hidden;
  $('gear').setAttribute('aria-expanded', String(!settings.hidden));
  resize();
});
$('refresh').addEventListener('click', () => window.meter.refresh());
$('quit').addEventListener('click', () => window.meter.quit());

window.meter.onData((data) => {
  last = data;
  render();
});
window.meter.ready();
