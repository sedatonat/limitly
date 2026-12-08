// "Fable açık" uyarısı için 10 alternatif; seçilen limit uyarısıyla (dolu hap) birlikte.
// Durumlar: Fable yok, Fable + normal, Fable + sarı, Fable + kırmızı; koyu ve açık menü çubuğu.
// Görseli üretmek için:  npx electron docs/fable-uyari.js
const { app, BrowserWindow } = require('electron');
const fs = require('fs');
const path = require('path');

const AMBER = '#F5B829';
const RED = '#E5333D';
const VIOLET = '#9B5CF6';
const states = [['Fable yok', 52, null, false], ['Fable · normal', 52, null, true], ['Fable · sarı', 30, AMBER, true], ['Fable · kırmızı', 10, RED, true]];

function ring(p, color = 'currentColor', lid = color) {
  const r = 5.25, c = 2 * Math.PI * r;
  return `<svg width="16" height="16" viewBox="0 0 16 16" style="vertical-align:-3px;flex:none">
    <rect x="3.5" y="0" width="9" height="2.2" rx=".6" fill="${lid}"/>
    <circle cx="8" cy="9.25" r="${r}" fill="none" stroke="${color}" stroke-opacity=".28" stroke-width="2.5"/>
    <circle cx="8" cy="9.25" r="${r}" fill="none" stroke="${color}" stroke-width="2.5"
      stroke-dasharray="${(c * p) / 100} ${c}" transform="rotate(-90 8 9.25)"/></svg>`;
}
const ink = (c) => (c === RED ? '#fff' : '#000');
// Seçilen limit uyarısı: dolu hap (normalde zeminsiz).
const limit = (p, c, inner = ring(p)) =>
  c ? `<span class="pill" style="background:${c};color:${ink(c)}">${inner} %${p}</span>` : `${inner} %${p}`;
const tok = '<span> · 423,5 Mn</span>';

const designs = [
  ['1. Ayrı mor hap', 'Limitin yanında "Fable" yazan mor bir hap.',
    (p, c, f) => `${limit(p, c)}${f ? ` <span class="pill" style="background:${VIOLET};color:#fff">Fable</span>` : ''}${tok}`],
  ['1. Ayrı mor hap, solda', '"Fable" hapı en solda, limit uyarısından önce.',
    (p, c, f) => `${f ? `<span class="pill" style="background:${VIOLET};color:#fff">Fable</span> ` : ''}${limit(p, c)}${tok}`, 'solda'],
  ['2. Halkada mor nokta', 'Halkanın sağ üstüne küçük mor bir nokta.',
    (p, c, f) => `${limit(p, c, `<span class="rel">${ring(p)}${f ? '<i class="badge"></i>' : ''}</span>`)}${tok}`],
  ['3. "F" rozeti', 'Yüzdenin yanında mor daire içinde F harfi.',
    (p, c, f) => `${limit(p, c)}${f ? ' <span class="disc">F</span>' : ''}${tok}`],
  ['4. Mor kapak', 'Kavanozun kapağı mor olur; başka bir şey değişmez.',
    (p, c, f) => `${limit(p, c, ring(p, 'currentColor', f ? VIOLET : 'currentColor'))}${tok}`],
  ['5. Mor yıldız', 'Yüzdenin önüne mor ✦ işareti.',
    (p, c, f) => `${f ? `<span style="color:${VIOLET};font-size:14px">✦</span> ` : ''}${limit(p, c)}${tok}`],
  ['6. Token yerine "Fable"', 'Fable açıkken token sayısının yerinde mor "Fable" yazar.',
    (p, c, f) => `${limit(p, c)}${f ? ` · <b style="color:${VIOLET}">Fable</b>` : tok}`],
  ['7. Mor çerçeve', 'Tüm öğenin çevresinde mor ince çerçeve.',
    (p, c, f) => `<span class="box" style="${f ? `box-shadow: inset 0 0 0 1.5px ${VIOLET}` : ''}">${limit(p, c)}${tok}</span>`],
  ['8. Sohbet sayılı hap', 'Mor hapta Fable kullanan sohbet sayısı.',
    (p, c, f) => `${limit(p, c)}${f ? ` <span class="pill" style="background:${VIOLET};color:#fff">F ×2</span>` : ''}${tok}`],
  ['9. Mor alt çizgi', 'Tüm öğenin altında mor bir çizgi.',
    (p, c, f) => `<span style="padding-bottom:3px;${f ? `box-shadow: inset 0 -2.5px 0 ${VIOLET}` : ''}">${limit(p, c)}${tok}</span>`],
  ['10. Mor ikinci halka', 'Halkanın yanında ikinci, mor bir kavanoz simgesi.',
    (p, c, f) => `${f ? `${ring(100, VIOLET)} ` : ''}${limit(p, c)}${tok}`],
];

