'use strict';

// Tepsi simgesi çizimi (resim dosyası gerektirmez). Piksel düzeni: BGRA.
const DIGITS = {
  0: '111101101101111',
  1: '010110010010111',
  2: '111001111100111',
  3: '111001111001111',
  4: '101101111001001',
  5: '111100111001111',
  6: '111100111101111',
  7: '111001001001001',
  8: '111101111101111',
  9: '111101111001111',
  '-': '000000111000000',
};

const SIZE = 32;

function canvas() {
  const buf = Buffer.alloc(SIZE * SIZE * 4);
  const set = (x, y, [r, g, b], a = 255) => {
    if (x < 0 || y < 0 || x >= SIZE || y >= SIZE) return;
    buf.set([b, g, r, a], (y * SIZE + x) * 4);
  };
  return { buf, set };
}

/** Mac üst barı: logodaki kapaklı halka (şablon görüntü, rengi sistem verir). */
function ring(percent) {
  const { buf, set } = canvas();
  const cx = SIZE / 2 - 0.5;
  const cy = 18.5;
  for (let y = 0; y < SIZE; y++) {
    for (let x = 0; x < SIZE; x++) {
      if (y >= 1 && y <= 3 && x >= 9 && x <= 22) set(x, y, [0, 0, 0]);
      const d = Math.hypot(x - cx, y - cy);
      if (d < 8 || d > 13) continue;
      const turn = (Math.atan2(x - cx, cy - y) / (2 * Math.PI) + 1) % 1;
      const filled = percent !== null && turn <= percent / 100;
      set(x, y, [0, 0, 0], filled ? 255 : 70);
    }
  }
  return buf;
}

/** Windows tepsisi: renkli zemin üzerinde yüzde rakamı. */
function badge(percent) {
  const { buf, set } = canvas();
  const color =
    percent === null ? [100, 100, 100] : percent >= 90 ? [190, 40, 40] : percent >= 70 ? [180, 110, 0] : [40, 110, 80];
  for (let y = 0; y < SIZE; y++) for (let x = 0; x < SIZE; x++) set(x, y, color);
  const text = percent === null ? '--' : String(Math.round(percent));
  const scale = text.length > 2 ? 2 : 4;
  const width = text.length * 4 * scale - scale;
  const left = Math.floor((SIZE - width) / 2);
  const top = Math.floor((SIZE - 5 * scale) / 2);
  [...text].forEach((ch, i) => {
    [...DIGITS[ch]].forEach((bit, p) => {
      if (bit !== '1') return;
      for (let dy = 0; dy < scale; dy++) {
        for (let dx = 0; dx < scale; dx++) {
          set(left + i * 4 * scale + (p % 3) * scale + dx, top + Math.floor(p / 3) * scale + dy, [255, 255, 255]);
        }
      }
    });
  });
  return buf;
}

module.exports = { SIZE, ring, badge };
