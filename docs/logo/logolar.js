// Limitly logo seçenekleri: 20 işaret, beyaz zemin, siyah çizim.
// Çalıştır:  npx electron docs/logo/logolar.js  →  docs/logo/png/*.png + docs/logo/hepsi.png
const { app, BrowserWindow } = require('electron');
const fs = require('fs');
const os = require('os');
const path = require('path');

const FONTS = process.env.FONTS || path.join(os.tmpdir(), 'canvas-fonts');
const OUT = path.join(__dirname, 'png');
const K = '#000';

// Açı 0 = tepe, saat yönünde.
const pt = (cx, cy, r, a) => [cx + r * Math.sin(a * Math.PI / 180), cy - r * Math.cos(a * Math.PI / 180)];
function arc(cx, cy, r, a0, a1) {
  const [x0, y0] = pt(cx, cy, r, a0), [x1, y1] = pt(cx, cy, r, a1);
  return `M${x0.toFixed(2)} ${y0.toFixed(2)} A${r} ${r} 0 ${a1 - a0 > 180 ? 1 : 0} 1 ${x1.toFixed(2)} ${y1.toFixed(2)}`;
}
const stroke = (d, w, cap = 'round') => `<path d="${d}" fill="none" stroke="${K}" stroke-width="${w}" stroke-linecap="${cap}" stroke-linejoin="round"/>`;
const ring = (r, w) => `<circle cx="512" cy="512" r="${r}" fill="none" stroke="${K}" stroke-width="${w}"/>`;

const logos = [
  ['Halka', 'Kalan limit, açık kalan yay', stroke(arc(512, 512, 300, 0, 270), 120)],
  ['Halka + L', 'Ölçü ve isim bir arada',
    stroke(arc(512, 512, 330, 0, 270), 96) + stroke('M452 380 V640 H600', 84)],
  ['Kronometre', 'Kalan süre; bugünkü simgenin sadesi',
    `<rect x="432" y="130" width="160" height="56" rx="28" fill="${K}"/>` + stroke(arc(512, 560, 270, 0, 270), 108)],
  ['Kavisli L', 'L harfinin köşesi bir ölçü yayı',
    stroke('M340 180 V600 A200 200 0 0 0 540 800 H700', 120)],
  ['İki halka', 'Haftalık ve 5 saatlik limit',
    stroke(arc(512, 512, 340, 0, 250), 84) + stroke(arc(512, 512, 200, 0, 140), 84)],
  ['Eksik dilim', 'Bir dilimi gitmiş daire',
    `<path d="M512 512 L${pt(512, 512, 340, 90).join(' ')} A340 340 0 1 1 ${pt(512, 512, 340, 0).join(' ')} Z" fill="${K}"/>`],
  ['Kap', 'Seviye çizgisiyle dolu bir kap',
    `<rect x="292" y="212" width="440" height="600" rx="96" fill="none" stroke="${K}" stroke-width="64"/>` +
    `<path d="M324 520 H700 V716 a64 64 0 0 1 -64 64 H388 a64 64 0 0 1 -64 -64 Z" fill="${K}"/>`],
  ['Kum saati', 'Akan zaman, kalan pay',
    `<path d="M300 180 H724 L512 512 L724 844 H300 L512 512 Z" fill="none" stroke="${K}" stroke-width="56" stroke-linejoin="round"/>` +
    `<path d="M512 560 L640 760 H384 Z" fill="${K}"/>`],
  ['Bölmeli halka', '12 bölme, 9’u dolu',
    Array.from({ length: 12 }, (_, i) => {
      const [x0, y0] = pt(512, 512, 240, i * 30), [x1, y1] = pt(512, 512, 360, i * 30);
      return `<line x1="${x0}" y1="${y0}" x2="${x1}" y2="${y1}" stroke="${K}" stroke-width="${i < 9 ? 64 : 20}" stroke-linecap="round"/>`;
    }).join('')],
  ['limitly', 'Yazı logo; altında kalan limit çizgisi',
    `<text x="512" y="560" text-anchor="middle" font-family="Outfit" font-weight="700" font-size="230" letter-spacing="-6" fill="${K}">limitly</text>` +
    `<rect x="232" y="640" width="330" height="40" rx="20" fill="${K}"/><rect x="582" y="652" width="210" height="16" rx="8" fill="${K}"/>`],
  ['Serif L', 'Klasik harf, halka içinde',
    ring(380, 28) + `<text x="512" y="690" text-anchor="middle" font-family="Gloock" font-size="520" fill="${K}">L</text>`],
  ['Azalan çubuklar', 'Harcandıkça kısalan limit',
    [0, 1, 2, 3].map((i) => `<rect x="${236 + i * 150}" y="${232 + i * 130}" width="100" height="${560 - i * 130}" rx="50" fill="${K}"/>`).join('')],
  ['Gösterge', 'İbreli yarım daire',
    stroke(arc(512, 640, 330, 270, 450), 84) + stroke(`M512 640 L${pt(512, 640, 270, 30).join(' ')}`, 56) + `<circle cx="512" cy="640" r="56" fill="${K}"/>`],
  ['Kare kap', 'Seviyesi görünen kare kap',
    `<path d="M240 240 H784 V784 H240 Z" fill="none" stroke="${K}" stroke-width="64" stroke-linejoin="round"/><rect x="272" y="560" width="480" height="192" fill="${K}"/>`],
  ['Nokta ızgara', '25 birim, 16’sı kaldı',
    Array.from({ length: 25 }, (_, i) => {
      const x = 272 + (i % 5) * 120, y = 272 + Math.floor(i / 5) * 120;
      return i < 9 ? `<circle cx="${x}" cy="${y}" r="26" fill="none" stroke="${K}" stroke-width="12"/>` : `<circle cx="${x}" cy="${y}" r="42" fill="${K}"/>`;
    }).join('')],
  ['Hilal', 'Azalan ay; tükenen ama biten değil',
    `<mask id="m"><rect width="1024" height="1024" fill="#fff"/><circle cx="640" cy="440" r="300" fill="#000"/></mask><circle cx="512" cy="512" r="340" fill="${K}" mask="url(#m)"/>`],
  ['Kapsül', 'İlerleme çubuğu, %60',
    `<rect x="152" y="392" width="720" height="240" rx="120" fill="none" stroke="${K}" stroke-width="48"/><rect x="216" y="456" width="380" height="112" rx="56" fill="${K}"/>`],
  ['Blok L', 'Dolu bir L; boşlukta kalan bir nokta',
    `<path d="M232 232 H472 V552 H792 V792 H232 Z" fill="${K}"/><circle cx="642" cy="382" r="110" fill="${K}"/>`],
  ['Satırlar', 'Kısalan satırlar; dolan sayfa',
    [560, 460, 340, 200].map((w, i) => `<rect x="232" y="${262 + i * 140}" width="${w}" height="80" rx="40" fill="${K}"/>`).join('')],
  ['L yüzde', 'L harfi ve iki halkadan yüzde işareti',
    stroke('M330 230 V760 H560', 104) + `<circle cx="680" cy="330" r="76" fill="none" stroke="${K}" stroke-width="52"/>` +
    `<circle cx="720" cy="680" r="76" fill="none" stroke="${K}" stroke-width="52"/>`],
];

