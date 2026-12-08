// LQD GUI 主进程。
//
// 界面只做展示与调用，所有系统操作都交给随包的 lqd 脚本，
// 通过 --json 输出 NDJSON，逐行解析后推给渲染进程。
const { app, BrowserWindow, ipcMain, dialog, shell } = require('electron');
const { spawn } = require('node:child_process');
const { stripVTControlCharacters } = require('node:util');
const path = require('node:path');
const fs = require('node:fs');

// lqd 脚本位置：打包后在 resources/lqd.sh，开发时在 gui/build/lqd.sh 或项目根。
function lqdPath() {
  const candidates = [
    path.join(process.resourcesPath || '', 'lqd.sh'),
    path.join(__dirname, 'build', 'lqd.sh'),
    path.join(__dirname, '..', 'dist', 'lqd.sh'),
    path.join(__dirname, '..', 'lqd'),
  ];
  for (const p of candidates) {
    try {
      fs.accessSync(p, fs.constants.R_OK);
      return p;
    } catch { /* 继续找 */ }
  }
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

// curl 和包管理器用回车刷新同一行，普通日志也可能没有结尾换行。
function readOutput(stream, report) {
  let buffer = '';
  let replace = false;
  stream.setEncoding('utf8');
  stream.on('data', (chunk) => {
    const parts = (buffer + chunk).split(/(\r\n|\r|\n)/);
    buffer = parts.pop();
    for (let i = 0; i < parts.length; i += 2) {
      const transient = parts[i + 1] === '\r';
      report(parts[i], replace, transient);
      replace = transient;
    }
  });
  stream.on('end', () => {
    if (buffer) report(buffer, replace, false);
  });
}

function streamLqd(args, sender, opts = {}) {
  const script = lqdPath();
  const finalArgs = [...args, '--json', '--live-progress'];
  const cmd = opts.privileged ? 'pkexec' : 'bash';
  const cmdArgs = opts.privileged ? ['bash', script, ...finalArgs] : [script, ...finalArgs];

  return new Promise((resolve) => {
    const child = spawn(cmd, cmdArgs, {
      env: { ...process.env, TERM: 'dumb' },
      stdio: ['ignore', 'pipe', 'pipe'],
    });
    const events = [];
    const push = (ev) => {
      if (ev.type === 'result') events.push(ev);
      if (sender && !sender.isDestroyed()) sender.send('lqd:event', ev);
    };

    const report = (source) => (raw, replace, transient) => {
      const line = stripVTControlCharacters(raw).trimEnd();
      if (!line) return;
      if (source === 'stdout' && !replace && !transient) {
        try {
          const event = JSON.parse(line);
          if (event?.type) { push(event); return; }
        } catch { /* 外部命令也会输出普通文本 */ }
      }
      push({ type: 'log', level: 'info', message: line, source, replace, transient });
    };
    if (opts.privileged) push({ type: 'step', message: '正在请求管理员授权' });
    readOutput(child.stdout, report('stdout'));
    readOutput(child.stderr, report('stderr'));

    child.on('error', (error) => {
      push({ type: 'log', level: 'error', message: error.message });
    });
    child.on('close', (code, signal) => {
      if (signal) push({ type: 'log', level: 'error', message: `进程被 ${signal} 终止` });
      resolve({ code: code ?? -1, events });
    });
  });
}

ipcMain.handle('lqd:run', (event, args) => streamLqd(args, event.sender));

ipcMain.handle('lqd:runPrivileged', (event, args) =>
  streamLqd(args, event.sender, { privileged: true }));

// 一次性命令：收集完整输出后返回解析结果。
function once(args) {
  return new Promise((resolve) => {
    const script = lqdPath();
    const child = spawn('bash', [script, ...args, '--json'], {
      env: { ...process.env, TERM: 'dumb' },
    });
    let out = '';
    child.stdout.setEncoding('utf8');
    child.stdout.on('data', (c) => { out += c; });
    child.on('close', () => {
      // 取第一条 result 事件的 data
      for (const line of out.split('\n')) {
        const t = line.trim();
        if (!t) continue;
        try {
          const ev = JSON.parse(t);
          if (ev.type === 'result' && ev.data) { resolve(ev.data); return; }
        } catch { /* 跳过非 JSON 行 */ }
      }
      resolve(null);
    });
    child.on('error', () => resolve(null));
  });
}

ipcMain.handle('lqd:detect', () => once(['detect']));
ipcMain.handle('lqd:doctor', () => once(['doctor']));
ipcMain.handle('lqd:checkUpdate', () => once(['check-update']));

ipcMain.handle('lqd:list', () => {
  return new Promise((resolve) => {
    const child = spawn('bash', [lqdPath(), 'list', '--json'], {
      env: { ...process.env, TERM: 'dumb' },
    });
    let out = '';
    child.stdout.setEncoding('utf8');
    child.stdout.on('data', (c) => { out += c; });
    child.on('close', () => {
      try { resolve(JSON.parse(out)); } catch { resolve([]); }
    });
    child.on('error', () => resolve([]));
  });
});

ipcMain.handle('lqd:openExternal', async (_e, url) => {
  if (/^https?:\/\//.test(url)) await shell.openExternal(url);
});

ipcMain.handle('lqd:confirm', async (_e, { title, message, cancelDefault }) => {
  const r = await dialog.showMessageBox(win, {
    type: 'question',
    buttons: ['取消', '继续'],
    defaultId: cancelDefault ? 0 : 1,
    cancelId: 0,
    title,
    message,
  });
  return r.response === 1;
});
