import { icon, avatar, nav, headerFlat, headerFloat, toast } from './parts.mjs';

const W = 393;

// ---------------------------------------------------------------- HOME ----
const stories = () => {
  const items = [['You', 'B', true, true], ['Sneha', 'S', true], ['Aayush', 'A', true], ['Prakriti', 'P', false], ['Bikash', 'B', true]];
  return `<div class="stories">${items.map(([name, letter, unseen, add], i) => `
    <div class="story">
      <div class="ringwrap">
        <div class="ring ${unseen ? 'unseen' : 'seen'}"><span class="inner">${avatar(letter, i + 1, 52)}</span></div>
        ${add ? `<span class="plus">${icon('plus', 11)}</span>` : ''}
      </div>
      <span class="storylabel ${unseen ? '' : 'dim'}">${name}</span>
    </div>`).join('')}</div>`;
};

const postHead = () => `<div class="posthead">
  ${avatar('A', 2, 36)}
  <div><div class="postname">Aayush Shrestha</div><div class="postmeta">Patan Durbar Square · 2h</div></div>
  <span class="dots">${icon('dots-three', 20)}</span></div>`;

const post = () => `${postHead()}
  <div class="media" style="height:344px"><img src="assets/pashupati.jpg"><div class="grad"></div></div>
  <div class="actions">
    <span class="act">${icon('heart', 24)}<span>128</span></span>
    <span class="act">${icon('chat-teardrop', 24)}<span>14</span></span>
    <span class="act locked">${icon('gift', 22)}<span>Gift</span></span>
    <span class="act right">${icon('paper-plane-tilt', 24)}</span>
    <span class="act right">${icon('bookmark-simple', 24)}</span>
  </div>
  <div class="likes">128 likes</div>
  <div class="caption"><b>aayush</b> Patan, bihana 7 baje. The square was almost empty.</div>
  <div style="height:12px"></div><div class="divider"></div>`;

const skeletons = () => `<div style="padding:0 16px">
  ${[0, 1].map(() => `<div style="display:flex;gap:10px;align-items:center;padding:12px 0">
    <div class="skel" style="width:36px;height:36px;border-radius:50%"></div>
    <div style="flex:1"><div class="skel" style="height:11px;width:42%;margin-bottom:6px"></div><div class="skel" style="height:9px;width:26%"></div></div>
  </div>
  <div class="skel" style="height:300px;border-radius:0;margin:0 -16px"></div>
  <div class="skel" style="height:11px;width:70%;margin-top:14px"></div>
  <div class="skel" style="height:11px;width:45%;margin-top:8px"></div>`).join('')}
</div>`;

const emptyHome = () => `<div class="empty">
  <div class="ic">${icon('mountains', 30)}</div>
  <div class="et">Nothing here yet</div>
  <div class="eh">Share something that matters to you.</div>
  <span class="obtn" style="margin-top:6px">${icon('plus', 18)}Create a post</span>
</div>`;

const errorHome = () => `<div class="empty">
  <div class="ic">${icon('cloud-slash', 30)}</div>
  <div class="et">Could not refresh</div>
  <div class="eh">Something went wrong. Check the current state before trying again.</div>
  <span class="obtn" style="margin-top:6px">Try again</span>
</div>`;

export function home(v, { state = 'normal', theme = 'dark' } = {}) {
  const hdr = v === 'before'
    ? headerFlat({
      left: '<span class="wordmark">sanjaal</span>',
      right: `<span class="btn">${icon('plus-square', 24)}</span><span class="btn">${icon('magnifying-glass', 24)}</span><span class="btn">${icon('bell', 24)}</span>`,
      tabs: '<div class="tabs"><span class="tab on">For you</span><span class="tab">Following</span></div>',
    })
    : headerFloat({
      left: '<span class="wordmark txtsh">sanjaal</span>',
      right: `<span class="btn">${icon('plus-square', 22)}</span><span class="btn">${icon('magnifying-glass', 22)}</span><span class="btn">${icon('bell', 22)}</span>`,
      seg: '<div class="seg mt"><span class="opt on">For you</span><span class="opt">Following</span></div>',
    });
  const top = v === 'before' ? 144 : 158;
  const body = state === 'normal' ? stories() + post()
    : state === 'loading' ? stories() + skeletons()
      : state === 'empty' ? stories() + emptyHome()
        : state === 'success' ? stories() + post() + toast('Post published')
          : stories() + errorHome();
  return `${hdr}<div style="position:absolute;top:${top}px;left:0;right:0;bottom:0;overflow:hidden">${body}</div>${nav(v, 0)}`;
}

