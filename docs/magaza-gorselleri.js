// App Store (Mac) ekran görüntüleri: 2880×1800, 4 adet.
// Panel görüntüleri uygulamanın kendisinden gelir:
//   open -n Limitly.app --args -render-panel -AppleLanguages "(tr)"  →  ~/.claude/limitjar/render/tr/
//   open -n Limitly.app --args -render-panel -AppleLanguages "(en)"  →  ~/.claude/limitjar/render/en/
// Sonra:  npx electron docs/magaza-gorselleri.js
const { app, BrowserWindow } = require('electron');
const fs = require('fs');
const os = require('os');
const path = require('path');

const T = {
  tr: {
    claude: 'Claude %58', codex: 'Codex %29', clock: 'Sal 8 Ara 08:00', tag: 'Claude ve Codex limit takibi',
    s1: ['Claude ve Codex<br>limitin üst barda.', 'Haftalık ve 5 saatlik kullanım, geçen süre ve bu hızla limitin yetip yetmeyeceği — Claude ve Codex için, tek bakışta.'],
    s2: ['Limit dolarken<br>renk değiştirir.', 'Claude ya da Codex limiti dolmaya yaklaşınca o taraf sarıya, sonra kırmızıya döner. Gözünün ucuyla bile fark edersin.'],
    states: ['Normal', 'Claude limiti azaldı', 'Codex limiti bitmek üzere'],
    s3: ['Fable çalışırken<br>haber verir.', 'Bir Claude Code sohbeti Fable ile yanıt veriyorsa üst barda mor “Fable” uyarısı çıkar.'],
    s4: ['Hangi model<br>ne kadar harcadı?', 'Bugün, bu hafta, bu ay: token kullanımı modellere göre ve son 7 günün grafiği. Açık ve koyu görünüm.'],
  },
  en: {
    claude: 'Claude 58%', codex: 'Codex 29%', clock: 'Tue Dec 8 8:00 AM', tag: 'AI Limit Tracker',
    s1: ['Claude and Codex<br>limits in your<br>menu bar.', 'Weekly and 5-hour usage, time elapsed, and whether your limit will last at this pace — for Claude and Codex, at a glance.'],
    s2: ['Changes color<br>as limits run low.', 'When your Claude or Codex limit is nearly used up, that side turns yellow, then red. You notice it out of the corner of your eye.'],
    states: ['Normal', 'Claude limit running low', 'Codex limit almost out'],
    s3: ['Tells you when<br>Fable is working.', 'When a Claude Code chat is answered by Fable, a purple “Fable” badge appears in the menu bar.'],
    s4: ['Which model<br>used how much?', 'Today, this week, this month: token usage by model and a 7-day chart. Light and dark appearance.'],
  },
};

let SRC, OUT, claude, codex, clock, tag;
const ICON = 'data:image/png;base64,' + fs.readFileSync(path.join(__dirname, 'uygulama-ekrani/simge-yeni.png')).toString('base64');
const img = (n) => 'data:image/png;base64,' + fs.readFileSync(path.join(SRC, n)).toString('base64');

// Üst bar şeridi (3 kat büyütülmüş). parts: [{img, tint}] veya metin.
function bar(parts, light = false) {
  const bg = light ? 'rgba(246,246,248,.92)' : 'rgba(28,28,32,.92)';
  const fg = light ? '#111' : '#fff';
  const inner = parts.map((p) => typeof p === 'string'
    ? `<span style="color:${fg}">${p}</span>`
    : `<img src="${img(p.img)}" style="height:${p.h || 54}px;${p.tint ? `filter:${light ? 'none' : 'invert(1)'}` : ''}">`).join('');
  return `<div class="bar" style="background:${bg}">
    <span class="dim" style="color:${fg}">◐ &nbsp;⌁ &nbsp;☁︎ 1°C</span>${inner}<span class="dim" style="color:${fg}">${clock}</span></div>`;
}

