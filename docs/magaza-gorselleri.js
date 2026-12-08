// App Store (Mac) ekran görüntüleri: 2880×1800, 4 adet.
// Panel görüntüleri uygulamanın kendisinden gelir:
//   open -n LimitJar.app --args -render-panel   →  ~/.claude/limitjar/render/
// Sonra:  npx electron docs/magaza-gorselleri.js
const { app, BrowserWindow } = require('electron');
const fs = require('fs');
const os = require('os');
const path = require('path');

const SRC = path.join(os.homedir(), '.claude/limitjar/render');
const OUT = path.join(__dirname, 'app-store/ekran');
const img = (n) => 'data:image/png;base64,' + fs.readFileSync(path.join(SRC, n)).toString('base64');

// Örnek değerler (üst barda Claude ve Codex ayrı görünür).
const claude = 'Claude %52';
const codex = 'Codex %71';
// Üst bar şeridi (3 kat büyütülmüş). parts: [{img, tint}] veya metin.
function bar(parts, light = false) {
  const bg = light ? 'rgba(246,246,248,.92)' : 'rgba(28,28,32,.92)';
  const fg = light ? '#111' : '#fff';
  const inner = parts.map((p) => typeof p === 'string'
    ? `<span style="color:${fg}">${p}</span>`
    : `<img src="${img(p.img)}" style="height:${p.h || 54}px;${p.tint ? `filter:${light ? 'none' : 'invert(1)'}` : ''}">`).join('');
  return `<div class="bar" style="background:${bg}">
    <span class="dim" style="color:${fg}">◐ &nbsp;⌁ &nbsp;☁︎ 1°C</span>${inner}<span class="dim" style="color:${fg}">Sal 8 Ara 08:00</span></div>`;
}

const shots = [
  {
    name: '1-ustbar-ve-panel',
    bg: 'radial-gradient(circle at 75% 30%, #27324a 0%, #12151d 60%)',
    title: 'Claude ve Codex<br>limitin üst barda.',
    sub: 'Haftalık ve 5 saatlik bakiye, kalan süre ve bu hızla limitin yetip yetmeyeceği — Claude ve Codex için, tek bakışta.',
    right: `${bar([{ img: 'ustbar-normal.png', tint: true }, ` ${claude} · ${codex}`])}
            <img class="panel" src="${img('magaza-gece.png')}">`,
  },
  {
    name: '2-renkli-uyari',
    bg: 'radial-gradient(circle at 70% 40%, #3a2c14 0%, #14120f 62%)',
    title: 'Limit dolarken<br>renk değiştirir.',
    sub: 'Claude ya da Codex limiti azalınca o taraf sarıya, sonra kırmızıya döner. Gözünün ucuyla bile fark edersin.',
    right: `<div class="states">
      <div class="state"><b>Normal</b>${bar([{ img: 'ustbar-normal.png', tint: true }, ` ${claude} · ${codex}`])}</div>
      <div class="state"><b>Claude limiti azaldı</b>${bar([{ img: 'ustbar-sari.png' }, ` ${codex}`])}</div>
      <div class="state"><b>Codex limiti bitmek üzere</b>${bar([{ img: 'ustbar-normal.png', tint: true }, ` ${claude}`, { img: 'ustbar-codex-kirmizi.png' }])}</div></div>`,
  },
  {
    name: '3-fable-uyarisi',
    bg: 'radial-gradient(circle at 72% 30%, #33215a 0%, #141020 62%)',
    title: 'Fable çalışırken<br>haber verir.',
    sub: 'Bir Claude Code sohbeti Fable ile yanıt veriyorsa üst barda mor “Fable” uyarısı çıkar.',
    right: `${bar([{ img: 'ustbar-fable.png' }, ' ', { img: 'ustbar-normal.png', tint: true }, ` ${claude} · ${codex}`])}
            <img class="panel" src="${img('magaza-fable.png')}">`,
  },
  {
    name: '4-modeller-gunduz',
    light: true,
    bg: 'radial-gradient(circle at 72% 30%, #ffffff 0%, #e6ebf3 65%)',
    title: 'Hangi model<br>ne kadar harcadı?',
    sub: 'Bugün, bu hafta, bu ay: token kullanımı modellere göre ve son 7 günün grafiği. Açık ve koyu görünüm.',
    right: `${bar([{ img: 'ustbar-normal.png', tint: true }, ` ${claude} · ${codex}`], true)}
            <img class="panel light" src="${img('magaza-gunduz.png')}">`,
  },
];

const page = (s) => `<!doctype html><html><head><meta charset="utf-8"><style>
  * { margin:0; box-sizing:border-box; }
  body { width:2880px; height:1800px; overflow:hidden; background:${s.bg}; font-family:-apple-system, 'SF Pro Display', sans-serif;
         color:${s.light ? '#111' : '#fff'}; display:flex; align-items:center; padding:0 160px; gap:120px; }
  .text { flex:1; }
  .logo { font-size:56px; font-weight:700; opacity:.7; margin-bottom:56px; letter-spacing:-.5px; }
  h1 { font-size:150px; line-height:1.02; font-weight:800; letter-spacing:-4px; }
  p { font-size:52px; line-height:1.35; margin-top:56px; opacity:.72; max-width:1150px; }
  .right { width:1180px; display:flex; flex-direction:column; align-items:center; gap:40px; }
  .bar { display:flex; align-items:center; gap:30px; height:96px; padding:0 44px; border-radius:26px; font-size:42px; font-weight:500;
         box-shadow:0 20px 60px rgba(0,0,0,.35); white-space:nowrap; font-variant-numeric:tabular-nums; }
  .bar img { vertical-align:middle; }
  .dim { opacity:.45; }
  .panel { height:1420px; border-radius:40px; box-shadow:0 40px 120px rgba(0,0,0,.55); }
  .panel.light { box-shadow:0 40px 120px rgba(40,60,90,.28); }
  .right .panel { height:${s.name.startsWith('1') || s.name.startsWith('3') || s.name.startsWith('4') ? 1440 : 1420}px; }
  .states { display:flex; flex-direction:column; gap:90px; }
  .state b { display:block; font-size:44px; opacity:.6; margin:0 0 22px 8px; font-weight:600; }
</style></head><body>
  <div class="text"><div class="logo">LimitJar</div><h1>${s.title}</h1><p>${s.sub}</p></div>
  <div class="right">${s.right}</div></body></html>`;

app.whenReady().then(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const win = new BrowserWindow({ width: 2880, height: 1800, show: false, useContentSize: true, webPreferences: { offscreen: true, zoomFactor: 1 } });
  for (const s of shots) {
    const file = path.join(os.tmpdir(), `limitjar-${s.name}.html`);
    fs.writeFileSync(file, page(s));
    await win.loadFile(file);
    await new Promise((r) => setTimeout(r, 500));
    const shot = await win.webContents.capturePage({ x: 0, y: 0, width: 2880, height: 1800 });
    fs.writeFileSync(path.join(OUT, `${s.name}.png`), shot.resize({ width: 2880, height: 1800 }).toPNG());
    console.log('yazıldı', s.name);
  }
  app.quit();
});
