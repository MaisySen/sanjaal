import { icon, avatar, nav, headerFlat, headerFloat, toast } from './parts.mjs';

// -------------------------------------------------------------- WALLET ----
export function wallet(v, { state = 'normal' } = {}) {
  const hdr = v === 'before'
    ? headerFlat({ center: '<span class="title19">Wallet</span>', right: `<span class="btn">${icon('arrow-clockwise', 22)}</span>` })
    : headerFloat({
      left: '<span style="font-size:calc(19px*var(--fs));font-weight:700;letter-spacing:-.3px" class="txtsh">Wallet</span>',
      right: `<span class="btn">${icon('arrow-clockwise', 21)}</span>`,
      pad: '5px 6px 5px 16px',
    });
  const top = v === 'before' ? 100 : 108;
  const action = (label, iconName) => `<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:7px">
      <span style="width:52px;height:52px;border-radius:16px;background:var(--card2);display:flex;align-items:center;justify-content:center;color:var(--ink2);border:.5px solid var(--hair)">${icon(iconName, 24)}</span>
      <span style="font-size:calc(12px*var(--fs));font-weight:600;color:var(--ink2);display:flex;align-items:center;gap:4px">${icon('lock-simple', 12)}${label}</span>
    </div>`;
  const balance = (n) => `<div style="text-align:center;padding:22px 0 6px">
      <div style="display:inline-flex;align-items:center;gap:7px;color:var(--ink2);font-size:calc(15px*var(--fs))">${icon('coins', 20)}<span>Coins</span></div>
      <div class="big" style="margin-top:6px">${n}</div>
    </div>`;
  const err = state === 'error' ? `<div class="note" style="margin:0 16px 14px"><span class="err">${icon('warning-circle', 18)}</span>
      <div><div style="font-weight:600;color:var(--ink)">Could not refresh the wallet</div>
      <div style="margin-top:2px">Showing the last loaded balance. Refresh before making changes.</div></div></div>
      <div style="display:flex;justify-content:center;margin-bottom:10px"><span class="obtn">Try again</span></div>` : '';
  return `${hdr}<div style="position:absolute;top:${top}px;left:0;right:0;bottom:0;overflow:hidden">
    ${balance(state === 'error' ? '240' : '240')}
    <div style="display:flex;padding:10px 16px 4px">${action('Add coins', 'plus-circle')}${action('Send', 'paper-plane-tilt')}${action('Cash out', 'tray-arrow-up')}</div>
    <div style="height:12px"></div>
    ${err}
    <div class="note" style="margin:0 16px 10px">${icon('lock-simple', 18)}<div>Adding coins is not switched on yet. Cash out is not available yet.</div></div>
    <div style="padding:0 16px;font-size:calc(12.5px*var(--fs));color:var(--ink2);line-height:1.4">Transfers are unavailable until live verification is complete.</div>
  </div>${nav(v, 3)}`;
}