// --------------------------------------------------------------- REELS ----
export function reels(v, { theme = 'dark' } = {}) {
  const hdr = v === 'before'
    ? headerFlat({
      left: `<span class="btn">${icon('plus', 24)}</span>`,
      center: '<span style="font-size:calc(20px*var(--fs));font-weight:700;letter-spacing:-.3px">Reels</span>',
      right: `<span class="btn">${icon('arrow-clockwise', 24)}</span>`,
      height: 52,
    })
    : headerFloat({
      left: '<span style="font-size:calc(17px*var(--fs));font-weight:700;letter-spacing:-.3px" class="txtsh">Reels</span>',
      right: `<span class="btn">${icon('arrow-clockwise', 21)}</span><span class="btn">${icon('plus', 21)}</span>`,
      pad: '5px 6px 5px 16px',
    });
  const rail = (label, iconName, size = 28) => `<div style="display:flex;flex-direction:column;align-items:center;gap:2px;margin-top:14px">
      <span style="color:#fff;filter:drop-shadow(0 1px 3px rgba(0,0,0,.6))">${icon(iconName, size)}</span>
      <span style="color:#fff;font-size:calc(11.5px*var(--fs));font-weight:600;text-shadow:0 1px 3px rgba(0,0,0,.7)">${label}</span>
    </div>`;
  return `${hdr}
  <div style="position:absolute;inset:0;overflow:hidden">
    <img src="assets/mahankal.jpg" style="width:100%;height:100%;object-fit:cover">
    <div style="position:absolute;inset:0;background:linear-gradient(180deg,rgba(0,0,0,.55),rgba(0,0,0,0) 22%,rgba(0,0,0,0) 52%,rgba(0,0,0,.82))"></div>
    <div style="position:absolute;top:${v === 'before' ? 104 : 118}px;left:0;right:0;height:2px;background:rgba(255,255,255,.22)">
      <div style="width:38%;height:100%;background:#fff"></div></div>
  </div>
  <div style="position:absolute;right:10px;bottom:150px;display:flex;flex-direction:column;align-items:center">
    <div style="position:relative;margin-bottom:6px">
      <span class="av" style="width:44px;height:44px;background:#6B3A2E;font-size:calc(17px*var(--fs));border:2px solid #fff">S</span>
      <span style="position:absolute;bottom:-7px;left:50%;transform:translateX(-50%);width:18px;height:18px;border-radius:50%;background:var(--red);display:flex;align-items:center;justify-content:center;color:#fff;border:1.5px solid rgba(0,0,0,.5)">${icon('plus', 10)}</span>
    </div>
    ${rail('1.2k', 'heart')}
    ${rail('48', 'chat-teardrop')}
    ${rail('Share', 'paper-plane-tilt')}
    ${rail('Save', 'bookmark-simple')}
    ${rail('Gift', 'gift')}
    ${rail('Sound', 'speaker-slash', 24)}
  </div>
  <div style="position:absolute;left:14px;right:96px;bottom:146px;color:#fff">
    <div style="font-size:calc(16px*var(--fs));font-weight:700;text-shadow:0 1px 4px rgba(0,0,0,.7)">@aayush</div>
    <div style="font-size:calc(14px*var(--fs));line-height:1.35;margin-top:6px;text-shadow:0 1px 4px rgba(0,0,0,.7)">Mahankal ko bihana. Kathmandu waking up.</div>
    <div style="display:flex;align-items:center;gap:6px;margin-top:10px;font-size:calc(13px*var(--fs));opacity:.95">
      ${icon('music-notes', 14)}<span style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis">Original audio · aayush</span>
    </div>
  </div>
  ${nav(v, 1)}`;
}

// --------------------------------------------------------------- CHATS ----
const convo = (letter, i, name, preview, time, unread, last) => `<div class="row ${last ? '' : 'flat'}">
  <div style="position:relative">${avatar(letter, i, 48)}</div>
  <div class="grow"><div class="rt">${name}</div><div class="rs">${preview}</div></div>
  <div class="rmeta"><span>${time}</span>${unread ? `<span class="unread">${unread}</span>` : ''}</div>
</div>`;

