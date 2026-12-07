'use strict';

const config = window.LQD_SITE;
const command = document.querySelector('#command');
const copy = document.querySelector('#copy');
const feedback = document.querySelector('#copy-status');

function showLink(id, url) {
  if (!url) return;
  const link = document.getElementById(id);
  link.href = url;
  link.hidden = false;
}

if (config?.pagesUrl) {
  const installUrl = new URL('install.sh', `${config.pagesUrl}/`);
  command.textContent = `curl -fsSL ${installUrl.href} | bash`;
  copy.disabled = false;
  copy.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(command.textContent);
      feedback.textContent = '安装命令已复制';
    } catch {
      const selection = window.getSelection();
      const range = document.createRange();
      range.selectNodeContents(command);
      selection.removeAllRanges();
      selection.addRange(range);
      command.focus();
      feedback.textContent = '已选中安装命令，可按 Ctrl+C 或 ⌘C 复制';
    }
  });
} else {
  command.textContent = '请从已部署的 LQD 首页获取安装命令。';
}

if (config?.repository) {
  document.querySelectorAll('[data-source]').forEach((link) => {
    link.href = config.repository;
    link.hidden = false;
  });
  showLink('readme', `${config.repository}#readme`);
  showLink('releases', config.release?.url || `${config.repository}/releases`);
}

if (config?.release?.tag) {
  document.querySelector('#release-status').textContent = config.release.cli
    ? `最新正式版 ${config.release.tag}`
    : `最新正式版 ${config.release.tag}。CLI 提供当前 Pages 构建。`;
  if (config.release.cli) showLink('download-cli', config.release.cli);
  if (config.release.cli && config.release.checksum) {
    showLink('download-sha', config.release.checksum);
  } else if (config.release.cli) {
    document.querySelector('#download-sha').hidden = true;
  }
  if (config.release.appImage) {
    showLink('download-gui', config.release.appImage);
    document.querySelector('#gui-status').hidden = true;
  } else {
    document.querySelector('#gui-status').textContent = '此 Release 暂无 AppImage 文件。';
  }
} else if (config?.repository) {
  document.querySelector('#release-status').textContent = '当前 Pages 构建可下载，GitHub 尚无正式 Release。';
  document.querySelector('#gui-status').textContent = '首个正式 Release 发布后提供 AppImage 下载。';
}
