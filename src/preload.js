'use strict';

const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('meter', {
  onData: (fn) => ipcRenderer.on('data', (_e, data) => fn(data)),
  ready: () => ipcRenderer.send('ready'),
  refresh: () => ipcRenderer.send('refresh'),
  quit: () => ipcRenderer.send('quit'),
  show: (value) => ipcRenderer.send('show', value),
  theme: (value) => ipcRenderer.send('theme', value),
  height: (h) => ipcRenderer.send('height', h),
});
