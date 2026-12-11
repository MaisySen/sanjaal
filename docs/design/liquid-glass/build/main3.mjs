import fs from 'node:fs';
import { frame, toast } from './parts.mjs';
import { home, reels, chats, chat } from './screens-a.mjs';
import { wallet, me, groupinfo, calls, gifts, onboarding } from './screens-b.mjs';

const OUT = '/tmp/render/out3';
fs.rmSync(OUT, { recursive: true, force: true });
fs.mkdirSync(OUT, { recursive: true });
fs.cpSync('/tmp/render/assets', `${OUT}/assets`, { recursive: true });

const S = { home, reels, chats, chat, wallet, me, groupinfo, calls, gifts, onboarding };
const ALL = Object.keys(S);
const jobs = [];
const add = (name, screen, v, opts = {}) => jobs.push({ name, screen, v, opts });

// 1. every screen in the new direction, dark
for (const s of ALL) add(`${s}-after-dark`, s, 'after', { theme: 'dark' });
// 2. every screen in the new direction, light
for (const s of ALL) add(`${s}-after-light`, s, 'after', { theme: 'light' });
// 3. large text
for (const s of ['home', 'chat', 'me', 'onboarding']) add(`${s}-after-dark-large`, s, 'after', { theme: 'dark', big: true });
for (const s of ['home', 'onboarding']) add(`${s}-after-light-large`, s, 'after', { theme: 'light', big: true });
// 4. states, each carried through normal / large text / contrast fallback
const STATES = [
  ['home', 'loading'], ['home', 'empty'], ['home', 'error'], ['home', 'success'],
  ['calls', 'empty'], ['calls', 'error'], ['calls', 'success'],
  ['gifts', 'loading'], ['gifts', 'error'],
  ['wallet', 'error'],
];
for (const [screen, state] of STATES) {
  add(`${screen}-${state}-after-dark`, screen, 'after', { state });
  add(`${screen}-${state}-after-dark-large`, screen, 'after', { state, big: true });
  add(`${screen}-${state}-after-dark-fallback`, screen, 'after', { state, mode: 'fallback' });
}

const manifest = [];
for (const j of jobs) {
  const body = S[j.screen](j.v, j.opts);
  const html = frame({ v: j.v, theme: j.opts.theme || 'dark', big: !!j.opts.big, mode: j.opts.mode || 'normal', body });
  fs.writeFileSync(`${OUT}/${j.name}.html`, html);
  manifest.push(j.name);
}
fs.writeFileSync('/tmp/render/manifest3.txt', manifest.join('\n'));
console.log(manifest.length + ' files');
