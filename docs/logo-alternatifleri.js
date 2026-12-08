const fs = require('fs'), path = require('path');
const out = process.argv[2];
const B = '#6CB4EE', D = '#1F6FB2', N = '#1B2029', W = '#F2F4F8', A = '#F0B048';
// Kavanoz gövdesi ve kapağı (1024'lük karede)
const body = 'M352 300 H672 C672 352 768 370 768 470 V740 C768 810 722 850 652 850 H372 C302 850 256 810 256 740 V470 C256 370 352 352 352 300 Z';
const lid = (c) => `<rect x="320" y="184" width="384" height="84" rx="30" fill="${c}"/>`;
const line = (c, w = 36) => `<path d="${body}" fill="none" stroke="${c}" stroke-width="${w}" stroke-linejoin="round"/>`;
let n = 0;
const clip = (inner) => { const id = 'k' + (++n); return `<clipPath id="${id}"><path d="${body}"/></clipPath><g clip-path="url(#${id})">${inner}</g>`; };
const tile = (bg, inner) => `<svg viewBox="0 0 1024 1024"><rect width="1024" height="1024" rx="230" fill="${bg}"/>${inner}</svg>`;
const logos = [
  ['1. Dolan Kavanoz', 'Mavi sıvı kalan limiti anlatır.', () => tile(N,
    clip(`<path d="M200 566 C330 516 420 616 540 566 C650 522 740 546 830 570 V900 H200Z" fill="${B}"/>`) + line(W) + lid(W))],
  ['2. Pil Kavanoz', 'Widget\'taki pil mantığı: üç kademe.', () => tile(D,
    line(W) + lid(W) + [700, 586, 472].map((y, i) => `<rect x="322" y="${y}" width="380" height="84" rx="34" fill="${i < 2 ? W : 'none'}" stroke="${W}" stroke-width="${i < 2 ? 0 : 18}"/>`).join(''))],
  ['3. Zaman Çizgisi', 'Dolgu limit, ince çizgi kalan süre.', () => tile('#DCEBF8',
    clip(`<rect x="200" y="530" width="640" height="400" fill="${D}"/><rect x="200" y="440" width="640" height="28" fill="${N}"/>`) + line(N) + lid(N))],
  ['4. J Kavanoz', 'LimitJar\'ın J harfi kavanozun içinde.', () => tile(B,
    `<path d="${body}" fill="${N}"/>` + lid(N) + `<path d="M448 450 H598 V650 C598 728 548 760 500 760 C456 760 420 736 408 692" fill="none" stroke="${W}" stroke-width="70" stroke-linecap="round" stroke-linejoin="round"/>`)],
  ['5. Token Kavanozu', 'Biriken token\'lar; azalınca sarı.', () => tile(N,
    line(W) + lid(W) + [[390,752],[512,752],[634,752],[451,646],[573,646]].map(([x,y]) => `<circle cx="${x}" cy="${y}" r="56" fill="${B}"/>`).join('') + `<circle cx="512" cy="508" r="56" fill="${A}"/>`)],
  ['6. Gösterge Halkası', 'En sade: halka kalan limit, üstü kapak.', () => tile(D,
    `<circle cx="512" cy="566" r="256" fill="none" stroke="#FFFFFF" stroke-opacity=".25" stroke-width="104"/><circle cx="512" cy="566" r="256" fill="none" stroke="#FFFFFF" stroke-width="104" stroke-linecap="round" pathLength="100" stroke-dasharray="64 100" transform="rotate(-90 512 566)"/>` + lid('#FFFFFF').replace('y="184"', 'y="150"'))],
];
const html = `<!doctype html><meta charset="utf-8"><style>
body{margin:0;background:#E9ECF1;font-family:-apple-system,sans-serif;color:#17202A;padding:28px}
.g{display:grid;grid-template-columns:repeat(3,360px);gap:20px}
.c{background:#fff;border-radius:20px;padding:24px;height:372px;box-sizing:border-box}
.big svg{width:200px;height:200px;display:block;margin:0 auto 16px}
h2{margin:0;font-size:19px}p{margin:4px 0 14px;font-size:13px;color:#55606D}
.s{display:flex;gap:14px;align-items:center}.s svg:nth-child(1){width:48px}.s svg:nth-child(2){width:32px}.s svg:nth-child(3){width:20px}.s svg{height:auto;aspect-ratio:1}
.s b{margin-left:auto;font-size:22px}</style><div class="g">` +
  logos.map(([t, d, f]) => `<div class="c"><div class="big">${f()}</div><h2>${t}</h2><p>${d}</p><div class="s">${f()}${f()}${f()}<b>LimitJar</b></div></div>`).join('') + '</div>';
fs.writeFileSync(path.join(out, 'logo.html'), html);
