const fs = require('fs'), path = require('path');
const icon = (bg, ink, arc, track) => `<svg viewBox="0 0 1024 1024"><rect x="4" y="4" width="1016" height="1016" rx="228" fill="${bg}" stroke="#000" stroke-opacity=".12" stroke-width="8"/>
<circle cx="512" cy="566" r="256" fill="none" stroke="${track || ink}" stroke-opacity="${track ? 1 : .16}" stroke-width="104"/>
<circle cx="512" cy="566" r="256" fill="none" stroke="${arc}" stroke-width="104" stroke-linecap="round" pathLength="100" stroke-dasharray="64 100" transform="rotate(-90 512 566)"/>
<rect x="320" y="150" width="384" height="84" rx="30" fill="${ink}"/></svg>`;
const W = '#FFFFFF', K = '#000000';
const all = [
  ['A. Siyah / Beyaz', 'Seçtiğin. Uygulandı.', W, K, K],
  ['B. Mavi vurgu', 'Siyah kapak, mavi seviye.', W, K, '#1F6FB2'],
  ['C. Yeşil vurgu', '"Yeterli limit" hissi.', W, K, '#1E7F4F'],
  ['D. Amber vurgu', '"Dikkat" hissi, sıcak.', W, K, '#C77700'],
  ['E. Mor vurgu', 'Yapay zeka çağrışımı.', W, K, '#6B4FD8'],
  ['F. Kırmızı vurgu', 'En dikkat çekici; uyarı gibi.', W, K, '#C62A47'],
  ['G. Sıcak kağıt', 'Kırık beyaz üstüne siyah.', '#F6F1E7', '#14120E', '#14120E'],
  ['H. Ters (koyu mod)', 'Siyah zemin, beyaz işaret.', '#0B0B0D', W, W],
];
const html = `<!doctype html><meta charset="utf-8"><style>
body{margin:0;background:#E9ECF1;font-family:-apple-system,sans-serif;color:#17202A;padding:28px}
.g{display:grid;grid-template-columns:repeat(4,262px);gap:18px}
.c{background:#fff;border-radius:20px;padding:22px;height:320px;box-sizing:border-box}
.big{width:170px;height:170px;display:block;margin:0 auto 14px}
h2{margin:0;font-size:17px}p{margin:3px 0 10px;font-size:12px;color:#55606D}
.s{display:flex;gap:12px;align-items:center}</style><div class="g">` +
  all.map(([t, d, bg, ink, arc]) => { const s = icon(bg, ink, arc); return `<div class="c">${s.replace('<svg ', '<svg class="big" ')}<h2>${t}</h2><p>${d}</p><div class="s">${s.replace('<svg ', '<svg width="44" height="44" ')}${s.replace('<svg ', '<svg width="30" height="30" ')}${s.replace('<svg ', '<svg width="18" height="18" ')}</div></div>`; }).join('') + '</div>';
fs.writeFileSync(path.join(__dirname, 'logo-renkleri.html'), html);