const css = `
* { box-sizing: border-box; margin: 0; padding: 0; }
body { font: 13px/1 -apple-system, sans-serif; font-variant-numeric: tabular-nums; background: #f4f5f7; color: #17202a; padding: 22px; }
.grid { display: grid; grid-template-columns: repeat(2, 1fr); gap: 18px; }
.card { background: #fff; border-radius: 14px; padding: 14px 16px; box-shadow: 0 1px 3px #0002; }
h3 { font-size: 14px; margin-bottom: 4px; } p { color: #5d6875; font-size: 12px; margin-bottom: 10px; }
.states { display: grid; grid-template-columns: 40px repeat(4, 1fr); gap: 6px; align-items: center; }
.head { font-size: 10.5px; color: #5d6875; text-align: center; }
.mode { font-size: 11px; color: #5d6875; }
.bar { height: 30px; border-radius: 6px; display: flex; align-items: center; justify-content: center; white-space: nowrap; font-weight: 500; font-size: 12px; }
.dark { background: #2b2c30; color: #fff; } .light { background: #e6e7ea; color: #000; }
.pill { display: inline-flex; align-items: center; gap: 4px; padding: 2px 6px; border-radius: 5px; font-weight: 600; }
.rel { position: relative; display: inline-flex; }
.badge { position: absolute; right: -2px; top: -2px; width: 7px; height: 7px; border-radius: 50%; background: ${VIOLET}; box-shadow: 0 0 0 1.5px var(--edge, #2b2c30); }
.light .badge { box-shadow: 0 0 0 1.5px #e6e7ea; }
.disc { display: inline-flex; align-items: center; justify-content: center; width: 17px; height: 17px; border-radius: 50%; background: ${VIOLET}; color: #fff; font-size: 10px; font-weight: 800; }
.box { padding: 3px 6px; border-radius: 6px; display: inline-flex; align-items: center; }
`;

app.whenReady().then(async () => {
  // ONLY=solda: yalnız o tasarım, ayrı dosyaya ve büyük.
  const only = process.env.ONLY;
  const list = only ? designs.filter((d) => d[3] === only) : designs.filter((d) => !d[3]);
  const cell = (fn, mode) => states.map(([, p, c, f]) => `<div class="bar ${mode}">${fn(p, c, f)}</div>`).join('');
  const cards = list.map(([title, note, fn]) => `<div class="card"><h3>${title}</h3><p>${note}</p>
    <div class="states"><span></span>${states.map(([n]) => `<span class="head">${n}</span>`).join('')}
    <span class="mode">Koyu</span>${cell(fn, 'dark')}<span class="mode">Açık</span>${cell(fn, 'light')}</div></div>`).join('');
  const file = path.join(app.getPath('temp'), 'fable-uyari.html');
  fs.writeFileSync(file, `<!DOCTYPE html><meta charset="utf-8"><style>${css}</style><div class="grid" style="${only ? 'grid-template-columns:1fr;zoom:1.6' : ''}">${cards}</div>`);
  const width = only ? 1300 : 1500;
  const win = new BrowserWindow({ show: false, width, height: 900, useContentSize: true, enableLargerThanScreen: true, webPreferences: { offscreen: true } });
  await win.loadFile(file);
  const height = await win.webContents.executeJavaScript('document.body.scrollHeight');
  win.setContentSize(width, height);
  await new Promise((r) => setTimeout(r, 400));
  fs.writeFileSync(path.join(__dirname, only ? `fable-uyari-${only}.png` : 'fable-uyari.png'), (await win.webContents.capturePage()).toPNG());
  app.quit();
});
