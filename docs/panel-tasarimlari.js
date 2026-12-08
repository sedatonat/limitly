// Açılır panel için 10 tasarım alternatifi. Görselleri üretmek için:
//   npx electron docs/panel-tasarimlari.js
const { app, BrowserWindow } = require('electron');
const fs = require('fs');
const path = require('path');

const models = [
  ['Sonnet 5.5', '247,8 Mn', '$61,65', 74, '#1F6FB2'],
  ['Opus 5.5', '77,4 Mn', '$34,97', 23, '#8A5CD6'],
  ['Fable 5.2', '8,8 Mn', '$9,21', 2.6, '#C77700'],
  ['Haiku 5.5', '171 bin', '$0,02', 0.4, '#1E7F4F'],
];
const rows = [['Girdi', '3 bin'], ['Çıktı', '1,1 Mn'], ['Önbelleğe yazma', '10,7 Mn'], ['Önbellekten okuma', '322,4 Mn']];

const seg = (items, on = 0) => `<div class="seg">${items.map((t, i) => `<span class="${i === on ? 'on' : ''}">${t}</span>`).join('')}</div>`;
const ranges = () => seg(['Bugün', '5 saat', '7 gün', '30 gün']);
const foot = () => `<div class="foot"><span>Güncellendi 06:02</span><span>↻ Yenile &nbsp; ⚙︎</span></div>`;
// dolgu = KALAN limit, ince çizgi = kalan süre (widget ile aynı dil)
const bar = (fill = 'var(--accent)', h = 10) =>
  `<div class="bar" style="height:${h}px"><i style="width:52%;background:${fill}"></i><u style="left:61%"></u></div>`;
const ring = (size, stroke, text = '') => `<div class="ring" style="width:${size}px;height:${size}px">
  <svg viewBox="0 0 100 100"><circle cx="50" cy="50" r="42" fill="none" stroke="var(--track)" stroke-width="${stroke}"/>
  <circle cx="50" cy="50" r="42" fill="none" stroke="var(--ink)" stroke-width="${stroke}" stroke-linecap="round" pathLength="100" stroke-dasharray="52 100" transform="rotate(-90 50 50)"/></svg><div>${text}</div></div>`;
const table = (list) => `<table>${list.map((r) => `<tr><td>${r[0]}</td><td>${r[1]}</td></tr>`).join('')}</table>`;
const modelTable = () => `<table>${models.map((m) => `<tr><td><b class="dot" style="background:${m[4]}"></b>${m[0]}</td><td>${m[1]}</td><td>${m[2]}</td></tr>`).join('')}</table>`;
const head = (right) => `<div class="head"><b>LimitJar</b><span>${right}</span></div>`;

