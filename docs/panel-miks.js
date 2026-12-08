// Seçilen dört parçanın (büyük yüzde, model payları, günlük grafik, limit/süre uyarısı)
// ve tahmin cümlesinin 5 karışımı. Görselleri üretmek için:  npx electron docs/panel-miks.js
const { app, BrowserWindow } = require('electron');
const fs = require('fs');
const path = require('path');

const models = [['Sonnet 5.5', 74, '$61,65'], ['Opus 5.5', 23, '$34,97'], ['Fable 5.2', 2.6, '$9,21'], ['Haiku 5.5', 0.4, '$0,02']];
const days = [['Çar', 38], ['Per', 56], ['Cum', 71], ['Cmt', 22], ['Paz', 18], ['Pzt', 64], ['Sal', 92]];
const colors = { color: ['#1F6FB2', '#8A5CD6', '#C77700', '#1E7F4F'], mono: ['#000', '#555', '#999', '#CCC'] };
const pct = (n) => `%${String(n).replace('.', ',')}`;

// 1. parça: büyük yüzde
const hero = (cls = '') => `<div class="head"><b>LimitJar</b><span>Haftalık</span></div>
  <div class="giant ${cls}">%52</div><div class="line"><b>kaldı</b><b>4g 6sa</b></div>`;
// 5. parça: tek cümlelik tahmin
const answer = (edge = '#A86200') => `<div class="answer" style="border-color:${edge}">Bu hızla limit, yenilenmeden yaklaşık <b>1 gün önce</b> biter.</div>`;
// 4. parça: kalan limit / kalan süre ve ne yapmalı
const pace = (limit = '#A86200') => `<div class="line"><span>Kalan limit</span><b>%52</b></div><div class="thick"><i style="width:52%;background:${limit}"></i></div>
  <div class="line"><span>Kalan süre</span><b>%61</b></div><div class="thick"><i style="width:61%;background:var(--time)"></i></div>
  <p>Yetmesi için günlük harcamayı yaklaşık %30 azalt.</p>`;
// 2. parça: model payları
const share = (set = colors.color) => `<div class="stack">${models.map((m, i) => `<i style="width:${m[1]}%;background:${set[i]}"></i>`).join('')}</div>
  <table>${models.map((m, i) => `<tr><td><b class="dot" style="background:${set[i]}"></b>${m[0]}</td><td>${pct(m[1])}</td><td>${m[2]}</td></tr>`).join('')}</table>`;
// 3. parça: haftanın grafiği
const chart = (height = 130) => `<div class="chart" style="height:${height}px">${days
  .map(([d, h], i) => `<div class="${i === 6 ? 'today' : ''}"><i style="height:${h}%"></i><span>${d}</span></div>`).join('')}</div>`;
const total = () => `<div class="line"><span>Bugün</span><b>334,2 Mn token · $106</b></div>`;
const seg = (items, on = 0) => `<div class="seg">${items.map((t, i) => `<span class="${i === on ? 'on' : ''}">${t}</span>`).join('')}</div>`;
const foot = () => `<div class="foot"><span>Güncellendi 06:02</span><span>↻ Yenile &nbsp; ⚙︎</span></div>`;

const designs = [
  ['A. Açık Klasik', 'Yukarıdan aşağı: durum, uyarı, geçmiş, modeller.', 'light', 340,
    `${hero()}${answer()}${pace()}<hr>${total()}${chart()}${share()}${foot()}`],

  ['B. Koyu', 'Aynı sıra, koyu zemin; grafik modellerden sonra.', 'dark', 340,
    `${hero()}${answer('#F0B048')}${pace('#F0B048')}<hr>${total()}${share(['#6CB4EE', '#A98BEA', '#F0B048', '#5CC48C'])}${chart()}${foot()}`],

  ['C. Siyah Beyaz', 'Logo gibi: renk yok. Uyarı yazıyla.', 'mono', 340,
    `${hero()}${answer('var(--ink)')}${pace('var(--ink)')}<hr>${total()}${chart()}${share(colors.mono)}${foot()}`],

  ['D. Kısa', 'Modeller ve grafik sekmeyle; panel kısalır.', 'light short', 340,
    `${hero('small')}${answer()}${pace()}<hr>${total()}${seg(['Modeller', 'Hafta'])}${share()}${foot()}`],

  ['E. Geniş', 'İki sütun: solda durum, sağda ayrıntı. Kaydırma yok.', 'light wide', 640,
    `<div class="cols"><div class="col">${hero()}${answer()}${pace()}</div>
     <div class="col">${seg(['Bugün', '5 saat', '7 gün', '30 gün'])}${total()}${chart(150)}${share()}</div></div>${foot()}`],
];

