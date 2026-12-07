// LQD GUI 渲染进程。只做界面与调用，不做系统操作。

const state = {
  components: [],
  selected: new Set(),
  system: null,
  mirror: 'aliyun',
  busy: false,
};

const $ = (sel) => document.querySelector(sel);
const $$ = (sel) => [...document.querySelectorAll(sel)];

const KIND_LABEL = {
  agent: 'AI AGENT CLI',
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
  const res = await window.lqd.run(['doctor']);
  const result = (res.events || []).find((e) => e.type === 'result' && e.id === 'doctor');
  if (!result) return;
  const rows = result.data.components || [];
  const map = new Map(rows.map((r) => [r.key, r]));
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
  btn.disabled = n === 0 || state.busy;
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
  if (!keys.length || state.busy) return;

  const ok = await window.lqd.confirm({
    title: '确认安装',
    message: `将安装：${keys.join(', ')}\n\n系统级组件可能需要管理员权限。`,
  });
  if (!ok) return;

  state.busy = true;
  updateInstallButton();
  renderComponents();
  $('#log').textContent = '';

  const off = window.lqd.onEvent((ev) => {
    if (ev.message) appendLog('#log', ev.message, classify(ev));
  });

  // 有系统级组件时走提权路径。
  const needsPriv = keys.some((k) => ['node', 'python', 'git', 'docker', 'build-essential', 'go'].includes(k));
  const runner = needsPriv && state.system && !state.system.isRoot
    ? window.lqd.runPrivileged
    : window.lqd.run;

  const res = await runner(['install', ...keys]);
  off();

  const result = (res.events || []).find((e) => e.type === 'result' && e.id === 'install');
  if (result) {
    const rows = result.data.results || [];
    const failed = rows.filter((r) => r.status === 'failed');
    const okCount = rows.filter((r) => r.status === 'installed').length;
    appendLog('#log', '', '');
    appendLog('#log', `完成：新装 ${okCount} 个，失败 ${failed.length} 个（用时 ${result.data.duration}）`,
      failed.length ? 'line-err' : 'line-ok');
    for (const f of failed) {
      appendLog('#log', `  ✗ ${f.name}：${f.error}`, 'line-err');
      if (f.manual) appendLog('#log', `    手动命令：${f.manual}`, '');
    }
  }
  if (res.stderr) appendLog('#log', res.stderr.trim(), 'line-warn');

  state.busy = false;
  state.selected.clear();
  await refreshInstalled();
  renderComponents();
}

function renderMirrors() {
  const grid = $('#mirrorGrid');
  grid.textContent = '';
  for (const m of MIRRORS) {
    const card = el('div', 'mirror');
    if (m.key === state.mirror) card.classList.add('selected');
    card.dataset.key = m.key;
    card.appendChild(el('div', 'mname', m.name));
    card.appendChild(el('div', 'mhost', m.host));
    const lat = el('div', 'mlat', '');
    card.appendChild(lat);
    card.addEventListener('click', () => {
      state.mirror = m.key;
      $$('.mirror').forEach((c) => c.classList.toggle('selected', c.dataset.key === m.key));
      $('#applyMirrorBtn').disabled = false;
    });
    grid.appendChild(card);
  }
  $('#applyMirrorBtn').disabled = true;
}

async function applyMirror() {
  const m = MIRRORS.find((x) => x.key === state.mirror);
  if (!m) return;
  const ok = await window.lqd.confirm({
    title: '确认换源',
    message: `将把包管理器切换到「${m.name}」。\n\n会先备份现有配置；验证失败会自动回滚。`,
  });
  if (!ok) return;

  $('#mirrorLog').textContent = '';
  const off = window.lqd.onEvent((ev) => {
    if (ev.message) appendLog('#mirrorLog', ev.message, classify(ev));
  });
  const runner = state.system && !state.system.isRoot ? window.lqd.runPrivileged : window.lqd.run;
  const res = await runner(['mirror', state.mirror]);
  off();
  if (res.code === 0) appendLog('#mirrorLog', '换源完成', 'line-ok');
  else appendLog('#mirrorLog', `换源失败（退出码 ${res.code}）`, 'line-err');
}

async function runDoctor() {
  const out = $('#doctorOut');
  out.textContent = '';
  const res = await window.lqd.run(['doctor']);
  const result = (res.events || []).find((e) => e.type === 'result' && e.id === 'doctor');
  if (!result) { out.appendChild(el('p', 'desc', '体检失败')); return; }
  const s = result.data.system;
  const head = el('div', 'doc-row');
  head.appendChild(el('span', '', `系统：${s.osRelease || s.id}`));
  head.appendChild(el('span', 'yes', `${s.family} / ${s.packageManager}`));
  out.appendChild(head);

  const arch = el('div', 'doc-row');
  arch.appendChild(el('span', '', `架构：${s.arch}   内核：${s.kernel}`));
  arch.appendChild(el('span', s.hasSystemd ? 'yes' : 'no', s.hasSystemd ? 'systemd' : '无 systemd'));
  out.appendChild(arch);

  for (const c of result.data.components || []) {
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
    $('#probeBtn').disabled = true;
    $('#probeBtn').textContent = '测速中…';
    const res = await window.lqd.run(['mirror', '--auto', '--dry-run']);
    const plan = (res.events || []).find((e) => e.type === 'result' && e.id === 'mirror-plan');
    if (plan && plan.data.provider) {
      state.mirror = plan.data.provider.key;
      renderMirrors();
      const card = $(`.mirror[data-key="${state.mirror}"]`);
      if (card) card.classList.add('selected');
      const lat = card && card.querySelector('.mlat');
      if (lat) lat.textContent = '最快';
      $('#applyMirrorBtn').disabled = false;
    }
    $('#probeBtn').disabled = false;
    $('#probeBtn').textContent = '自动测速';
  });

  $$('.tab').forEach((tab) => {
    tab.addEventListener('click', () => {
      $$('.tab').forEach((t) => t.classList.toggle('active', t === tab));
      $$('.panel').forEach((p) => p.classList.toggle('active', p.id === `panel-${tab.dataset.tab}`));
    });
  });
}

boot();