// ------------------------------------------------------------------ ME ----
export function me(v, { state = 'normal', fs = 1 } = {}) {
  // Mirrors ProfileHeader: past ~1.36x the app moves the three counts out of the
  // avatar row into a wrapping row of their own, so no label can collide.
  const large = fs > 1.357;
  const statCells = [['84', 'Posts'], ['1.2k', 'Followers'], ['318', 'Following']]
    .map(([n, l]) => `<span style="display:flex;flex-direction:column;align-items:center;gap:2px"><b style="font-size:calc(17px*var(--fs));font-weight:700;letter-spacing:-.3px">${n}</b><span style="font-size:calc(12px*var(--fs));color:var(--ink2);white-space:nowrap">${l}</span></span>`).join('');
  const statsInline = large ? '' : `<div style="display:flex;flex:1;justify-content:space-around">${statCells}</div>`;
  const statsWrap = large ? `<div style="display:flex;flex-wrap:wrap;justify-content:space-around;gap:8px 16px;margin-top:12px">${statCells}</div>` : '';
  const hdr = v === 'before'
    ? headerFlat({ center: '<span class="title19">@maya</span>',
      right: `<span class="btn">${icon('plus', 22)}</span><span class="btn">${icon('bell', 22)}<span class="badge" style="top:4px;right:2px">3</span></span><span class="btn">${icon('gear', 22)}</span>` })
    : headerFloat({
      left: '<span style="font-size:calc(17px*var(--fs));font-weight:700;letter-spacing:-.3px" class="txtsh">@maya</span>',
      right: `<span class="btn">${icon('plus', 21)}</span><span class="btn">${icon('bell', 21)}<span class="badge" style="top:6px;right:4px">3</span></span><span class="btn">${icon('gear', 21)}</span>`,
      pad: '5px 6px 5px 16px',
    });
  const top = v === 'before' ? 100 : 108;
  const cells = ['momo_jhol', 'lakeside_sunset', 'temple_bells', 'mountain_high', 'flags', 'mahankal'];
  const buttons = v === 'before'
    ? `<div style="display:flex;gap:8px;margin-top:14px"><span class="obtn" style="flex:1;justify-content:center">${icon('pencil-simple', 18)}Edit profile</span><span class="obtn" style="flex:1;justify-content:center">${icon('paper-plane-tilt', 18)}Share</span></div>`
    : `<div style="display:flex;gap:8px;margin-top:14px"><span class="obtn glassbtn" style="flex:1;justify-content:center">${icon('pencil-simple', 18)}Edit profile</span><span class="obtn" style="flex:1;justify-content:center">${icon('paper-plane-tilt', 18)}Share</span></div>`;
  const tabs = v === 'before'
    ? `<div style="display:flex;margin:16px 16px 0;border-bottom:.5px solid var(--line)">
        <span style="flex:1;height:42px;display:flex;align-items:center;justify-content:center;gap:6px;font-size:calc(13px*var(--fs));font-weight:600;position:relative;color:var(--ink)">${icon('grid-nine', 15)}Posts
          <span style="position:absolute;bottom:-.5px;width:34px;height:2.5px;border-radius:2px;background:var(--red);left:50%;transform:translateX(-50%)"></span></span>
        <span style="flex:1;height:42px;display:flex;align-items:center;justify-content:center;gap:6px;font-size:calc(13px*var(--fs));font-weight:600;color:var(--ink2)">${icon('bookmark-simple', 15)}Saved</span></div>`
    : `<div style="margin:14px 16px 0"><div class="seg"><span class="opt on">Posts</span><span class="opt">Saved</span></div></div>`;
  const grid = `<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:${v === 'after' ? '3px' : '2px'};margin-top:${v === 'after' ? '3px' : '2px'};${v === 'after' ? 'padding:0 12px' : ''}">
      ${cells.map(c => `<div style="aspect-ratio:1;overflow:hidden;background:var(--card);${v === 'after' ? 'border-radius:8px' : ''}"><img src="assets/${c}.jpg" style="width:100%;height:100%;object-fit:cover;display:block"></div>`).join('')}</div>`;
  return `${hdr}<div style="position:absolute;top:${top}px;left:0;right:0;bottom:0;overflow:hidden">
    <div style="padding:14px 16px 0">
      <div style="display:flex;align-items:center;gap:20px">
        <div style="width:88px;height:88px;border-radius:50%;padding:2.5px;background:linear-gradient(150deg,var(--red),var(--accent));display:flex">
          <span style="border-radius:50%;padding:2px;background:var(--bg);display:flex">${avatar('M', 4, 79)}</span></div>
        ${statsInline}
      </div>
      ${statsWrap}
      <div class="h2" style="margin-top:12px">Maya Shrestha</div>
      <div style="font-size:calc(13.5px*var(--fs));color:var(--ink2);margin-top:1px">@maya</div>
      <div style="font-size:calc(14px*var(--fs));line-height:1.38;margin-top:6px;letter-spacing:-.1px">Kathmandu · Fixture account for design renders.</div>
      ${buttons}
    </div>
    ${tabs}${grid}
  </div>${nav(v, 4)}`;
}

