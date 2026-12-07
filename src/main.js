'use strict';

const { app, BrowserWindow, Menu, Tray, ipcMain, nativeImage, screen } = require('electron');
const fs = require('fs');
const path = require('path');
const { Worker } = require('worker_threads');
const { fetchLimits } = require('./limits');
const format = require('./format');
const icon = require('./icon');

const SCAN_EVERY = 30_000;
const LIMITS_EVERY = 180_000;
const WIDTH = 340;
const isMac = process.platform === 'darwin';

let tray;
let win;
let worker;
let scanning = false;
let limitsBusy = false;
let nextLimitsAt = 0;
let hiddenAt = 0;
let settings = { show: 'both' }; // both | percent | tokens

const data = { usage: null, progress: null, limits: null, limitsError: null, usageError: null, updatedAt: null };

const settingsFile = () => path.join(app.getPath('userData'), 'settings.json');

function loadSettings() {
  try {
    Object.assign(settings, JSON.parse(fs.readFileSync(settingsFile(), 'utf8')));
  } catch {
    // ilk açılış
  }
}

// Son bilinen limit saklanır: oturum anahtarının süresi dolunca da görünsün.
const limitsFile = () => path.join(app.getPath('userData'), 'limits.json');

function loadLimits() {
  try {
    data.limits = JSON.parse(fs.readFileSync(limitsFile(), 'utf8'));
  } catch {
    // henüz kayıt yok
  }
}

function saveLimits() {
  fs.mkdirSync(app.getPath('userData'), { recursive: true });
  fs.writeFileSync(limitsFile(), JSON.stringify(data.limits));
}

function saveSettings() {
  fs.mkdirSync(app.getPath('userData'), { recursive: true });
  fs.writeFileSync(settingsFile(), JSON.stringify(settings));
}

function startWorker() {
  worker = new Worker(path.join(__dirname, 'worker.js'), {
    workerData: { cacheFile: path.join(app.getPath('userData'), 'usage-cache.json') },
  });
  worker.on('message', (msg) => {
    if (msg.type === 'progress') {
      data.progress = msg.ratio;
    } else {
      scanning = false;
      data.progress = null;
      if (msg.type === 'summary') {
        data.usage = msg.summary;
        data.usageError = null;
        data.updatedAt = Date.now();
      } else {
        data.usageError = msg.message;
      }
    }
    render();
  });
  worker.on('error', (err) => {
    data.usageError = String(err.message);
    render();
  });
  worker.on('exit', () => {
    worker = null;
    scanning = false;
  });
}

function scan() {
  if (scanning) return;
  if (!worker) startWorker();
  scanning = true;
  worker.postMessage('scan');
}

async function refreshLimits() {
  if (limitsBusy || Date.now() < nextLimitsAt) return;
  limitsBusy = true;
  try {
    data.limits = { ...(await fetchLimits()), at: Date.now() };
    data.limitsError = null;
    saveLimits();
    nextLimitsAt = Date.now() + LIMITS_EVERY - 1000;
  } catch (err) {
    data.limitsError = err.message;
    nextLimitsAt = Date.now() + Math.max(err.retryAfter * 1000 || 0, 60_000);
  } finally {
    limitsBusy = false;
    render();
  }
}

function refresh() {
  scan();
  refreshLimits();
}

function trayImage(percent) {
  const image = nativeImage.createFromBitmap(isMac ? icon.ring(percent) : icon.badge(percent), {
    width: icon.SIZE,
    height: icon.SIZE,
    scaleFactor: 2,
  });
  if (isMac) image.setTemplateImage(true);
  return image;
}

function render() {
  // 5 saatlik pencere yoksa haftalık limit gösterilir.
  // Eski bilgide, sıfırlanma zamanı geçmiş pencerenin yüzdesi artık geçersizdir.
  const stale = Boolean(data.limitsError);
  const windows = (data.limits ? data.limits.windows : []).filter(
    (w) => !(stale && w.resetsAt && Date.parse(w.resetsAt) < Date.now()),
  );
  const main = windows.find((w) => w.key === 'five_hour') || windows.find((w) => w.key === 'seven_day');
  const percent = main ? Math.round(main.percent) : null;
  const today = data.usage && data.usage.today;

  tray.setImage(trayImage(percent));

  const parts = [];
  if (settings.show !== 'tokens' && percent !== null) parts.push(`${stale ? '~' : ''}%${percent}`);
  if (settings.show !== 'percent' || percent === null) {
    parts.push(today ? format.tokens(today.total) : '…');
  }
  if (isMac) tray.setTitle(` ${parts.join(' · ')}`, { fontType: 'monospacedDigit' });

  const tip = ['Claude Token Meter'];
  if (main) tip.push(`${main.label}: ${stale ? '~' : ''}%${percent}`);
  if (today) tip.push(`Bugün: ${format.tokens(today.total)} token · ${format.money(today.cost)}`);
  tray.setToolTip(tip.join('\n'));

  sendData();
}