const designs = [
  ['1. Pil Satırı', 'Widget ile aynı dil. En tanıdık.', 'light', `
    <div class="line"><b>Claude haftalık</b><b>%52 kaldı</b></div>${bar()}
    <p>4 gün 6 saat sonra yenilenir · 34 dk önce ölçüldü</p>${ranges()}
    <h1>334,2 Mn <small>token</small></h1><p>yaklaşık $106 · 1.236 istek</p>
    <h3>Modele göre</h3>${modelTable()}<h3>Ayrıntı</h3>${table(rows)}${foot()}`],

  ['2. Büyük Halka', 'Logodaki halka: ilk bakışta kalan limit.', 'dark', `
    ${head('Haftalık limit')}
    <div class="center"><div class="lid"></div>${ring(180, 11, '<em>%52</em><span>kaldı</span>')}<p>4 gün 6 saat sonra yenilenir</p></div>
    <div class="trio"><div><em>334 Mn</em><span>token</span></div><div><em>$106</em><span>liste fiyatı</span></div><div><em>1.236</em><span>istek</span></div></div>
    ${ranges()}${modelTable()}${foot()}`],

  ['3. Siyah Beyaz', 'Logonun sadeliği: renk yok, büyük yazı.', 'mono', `
    ${head('Haftalık')}
    <div class="giant">%52</div><div class="line"><b>kaldı</b><b>4g 6sa</b></div>${bar('var(--ink)', 6)}
    <hr>${ranges()}
    <div class="line big"><span>Token</span><b>334,2 Mn</b></div><div class="line big"><span>Tutar</span><b>≈ $106</b></div><div class="line big"><span>İstek</span><b>1.236</b></div>
    <hr>${table(models.map((m) => [m[0], m[1]]))}${foot()}`],

  ['4. Kutular', 'Her bilgi kendi kutusunda; göz gezdirmesi kolay.', 'soft', `
    ${ranges()}
    <div class="tiles">
      <div class="tile wide"><span>Haftalık limit</span><em>%52 kaldı</em>${bar()}<span>4 gün 6 saat sonra yenilenir</span></div>
      <div class="tile"><span>Token</span><em>334 Mn</em></div><div class="tile"><span>Tutar</span><em>$106</em></div>
      <div class="tile"><span>İstek</span><em>1.236</em></div><div class="tile"><span>Önbellekten</span><em>%96</em></div>
      <div class="tile wide">${modelTable()}</div>
    </div>${foot()}`],

  ['5. Önce Para', 'Tutar en üstte; kim ne harcadı çubukla.', 'light', `
    ${ranges()}
    <p class="cap">API liste fiyatıyla yaklaşık</p><div class="giant">$106</div><p class="cap">334,2 Mn token · 1.236 istek</p>
    ${models.map((m) => `<div class="line"><span>${m[0]}</span><b>${m[2]}</b></div><div class="mini"><i style="width:${Math.max(1, parseFloat(m[2].slice(1).replace(',', '.')) / 0.6165)}%;background:${m[4]}"></i></div>`).join('')}
    <hr><div class="line"><span>Haftalık limit</span><b>%52 kaldı</b></div>${bar()}<p>Liste fiyatıyla karşılığıdır; fatura tutarı değildir.</p>${foot()}`],

  ['6. Renk Şeridi', 'Modellerin payı tek şeritte.', 'dark', `
    ${head('%52 kaldı')}${bar()}<p>Haftalık · 4 gün 6 saat sonra yenilenir</p>
    ${ranges()}<h1>334,2 Mn <small>token</small></h1>
    <div class="stack">${models.map((m) => `<i style="width:${m[3]}%;background:${m[4]}"></i>`).join('')}</div>
    <table>${models.map((m) => `<tr><td><b class="dot" style="background:${m[4]}"></b>${m[0]}</td><td>%${String(m[3]).replace('.', ',')}</td><td>${m[2]}</td></tr>`).join('')}</table>
    <h3>Token türü</h3>
    <div class="stack"><i style="width:96.5%;background:#6CB4EE"></i><i style="width:3.2%;background:#F0B048"></i><i style="width:.3%;background:#F2F4F8"></i></div>
    ${table(rows)}${foot()}`],

  ['7. Yeter mi?', 'Sayı yerine cevap: bu hızla ne olur.', 'soft', `
    ${head('Haftalık limit')}
    <div class="answer">Bu hızla limit, yenilenmeden yaklaşık <b>1 gün önce</b> biter.</div>
    <div class="line"><span>Kalan limit</span><b>%52</b></div><div class="mini thick"><i style="width:52%;background:#A86200"></i></div>
    <div class="line"><span>Kalan süre</span><b>%61</b></div><div class="mini thick"><i style="width:61%;background:#55606D"></i></div>
    <p>Yetmesi için günlük harcamayı yaklaşık %30 azalt.</p>
    <hr>${ranges()}<h1>334,2 Mn <small>token</small></h1><p>yaklaşık $106 · 1.236 istek</p>${modelTable()}${foot()}`],

  ['8. Haftanın Grafiği', 'Gün gün harcama (grafik örnek veridir).', 'dark', `
    <div class="line"><b>%52 kaldı</b><span>4g 6sa</span></div>${bar()}
    ${seg(['Bugün', '5 saat', '7 gün', '30 gün'], 2)}
    <div class="chart">${[['Çar', 38], ['Per', 56], ['Cum', 71], ['Cmt', 22], ['Paz', 18], ['Pzt', 64], ['Sal', 92]].map(([d, h], i) => `<div><i style="height:${h}%;opacity:${i === 6 ? 1 : 0.45}"></i><span>${d}</span></div>`).join('')}</div>
    <div class="line"><span>Bugün</span><b>334,2 Mn · $106</b></div>
    <h3>Modele göre</h3>${modelTable()}${foot()}`],

  ['9. Minik', 'Yalnızca gerekeni; ayrıntı istenince açılır.', 'light', `
    <div class="row">${ring(76, 13)}<div><em class="num">%52 kaldı</em><span>4g 6sa sonra yenilenir</span></div></div>
    <hr><div class="line big"><span>Bugün</span><b>334,2 Mn</b></div><div class="line big"><span>Tutar</span><b>≈ $106</b></div>
    <hr><div class="line"><span>Modeller ve ayrıntı</span><b>›</b></div><div class="line"><span>Geçmiş (5 saat, 7 ve 30 gün)</span><b>›</b></div><div class="line"><span>Ayarlar</span><b>›</b></div>${foot()}`],

  ['10. Fiş', 'Eğlenceli: harcaman bir kasa fişi.', 'receipt', `
    <div class="center"><b>** LIMITJAR **</b><br>BUGÜN · 06:02</div><hr>
    ${table(models.map((m) => [`${m[0]}<br><small>${m[1]} token</small>`, m[2]]))}<hr>
    ${table(rows)}<hr>
    <div class="line big"><b>TOPLAM</b><b>$106</b></div><div class="line"><span>334,2 Mn token</span><span>1.236 istek</span></div><hr>
    <div class="center">KALAN HAFTALIK LİMİT: %52<br>[██████████░░░░░░░░░░]<br>4 GÜN 6 SAAT SONRA YENİLENİR</div>`],
];