// ---------------------------------------------------------- GROUP INFO ----
export function groupinfo(v) {
  const hdr = v === 'before'
    ? headerFlat({ center: '<span class="title19">Group info</span>' })
    : headerFloat({ left: '<span style="font-size:calc(17px*var(--fs));font-weight:700;letter-spacing:-.3px" class="txtsh">Group info</span>', pad: '5px 6px 5px 16px' });
  const top = v === 'before' ? 100 : 108;
  const members = [['S', 1, 'Sneha Gurung', 'sneha'], ['A', 2, 'Aayush Shrestha', 'aayush'], ['P', 3, 'Prakriti Rai', 'prakriti'], ['B', 4, 'Bikash Thapa', 'bikash'], ['R', 5, 'Ramesh Karki', 'ramesh']];
  const action = (iconName, label) => `<div style="display:flex;align-items:center;gap:12px;padding:12px 14px;font-size:calc(15px*var(--fs));font-weight:600;color:var(--ink)">${icon(iconName, 20)}<span>${label}</span></div>`;
  return `${hdr}<div style="position:absolute;top:${top}px;left:0;right:0;bottom:0;overflow:hidden">
    <div style="display:flex;flex-direction:column;align-items:center;padding:16px 24px 6px;text-align:center">
      <div style="width:84px;height:84px;border-radius:50%;background:var(--card3);display:flex;align-items:center;justify-content:center;color:var(--ink2)">${icon('users-three', 38)}</div>
      <div class="h2" style="margin-top:10px">Patan Photographers</div>
      <div class="small" style="margin-top:2px">6 members</div>
    </div>
    <div class="grp" style="margin-top:10px">${action('user-plus', 'Add people')}${action('pencil-simple', 'Rename group')}</div>
    <div class="sectitle">Members</div>
    <div class="grp">
      ${members.map(([l, i, n, u]) => `<div class="row">${avatar(l, i, 40)}<div class="grow"><div class="rt">${n}</div><div class="rs">@${u}</div></div></div>`).join('')}
    </div>
    <div class="grp" style="margin-top:12px"><div style="display:flex;align-items:center;gap:12px;padding:12px 14px;font-size:calc(15px*var(--fs));font-weight:600;color:var(--ink)">${icon('sign-out', 20)}<span>Leave group</span></div></div>
  </div>`;
}

// --------------------------------------------------------------- CALLS ----
export function calls(v, { state = 'normal' } = {}) {
  const hdr = v === 'before'
    ? headerFlat({ center: '<span class="title19">Calls</span>', right: `<span class="btn">${icon('arrow-clockwise', 22)}</span>` })
    : headerFloat({
      left: '<span style="font-size:calc(19px*var(--fs));font-weight:700;letter-spacing:-.3px" class="txtsh">Calls</span>',
      right: `<span class="btn">${icon('arrow-clockwise', 21)}</span>`, pad: '5px 6px 5px 16px',
    });
  const top = v === 'before' ? 100 : 108;
  const rows = [['S', 1, 'Sneha Gurung', 'Video call · 2m ago', 'video-camera', 'phone-incoming'],
    ['A', 2, 'Aayush Shrestha', 'Voice call · 1h ago', 'phone', 'phone-outgoing'],
    ['P', 3, 'Prakriti Rai', 'Missed voice call · Yesterday', 'phone', 'phone-x-fill'],
    ['B', 4, 'Bikash Thapa', 'Video call · Mon', 'video-camera', 'phone-incoming']];
  const body = state === 'success'
    ? `<div style="padding-top:4px">${rows.map(([l, i, n, s2, ic, dir]) => `<div class="row flat">
        ${avatar(l, i, 44)}<div class="grow"><div class="rt">${n}</div>
        <div class="rs" style="display:flex;align-items:center;gap:5px">${icon(dir, 13)}<span>${s2}</span></div></div>
        <span class="btn" style="width:40px;height:40px">${icon(ic, 22)}</span></div>`).join('')}</div>${toast('Call connected')}`
    : state === 'empty'
    ? `<div class="empty"><div class="ic">${icon('phone', 30)}</div><div class="et">No calls yet</div>
       <div class="eh">Start a call from any chat.</div></div>`
    : state === 'error'
      ? `<div class="empty"><div class="ic">${icon('cloud-slash', 30)}</div><div class="et">Calls could not be loaded.</div>
         <div class="eh">Check your connection and try again.</div><span class="obtn" style="margin-top:6px">Try again</span></div>`
      : `<div style="padding-top:4px">${rows.map(([l, i, n, s, ic, dir]) => `<div class="row flat">
          ${avatar(l, i, 44)}<div class="grow"><div class="rt">${n}</div>
          <div class="rs" style="display:flex;align-items:center;gap:5px">${icon(dir, 13)}<span>${s}</span></div></div>
          <span class="btn" style="width:40px;height:40px">${icon(ic, 22)}</span></div>`).join('')}</div>`;
  return `${hdr}<div style="position:absolute;top:${top}px;left:0;right:0;bottom:0;overflow:hidden">${body}</div>${nav(v, 2)}`;
}