export function chats(v, { state = 'normal', unread = 4 } = {}) {
  const hdr = v === 'before'
    ? headerFlat({
      center: '<span class="title19">Chats</span>',
      right: `<span class="btn">${icon('note-pencil', 22)}</span>`,
    })
    : headerFloat({
      left: '<span style="font-size:calc(19px*var(--fs));font-weight:700;letter-spacing:-.3px" class="txtsh">Chats</span>',
      right: `<span class="btn">${icon('magnifying-glass', 21)}</span><span class="btn">${icon('note-pencil', 21)}</span>`,
      pad: '5px 6px 5px 16px',
    });
  const top = v === 'before' ? 100 : 108;
  const list = state === 'empty' ? `<div class="empty">
      <div class="ic">${icon('chats-circle', 30)}</div>
      <div class="et">No chats yet</div>
      <div class="eh">Search for someone and say hello.</div>
      <span class="obtn" style="margin-top:6px">${icon('magnifying-glass', 17)}Find people</span>
    </div>`
    : `<div style="padding-top:4px">
      ${convo('S', 1, 'Sneha Gurung', 'Jam na. 1 baje?', '12:09', 2)}
      ${convo('A', 2, 'Aayush Shrestha', 'Photo: Patan, bihana', '11:42', 0)}
      ${convo('P', 3, 'Prakriti Rai', 'Hajur, bholi bhetaum.', 'Yesterday', 0)}
      ${convo('B', 4, 'Bikash Thapa', 'Voice message', 'Yesterday', 1)}
      ${convo('N', 5, 'Nepal Trekkers', 'Ramesh: Koshi ko photo hala na', 'Mon', 0)}
      ${convo('M', 0, 'Maya Shrestha', 'Thank you dai', 'Sun', 0)}
      ${convo('R', 5, 'Ramesh Karki', 'Bholi bhetaum hola', 'Sat', 0)}
      ${convo('S', 1, 'Sanjaal Tester', 'Build 2024 installed', 'Sat', 0)}
      ${convo('B', 4, 'Bikash Thapa', 'Momo khana jam na', 'Fri', 3)}
      ${convo('P', 3, 'Prakriti Rai', 'Photo patha', 'Fri', 0, true)}
    </div>`;
  return `${hdr}<div style="position:absolute;top:${top}px;left:0;right:0;bottom:0;overflow:hidden">${list}</div>${nav(v, 2, unread)}`;
}

// ---------------------------------------------------------------- CHAT ----
export function chat(v, { theme = 'dark' } = {}) {
  const hdr = v === 'before'
    ? `<div class="hdr-flat"><div class="bar center">
        <div style="position:absolute;left:12px;display:flex;align-items:center;gap:8px">${avatar('S', 1, 32)}</div>
        <div style="text-align:center"><div style="font-size:calc(16px*var(--fs));font-weight:700;letter-spacing:-.2px">Sneha Gurung</div>
        <div style="font-size:calc(11.5px*var(--fs));color:var(--ink2);margin-top:1px">Active now</div></div>
        <div style="position:absolute;right:4px;display:flex">
          <span class="btn" style="width:40px;height:40px">${icon('phone', 22)}</span>
          <span class="btn" style="width:40px;height:40px">${icon('video-camera', 22)}</span>
        </div></div></div>`
    : headerFloat({
      left: `${avatar('S', 1, 34)}<div><div style="font-size:calc(15.5px*var(--fs));font-weight:700;letter-spacing:-.2px">Sneha Gurung</div>
        <div style="font-size:calc(11.5px*var(--fs));color:var(--ink2);margin-top:1px">Active now</div></div>`,
      right: `<span class="btn">${icon('phone', 21)}</span><span class="btn">${icon('video-camera', 21)}</span>`,
      pad: '6px 6px 6px 8px',
    });
  const top = v === 'before' ? 108 : 116;
  const msgs = [
    { who: 'them', text: 'Sanjaal ma post gareko dekhye. Patan ko photo ramro chha.', t: '12:04' },
    { who: 'me', text: 'Ho ni. Bihana 5 baje gako, ek jana pani thiyena.', t: '12:06' },
    { who: 'them', text: 'Photo patha na', t: '12:06' },
    { who: 'me', photo: 'assets/mahankal.jpg', t: '12:07' },
    { who: 'them', text: 'Wow. Yo ta postcard jasto chha.', t: '12:07' },
    { who: 'me', text: 'Bhok lagyo? Momo khana jam', t: '12:08' },
    { who: 'them', text: 'Jam na. 1 baje?', t: '12:09' },
  ];
  const body = msgs.map(m => m.photo
    ? `<div class="msgrow"><div class="msg me" style="padding:4px 4px 6px"><span class="photo"><img src="${m.photo}"></span><span class="t" style="padding:2px 6px 0">${m.t}</span></div></div>`
    : `<div class="msgrow"><div class="msg ${m.who}">${m.text}<span class="t">${m.t}</span></div></div>`).join('');
  const composer = v === 'before'
    ? `<div class="composer"><span class="cb">${icon('image', 24)}</span><div class="field">Message</div>
       <span class="cb">${icon('microphone', 24)}</span><span class="send">${icon('paper-plane-tilt-fill', 20)}</span></div>`
    : `<div class="composer composer-glass glass">
       <span class="cb" style="position:relative;z-index:2">${icon('image', 22)}</span>
       <div class="field" style="position:relative;z-index:2">Message</div>
       <span class="cb" style="position:relative;z-index:2">${icon('microphone', 22)}</span>
       <span class="send" style="position:relative;z-index:2">${icon('paper-plane-tilt-fill', 18)}</span></div>`;
  return `${hdr}<div style="position:absolute;top:${top}px;left:0;right:0;bottom:0;overflow:hidden">
    <div style="padding:6px 0 130px"><div class="daysep">Today 12:04</div>${body}</div></div>${composer}`;
}
