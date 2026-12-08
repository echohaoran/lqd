const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('lqd', {
  run: (args) => ipcRenderer.invoke('lqd:run', args),
  runPrivileged: (args) => ipcRenderer.invoke('lqd:runPrivileged', args),
  detect: () => ipcRenderer.invoke('lqd:detect'),
  checkUpdate: () => ipcRenderer.invoke('lqd:checkUpdate'),
  doctor: () => ipcRenderer.invoke('lqd:doctor'),
  list: () => ipcRenderer.invoke('lqd:list'),
  openExternal: (url) => ipcRenderer.invoke('lqd:openExternal', url),
  confirm: (opts) => ipcRenderer.invoke('lqd:confirm', opts),
  onEvent: (cb) => {
    const handler = (_e, ev) => cb(ev);
    ipcRenderer.on('lqd:event', handler);
    return () => ipcRenderer.removeListener('lqd:event', handler);
  },
});
