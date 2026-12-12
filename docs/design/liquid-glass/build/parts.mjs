import fs from 'node:fs';
import path from 'node:path';
import { css } from './css.mjs';

const ICON_DIR = '/tmp/sanjaal/app/assets/icons';

export const icon = (name, size = 24) => {
  const svg = fs.readFileSync(path.join(ICON_DIR, `${name}.svg`), 'utf8')
    .replace('<svg ', `<svg width="${size}" height="${size}" `);
  return `<span class="ico">${svg}</span>`;
};

const tones = ['#24405F', '#6B3A2E', '#3F5B45', '#5A3E6B', '#7A5A1E', '#2F5961'];
export const avatar = (letter, i, size) =>
  `<span class="av" style="width:${size}px;height:${size}px;background:${tones[i % tones.length]};font-size:${Math.round(size * 0.42)}px">${letter}</span>`;

export const statusbar = () => `
<div class="statusbar">
  <span class="clock">9:41</span>
  <span class="sbright">
    <span class="bars"><i></i><i></i><i></i><i></i></span>
    <span class="wifi"><svg width="16" height="12" viewBox="0 0 16 12" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><path d="M1.2 4.2a10 10 0 0 1 13.6 0"/><path d="M3.9 7a6.2 6.2 0 0 1 8.2 0"/><circle cx="8" cy="10.2" r="1.1" fill="currentColor" stroke="none"/></svg></span>
    <span class="batt"><span></span></span>
  </span>
</div>`;

const NAV = [
  ['house', 'house-fill', 'Home', 0],
  ['play-circle', 'play-circle-fill', 'Reels', 0],
  ['chat-circle', 'chat-circle-fill', 'Chats', 4],
  ['wallet', 'wallet-fill', 'Wallet', 0],
  ['user-circle', 'user-circle-fill', 'Me', 0],
];

// Only the selected tab shows its label; every tab keeps its accessible name
// (title attribute stands in for Semantics in the render).
export const nav = (v, active, unread = 4) => `
<div class="navwrap">
  <div class="nav ${v === 'after' ? 'glass nav-glass' : 'nav-flat'} ${unread ? 'hasbadge' : ''}">
    ${NAV.map((it, i) => `
      <div class="navitem ${i === active ? 'on' : ''}" role="tab" aria-selected="${i === active}" aria-label="${it[2]}" title="${it[2]}">
        <div class="navicon">${icon(i === active ? it[1] : it[0], 26)}${it[3] && unread ? `<span class="badge">${unread}</span>` : ''}</div>
        <span class="dot"></span>
        ${v === 'before'
          ? (i === active ? `<span class="navlabel">${it[2]}</span>` : '')
          : `<span class="navlabel">${i === active ? it[2] : '&nbsp;'}</span>`}
      </div>`).join('')}
  </div>
</div>`;

export const toast = (text, iconName = 'check-circle') => `
<div class="toast">${icon(iconName, 18)}<span>${text}</span></div>`;

// ---- headers -------------------------------------------------------------
export const headerFlat = ({ left = '', center = '', right = '', tabs = '', height = 56 }) => `
<div class="hdr-flat">
  <div class="bar ${center ? 'center' : ''}" style="height:${height}px">
    ${left}
    ${center}
    ${right ? `<div class="hdr-actions" ${center ? 'style="position:absolute;right:2px;display:flex"' : ''}>${right}</div>` : ''}
  </div>
  ${tabs}
</div>`;

export const headerFloat = ({ left = '', right = '', seg = '', pad = '6px 6px 8px' }) => `
<div class="hdr-float glass" style="padding:${pad}">
  <div class="bar">
    <div style="position:relative;z-index:2;display:flex;align-items:center;gap:10px;min-width:0">${left}</div>
    <div class="hdr-actions" style="position:relative;z-index:2">${right}</div>
  </div>
  ${seg}
</div>`;

export const frame = ({ v, theme = 'dark', big = false, mode = 'normal', body, aurora = false, extraClass = '', width = 393, height = 852, fs = null }) => `<!doctype html>
<html data-v="${v}"><head><meta charset="utf-8"><style>${css}</style>
<style>body{width:${width}px;height:${height}px}.phone{width:${width}px;height:${height}px}${fs ? `body{--fs:${fs}}` : ''}</style></head>
<body class="${theme} ${v} ${(big || fs) ? 'bigtext' : ''} ${mode === 'fallback' ? 'fallback' : ''} ${mode === 'contrast' ? 'contrast' : ''} ${extraClass}"${fs ? ` style="--fs:${fs}"` : ''}>
<div class="phone">${v === 'after' && aurora ? '<div class="aurora"></div>' : ''}${statusbar()}${body}<div class="homebar"></div></div>
</body></html>`;
