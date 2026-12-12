import fs from 'node:fs';
import { frame } from './parts.mjs';
import { home, reels, chats, chat } from './screens-a.mjs';
import { wallet, me, groupinfo, calls, gifts, onboarding } from './screens-b.mjs';
const OUT = '/tmp/render/out5';
fs.rmSync(OUT, { recursive: true, force: true });
fs.mkdirSync(OUT, { recursive: true });
fs.cpSync('/tmp/render/assets', `${OUT}/assets`, { recursive: true });
const S = { home, reels, chats, chat, wallet, me, groupinfo, calls, gifts, onboarding };
const jobs = [];
for (const s of Object.keys(S)) jobs.push({ name: `${s}-after-320x844-1_8x`, screen: s, width: 320, height: 844, fs: 1.8 });
for (const s of Object.keys(S)) jobs.push({ name: `${s}-after-393`, screen: s, width: 393, height: 852 });
const manifest = [];
for (const j of jobs) {
  const body = S[j.screen]('after', { fs: j.fs || 1 });
  const html = frame({ v: 'after', theme: 'dark', fs: j.fs || null, width: j.width, height: j.height, body });
  fs.writeFileSync(`${OUT}/${j.name}.html`, html);
  manifest.push(`${j.name} ${j.width} ${j.height}`);
}
fs.writeFileSync('/tmp/render/manifest5.txt', manifest.join('\n'));
console.log(manifest.length + ' files');
