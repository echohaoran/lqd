// LQD GUI 渲染进程。只做界面与调用，不做系统操作。

const state = {
  components: [],
  selected: new Set(),
  system: null,
  mirror: 'aliyun',
  busy: false,
  mirrorBusy: false,
  mirrorResults: new Map(),
  bestMirror: '',
};

const $ = (sel) => document.querySelector(sel);
const $$ = (sel) => [...document.querySelectorAll(sel)];

const KIND_LABEL = {
  agent: 'AI AGENT',
  ide: '编程 IDE',
  store: '应用商店',
  dev: '开发环境',
  tool: '基础工具',
};

const MIRRORS = [
  { key: 'aliyun', name: '阿里云', host: 'mirrors.aliyun.com' },
  { key: 'tuna', name: '清华 TUNA', host: 'mirrors.tuna.tsinghua.edu.cn' },
  { key: 'ustc', name: '中科大 USTC', host: 'mirrors.ustc.edu.cn' },
  { key: 'huawei', name: '华为云', host: 'mirrors.huaweicloud.com' },
  { key: 'tencent', name: '腾讯云', host: 'mirrors.cloud.tencent.com' },
  { key: 'nju', name: '南京大学', host: 'mirrors.nju.edu.cn' },
  { key: 'official', name: '官方源', host: '发行版默认地址' },
];

function el(tag, cls, text) {
  const n = document.createElement(tag);
  if (cls) n.className = cls;
  if (text != null) n.textContent = text;
  return n;
}

async function boot() {
  state.system = await window.lqd.detect();
  renderSystem();
  state.components = await window.lqd.list();
  await refreshInstalled();
  renderComponents();
  renderMirrors();
  bind();
  runDoctor();
}

function renderSystem() {
  const s = state.system;
  const box = $('#sysinfo');
  if (!s) { box.textContent = '无法检测系统'; return; }
  const name = s.osRelease || s.id || '未知发行版';
  box.textContent = `${name} · ${s.arch} · ${s.packageManager}`;
  if (s.warnings && s.warnings.length) {
    box.title = s.warnings.join('\n');
    box.textContent += ' ⚠';
  }
}

// 用 doctor 拿到已装状态与版本。
async function refreshInstalled() {
  const data = await window.lqd.doctor();
  if (!data || !data.components) return;
  const map = new Map(data.components.map((r) => [r.key, r]));
  state.components = state.components.map((c) => ({
    ...c,
    installed: map.get(c.key)?.installed ?? false,
    version: map.get(c.key)?.version ?? '',
  }));
}

function renderComponents() {
  const wrap = $('#components');
  wrap.textContent = '';
  let lastKind = null;
  for (const c of state.components) {
    if (c.kind !== lastKind) {
      lastKind = c.kind;
      wrap.appendChild(el('div', 'group-label', KIND_LABEL[c.kind] || c.kind));
    }
    const row = el('label', 'comp');
    if (c.installed) row.classList.add('installed');
    if (state.selected.has(c.key)) row.classList.add('selected');

    const cb = el('input');
    cb.type = 'checkbox';
    cb.checked = state.selected.has(c.key);
    cb.disabled = c.installed || state.busy;
    cb.addEventListener('change', () => {
      if (cb.checked) state.selected.add(c.key);
      else state.selected.delete(c.key);
      row.classList.toggle('selected', cb.checked);
      updateInstallButton();
    });

    const meta = el('div', 'meta');
    const nameRow = el('div', 'name', c.name);
    if (c.installed && c.version) {
      const v = el('span', 'ver', `  ${c.version}`);
      nameRow.appendChild(v);
    }
    meta.appendChild(nameRow);
    meta.appendChild(el('div', 'desc', c.description));

    row.appendChild(cb);
    row.appendChild(meta);
    wrap.appendChild(row);
  }
  updateInstallButton();
}

function updateInstallButton() {
  const n = state.selected.size;
  const btn = $('#installBtn');
  btn.disabled = n === 0 || state.busy || state.mirrorBusy;
  btn.textContent = state.busy ? '安装中…' : n ? `开始安装（${n}）` : '开始安装';
  $('#hint').textContent = state.busy
    ? '正在执行，请勿关闭窗口'
    : n ? '将自动处理依赖' : '选择要安装的组件';
}