function sendData() {
  if (win && !win.isDestroyed()) win.webContents.send('data', { ...data, show: settings.show, isMac });
}

function createWindow() {
  win = new BrowserWindow({
    width: WIDTH,
    height: 480,
    show: false,
    frame: false,
    resizable: false,
    movable: false,
    fullscreenable: false,
    skipTaskbar: true,
    alwaysOnTop: true,
    webPreferences: { preload: path.join(__dirname, 'preload.js'), sandbox: true, contextIsolation: true },
  });
  win.loadFile(path.join(__dirname, 'popup.html'));
  win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  win.webContents.on('will-navigate', (e) => e.preventDefault());
  win.on('blur', () => {
    hiddenAt = Date.now();
    win.hide();
  });
}

/** Pencereyi simgenin yanına koyar: Mac'te altına, Windows'ta genelde üstüne. */
function placeWindow() {
  const t = tray.getBounds();
  const [, height] = win.getSize();
  const point = t.width ? { x: t.x, y: t.y } : screen.getCursorScreenPoint();
  const area = screen.getDisplayNearestPoint(point).workArea;
  const x = Math.round(point.x + t.width / 2 - WIDTH / 2);
  const y = point.y < area.y + area.height / 2 ? area.y + 4 : area.y + area.height - height - 4;
  win.setPosition(Math.max(area.x + 4, Math.min(x, area.x + area.width - WIDTH - 4)), y);
}

function toggleWindow() {
  // Simgeye ikinci tıklamada önce blur gelir; pencereyi hemen geri açma.
  if (win.isVisible() || Date.now() - hiddenAt < 250) return win.hide();
  placeWindow();
  win.show();
  win.focus();
  sendData();
  refresh();
}

const SHOW_OPTIONS = ['percent', 'tokens', 'both'];

function setShow(value) {
  if (!SHOW_OPTIONS.includes(value)) return;
  settings.show = value;
  saveSettings();
  render();
}

function contextMenu() {
  const option = (value, label) => ({
    label,
    type: 'radio',
    checked: settings.show === value,
    click: () => setShow(value),
  });
  return Menu.buildFromTemplate([
    { label: 'Aç', click: () => toggleWindow() },
    { label: 'Şimdi yenile', click: () => refresh() },
    { type: 'separator' },
    ...(isMac
      ? [
          {
            label: 'Üst barda göster',
            submenu: [option('both', 'Limit ve token'), option('percent', 'Yalnız limit'), option('tokens', 'Yalnız token')],
          },
        ]
      : []),
    {
      label: 'Bilgisayar açılınca başlat',
      type: 'checkbox',
      enabled: app.isPackaged,
      checked: app.getLoginItemSettings().openAtLogin,
      click: (item) => app.setLoginItemSettings({ openAtLogin: item.checked }),
    },
    { type: 'separator' },
    { label: 'Çıkış', click: () => app.quit() },
  ]);
}

if (!app.requestSingleInstanceLock()) {
  app.quit();
} else {
  app.whenReady().then(() => {
    if (isMac) app.dock.hide();
    loadSettings();
    loadLimits();
    tray = new Tray(trayImage(null));
    createWindow();
    tray.on('click', toggleWindow);
    tray.on('right-click', () => tray.popUpContextMenu(contextMenu()));

    ipcMain.on('ready', () => render());
    ipcMain.on('refresh', () => refresh());
    ipcMain.on('show', (_e, value) => setShow(value));
    ipcMain.on('quit', () => app.quit());
    ipcMain.on('height', (_e, h) => {
      if (!Number.isFinite(h)) return;
      win.setSize(WIDTH, Math.round(Math.min(Math.max(h, 200), 820)));
      if (win.isVisible()) placeWindow();
    });

    render();
    refresh();
    setInterval(refresh, SCAN_EVERY);
  });
  app.on('second-instance', () => toggleWindow());
  app.on('window-all-closed', () => {});
}
