// LQD GUI 主进程。
//
// 界面只做展示与调用，所有系统操作都交给随包的 lqd 二进制，
// 通过 --json 输出 NDJSON，逐行解析后推给渲染进程。
const { app, BrowserWindow, ipcMain, dialog, shell } = require('electron');
const { spawn } = require('node:child_process');
const path = require('node:path');
const fs = require('node:fs');

// 二进制位置：打包后在 resources/lqd，开发时在 gui/build/lqd 或项目根。
function lqdPath() {
  const candidates = [
    path.join(process.resourcesPath || '', 'lqd'),
    path.join(__dirname, 'build', 'lqd'),
    path.join(__dirname, '..', 'lqd'),
    path.join(__dirname, 'lqd'),
  ];
  for (const p of candidates) {
    try {
      fs.accessSync(p, fs.constants.X_OK);
      return p;
    } catch { /* 继续找 */ }
  }
  // 最后退回 PATH
  return 'lqd';
}

let win = null;

function createWindow() {
  win = new BrowserWindow({
    width: 1080,
    height: 760,
    minWidth: 860,
    minHeight: 600,
    backgroundColor: '#0b0b0b',
    titleBarStyle: 'hiddenInset',
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: false,
    },
  });
  win.loadFile(path.join(__dirname, 'renderer', 'index.html'));
}

app.whenReady().then(createWindow);

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit();
});

app.on('activate', () => {
  if (BrowserWindow.getAllWindows().length === 0) createWindow();
});

// 运行 lqd 命令，流式回传事件。
ipcMain.handle('lqd:run', async (event, args) => {
  const bin = lqdPath();
  return new Promise((resolve) => {
    const child = spawn(bin, [...args, '--json'], {
      env: { ...process.env },
    });
    const events = [];
    let buf = '';
    let stderr = '';

    const onData = (chunk) => {
      buf += chunk.toString();
      let idx;
      while ((idx = buf.indexOf('\n')) >= 0) {
        const line = buf.slice(0, idx).trim();
        buf = buf.slice(idx + 1);
        if (!line) continue;
        try {
          const ev = JSON.parse(line);
          events.push(ev);
          if (!event.sender.isDestroyed()) {
            event.sender.send('lqd:event', ev);
          }
        } catch {
          // 非 JSON 行按普通日志处理
          if (!event.sender.isDestroyed()) {
            event.sender.send('lqd:event', { type: 'log', message: line });
          }
        }
      }
    };

    child.stdout.on('data', onData);
    child.stderr.on('data', (c) => { stderr += c.toString(); });

    child.on('close', (code) => {
      resolve({ code, events, stderr });
    });
    child.on('error', (err) => {
      resolve({ code: -1, events, stderr: String(err) });
    });
  });
});

// 需要提权的操作：用系统图形提权对话框。
ipcMain.handle('lqd:runPrivileged', async (event, args) => {
  const bin = lqdPath();
  const cmd = `pkexec "${bin}" ${args.map((a) => `"${a}"`).join(' ')} --json`;
  return new Promise((resolve) => {
    const child = spawn('sh', ['-c', cmd]);
    const events = [];
    let buf = '';
    let stderr = '';
    child.stdout.on('data', (chunk) => {
      buf += chunk.toString();
      let idx;
      while ((idx = buf.indexOf('\n')) >= 0) {
        const line = buf.slice(0, idx).trim();
        buf = buf.slice(idx + 1);
        if (!line) continue;
        try {
          const ev = JSON.parse(line);
          events.push(ev);
          if (!event.sender.isDestroyed()) event.sender.send('lqd:event', ev);
        } catch {
          if (!event.sender.isDestroyed()) event.sender.send('lqd:event', { type: 'log', message: line });
        }
      }
    });
    child.stderr.on('data', (c) => { stderr += c.toString(); });
    child.on('close', (code) => resolve({ code, events, stderr }));
    child.on('error', (err) => resolve({ code: -1, events, stderr: String(err) }));
  });
});

ipcMain.handle('lqd:detect', async () => {
  return new Promise((resolve) => {
    const child = spawn(lqdPath(), ['detect', '--json']);
    let out = '';
    let err = '';
    child.stdout.on('data', (c) => { out += c.toString(); });
    child.stderr.on('data', (c) => { err += c.toString(); });
    child.on('close', () => {
      try {
        resolve(JSON.parse(out));
      } catch {
        console.error('detect 失败', err || out);
        resolve(null);
      }
    });
    child.on('error', (e) => {
      console.error('无法启动 lqd：', e.message);
      resolve(null);
    });
  });
});

ipcMain.handle('lqd:list', async () => {
  return new Promise((resolve) => {
    const child = spawn(lqdPath(), ['list', '--json']);
    let out = '';
    child.stdout.on('data', (c) => { out += c.toString(); });
    child.on('close', () => {
      try { resolve(JSON.parse(out)); } catch { resolve([]); }
    });
    child.on('error', () => resolve([]));
  });
});

ipcMain.handle('lqd:openExternal', async (_e, url) => {
  if (/^https?:\/\//.test(url)) await shell.openExternal(url);
});

ipcMain.handle('lqd:confirm', async (_e, { title, message }) => {
  const r = await dialog.showMessageBox(win, {
    type: 'question',
    buttons: ['取消', '继续'],
    defaultId: 1,
    cancelId: 0,
    title,
    message,
  });
  return r.response === 1;
});