function appendLog(container, text, cls) {
  const box = $(container);
  const ph = box.querySelector('.placeholder');
  if (ph) ph.remove();
  const line = el('div', cls || '', text);
  box.appendChild(line);
  box.scrollTop = box.scrollHeight;
}

function classify(ev) {
  if (ev.type === 'step') {
    if (ev.status === 'failed') return 'line-err';
    if (ev.status === 'done') return 'line-ok';
    if (ev.status === 'skipped') return 'line-warn';
    return 'line-step';
  }
  if (ev.level === 'error') return 'line-err';
  if (ev.level === 'warn') return 'line-warn';
  if (ev.level === 'success') return 'line-ok';
  return '';
}

async function doInstall() {
  const keys = [...state.selected];
  if (!keys.length || state.busy || state.mirrorBusy) return;

  const names = state.components.filter((c) => state.selected.has(c.key)).map((c) => c.name);
  const ok = await window.lqd.confirm({
    title: '确认安装',
    message: `将安装：${names.join('、')}\n\n系统级组件可能需要管理员权限。`,
  });
  if (!ok) return;

  state.busy = true;
  updateInstallButton();
  renderComponents();
  $('#log').textContent = '';

  const off = window.lqd.onEvent((ev) => {
    if (ev.message) appendLog('#log', ev.message, classify(ev));
  });

  const nodeUsesPackageManager = state.system?.packageManager === 'apk' || state.system?.libc === 'musl';
  const systemKeys = ['python', 'git', 'docker', 'build-essential', 'spark-store', 'qoder-cn'];
  if (nodeUsesPackageManager) systemKeys.push('node');
  const toInstall = new Set(keys);
  if (nodeUsesPackageManager && state.components.some((c) => c.needsNode && toInstall.has(c.key))) {
    if (!state.components.find((c) => c.key === 'node')?.installed) toInstall.add('node');
  }
  const privileged = state.system?.isRoot === false ? window.lqd.runPrivileged : window.lqd.run;
  const system = [...toInstall].filter((key) => systemKeys.includes(key));
  const user = [...toInstall].filter((key) => !systemKeys.includes(key));
  let failed = false;
  try {
    for (const [group, run] of [[system, privileged], [user, window.lqd.run]]) {
      if (!group.length) continue;
      const { code, stderr } = await run(['install', ...group]);
      if (stderr) appendLog('#log', stderr.trim(), 'line-warn');
      if (code !== 0) failed = true;
    }
  } catch (error) {
    failed = true;
    appendLog('#log', error.message, 'line-err');
  } finally {
    off();
  }
  appendLog('#log', failed ? '安装结束，有组件未成功' : '全部安装完成', failed ? 'line-err' : 'line-ok');

  state.busy = false;
  state.selected.clear();
  await refreshInstalled();
  renderComponents();
}

function renderMirrors() {
  const grid = $('#mirrorGrid');
  grid.textContent = '';
  for (const m of MIRRORS) {
    const card = el('button', 'mirror');
    card.type = 'button';
    card.disabled = state.mirrorBusy;
    if (m.key === state.mirror) card.classList.add('selected');
    card.dataset.key = m.key;
    card.appendChild(el('div', 'mname', m.name));
    card.appendChild(el('div', 'mhost', m.host));
    const ms = state.mirrorResults.get(m.key);
    const label = ms === null ? '不可用' : ms === undefined ? '' : `${ms}ms`;
    const lat = el('div', 'mlat', m.key === state.bestMirror ? `${label} · 最快` : label);
    card.appendChild(lat);
    card.addEventListener('click', () => {
      state.mirror = m.key;
      $$('.mirror').forEach((c) => c.classList.toggle('selected', c.dataset.key === m.key));
      $('#applyMirrorBtn').disabled = state.mirrorResults.get(m.key) === null;
    });
    grid.appendChild(card);
  }
  $('#applyMirrorBtn').disabled = state.mirrorBusy || state.mirrorResults.get(state.mirror) === null;
  $('#probeBtn').disabled = state.mirrorBusy;
  updateInstallButton();
}

