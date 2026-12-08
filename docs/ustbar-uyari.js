// Üst bar uyarısı için 10 alternatif: normal (%52), sarı (%30), kırmızı (%10);
// koyu ve açık menü çubuğunda. Görseli üretmek için:  npx electron docs/ustbar-uyari.js
const { app, BrowserWindow } = require('electron');
const fs = require('fs');
const path = require('path');

const AMBER = '#F5B829';
const RED = '#E5333D';
const states = [['normal', 52, null], ['sarı', 30, AMBER], ['kırmızı', 10, RED]];

// Logodaki kapaklı halka; dolu kısım kalan bakiye kadar.
function ring(p, color = 'currentColor', size = 16) {
  const r = 5.25, c = 2 * Math.PI * r;
  return `<svg width="${size}" height="${size}" viewBox="0 0 16 16" style="vertical-align:-3px">
    <rect x="4.5" y="0.5" width="7" height="1.5" rx=".5" fill="${color}"/>
    <circle cx="8" cy="9.25" r="${r}" fill="none" stroke="${color}" stroke-opacity=".28" stroke-width="2.5"/>
    <circle cx="8" cy="9.25" r="${r}" fill="none" stroke="${color}" stroke-width="2.5"
      stroke-dasharray="${(c * p) / 100} ${c}" transform="rotate(-90 8 9.25)"/></svg>`;
}
const tok = '<span class="t"> · 423,5 Mn</span>';

const designs = [
  ['1. Dolu hap', 'Halka ve yüzde renkli bir hapın içinde.',
    (p, c, ink) => c ? `<span class="pill" style="background:${c};color:${c === RED ? '#fff' : '#000'}">${ring(p)} %${p}</span>${tok}` : `${ring(p)} %${p}${tok}`],
  ['2. Yalnız halka renkli', 'Yazı aynı kalır; halka sarı ya da kırmızı olur.',
    (p, c) => `${ring(p, c || 'currentColor')} %${p}${tok}`],
  ['3. Halka ve yüzde renkli', 'Zemin yok; halka ve yüzde rengini değiştirir.',
    (p, c) => `<span style="color:${c || 'inherit'}">${ring(p)} <b>%${p}</b></span>${tok}`],
  ['4. Renkli nokta', 'Yüzdenin önüne küçük bir uyarı noktası gelir.',
    (p, c) => `${ring(p)} ${c ? `<i class="dot" style="background:${c}"></i>` : ''}%${p}${tok}`],
  ['5. Alt çizgi', 'Yüzdenin altında renkli bir çizgi.',
    (p, c) => `${ring(p)} <span style="${c ? `box-shadow: inset 0 -2.5px 0 ${c}` : ''}">%${p}</span>${tok}`],
  ['6. Çerçeve', 'Renkli kenarlık; içi menü çubuğu renginde.',
    (p, c) => c ? `<span class="pill" style="box-shadow: inset 0 0 0 1.5px ${c}">${ring(p, c)} %${p}</span>${tok}` : `${ring(p)} %${p}${tok}`],
  ['7. Uyarı işareti', 'Uyarıda halkanın yerine ⚠︎ (sarı) ya da ⛔︎ (kırmızı).',
    (p, c) => c ? `<span style="color:${c};font-size:15px">${c === RED ? '⛔︎' : '⚠︎'}</span> %${p}${tok}` : `${ring(p)} %${p}${tok}`],
  ['8. Yalnız yüzde kutuda', 'Halka aynı; yüzde renkli bir kutucukta.',
    (p, c) => `${ring(p)} ${c ? `<span class="pill" style="background:${c};color:${c === RED ? '#fff' : '#000'}">%${p}</span>` : `%${p}`}${tok}`],
  ['9. Dolu daire', 'Uyarıda halka renkli bir daireye dönüşür, içinde yüzde.',
    (p, c) => c ? `<span class="disc" style="background:${c};color:${c === RED ? '#fff' : '#000'}">${p}</span>${tok}` : `${ring(p)} %${p}${tok}`],
  ['10. Pil', 'Halka yerine pil; dolu kısım bakiye kadar ve renkli.',
    (p, c) => `<span class="bat"><i style="width:${p}%;background:${c || 'currentColor'}"></i></span> <span style="color:${c || 'inherit'}">%${p}</span>${tok}`],
];

const css = `
* { box-sizing: border-box; margin: 0; padding: 0; }
body { font: 13px/1 -apple-system, sans-serif; font-variant-numeric: tabular-nums; background: #f4f5f7; color: #17202a; padding: 22px; }
.grid { display: grid; grid-template-columns: repeat(2, 1fr); gap: 18px; }
.card { background: #fff; border-radius: 14px; padding: 14px 16px; box-shadow: 0 1px 3px #0002; }
h3 { font-size: 14px; margin-bottom: 4px; } p { color: #5d6875; font-size: 12px; margin-bottom: 10px; }
.states { display: grid; grid-template-columns: 52px repeat(3, 1fr); gap: 6px; align-items: center; }
.head { font-size: 11px; color: #5d6875; text-align: center; }
.mode { font-size: 11px; color: #5d6875; }
.bar { height: 30px; border-radius: 6px; display: flex; align-items: center; justify-content: center; white-space: nowrap; font-weight: 500; }
.dark { background: #2b2c30; color: #fff; } .light { background: #e6e7ea; color: #000; }
.t { opacity: .95; }
.pill { display: inline-flex; align-items: center; gap: 4px; padding: 2px 6px; border-radius: 5px; }
.dot { display: inline-block; width: 7px; height: 7px; border-radius: 50%; margin-right: 4px; vertical-align: 1px; }
.disc { display: inline-flex; align-items: center; justify-content: center; width: 19px; height: 19px; border-radius: 50%; font-size: 10.5px; font-weight: 700; }
.bat { display: inline-block; position: relative; width: 22px; height: 11px; border: 1.5px solid currentColor; border-radius: 3px; padding: 1px; vertical-align: -1px; }
.bat::after { content: ''; position: absolute; right: -4px; top: 3px; width: 2px; height: 4px; background: currentColor; border-radius: 0 1px 1px 0; }
.bat i { display: block; height: 100%; border-radius: 1px; }
`;

app.whenReady().then(async () => {
  const cell = (fn, mode) => states.map(([, p, c]) => `<div class="bar ${mode}">${fn(p, c)}</div>`).join('');
  const cards = designs.map(([title, note, fn]) => `<div class="card"><h3>${title}</h3><p>${note}</p>
    <div class="states"><span></span>${states.map(([n, p]) => `<span class="head">${n} (%${p})</span>`).join('')}
    <span class="mode">Koyu</span>${cell(fn, 'dark')}<span class="mode">Açık</span>${cell(fn, 'light')}</div></div>`).join('');
  const file = path.join(app.getPath('temp'), 'ustbar-uyari.html');
  fs.writeFileSync(file, `<!DOCTYPE html><meta charset="utf-8"><style>${css}</style><div class="grid">${cards}</div>`);
  const width = 1240;
  const win = new BrowserWindow({ show: false, width, height: 900, useContentSize: true, enableLargerThanScreen: true, webPreferences: { offscreen: true } });
  await win.loadFile(file);
  const height = await win.webContents.executeJavaScript('document.body.scrollHeight');
  win.setContentSize(width, height);
  await new Promise((r) => setTimeout(r, 400));
  fs.writeFileSync(path.join(__dirname, 'ustbar-uyari.png'), (await win.webContents.capturePage()).toPNG());
  app.quit();
});