const css = `
*{box-sizing:border-box}body{margin:0;padding:24px;background:#C9CED6;font-family:-apple-system,sans-serif}
.g{display:grid;grid-template-columns:repeat(5,340px);gap:20px;align-items:start}
.title{height:52px}.title b{display:block;font-size:19px;color:#17202A}.title span{font-size:13px;color:#3E4753}
.p{height:640px;border-radius:16px;padding:16px;font-size:13px;color:var(--ink);background:var(--bg);box-shadow:0 8px 24px #0003;display:flex;flex-direction:column;gap:8px;overflow:hidden}
.light{--bg:#fff;--ink:#17202A;--soft:#5D6875;--track:#E3E8EF;--card:#F2F4F8;--accent:#1F6FB2}
.dark{--bg:#1B1D22;--ink:#F2F4F8;--soft:#A5AEBB;--track:#353A45;--card:#262A32;--accent:#6CB4EE}
.mono{--bg:#fff;--ink:#000;--soft:#555;--track:#DDD;--card:#F1F1F1;--accent:#000}
.soft{--bg:#EEF1F6;--ink:#17202A;--soft:#5D6875;--track:#DDE3EC;--card:#fff;--accent:#1F6FB2}
.receipt{--bg:#FBF8EF;--ink:#1D1B16;--soft:#5E594C;--track:#E5DFCF;--card:#F1ECDD;--accent:#1D1B16;font-family:ui-monospace,Menlo,monospace;font-size:12px;border-radius:2px}
p,h1,h3{margin:0}p,span,small{color:var(--soft)}h1{font-size:30px}h1 small{font-size:14px;font-weight:500}h3{font-size:12px;color:var(--soft);margin-top:4px}
hr{width:100%;border:0;border-top:1px solid var(--track);margin:2px 0}.receipt hr{border-top:1px dashed var(--soft)}
.line,.head,.foot{display:flex;justify-content:space-between;align-items:baseline;gap:8px}.big{font-size:17px}.big b{font-size:19px}
.head b{font-size:15px}.foot{margin-top:auto;font-size:11px;color:var(--soft)}
.seg{display:flex;gap:3px;background:var(--card);border-radius:9px;padding:3px;margin:4px 0;border:1px solid var(--track);flex:none}
.seg span{flex:1;text-align:center;padding:5px 0;border-radius:7px;font-size:12px}.seg .on{background:var(--ink);color:var(--bg);font-weight:600}
.bar{position:relative;background:var(--track);border-radius:9px;flex:none}.bar i{display:block;height:100%;border-radius:9px}.bar u{position:absolute;top:-3px;bottom:-3px;width:2px;background:var(--ink)}
table{width:100%;border-collapse:collapse}td{padding:4px 0;border-bottom:1px solid var(--track)}.receipt td{border:0;padding:2px 0}td+td{text-align:right;padding-left:8px;white-space:nowrap}
.dot{display:inline-block;width:8px;height:8px;border-radius:50%;margin-right:7px}
.center{text-align:center}.lid{width:70px;height:13px;border-radius:5px;background:var(--ink);margin:2px auto 5px}
.ring{position:relative;margin:0 auto;flex:none}.ring svg{width:100%;height:100%}.ring div{position:absolute;inset:0;display:flex;flex-direction:column;justify-content:center;align-items:center}.ring em{font-size:40px;font-style:normal;font-weight:700}
.trio{display:flex;text-align:center;background:var(--card);border-radius:12px;padding:8px}.trio div{flex:1}.trio em,.tile em,.num{display:block;font-style:normal;font-weight:700;font-size:20px}
.giant{font-size:84px;font-weight:800;letter-spacing:-3px;line-height:1;text-align:center}.cap{text-align:center}
.tiles{display:grid;grid-template-columns:1fr 1fr;gap:8px}.tile{background:var(--card);border-radius:12px;padding:10px 12px}.wide{grid-column:1/3;display:flex;flex-direction:column;gap:7px}
.mini{height:5px;background:var(--track);border-radius:5px;flex:none}.mini i{display:block;height:100%;border-radius:5px}.thick{height:12px}
.stack{display:flex;height:18px;border-radius:6px;overflow:hidden;gap:1px;flex:none}
.answer{font-size:23px;line-height:1.3;background:var(--card);border-radius:14px;padding:14px;border-left:6px solid #A86200}
.chart{display:flex;align-items:flex-end;gap:9px;height:190px;margin:6px 0;flex:none}.chart div{flex:1;height:100%;display:flex;flex-direction:column;justify-content:flex-end;align-items:center;gap:5px}.chart i{width:100%;background:var(--accent);border-radius:5px 5px 0 0}.chart span{font-size:11px}
.row{display:flex;gap:14px;align-items:center}.row .ring{margin:0}.num{font-size:26px}`;

app.on('window-all-closed', () => {});
app.whenReady().then(async () => {
  for (const [from, name] of [[0, 'panel-tasarimlari-1-5'], [5, 'panel-tasarimlari-6-10']]) {
    const html = `<!doctype html><meta charset="utf-8"><style>${css}</style><div class="g">${designs.slice(from, from + 5)
      .map(([t, d, theme, body]) => `<div><div class="title"><b>${t}</b><span>${d}</span></div><div class="p ${theme}">${body}</div></div>`).join('')}</div>`;
    const file = path.join(app.getPath('temp'), `${name}.html`);
    fs.writeFileSync(file, html);
    const window = new BrowserWindow({ show: false, width: 1828, height: 740, useContentSize: true, enableLargerThanScreen: true, webPreferences: { offscreen: true } });
    await window.loadFile(file);
    await new Promise((done) => setTimeout(done, 800));
    fs.writeFileSync(path.join(__dirname, `${name}.png`), (await window.webContents.capturePage()).toPNG());
    window.destroy();
    fs.unlinkSync(file);
  }
  app.quit();
});