const fontFace = ['Outfit-Bold.ttf:Outfit:700', 'Gloock-Regular.ttf:Gloock:400']
  .map((f) => { const [file, fam, w] = f.split(':'); return `@font-face{font-family:${fam};font-weight:${w};src:url("file://${path.join(FONTS, file)}")}`; }).join('');
const svg = (body) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024"><rect width="1024" height="1024" fill="#fff"/>${body}</svg>`;

async function shoot(win, html, w, h, file) {
  const f = path.join(os.tmpdir(), 'limitly-logo.html');
  fs.writeFileSync(f, `<!doctype html><meta charset="utf-8"><style>${fontFace}*{margin:0}body{width:${w}px;height:${h}px;background:#fff;overflow:hidden}</style>${html}`);
  win.setContentSize(w, h);
  await win.loadFile(f);
  await new Promise((r) => setTimeout(r, 400));
  const img = await win.webContents.capturePage({ x: 0, y: 0, width: w, height: h });
  fs.writeFileSync(file, img.resize({ width: w, height: h }).toPNG());
}

app.whenReady().then(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const win = new BrowserWindow({ width: 1024, height: 1024, show: false, useContentSize: true, webPreferences: { offscreen: true } });
  for (const [i, [name, , body]] of logos.entries()) {
    const n = String(i + 1).padStart(2, '0');
    fs.writeFileSync(path.join(OUT, `${n}.svg`), svg(body));
    await shoot(win, svg(body), 1024, 1024, path.join(OUT, `${n}.png`));
    console.log(n, name);
  }
  // Toplu sayfa: 5 sütun × 4 satır
  const cell = (i, [name, note, body]) => `<div class="c"><div class="t">${svg(body).replace('width="1024" height="1024"', 'width="300" height="300"')}</div>
    <b>${String(i + 1).padStart(2, '0')} · ${name}</b><span>${note}</span></div>`;
  await shoot(win, `<style>body{font-family:-apple-system,sans-serif;padding:60px 70px;box-sizing:border-box}
    .g{display:grid;grid-template-columns:repeat(5,300px);gap:56px 60px}.t{border:1px solid #e4e4e4;border-radius:66px;overflow:hidden;width:300px;height:300px}
    b{display:block;margin:18px 0 4px;font-size:22px;color:#111}span{font-size:17px;color:#777}</style>
    <div class="g">${logos.map((l, i) => cell(i, l)).join('')}</div>`, 1920, 1820, path.join(__dirname, 'hepsi.png'));
  app.quit();
});
