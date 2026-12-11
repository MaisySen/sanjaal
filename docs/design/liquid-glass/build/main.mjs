import fs from 'node:fs';
import { frame } from './parts.mjs';
import { home, reels, chats, chat } from './screens-a.mjs';
import { wallet, me, groupinfo, calls, gifts, onboarding } from './screens-b.mjs';

const OUT = '/tmp/render/out2';
fs.rmSync(OUT, { recursive: true, force: true });
fs.mkdirSync(OUT, { recursive: true });
// Photos, Inter and NotoSansDevanagari come from ASSETS_DIR (default: /tmp/render/assets).
fs.cpSync(process.env.ASSETS_DIR || '/tmp/render/assets', `${OUT}/assets`, { recursive: true });

const S = { home, reels, chats, chat, wallet, me, groupinfo, calls, gifts, onboarding };
const jobs = [];
const add = (name, screen, v, opts = {}) => jobs.push({ name, screen, v, opts });

const ALL = Object.keys(S);

// 1. before/after pairs, dark
for (const s of ALL) { add(`${s}-before-dark`, s, 'before', { theme: 'dark' }); add(`${s}-after-dark`, s, 'after', { theme: 'dark' }); }
// 2. light: pairs for three representative screens
for (const s of ['home', 'me', 'onboarding']) { add(`${s}-before-light`, s, 'before', { theme: 'light' }); add(`${s}-after-light`, s, 'after', { theme: 'light' }); }
// 3. light after for the rest
for (const s of ['reels', 'chats', 'chat', 'wallet', 'groupinfo', 'calls', 'gifts']) add(`${s}-after-light`, s, 'after', { theme: 'light' });
// 4. large text
for (const s of ['home', 'chat', 'me', 'onboarding']) add(`${s}-after-dark-large`, s, 'after', { theme: 'dark', big: true });
for (const s of ['home', 'onboarding']) add(`${s}-after-light-large`, s, 'after', { theme: 'light', big: true });
// 5. states (dark, after)
add('home-loading-after-dark', 'home', 'after', { state: 'loading' });
add('home-empty-after-dark', 'home', 'after', { state: 'empty' });
add('home-error-after-dark', 'home', 'after', { state: 'error' });
add('calls-empty-after-dark', 'calls', 'after', { state: 'empty' });
add('calls-error-after-dark', 'calls', 'after', { state: 'error' });
add('gifts-loading-after-dark', 'gifts', 'after', { state: 'loading' });
add('gifts-error-after-dark', 'gifts', 'after', { state: 'error' });
add('wallet-error-after-dark', 'wallet', 'after', { state: 'error' });

const manifest = [];
for (const j of jobs) {
  const fn = S[j.screen];
  const body = fn(j.v, j.opts);
  const html = frame({
    v: j.v,
    theme: j.opts.theme || 'dark',
    big: !!j.opts.big,
    aurora: !['reels', 'gifts'].includes(j.screen) || j.opts.aurora,
    body,
  });
  fs.writeFileSync(`${OUT}/${j.name}.html`, html);
  manifest.push(j.name);
}
fs.writeFileSync('/tmp/render/manifest.txt', manifest.join('\n'));
console.log(manifest.length + ' files');
