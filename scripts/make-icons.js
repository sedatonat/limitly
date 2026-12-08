'use strict';

// Logodan ("Gösterge Halkası") tüm uygulama simgelerini üretir. Mac'te:
//   npx electron scripts/make-icons.js
const { app, BrowserWindow, nativeImage } = require('electron');
const { execFileSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..');
// Karar: beyaz zemin üzerine siyah işaret.
const PAPER = '#FFFFFF';
const INK = '#000000';

const mark = `
  <circle cx="512" cy="566" r="256" fill="none" stroke="${INK}" stroke-opacity=".14" stroke-width="104"/>
  <circle cx="512" cy="566" r="256" fill="none" stroke="${INK}" stroke-width="104" stroke-linecap="round"
          pathLength="100" stroke-dasharray="64 100" transform="rotate(-90 512 566)"/>
  <rect x="320" y="150" width="384" height="84" rx="30" fill="${INK}"/>`;

const svg = (inner) => `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">${inner}</svg>`;
// iPhone/iPad: tam kare (köşeyi sistem yuvarlar). Mac/Windows: kenar boşluklu yuvarlak kare.
const square = svg(`<rect width="1024" height="1024" fill="${PAPER}"/>${mark}`);
const rounded = svg(`<rect x="100" y="100" width="824" height="824" rx="185" fill="${PAPER}" stroke="${INK}" stroke-opacity=".12" stroke-width="4"/>
  <g transform="translate(100 100) scale(.8046875)">${mark}</g>`);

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

  const mac = await draw(rounded);
  write(path.join(root, 'docs/logo.svg'), rounded);
  write(path.join(root, 'build/icon.png'), mac.toPNG());

  const set = path.join(root, 'widget/App/Assets.xcassets/AppIcon.appiconset');
  const images = [{ idiom: 'universal', platform: 'ios', size: '1024x1024', filename: 'ios.png' }];

  // App Store saydamlık kanalı istemez: JPEG üzerinden geçirilince kanal kalkar.
  const ios = path.join(set, 'ios.png');
  const temp = path.join(app.getPath('temp'), 'limitjar-ios.jpg');
  write(temp, (await draw(square)).toJPEG(100));
  fs.mkdirSync(set, { recursive: true });
  execFileSync('sips', ['-s', 'format', 'png', temp, '--out', ios], { stdio: 'ignore' });
  fs.unlinkSync(temp);

  for (const size of [16, 32, 128, 256, 512]) {
    for (const scale of [1, 2]) {
      const filename = `mac-${size}@${scale}x.png`;
      const pixels = size * scale;
      write(path.join(set, filename), mac.resize({ width: pixels, height: pixels, quality: 'best' }).toPNG());
      images.push({ idiom: 'mac', size: `${size}x${size}`, scale: `${scale}x`, filename });
    }
  }

  const info = { author: 'xcode', version: 1 };
  write(path.join(set, 'Contents.json'), JSON.stringify({ images, info }, null, 2));
  write(path.join(set, '../Contents.json'), JSON.stringify({ info }, null, 2));
  app.quit();
});
