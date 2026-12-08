// Model payları için 5 çubuk grafik alternatifi (gece ve gündüz).
// Görseli üretmek için:  npx electron docs/model-grafik.js
const { app, BrowserWindow } = require('electron');
const fs = require('fs');
const path = require('path');

const models = [
  ['Sonnet 5.5', 74, '%74', '286,7 Mn'],
  ['Opus 5.5', 23, '%23', '89,6 Mn'],
  ['Fable 5.2', 2.3, '%2,3', '8,8 Mn'],
  ['Haiku 5.5', 0.04, '<%0,1', '171 bin'],
];
const max = models[0][1];
// Çok küçük pay da görünsün diye en az 3 piksel.
const w = (p, scale = 100) => `max(3px, ${(p / scale) * 100}%)`;
const head = `<div class="line"><span class="sel">Bugün ⌄</span><b>370,7 Mn token</b></div>`;

const designs = [
  ['A. Ad üstte, çubuk altta', 'Her model iki satır: ad ve değerler, altında payı kadar çubuk.',
    models.map((m, i) => `<div class="a"><div class="line"><span><b class="dot c${i}"></b>${m[0]}</span><span><b>${m[2]}</b> · ${m[3]}</span></div>
      <div class="track"><i class="c${i}" style="width:${w(m[1])}"></i></div></div>`).join('')],

  ['B. Tek satır', 'Ad solda, çubuk ortada, yüzde sağda. Token, üzerine gelince.',
    models.map((m, i) => `<div class="b"><span>${m[0]}</span><div class="track"><i class="c${i}" style="width:${w(m[1])}"></i></div><b>${m[2]}</b></div>`).join('')],

  ['C. Dolan satır', 'Satırın arkası payı kadar dolar; yazı üstünde.',
    models.map((m, i) => `<div class="c"><i class="c${i}" style="width:${w(m[1])}"></i><span>${m[0]}</span><b>${m[2]} · ${m[3]}</b></div>`).join('')],

  ['D. Dikey sütunlar', 'Haftalık grafikle aynı dil: her model bir sütun.',
    `<div class="d">${models.map((m, i) => `<div><b>${m[2]}</b><div class="col"><i class="c${i}" style="height:${w(m[1])}"></i></div><span>${m[0].replace(' ', '<br>')}</span></div>`).join('')}</div>`],

  ['E. En büyüğe göre', 'En çok kullanılan tam boy; diğerleri ona göre. Değer çubuğun ucunda.',
    models.map((m, i) => `<div class="e"><span>${m[0]}</span><div class="bar"><i class="c${i}" style="width:${w(m[1], max)}"></i><b>${m[2]}</b></div></div>`).join('')],
];

const css = `
* { box-sizing: border-box; margin: 0; padding: 0; }
body { font: 13px/1.4 -apple-system, sans-serif; font-variant-numeric: tabular-nums; padding: 24px; display: flex; flex-direction: column; gap: 22px; background: #8c939e; }
.row { display: flex; gap: 22px; }
.card { width: 340px; padding: 16px; border-radius: 14px; display: flex; flex-direction: column; gap: 9px; background: var(--bg); color: var(--ink); }
.dark { --bg: #1b1d22; --ink: #f2f4f8; --soft: #a5aebb; --track: #353a45; --c0: #6cb4ee; --c1: #a98bea; --c2: #f0b048; --c3: #5cc48c; }
.light { --bg: #fff; --ink: #17202a; --soft: #5d6875; --track: #e3e8ef; --c0: #1f6fb2; --c1: #8a5cd6; --c2: #c77700; --c3: #1e7f4f; }
.c0 { background: var(--c0); } .c1 { background: var(--c1); } .c2 { background: var(--c2); } .c3 { background: var(--c3); }
h3 { font-size: 14px; } .note { color: var(--soft); font-size: 11.5px; margin-bottom: 4px; }
span { color: var(--soft); } .line { display: flex; justify-content: space-between; align-items: center; }
.sel { color: var(--soft); }
.dot { display: inline-block; width: 8px; height: 8px; border-radius: 50%; margin-right: 7px; }
.track { height: 8px; border-radius: 4px; background: var(--track); overflow: hidden; } .track i { display: block; height: 100%; border-radius: 4px; }
.a { display: flex; flex-direction: column; gap: 4px; padding: 2px 0; }
.a span b { color: var(--ink); }
.b { display: grid; grid-template-columns: 78px 1fr 48px; gap: 10px; align-items: center; padding: 3px 0; }
.b span { color: var(--ink); } .b b { text-align: right; }
.c { position: relative; height: 30px; border-radius: 7px; background: var(--track); overflow: hidden; display: flex; justify-content: space-between; align-items: center; padding: 0 10px; }
.c i { position: absolute; left: 0; top: 0; bottom: 0; opacity: .45; }
.c span, .c b { position: relative; color: var(--ink); }
.d { display: flex; gap: 12px; height: 150px; margin-top: 4px; }
.d > div { flex: 1; display: flex; flex-direction: column; align-items: center; gap: 5px; text-align: center; }
.d .col { flex: 1; width: 100%; display: flex; align-items: flex-end; background: var(--track); border-radius: 6px; overflow: hidden; }
.d .col i { width: 100%; border-radius: 6px 6px 0 0; } .d span { font-size: 11px; line-height: 1.2; }
.e { display: grid; grid-template-columns: 78px 1fr; gap: 10px; align-items: center; padding: 3px 0; }
.e span { color: var(--ink); }
.e .bar { display: flex; align-items: center; gap: 6px; } .e .bar i { display: block; height: 14px; border-radius: 4px; } .e .bar b { white-space: nowrap; font-size: 12px; }
`;

app.whenReady().then(async () => {
  const card = (mode) => (d) => `<div class="card ${mode}"><h3>${d[0]}</h3><p class="note">${d[1]}</p>${head}${d[2]}</div>`;
  const html = `<!DOCTYPE html><meta charset="utf-8"><style>${css}</style>
    <div class="row">${designs.map(card('dark')).join('')}</div>
    <div class="row">${designs.map(card('light')).join('')}</div>`;
  const file = path.join(app.getPath('temp'), 'model-grafik.html');
  fs.writeFileSync(file, html);
  const win = new BrowserWindow({ show: false, width: 5 * 340 + 6 * 22 + 4, height: 900, useContentSize: true, enableLargerThanScreen: true, webPreferences: { offscreen: true } });
  await win.loadFile(file);
  const height = await win.webContents.executeJavaScript('document.body.scrollHeight');
  win.setContentSize(5 * 340 + 6 * 22 + 4, height);
  await new Promise((r) => setTimeout(r, 400));
  fs.writeFileSync(path.join(__dirname, 'model-grafik.png'), (await win.webContents.capturePage()).toPNG());
  app.quit();
});