// --------------------------------------------------------------- GIFTS ----
export function gifts(v, { state = 'success' } = {}) {
  const items = [['Rose', 10, 'flower'], ['Khada', 50, 'flower'], ['Momo', 20, 'bowl-food'],
    ['Crown', 200, 'crown'], ['Drum', 80, 'music-notes'], ['Chariot', 500, 'rocket-launch']];
  const grid = state === 'success' ? `<div class="giftgrid">${items.map(([n, c, ic]) => `
      <div class="giftcell">${icon(ic, 26)}
        <div class="gn">${n}</div><div class="gc">${icon('coins', 12)}${c}</div>
        ${c > 240 ? '<div class="err" style="font-size:calc(10.5px*var(--fs));font-weight:600;margin-top:2px">Not enough coins</div>' : ''}
      </div>`).join('')}</div>`
    : state === 'loading' ? `<div style="display:flex;justify-content:center;padding:40px 0"><span class="spinner"></span></div>`
      : `<div style="text-align:center;padding:26px 18px">
          <div style="font-size:calc(14px*var(--fs));color:var(--ink2)">Could not load this.</div>
          <div style="margin-top:14px"><span class="obtn">Try again</span></div></div>`;
  return `<div style="position:absolute;inset:0;overflow:hidden"><img src="assets/pashupati.jpg" style="width:100%;height:100%;object-fit:cover;filter:saturate(.9)"><div style="position:absolute;inset:0;background:rgba(0,0,0,.55)"></div></div>
    <div class="sheet">
      <div class="handle"></div>
      <div style="padding:0 18px 10px;display:flex;align-items:center;gap:10px">
        ${avatar('A', 2, 40)}
        <div style="min-width:0">
          <div class="h2" style="font-size:calc(16px*var(--fs))">Gifts for @aayush</div>
          <div class="small" style="margin-top:2px">A gift costs coins from your wallet.</div>
        </div>
      </div>
      <div style="padding:0 18px 12px"><span class="pill">${icon('coins', 14)}Your balance: 240 coins</span></div>
      <div style="padding:0 18px 14px"><div class="note">${icon('info', 18)}<div>Gift sending is unavailable. No coins will be spent here. You can still view gifts and your balance.</div></div></div>
      ${grid}
    </div>`;
}

// ----------------------------------------------------------- ONBOARDING ----
export function onboarding(v) {
  const cta = v === 'before'
    ? `<span class="obtn" style="height:48px;padding:0 26px;font-size:calc(15px*var(--fs));font-weight:700">खाता बनाउनुहोस्</span>`
    : `<span class="glass" style="display:inline-flex;align-items:center;justify-content:center;height:48px;padding:0 26px;border-radius:14px;font-size:calc(15px*var(--fs));font-weight:700;color:var(--ink)">खाता बनाउनुहोस्</span>`;
  return `<div style="position:absolute;inset:0;display:flex;flex-direction:column;padding:52px 24px 30px">
    <div style="display:flex;align-items:center;justify-content:space-between">
      <span class="ne" style="font-size:calc(12.5px*var(--fs));color:var(--ink2)">भाषा</span>
      <span class="ne" style="font-size:calc(13px*var(--fs));font-weight:700;color:var(--accent)">नेपाली</span>
    </div>
    <div style="flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center;gap:12px">
      <span class="wordmark" style="font-size:calc(34px*var(--fs));letter-spacing:-1.9px;margin-bottom:14px">sanjaal</span>
      <div class="ne h1">आफ्नो समुदायसँग साझा गर्नुहोस्</div>
      <div class="ne body" style="color:var(--ink2);max-width:280px">जहाँ भए पनि, नेपालीका लागि आफ्नै ठाउँ।</div>
      <div style="margin-top:16px">${cta}</div>
      <div class="ne small" style="margin-top:6px">तपाईंबाटै सुरु हुन्छ समुदाय।</div>
    </div>
    <div style="display:flex;flex-direction:column;align-items:center;gap:10px">
      <span class="ne" style="font-size:calc(14px*var(--fs));font-weight:600;color:var(--ink)">साइन इन</span>
      <span class="ne" style="font-size:calc(12.5px*var(--fs));color:var(--ink2)">हाम्रोबारे, गोपनीयता र सर्त</span>
    </div>
  </div>`;
}