const css = `
*{box-sizing:border-box}body{margin:0;padding:24px;background:#C9CED6;font-family:-apple-system,sans-serif}
.g{display:flex;gap:20px;align-items:flex-start}
.title{height:52px}.title b{display:block;font-size:19px;color:#17202A}.title span{font-size:13px;color:#3E4753}
.p{border-radius:16px;padding:16px;font-size:13px;color:var(--ink);background:var(--bg);box-shadow:0 8px 24px #0003;display:flex;flex-direction:column;gap:8px;height:790px}
.short{height:590px}.wide{height:530px}
.light{--bg:#fff;--ink:#17202A;--soft:#5D6875;--track:#E3E8EF;--card:#F2F4F8;--bar:#1F6FB2;--time:#55606D}
.dark{--bg:#1B1D22;--ink:#F2F4F8;--soft:#A5AEBB;--track:#353A45;--card:#262A32;--bar:#6CB4EE;--time:#8A94A3}
.mono{--bg:#fff;--ink:#000;--soft:#555;--track:#E2E2E2;--card:#F1F1F1;--bar:#000;--time:#8A8A8A}
p{margin:0}p,span{color:var(--soft)}hr{width:100%;border:0;border-top:1px solid var(--track);margin:2px 0}
.line,.head,.foot{display:flex;justify-content:space-between;align-items:baseline;gap:8px}.head b{font-size:15px}
.foot{margin-top:auto;font-size:11px}
.giant{font-size:88px;font-weight:800;letter-spacing:-3px;line-height:1;text-align:center}.giant.small{font-size:64px}
.answer{font-size:18px;line-height:1.3;background:var(--card);border-radius:12px;padding:11px 12px;border-left:6px solid;flex:none}
.thick{height:12px;background:var(--track);border-radius:6px;flex:none}.thick i{display:block;height:100%;border-radius:6px}
.stack{display:flex;height:14px;border-radius:5px;overflow:hidden;gap:1px;flex:none;margin-top:4px}
table{width:100%;border-collapse:collapse}td{padding:4px 0;border-bottom:1px solid var(--track)}td+td{text-align:right;padding-left:8px;width:62px}
.dot{display:inline-block;width:8px;height:8px;border-radius:50%;margin-right:7px}
.chart{display:flex;align-items:flex-end;gap:9px;flex:none}.chart div{flex:1;height:100%;display:flex;flex-direction:column;justify-content:flex-end;align-items:center;gap:5px}
.chart i{width:100%;background:var(--bar);opacity:.4;border-radius:5px 5px 0 0}.chart .today i{opacity:1}.chart span{font-size:11px}
.seg{display:flex;gap:3px;background:var(--card);border-radius:9px;padding:3px;flex:none}.seg span{flex:1;text-align:center;padding:5px 0;border-radius:7px;font-size:12px}.seg .on{background:var(--ink);color:var(--bg);font-weight:600}
.cols{display:flex;gap:22px}.col{flex:1;display:flex;flex-direction:column;gap:8px}.col+.col{border-left:1px solid var(--track);padding-left:22px}`;

app.on('window-all-closed', () => {});
app.whenReady().then(async () => {
  for (const [list, name] of [[designs.slice(0, 3), 'panel-miks-A-C'], [designs.slice(3), 'panel-miks-D-E']]) {
    const html = `<!doctype html><meta charset="utf-8"><style>${css}</style><div class="g">${list
      .map(([t, d, theme, w, body]) => `<div style="width:${w}px"><div class="title"><b>${t}</b><span>${d}</span></div><div class="p ${theme}">${body}</div></div>`).join('')}</div>`;
    const file = path.join(app.getPath('temp'), `${name}.html`);
    fs.writeFileSync(file, html);
    const width = list.reduce((sum, item) => sum + item[3], 48 + 20 * (list.length - 1));
    const height = name.endsWith('A-C') ? 890 : 690;
    const window = new BrowserWindow({ show: false, width, height, useContentSize: true, enableLargerThanScreen: true, webPreferences: { offscreen: true } });
    await window.loadFile(file);
    await new Promise((done) => setTimeout(done, 800));
    fs.writeFileSync(path.join(__dirname, `${name}.png`), (await window.webContents.capturePage()).toPNG());
    window.destroy();
    fs.unlinkSync(file);
  }
  app.quit();
});