const shots = (t) => [
  {
    name: '1-ustbar-ve-panel',
    bg: 'radial-gradient(circle at 75% 30%, #27324a 0%, #12151d 60%)',
    title: t.s1[0], sub: t.s1[1],
    right: `${bar([{ img: 'ustbar-normal.png', tint: true }, ` ${claude} · ${codex}`])}
            <img class="panel" src="${img('magaza-gece.png')}">`,
  },
  {
    name: '2-renkli-uyari',
    bg: 'radial-gradient(circle at 70% 40%, #3a2c14 0%, #14120f 62%)',
    title: t.s2[0], sub: t.s2[1],
    right: `<div class="states">
      <div class="state"><b>${t.states[0]}</b>${bar([{ img: 'ustbar-normal.png', tint: true }, ` ${claude} · ${codex}`])}</div>
      <div class="state"><b>${t.states[1]}</b>${bar([{ img: 'ustbar-sari.png' }, ` ${codex}`])}</div>
      <div class="state"><b>${t.states[2]}</b>${bar([{ img: 'ustbar-normal.png', tint: true }, ` ${claude}`, { img: 'ustbar-codex-kirmizi.png' }])}</div></div>`,
  },
  {
    name: '3-fable-uyarisi',
    bg: 'radial-gradient(circle at 72% 30%, #33215a 0%, #141020 62%)',
    title: t.s3[0], sub: t.s3[1],
    right: `${bar([{ img: 'ustbar-fable.png' }, ' ', { img: 'ustbar-normal.png', tint: true }, ` ${claude} · ${codex}`])}
            <img class="panel" src="${img('magaza-fable.png')}">`,
  },
  {
    name: '4-modeller-gunduz',
    light: true,
    bg: 'radial-gradient(circle at 72% 30%, #ffffff 0%, #e6ebf3 65%)',
    title: t.s4[0], sub: t.s4[1],
    right: `${bar([{ img: 'ustbar-normal.png', tint: true }, ` ${claude} · ${codex}`], true)}
            <img class="panel light" src="${img('magaza-gunduz.png')}">`,
  },
];

const page = (s) => `<!doctype html><html><head><meta charset="utf-8"><style>
  * { margin:0; box-sizing:border-box; }
  body { width:2880px; height:1800px; overflow:hidden; background:${s.bg}; font-family:-apple-system, 'SF Pro Display', sans-serif;
         color:${s.light ? '#111' : '#fff'}; display:flex; align-items:center; padding:0 160px; gap:120px; }
  .text { flex:1; }
  .brand { display:flex; align-items:center; gap:44px; margin-bottom:84px; }
  .brand img { width:210px; height:210px; border-radius:48px; box-shadow:0 18px 50px rgba(0,0,0,${s.light ? '.16' : '.45'}); ${s.light ? 'outline:2px solid rgba(0,0,0,.06);' : ''} }
  .name { font-size:136px; font-weight:800; letter-spacing:-4px; line-height:1; }
  .tag { font-size:44px; font-weight:500; opacity:.6; margin-top:14px; }
  h1 { font-size:112px; line-height:1.04; font-weight:800; letter-spacing:-3px; }
  p { font-size:46px; line-height:1.35; margin-top:44px; opacity:.72; max-width:1150px; }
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
  <div class="text"><div class="brand"><img src="${ICON}"><div><div class="name">Limitly</div><div class="tag">${tag}</div></div></div><h1>${s.title}</h1><p>${s.sub}</p></div>
  <div class="right">${s.right}</div></body></html>`;

app.whenReady().then(async () => {
  const win = new BrowserWindow({ width: 2880, height: 1800, show: false, useContentSize: true, webPreferences: { offscreen: true, zoomFactor: 1 } });
  for (const lang of ['tr', 'en']) {
  const t = T[lang];
  SRC = path.join(os.homedir(), '.claude/limitjar/render', lang);
  OUT = path.join(__dirname, 'app-store/ekran', lang);
  ({ claude, codex, clock, tag } = t);
  fs.mkdirSync(OUT, { recursive: true });
  for (const s of shots(t)) {
    const file = path.join(os.tmpdir(), `limitly-${s.name}.html`);
    fs.writeFileSync(file, page(s));
    await win.loadFile(file);
    await new Promise((r) => setTimeout(r, 500));
    const shot = await win.webContents.capturePage({ x: 0, y: 0, width: 2880, height: 1800 });
    fs.writeFileSync(path.join(OUT, `${s.name}.png`), shot.resize({ width: 2880, height: 1800 }).toPNG());
    console.log('yazıldı', lang, s.name);
  }
  }
  app.quit();
});