async function applyMirror() {
  const m = MIRRORS.find((x) => x.key === state.mirror);
  if (!m || state.mirrorBusy || state.busy) return;
  const ok = await window.lqd.confirm({
    title: '确认换源',
    message: `将把包管理器切换到「${m.name}」。\n\n会先备份现有配置；验证失败会自动回滚。`,
  });
  if (!ok) return;

  state.mirrorBusy = true;
  renderMirrors();
  $('#mirrorLog').textContent = '';
  const off = window.lqd.onEvent((ev) => {
    if (ev.message) appendLog('#mirrorLog', ev.message, classify(ev));
  });
  const runner = state.system && !state.system.isRoot ? window.lqd.runPrivileged : window.lqd.run;
  try {
    const res = await runner(['mirror', m.key]);
    if (res.stderr) appendLog('#mirrorLog', res.stderr.trim(), 'line-warn');
    if (res.code !== 0) appendLog('#mirrorLog', `换源失败（退出码 ${res.code}）`, 'line-err');
  } catch (error) {
    appendLog('#mirrorLog', error.message, 'line-err');
  } finally {
    off();
    state.mirrorBusy = false;
    renderMirrors();
  }
}

async function runDoctor() {
  const out = $('#doctorOut');
  out.textContent = '';
  const data = await window.lqd.doctor();
  if (!data) { out.appendChild(el('p', 'desc', '体检失败')); return; }
  const s = data.system || {};
  const head = el('div', 'doc-row');
  head.appendChild(el('span', '', `系统：${s.osRelease || s.id || '未知'}`));
  head.appendChild(el('span', 'yes', `${s.family || '?'} / ${s.packageManager || '无包管理器'}`));
  out.appendChild(head);

  const arch = el('div', 'doc-row');
  arch.appendChild(el('span', '', `架构：${s.arch}   libc：${s.libc || '未知'}`));
  arch.appendChild(el('span', s.hasSystemd ? 'yes' : 'no', s.hasSystemd ? 'systemd' : '无 systemd'));
  out.appendChild(arch);

  for (const c of data.components || []) {
    const row = el('div', 'doc-row');
    row.appendChild(el('span', '', c.name));
    row.appendChild(el('span', c.installed ? 'yes' : 'no',
      c.installed ? (c.version || '已安装') : '未安装'));
    out.appendChild(row);
  }
}

function bind() {
  $('#installBtn').addEventListener('click', doInstall);
  $('#applyMirrorBtn').addEventListener('click', applyMirror);
  $('#doctorBtn').addEventListener('click', runDoctor);

  $('#selectAll').addEventListener('click', () => {
    for (const c of state.components) if (!c.installed) state.selected.add(c.key);
    renderComponents();
  });
  $('#clearAll').addEventListener('click', () => {
    state.selected.clear();
    renderComponents();
  });

  $('#probeBtn').addEventListener('click', async () => {
    if (state.mirrorBusy || state.busy) return;
    state.mirrorBusy = true;
    renderMirrors();
    $('#probeBtn').textContent = '测速中…';
    $('#mirrorLog').textContent = '';
    const off = window.lqd.onEvent((ev) => {
      if (ev.message) appendLog('#mirrorLog', ev.message, classify(ev));
    });
    try {
      const { events, stderr } = await window.lqd.run(['mirror', '--test']);
      const probe = events.find((ev) => ev.type === 'result' && ev.id === 'mirror-probe')?.data;
      if (probe) {
        state.mirrorResults = new Map(probe.mirrors.map((m) => [m.key, m.latencyMs]));
        state.bestMirror = probe.best;
        if (probe.best) state.mirror = probe.best;
      }
      if (stderr) appendLog('#mirrorLog', stderr.trim(), 'line-warn');
    } catch (error) {
      appendLog('#mirrorLog', error.message, 'line-err');
    } finally {
      off();
      state.mirrorBusy = false;
      $('#probeBtn').textContent = '测试延迟';
      renderMirrors();
    }
  });

  $$('.tab').forEach((tab) => {
    tab.addEventListener('click', () => {
      $$('.tab').forEach((t) => t.classList.toggle('active', t === tab));
      $$('.panel').forEach((p) => p.classList.toggle('active', p.id === `panel-${tab.dataset.tab}`));
    });
  });
}

boot();
