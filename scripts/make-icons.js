'use strict';

// Logodan ("Halka + L") tüm uygulama simgelerini üretir. Mac'te:
//   npx electron scripts/make-icons.js
const { app, BrowserWindow, nativeImage } = require('electron');
const { execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..');
// Karar: beyaz zemin üzerine siyah işaret; işaret simgenin %88'ini kaplar.
const PAPER = '#FFFFFF';
const INK = '#000000';
const FILL = 0.88;

// Açı 0 = tepe, saat yönünde: 270 derecelik yay ve içinde L.
const pt = (r, a) => [512 + r * Math.sin(a * Math.PI / 180), 512 - r * Math.cos(a * Math.PI / 180)];
const [x0, y0] = pt(330, 0), [x1, y1] = pt(330, 270);
const RING = 96, L = 84;
const scale = (FILL * 1024) / (660 + RING);
const mark = `<g transform="translate(512 512) scale(${scale}) translate(-512 -512)" fill="none" stroke="${INK}" stroke-linecap="round" stroke-linejoin="round">
  <path d="M${x0} ${y0} A330 330 0 1 1 ${x1} ${y1}" stroke-width="${RING}"/>
  <path d="M452 380 V640 H600" stroke-width="${L}"/></g>`;

const svg = (inner) => `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">${inner}</svg>`;
// Tam kare: köşeleri sistem yuvarlar (iPhone, iPad ve macOS 26).
const square = svg(`<rect width="1024" height="1024" fill="${PAPER}"/>${mark}`);

app.whenReady().then(async () => {
  const window = new BrowserWindow({ show: false });
  await window.loadURL('data:text/html,<meta charset="utf-8">');

  const draw = async (source) => {
    const url = `data:image/svg+xml;base64,${Buffer.from(source).toString('base64')}`;
    const png = await window.webContents.executeJavaScript(`new Promise((done, fail) => {
      const image = new Image();
      image.onload = () => {
        const canvas = Object.assign(document.createElement('canvas'), { width: 1024, height: 1024 });
        canvas.getContext('2d').drawImage(image, 0, 0);
        done(canvas.toDataURL('image/png'));
      };
      image.onerror = fail;
      image.src = ${JSON.stringify(url)};
    })`);
    return nativeImage.createFromDataURL(png);
  };

  const write = (file, data) => {
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, data);
  };

  write(path.join(root, 'docs/logo.svg'), square);

  // Mac (macOS 26 ve sonrası): Icon Composer simgesi. Tam kare PNG verilince macOS
  // işareti gri bir çerçevenin içine küçültüyor; burada zemin ve işaret ayrı verilir.
  const composer = path.join(root, 'apple/Mac/AppIcon.icon');
  write(path.join(composer, 'Assets/mark.svg'), svg(mark));
  write(path.join(composer, 'icon.json'), JSON.stringify({
    fill: { solid: 'srgb:1.00000,1.00000,1.00000,1.00000' },
    groups: [{
      layers: [{ 'image-name': 'mark.svg', name: 'mark', glass: false }],
      shadow: { kind: 'none', opacity: 0.5 },
      specular: false,
      translucency: { enabled: false, value: 0.5 },
    }],
    'supported-platforms': { squares: ['macOS'] },
  }, null, 2));

  const set = path.join(root, 'apple/App/Assets.xcassets/AppIcon.appiconset');
  fs.mkdirSync(set, { recursive: true });
  const images = [{ idiom: 'universal', platform: 'ios', size: '1024x1024', filename: 'ios.png' }];

  // App Store saydamlık kanalı istemez: JPEG üzerinden geçirilince kanal kalkar.
  const icon = await draw(square);
  const opaque = (image, file) => {
    const temp = path.join(app.getPath('temp'), 'limitly-icon.jpg');
    write(temp, image.toJPEG(100));
    execFileSync('sips', ['-s', 'format', 'png', temp, '--out', file], { stdio: 'ignore' });
    fs.unlinkSync(temp);
  };
  opaque(icon, path.join(set, 'ios.png'));

  for (const size of [16, 32, 128, 256, 512]) {
    for (const scale of [1, 2]) {
      const filename = `mac-${size}@${scale}x.png`;
      const pixels = size * scale;
      opaque(icon.resize({ width: pixels, height: pixels, quality: 'best' }), path.join(set, filename));
      images.push({ idiom: 'mac', size: `${size}x${size}`, scale: `${scale}x`, filename });
    }
  }

  const info = { author: 'xcode', version: 1 };
  write(path.join(set, 'Contents.json'), JSON.stringify({ images, info }, null, 2));
  write(path.join(set, '../Contents.json'), JSON.stringify({ info }, null, 2));
  app.quit();
});
