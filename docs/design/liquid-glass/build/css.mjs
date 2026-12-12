export const css = String.raw`
*{box-sizing:border-box;margin:0;padding:0}
@font-face{font-family:Inter;src:url(assets/inter.woff2) format('woff2');font-weight:300 900;font-style:normal}
@font-face{font-family:NotoDev;src:url(assets/NotoSansDevanagari.ttf) format('truetype');font-weight:100 900}
html,body{background:#000}
body{width:393px;height:852px;overflow:hidden;font-family:Inter,sans-serif;-webkit-font-smoothing:antialiased;
  color:var(--ink);font-feature-settings:'tnum' 1}
:root{--fs:1;--ink:#F5F5F4;--ink2:#9A9AA0;--ink3:#6E6E75;--line:#2A2A2D;--card:#141416;--card2:#1C1C1E;--card3:#2C2C30;
  --accent:#FF5468;--red:#B3122B;--bg:#000;--onred:#fff;--scrim:rgba(11,11,12,.86);--hair:rgba(255,255,255,.075);
  --glassbg:rgba(10,10,12,.34);--glassline:rgba(255,255,255,.14);--seg:rgba(0,0,0,.30);--segthumb:rgba(255,255,255,.10)}
.light{--fs:1;--ink:#0B0B0C;--ink2:#5F636A;--ink3:#8A8E95;--line:#DCDDE0;--card:#F5F5F5;--card2:#F0F1F3;--card3:#E9EBEE;
  --accent:#B3122B;--red:#B3122B;--bg:#fff;--onred:#fff;--scrim:rgba(255,255,255,.86);--hair:rgba(0,0,0,.07);
  --glassbg:rgba(255,255,255,.52);--glassline:rgba(255,255,255,.75);--seg:rgba(0,0,0,.05);--segthumb:rgba(255,255,255,.92)}
.phone{position:relative;width:393px;height:852px;background:var(--bg);overflow:hidden}
.ico{display:inline-flex;line-height:0}
.ico svg{display:block}
.av{display:inline-flex;align-items:center;justify-content:center;border-radius:50%;color:#fff;font-weight:700;flex:0 0 auto}
.ne{font-family:NotoDev,Inter,sans-serif}

/* contrast / reduced-transparency fallback */
.fallback .glass{background:#0A0A0B;backdrop-filter:none;-webkit-backdrop-filter:none;border:.5px solid rgba(255,255,255,.30);box-shadow:none}
.fallback.light .glass{background:#fff;border-color:rgba(0,0,0,.30)}
.fallback .glass::before{background:none}
.fallback .glass::after{background:none}
.fallback .nav-flat{background:#0A0A0B;backdrop-filter:none;-webkit-backdrop-filter:none;border:.8px solid rgba(255,255,255,.30);box-shadow:none}
.fallback.light .nav-flat{background:#fff;border-color:rgba(0,0,0,.30)}
.fallback .hdr-flat{background:#0A0A0B;backdrop-filter:none;-webkit-backdrop-filter:none}
.fallback.light .hdr-flat{background:#fff}
.fallback .composer-glass .field{background:rgba(0,0,0,.45)}

.contrast .glass{background:#0A0A0B;backdrop-filter:none;-webkit-backdrop-filter:none;border:1px solid rgba(255,255,255,.30);box-shadow:none}
.contrast.light .glass{background:#fff;border-color:rgba(0,0,0,.30)}
.contrast .glass::before,.contrast .glass::after{background:none}
.contrast .nav-flat{background:#0A0A0B;backdrop-filter:none;-webkit-backdrop-filter:none;border:1px solid rgba(255,255,255,.30);box-shadow:none}
.contrast.light .nav-flat{background:#fff;border-color:rgba(0,0,0,.30)}

/* success toast (how the app confirms: a floating snackbar) */
.toast{position:absolute;left:16px;right:16px;bottom:96px;z-index:70;border-radius:14px;padding:13px 16px;
  display:flex;align-items:center;gap:10px;font-size:calc(14px*var(--fs));font-weight:600;
  background:var(--ink);color:var(--bg);box-shadow:0 10px 28px rgba(0,0,0,.45)}
.light .toast{box-shadow:0 10px 28px rgba(0,0,0,.18)}

/* status bar */
.statusbar{position:absolute;top:0;left:0;right:0;height:44px;display:flex;align-items:center;justify-content:space-between;
  padding:0 24px;z-index:60;color:var(--ink)}
.clock{font-size:calc(15px*var(--fs));font-weight:600;letter-spacing:-.2px}
.sbright{display:flex;align-items:center;gap:6px}
.bars{display:flex;align-items:flex-end;gap:1.5px;height:11px}
.bars i{width:3px;background:currentColor;border-radius:1px;display:block}
.bars i:nth-child(1){height:4px}.bars i:nth-child(2){height:6px}.bars i:nth-child(3){height:8.5px}.bars i:nth-child(4){height:11px;opacity:.35}
.wifi{display:flex;align-items:center;opacity:.95}
.batt{width:24px;height:12px;border:1.2px solid currentColor;border-radius:3.5px;padding:1.6px;opacity:.9}
.batt span{display:block;height:100%;width:72%;background:currentColor;border-radius:1.5px}

/* BEFORE: full-bleed blurred header */
.hdr-flat{position:absolute;top:44px;left:0;right:0;z-index:40;background:var(--scrim);
  backdrop-filter:blur(20px) saturate(1.2);-webkit-backdrop-filter:blur(20px) saturate(1.2);border-bottom:.5px solid var(--line)}
.hdr-flat .bar{height:56px;display:flex;align-items:center;justify-content:space-between;padding:0 4px 0 16px}
.hdr-flat .bar.center{justify-content:center;position:relative;padding:0 4px}
.wordmark{font-size:calc(28px*var(--fs));font-weight:800;letter-spacing:-1.6px;color:var(--accent);line-height:1}
.title19{font-size:calc(19px*var(--fs));font-weight:700;letter-spacing:-.3px}
.hdr-actions{display:flex;align-items:center}
.btn{width:44px;height:44px;display:flex;align-items:center;justify-content:center;color:var(--ink);position:relative}
.tabs{height:44px;display:flex;align-items:center;justify-content:center;gap:28px}
.tab{font-size:calc(16px*var(--fs));font-weight:500;color:var(--ink2);position:relative;height:44px;display:flex;align-items:center}
.tab.on{font-weight:700;color:var(--ink)}
.tab.on::after{content:'';position:absolute;bottom:0;left:50%;transform:translateX(-50%);width:28px;height:3px;border-radius:999px;background:var(--red)}

/* AFTER: floating glass shells */
.aurora{display:none}
.glass{background:var(--glassbg);backdrop-filter:blur(30px) saturate(1.8);-webkit-backdrop-filter:blur(30px) saturate(1.8);
  border:.5px solid var(--glassline);position:relative;overflow:hidden;box-shadow:0 18px 40px rgba(0,0,0,.28)}
.glass::before{content:'';position:absolute;left:14%;right:14%;top:0;height:1px;
  background:linear-gradient(90deg,rgba(255,255,255,0),rgba(255,255,255,.62),rgba(255,255,255,0))}
.light .glass::before{background:linear-gradient(90deg,rgba(255,255,255,0),rgba(255,255,255,.95),rgba(255,255,255,0))}
.glass::after{content:'';position:absolute;inset:0;pointer-events:none;
  background:
    radial-gradient(120% 140% at 100% 0%, rgba(255,84,104,.18) 0%, rgba(255,84,104,.05) 38%, rgba(255,84,104,0) 70%),
    radial-gradient(120% 140% at 0% 0%, rgba(64,52,186,.10) 0%, rgba(64,52,186,0) 60%),
    linear-gradient(180deg,rgba(255,255,255,.07),rgba(255,255,255,0) 42%,rgba(0,0,0,.06))}
.light .glass::after{background:
    radial-gradient(120% 140% at 100% 0%, rgba(179,18,43,.10) 0%, rgba(179,18,43,.03) 38%, rgba(179,18,43,0) 70%),
    radial-gradient(120% 140% at 0% 0%, rgba(64,52,186,.05) 0%, rgba(64,52,186,0) 60%),
    linear-gradient(180deg,rgba(255,255,255,.35),rgba(255,255,255,0) 42%,rgba(0,0,0,.02))}
.hdr-float{position:absolute;top:52px;left:12px;right:12px;z-index:40;border-radius:26px;padding:6px 6px 8px}
.hdr-float .bar{height:44px;display:flex;align-items:center;justify-content:space-between;padding:0 2px 0 12px;position:relative;z-index:2}
.hdr-float .wordmark{font-size:calc(25px*var(--fs));letter-spacing:-1.4px}
.hdr-float .btn{width:38px;height:38px;border-radius:19px}
.seg{position:relative;z-index:2;height:32px;border-radius:10px;background:var(--seg);
  display:flex;align-items:center;padding:2px;border:.5px solid rgba(255,255,255,.05)}
.light .seg{border-color:rgba(0,0,0,.04)}
.seg .opt{flex:1;height:28px;display:flex;align-items:center;justify-content:center;font-size:calc(13px*var(--fs));font-weight:500;color:var(--ink2);border-radius:8px;letter-spacing:-.1px}
.seg .opt.on{background:var(--segthumb);color:var(--ink);font-weight:700;box-shadow:inset 0 .5px 0 rgba(255,255,255,.16),0 2px 6px rgba(0,0,0,.18)}
.seg.mt{margin:4px 4px 0}
.txtsh{text-shadow:0 .5px 2px rgba(0,0,0,.45)}
.light .txtsh{text-shadow:0 .5px 2px rgba(255,255,255,.5)}

/* stories */
.stories{display:flex;gap:12px;padding:0 15px;height:92px;align-items:center;overflow:hidden}
.story{width:62px;display:flex;flex-direction:column;align-items:center;gap:5px;flex:0 0 auto}
.ringwrap{position:relative;width:62px;height:62px}
.ring{width:62px;height:62px;border-radius:50%;padding:2.5px;display:flex;align-items:center;justify-content:center}
.ring.unseen{background:linear-gradient(150deg,var(--red),var(--accent))}
.ring.seen{background:var(--line)}
.ring .inner{border-radius:50%;padding:2px;background:var(--bg);display:flex}
.storylabel{font-size:calc(11px*var(--fs));letter-spacing:-.1px;color:var(--ink);max-width:64px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.storylabel.dim{color:var(--ink2)}
.plus{position:absolute;right:-2px;bottom:-2px;width:20px;height:20px;border-radius:50%;background:var(--red);
  border:2px solid var(--bg);display:flex;align-items:center;justify-content:center;color:#fff}

/* post */
.posthead{display:flex;align-items:center;gap:10px;padding:8px 12px 8px 16px}
.postname{font-size:calc(15px*var(--fs));font-weight:700;letter-spacing:-.2px;line-height:1.2}
.postmeta{font-size:calc(12px*var(--fs));color:var(--ink2);letter-spacing:-.05px;margin-top:1px}
.dots{margin-left:auto;color:var(--ink2);display:flex;width:32px;height:32px;align-items:center;justify-content:center}
.media{position:relative;overflow:hidden}
.media img{width:100%;height:100%;object-fit:cover;display:block}
.media .grad{position:absolute;inset:0;background:linear-gradient(180deg,rgba(0,0,0,.28),rgba(0,0,0,0) 30%,rgba(0,0,0,0) 70%,rgba(0,0,0,.22))}
.actions{display:flex;align-items:center;padding:6px 6px 2px 6px}
.act{display:flex;align-items:center;gap:6px;height:40px;padding:0 10px;color:var(--ink);font-size:calc(13px*var(--fs));font-weight:600}
.act.right{margin-left:auto;padding:0 8px}
.act.locked{color:var(--ink2)}
.likes{padding:0 16px;font-size:calc(14px*var(--fs));font-weight:700;letter-spacing:-.1px}
.caption{padding:2px 16px 0;font-size:calc(14px*var(--fs));line-height:1.34;letter-spacing:-.15px;color:var(--ink)}
.caption b{font-weight:700}
.divider{height:.5px;background:var(--line);margin:0 16px;opacity:.7}

/* nav */
.navwrap{position:absolute;left:0;right:0;bottom:0;z-index:50;display:flex;justify-content:center;padding-bottom:26px}
.nav{width:calc(100% - 28px);height:62px;border-radius:32px;display:flex;align-items:center;padding:0 6px}
/* badge room: 10px headroom at normal text, a 30px band above the icons at large text */
.after .nav.hasbadge{height:78px}
.nav-flat{background:rgba(0,0,0,.38);backdrop-filter:blur(22px) saturate(1.4);-webkit-backdrop-filter:blur(22px) saturate(1.4);
  border:.8px solid rgba(255,255,255,.14);
  box-shadow:inset 0 1px 0 rgba(255,255,255,.10),inset 0 0 0 1px rgba(255,255,255,.06),0 14px 34px rgba(0,0,0,.5)}
.light .nav-flat{background:rgba(255,255,255,.62);border-color:rgba(0,0,0,.08);
  box-shadow:inset 0 1px 0 rgba(255,255,255,.9),0 10px 26px rgba(0,0,0,.14)}
.bigtext.after .nav.hasbadge{height:108px}
.nav-glass{width:calc(100% - 32px);
  box-shadow:0 20px 44px rgba(0,0,0,.45),inset 0 .5px 0 rgba(255,255,255,.22)}
.navitem{flex:1;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:2px;color:var(--ink2);position:relative}
.navitem .navicon{position:relative;display:flex;line-height:0}
.bigtext.after .hasbadge .navicon{padding-top:34px}
.bigtext.after .hasbadge .badge{top:calc((34px - 16px*min(var(--fs),1.3))/2);left:50%;right:auto;transform:translateX(-50%)}
.after .badge{top:-4px;right:-10px;min-width:calc(16px*min(var(--fs),1.3));height:calc(16px*min(var(--fs),1.3));font-size:calc(10px*min(var(--fs),1.3))}
.navitem .dot{width:4px;height:4px;border-radius:50%;background:transparent;margin-top:1px}
.navitem .navlabel{font-size:min(calc(12px*var(--fs)),17px);font-weight:700;line-height:1.1;margin-top:1px}
.before .navitem .navlabel{font-size:calc(10px*var(--fs));font-weight:500}
.before .nav{height:62px;border-radius:32px}
.navitem.on{color:var(--ink)}
.navitem.on .navlabel{font-weight:700}
.navitem.on .dot{background:var(--red)}
.badge{position:absolute;top:-5px;right:-8px;min-width:16px;height:16px;border-radius:9px;background:var(--red);color:#fff;
  font-size:calc(10px*var(--fs));font-weight:700;display:flex;align-items:center;justify-content:center;padding:0 4px;border:1.5px solid rgba(0,0,0,.55)}
.homebar{position:absolute;bottom:8px;left:50%;transform:translateX(-50%);width:110px;height:4px;border-radius:3px;background:rgba(255,255,255,.32);z-index:55}
.light .homebar{background:rgba(0,0,0,.22)}

/* chat */
.msg{max-width:75%;padding:9px 14px;border-radius:20px;font-size:calc(15px*var(--fs));line-height:1.34;letter-spacing:-.15px;position:relative}
.msg.them{background:var(--card3);color:var(--ink);border-bottom-left-radius:5px;margin-right:auto}
.msg.me{background:var(--red);color:#fff;border-bottom-right-radius:5px;margin-left:auto}
.msg .t{font-size:calc(11px*var(--fs));margin-top:3px;display:block;opacity:.72;font-weight:500}
.msgrow{display:flex;padding:0 14px;margin-top:3px}
.daysep{text-align:center;font-size:calc(11px*var(--fs));color:var(--ink3);font-weight:600;margin:6px 0 12px;letter-spacing:.2px}
.photo{width:220px;border-radius:14px;overflow:hidden;display:block}
.photo img{width:100%;height:150px;object-fit:cover;display:block}
.after .msg.them{background:rgba(255,255,255,.055);border:.5px solid rgba(255,255,255,.075);border-bottom-left-radius:6px;box-shadow:inset 0 .5px 0 rgba(255,255,255,.06)}
.light.after .msg.them{background:#fff;border-color:rgba(0,0,0,.06);box-shadow:0 1px 2px rgba(0,0,0,.05)}
.after .msg.me{border-bottom-right-radius:6px;box-shadow:inset 0 .5px 0 rgba(255,255,255,.16),0 6px 16px rgba(140,10,30,.35)}
.composer{position:absolute;left:0;right:0;bottom:0;padding:8px 8px 26px;display:flex;align-items:flex-end;gap:6px;z-index:30}
.composer .field{flex:1;height:44px;border-radius:24px;background:var(--card2);display:flex;align-items:center;padding:0 18px;color:var(--ink3);font-size:calc(15px*var(--fs));letter-spacing:-.1px}
.composer .cb{width:40px;height:40px;display:flex;align-items:center;justify-content:center;color:var(--ink)}
.send{width:40px;height:40px;border-radius:50%;background:var(--red);display:flex;align-items:center;justify-content:center;color:#fff}
.composer-glass{border-radius:26px;padding:7px;left:12px;right:12px;bottom:22px;display:flex;align-items:center;gap:4px}
.composer-glass .field{height:40px;border-radius:14px;background:rgba(0,0,0,.34);border:.5px solid rgba(255,255,255,.06)}
.light .composer-glass .field{background:rgba(0,0,0,.045);border-color:rgba(0,0,0,.05)}
.composer-glass .send{width:36px;height:36px}
.composer-glass .cb{width:36px;height:36px}

/* lists */
.row{display:flex;align-items:center;gap:12px;padding:9px 16px}
.row .grow{flex:1;min-width:0}
.row .rt{font-size:calc(16px*var(--fs));font-weight:600;letter-spacing:-.2px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.row .rs{font-size:calc(12.5px*var(--fs));color:var(--ink2);white-space:nowrap;overflow:hidden;text-overflow:ellipsis;margin-top:2px}
.row .rmeta{font-size:calc(11.5px*var(--fs));color:var(--ink2);text-align:right;display:flex;flex-direction:column;align-items:flex-end;gap:4px}
.row .unread{min-width:20px;height:20px;border-radius:10px;background:var(--red);color:#fff;font-size:calc(11px*var(--fs));font-weight:700;
  display:flex;align-items:center;justify-content:center;padding:0 5px}
.row.flat{border-bottom:.5px solid var(--line)}
.card{background:var(--card);border-radius:14px;border:.5px solid var(--hair)}
.sectitle{font-size:calc(12px*var(--fs));font-weight:700;letter-spacing:.2px;color:var(--ink2);padding:0 20px;margin:16px 0 8px;text-transform:uppercase}
.grp{background:var(--card);border-radius:14px;border:.5px solid var(--hair);margin:0 16px;overflow:hidden}
.grp .row{border-bottom:.5px solid var(--hair);padding:11px 14px}
.grp .row:last-child{border-bottom:none}
.center{text-align:center}
.empty{padding:0 32px;display:flex;flex-direction:column;align-items:center;justify-content:center;height:100%;gap:10px}
.empty .ic{width:68px;height:68px;border-radius:50%;background:var(--card2);display:flex;align-items:center;justify-content:center;color:var(--ink2)}
.empty .et{font-size:calc(17px*var(--fs));font-weight:700;letter-spacing:-.3px}
.empty .eh{font-size:calc(14px*var(--fs));color:var(--ink2);line-height:1.4;text-align:center}
.obtn{height:40px;padding:0 18px;border-radius:14px;background:var(--card2);color:var(--ink);font-size:calc(14px*var(--fs));font-weight:600;
  display:inline-flex;align-items:center;gap:7px}
.obtn.glassbtn{background:rgba(255,255,255,.10);border:.5px solid rgba(255,255,255,.16);box-shadow:inset 0 .5px 0 rgba(255,255,255,.20)}
.light .obtn.glassbtn{background:rgba(255,255,255,.9);border-color:rgba(0,0,0,.08);box-shadow:0 1px 3px rgba(0,0,0,.08)}
.fbtn{height:48px;padding:0 22px;border-radius:14px;background:var(--red);color:#fff;font-size:calc(15px*var(--fs));font-weight:700;
  display:inline-flex;align-items:center;justify-content:center;gap:8px}
.spinner{width:26px;height:26px;border-radius:50%;border:2.5px solid var(--line);border-top-color:var(--accent);animation:none}
.skel{background:var(--card);border-radius:10px}
.pill{height:26px;padding:0 10px;border-radius:20px;background:var(--card3);display:inline-flex;align-items:center;gap:6px;font-size:calc(12px*var(--fs));font-weight:700}
.note{display:flex;gap:10px;padding:10px 12px;border-radius:14px;background:var(--card3);font-size:calc(12px*var(--fs));line-height:1.35;color:var(--ink2)}
.err{color:#FF7A75}
.light .err{color:#B3261E}
.big{font-size:calc(56px*var(--fs));font-weight:800;letter-spacing:-2.4px;line-height:1}
.h1{font-size:calc(24px*var(--fs));font-weight:700;letter-spacing:-.5px;line-height:1.25}
.h2{font-size:calc(18px*var(--fs));font-weight:700;letter-spacing:-.3px}
.body{font-size:calc(15.5px*var(--fs));line-height:1.4;letter-spacing:-.15px}
.small{font-size:calc(12.5px*var(--fs));color:var(--ink2);line-height:1.4}
.sheet{position:absolute;left:0;right:0;bottom:0;background:var(--bg);border-radius:28px 28px 0 0;border-top:.5px solid var(--line);
  padding:10px 0 26px;z-index:45;box-shadow:0 -20px 60px rgba(0,0,0,.45)}
.handle{width:36px;height:4px;border-radius:2px;background:var(--line);margin:0 auto 12px}
.giftgrid{display:grid;grid-template-columns:repeat(3,1fr);gap:10px;padding:0 18px}
.giftcell{background:var(--card);border:.5px solid var(--hair);border-radius:14px;padding:12px 6px;text-align:center}
.giftcell .gn{font-size:calc(12px*var(--fs));font-weight:600;margin-top:6px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.giftcell .gc{font-size:calc(12px*var(--fs));font-weight:700;color:var(--ink2);margin-top:3px;display:flex;align-items:center;justify-content:center;gap:4px}
.bigtext{--fs:1.3}
.bigtext .nav{height:74px}
.bigtext .nav-glass{height:74px}
.bigtext .media{height:300px !important}
.bigtext .hdr-float .bar{height:auto;min-height:44px;padding-top:5px;padding-bottom:5px}
.bigtext .hdr-flat .bar{height:auto;min-height:56px;padding-top:6px;padding-bottom:6px}
.bigtext .nav{height:auto;min-height:62px;padding-top:7px;padding-bottom:7px}
.bigtext .seg{height:auto;min-height:32px;padding:3px 2px}
.bigtext .seg .opt{height:auto;min-height:28px}
.bigtext .row{padding-top:11px;padding-bottom:11px}
.bigtext .msg{max-width:82%}
.bigtext .big{font-size:calc(56px*var(--fs))}
.bigtext .composer .field{height:auto;min-height:44px;padding-top:9px;padding-bottom:9px}
.bigtext .obtn,.bigtext .fbtn{height:auto;min-height:44px;padding-top:10px;padding-bottom:10px}
.bigtext .navlabel,.bigtext .row .rs{font-size:calc(12.5px*var(--fs))}
`;
