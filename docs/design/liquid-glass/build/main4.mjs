import fs from 'node:fs';
import { frame } from './parts.mjs';
import { home, reels, chats, chat } from './screens-a.mjs';
import { wallet, me, groupinfo, calls, gifts, onboarding } from './screens-b.mjs';

const OUT = '/tmp/render/out4';
fs.rmSync(OUT, { recursive: true, force: true });
fs.mkdirSync(OUT, { recursive: true });
fs.cpSync('/tmp/render/assets', `${OUT}/assets`, { recursive: true });

const S = { home, reels, chats, chat, wallet, me, groupinfo, calls, gifts, onboarding };
const jobs = [];
const add = (name, screen, opts = {}) => jobs.push({ name, screen, opts });

// Proof set: the floating bar over scrolling content, the badge at 320x844 with
// 1.8x type, and the accessibility fallbacks in those same conditions.
add('proof-chats-scroll-393-dark', 'chats', { width: 393, height: 852 });
add('proof-chats-scroll-393-large', 'chats', { big: true });
add('proof-chats-scroll-393-fallback', 'chats', { mode: 'fallback' });
add('proof-chats-scroll-393-contrast', 'chats', { mode: 'contrast' });
add('proof-home-scroll-393-dark', 'home', {});
add('proof-home-scroll-393-large', 'home', { big: true });
add('proof-reels-scroll-393-dark', 'reels', {});
add('proof-chats-320x844-1_8x-dark', 'chats', { width: 320, height: 844, fs: 1.8 });
add('proof-chats-320x844-1_8x-fallback', 'chats', { width: 320, height: 844, fs: 1.8, mode: 'fallback' });
add('proof-chats-320x844-1_8x-contrast', 'chats', { width: 320, height: 844, fs: 1.8, mode: 'contrast' });
add('proof-home-320x844-1_8x-dark', 'home', { width: 320, height: 844, fs: 1.8 });
add('proof-me-320x844-1_8x-dark', 'me', { width: 320, height: 844, fs: 1.8 });
add('proof-chats-320x844-badge-0-dark', 'chats', { width: 320, height: 844, fs: 1.8, unread: 0 });
add('proof-chats-393-badge-120-dark', 'chats', { unread: 120 });

const manifest = [];
for (const j of jobs) {
  const body = S[j.screen]('after', { ...j.opts, unread: j.opts.unread });
  const html = frame({
    v: 'after',
    theme: 'dark',
    big: !!j.opts.big,
    mode: j.opts.mode || 'normal',
    width: j.opts.width || 393,
    height: j.opts.height || 852,
    fs: j.opts.fs || null,
    body,
  });
  fs.writeFileSync(`${OUT}/${j.name}.html`, html);
  manifest.push(j.name);
}
fs.writeFileSync('/tmp/render/manifest4.json', JSON.stringify(jobs.map(j => ({ name: j.name, w: j.opts.width || 393, h: j.opts.height || 852 })), null, 1));
console.log(manifest.length + ' files');
