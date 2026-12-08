// LQD GUI 渲染进程。只做界面与调用，不做系统操作。

const state = {
  components: [],
  selected: new Set(),
  componentAction: 'install',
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
  office: '办公助手',
  store: '应用商店',
  browser: '浏览器',
  input: '输入法',
  shell: 'Shell 工具',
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

// 用 doctor 拿到安装状态、版本和可用的卸载方式。
async function refreshInstalled() {
  const data = await window.lqd.doctor();
  if (!data || !data.components) return;
  const map = new Map(data.components.map((r) => [r.key, r]));
  state.components = state.components.map((c) => ({
    ...c,
    installed: map.get(c.key)?.installed ?? false,
    version: map.get(c.key)?.version ?? '',
    removal: map.get(c.key)?.removal ?? '',
  }));
}

function canSelect(component) {
  return state.componentAction === 'uninstall' ? Boolean(component.removal) : !component.installed;
}

function renderComponents() {
  const wrap = $('#components');
  wrap.textContent = '';
  let lastKind = null;
  for (const c of state.components) {
    if (state.componentAction === 'uninstall' && !c.removal) continue;
    if (c.kind !== lastKind) {
      lastKind = c.kind;
      wrap.appendChild(el('div', 'group-label', KIND_LABEL[c.kind] || c.kind));
    }
    const row = el('label', 'comp');
    if (c.installed && !canSelect(c)) row.classList.add('installed');
    if (state.selected.has(c.key)) row.classList.add('selected');

    const cb = el('input');
    cb.type = 'checkbox';
    cb.checked = state.selected.has(c.key);
    cb.disabled = !canSelect(c) || state.busy;
    cb.addEventListener('change', () => {
      if (cb.checked) state.selected.add(c.key);
      else state.selected.delete(c.key);
      row.classList.toggle('selected', cb.checked);
      updateComponentControls();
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
  if (state.componentAction === 'uninstall' && !wrap.childElementCount) {
    wrap.appendChild(el('p', 'desc', '当前没有可卸载的组件'));
  }
  updateComponentControls();
}

function updateComponentControls() {
  const n = state.selected.size;
  const removing = state.componentAction === 'uninstall';
  const action = removing ? '卸载' : '安装';
  const btn = $('#installBtn');
  btn.disabled = n === 0 || state.busy || state.mirrorBusy;
  btn.textContent = state.busy ? `${action}中…` : n ? `开始${action}（${n}）` : `开始${action}`;
  $('#componentMode').textContent = removing ? '切换到安装' : '切换到卸载';
  for (const id of ['componentMode', 'selectAll', 'clearAll']) {
    $(`#${id}`).disabled = state.busy;
  }
  $('#hint').textContent = state.busy
    ? '正在执行，请勿关闭窗口'
    : removing ? '保留用户配置和共享依赖' : n ? '将自动处理依赖' : '选择要安装的组件';
}

function appendLog(container, text, cls, ev) {
  const box = $(container);
  const following = box.scrollHeight - box.clientHeight - box.scrollTop < 24;
  const ph = box.querySelector('.placeholder');
  if (ph) ph.remove();
  const last = box.lastElementChild;
  const replace = ev?.replace && last?.dataset.progressSource === ev.source;
  const line = replace ? last : el('div');
  line.textContent = text;
  line.className = cls || '';
  line.dataset.progressSource = ev?.transient ? ev.source : '';
  if (!replace) box.appendChild(line);
  if (following) box.scrollTop = box.scrollHeight;
}

function classify(ev) {
  if (ev.level === 'error') return 'line-err';
  if (ev.level === 'warn') return 'line-warn';
  if (ev.level === 'success') return 'line-ok';
  if (ev.type === 'step') {
    if (ev.level === 'skipped') return 'line-warn';
    return 'line-step';
  }
  return '';
}

function appendEvent(container, ev) {
  if (ev.message) appendLog(container, ev.message, classify(ev), ev);
}

async function runComponentAction() {
  const keys = [...state.selected];
  if (!keys.length || state.busy || state.mirrorBusy) return;

  const command = state.componentAction;
  const removing = command === 'uninstall';
  const action = removing ? '卸载' : '安装';
  const names = state.components.filter((c) => state.selected.has(c.key)).map((c) => c.name);
  let detail = removing ? '保留用户配置和共享依赖。' : '系统级组件可能需要管理员权限。';
  let rimeFrontend;
  if (!removing && keys.includes('rime')) {
    const plan = await window.lqd.run(['rime', 'plan']);
    const recommendation = plan.events.find((event) => event.id === 'rime-plan')?.data;
    if (plan.code !== 0 || !recommendation) {
      appendLog('#log', '无法读取 RIME 输入法推荐。', 'line-err');
      return;
    }
    rimeFrontend = recommendation.frontend;
    detail += `\n推荐使用 ${recommendation.label} 安装 RIME，并加入雾凇拼音。`;
  }
  const ok = await window.lqd.confirm({
    title: `确认${action}`,
    message: `将${action} ${names.join('、')}\n\n${detail}`,
    cancelDefault: removing || Boolean(rimeFrontend),
  });
  if (!ok) return;

  state.busy = true;
  renderComponents();
  $$('.tab').find((tab) => tab.dataset.tab === 'install').click();
  $('#log').textContent = '';
  const status = $('#componentStatus');
  status.hidden = false;
  status.textContent = `正在准备${action}…`;

  const off = window.lqd.onEvent((ev) => {
    appendEvent('#log', ev);
    if (ev.type === 'step' && ev.message) status.textContent = ev.message;
  });

  const nodeUsesPackageManager = state.system?.packageManager === 'apk' || state.system?.libc === 'musl';
  const systemKeys = ['python', 'git', 'docker', 'build-essential', 'spark-store', 'qoder-cn', 'workbuddy', 'edge', 'chrome', 'chromium', 'firefox'];
  systemKeys.push(...state.components.filter((c) => c.kind === 'shell' && c.key !== 'ghostty').map((c) => c.key));
  if (nodeUsesPackageManager) systemKeys.push('node');
  const targets = new Set(keys);
  if (rimeFrontend) targets.delete('rime');
  if (!removing && nodeUsesPackageManager && state.components.some((c) => c.needsNode && targets.has(c.key))) {
    if (!state.components.find((c) => c.key === 'node')?.installed) targets.add('node');
  }
  const privileged = state.system?.isRoot === false ? window.lqd.runPrivileged : window.lqd.run;
  const needsPrivilege = (key) => removing
    ? state.components.find((c) => c.key === key)?.removal === 'system'
    : systemKeys.includes(key);
  const system = [...targets].filter(needsPrivilege);
  const user = [...targets].filter((key) => !needsPrivilege(key));
  let failed = false;
  try {
    if (rimeFrontend) {
      for (const [phase, run] of [['packages', privileged], ['data', window.lqd.run]]) {
        const { code } = await run(['rime', phase, rimeFrontend, '--yes']);
        if (code !== 0) {
          appendLog('#log', `RIME ${phase === 'packages' ? '软件包安装' : '词库部署'}失败（退出码 ${code}）`, 'line-err');
          failed = true;
          break;
        }
      }
    }
    for (const [group, run] of [[system, privileged], [user, window.lqd.run]]) {
      if (!group.length) continue;
      const { code } = await run(removing ? [command, '--yes', ...group] : [command, ...group]);
      if (code !== 0) {
        appendLog('#log', `${action}命令未完成（退出码 ${code}）`, 'line-err');
        failed = true;
      }
    }
  } catch (error) {
    failed = true;
    appendLog('#log', error.message, 'line-err');
  } finally {
    off();
  }
  status.textContent = failed ? `${action}结束，有组件未成功` : `全部${action}完成`;
  appendLog('#log', status.textContent, failed ? 'line-err' : 'line-ok');

  state.selected.clear();
  try {
    await refreshInstalled();
  } finally {
    state.busy = false;
    renderComponents();
  }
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
  $('#restoreMirrorBtn').disabled = state.mirrorBusy || state.busy;
  updateComponentControls();
}

async function applyMirror(restore = false) {
  const m = MIRRORS.find((x) => x.key === (restore ? 'official' : state.mirror));
  if (!m || state.mirrorBusy || state.busy) return;
  restore = m.key === 'official';
  const action = restore ? '恢复默认源并覆盖源文件中后续的手动编辑' : `切换到「${m.name}」`;
  const ok = await window.lqd.confirm({
    title: restore ? '确认恢复默认源' : '确认换源',
    message: `将${action}，随后刷新索引并升级已安装的软件包。`,
    cancelDefault: true,
  });
  if (!ok) return;

  state.mirrorBusy = true;
  renderMirrors();
  $('#mirrorLog').textContent = '';
  const off = window.lqd.onEvent((ev) => appendEvent('#mirrorLog', ev));
  const runner = state.system && !state.system.isRoot ? window.lqd.runPrivileged : window.lqd.run;
  try {
    const res = await runner(['mirror', restore ? '--restore' : m.key]);
    if (res.code !== 0) appendLog('#mirrorLog', `操作未完成（退出码 ${res.code}）`, 'line-err');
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

async function checkUpdate() {
  const button = $('#checkUpdateBtn');
  const download = $('#releaseBtn');
  const status = $('#updateStatus');
  button.disabled = true;
  download.hidden = true;
  status.textContent = '正在检查正式版本…';
  try {
    const release = await window.lqd.checkUpdate();
    if (!release) throw new Error('无法读取正式版版本信息');
    switch (release.status) {
      case 'available':
        status.textContent = `当前版本 ${release.current}，发现新版本 ${release.latest}`;
        download.onclick = () => window.lqd.openExternal(release.url);
        download.hidden = false;
        break;
      case 'ahead':
        status.textContent = `当前版本 ${release.current} 高于最新正式版 ${release.latest}`;
        break;
      default:
        status.textContent = `LQD ${release.current} 已是最新正式版`;
    }
  } catch {
    status.textContent = '无法读取正式版版本信息，请检查网络或镜像地址。';
  } finally {
    button.disabled = false;
  }
}

function bind() {
  $('#installBtn').addEventListener('click', runComponentAction);
  $('#applyMirrorBtn').addEventListener('click', () => applyMirror());
  $('#restoreMirrorBtn').addEventListener('click', () => applyMirror(true));
  $('#doctorBtn').addEventListener('click', runDoctor);
  $('#checkUpdateBtn').addEventListener('click', checkUpdate);

  $('#componentMode').addEventListener('click', () => {
    state.componentAction = state.componentAction === 'install' ? 'uninstall' : 'install';
    state.selected.clear();
    renderComponents();
  });
  $('#selectAll').addEventListener('click', () => {
    for (const c of state.components) if (canSelect(c)) state.selected.add(c.key);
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
    const off = window.lqd.onEvent((ev) => appendEvent('#mirrorLog', ev));
    try {
      const { events, code } = await window.lqd.run(['mirror', '--test']);
      const probe = events.find((ev) => ev.type === 'result' && ev.id === 'mirror-probe')?.data;
      if (probe) {
        state.mirrorResults = new Map(probe.mirrors.map((m) => [m.key, m.latencyMs]));
        state.bestMirror = probe.best;
        if (probe.best) state.mirror = probe.best;
      }
      if (code !== 0) appendLog('#mirrorLog', `测速未完成（退出码 ${code}）`, 'line-err');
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
