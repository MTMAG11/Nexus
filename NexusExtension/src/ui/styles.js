// One stylesheet for every Nexus screen (the app page, the popup and the in-page panels). It only reads the
// --nx-* variables, so a theme changes all of them at once. Colors are never the only signal, focus is always
// visible, and motion is off when the system asks for less.
(function (root) {
  'use strict';
  const CSS = `
:host,.nx{all:initial}
.nx,.nx *{box-sizing:border-box}
.nx{display:block;font-synthesis:style;font-family:var(--nx-font);font-weight:var(--nx-body-weight,400);letter-spacing:var(--nx-tracking,0);font-size:calc(13px*var(--nx-font-scale,1));line-height:1.45;color:var(--nx-text);background:var(--nx-bg);--s:calc(var(--nx-space,1)*.9);position:relative}
.nx h1,.nx h2,.nx h3,.nx p,.nx ul,.nx ol,.nx dl,.nx dd{margin:0;padding:0}
.nx ul,.nx ol{list-style:none}
.nx h1,.nx h2,.nx h3{font-family:var(--nx-head-font,var(--nx-font))}
.nx h1{font-size:1.68em;font-weight:var(--nx-head-weight,500);letter-spacing:calc(var(--nx-tracking,0em) - .008em);line-height:1.25;padding-top:1px}.nx h2{font-size:1.2em;font-weight:var(--nx-head-weight,500);line-height:1.3}.nx h3{font-size:1.02em;font-weight:var(--nx-head-weight,500);line-height:1.35}.nx b,.nx strong{font-weight:500}
.nx a{color:var(--nx-link,var(--nx-accent));text-decoration:underline;text-decoration-thickness:1px;text-underline-offset:3px}
.nx button,.nx input,.nx select,.nx textarea{font:inherit;color:inherit}
.nx :focus-visible{outline:2px solid var(--nx-accent);outline-offset:2px}
.nx .muted{color:var(--nx-text-muted)}.nx .small{font-size:.85em}
.nx .row{display:flex;gap:calc(8px*var(--s));align-items:center;flex-wrap:wrap}
.nx .bigcode.digits{font-size:2.6em;letter-spacing:.06em;text-align:center}.nx label.row:has(>input[type=radio],>input[type=checkbox]){flex-wrap:nowrap}.nx label.row>input[type=radio],.nx label.row>input[type=checkbox]{flex:none;width:auto}
.nx .row.between{justify-content:space-between}
.nx .stack>*+*{margin-top:calc(10px*var(--s))}
.nx .grid{display:grid;gap:calc(14px*var(--s));grid-template-columns:repeat(auto-fill,minmax(var(--nx-card-min,250px),1fr))}
/* navigation: a column of signs; what it is called is under it */
.nx .shell{display:grid;grid-template-columns:92px minmax(0,1fr);min-height:100vh}
.nx .side{background:var(--nx-sidebar);color:var(--nx-sidebar-text);position:sticky;top:0;height:100vh;display:flex;flex-direction:column;align-items:center;gap:3px;padding:20px 0 16px;isolation:isolate;overflow:hidden auto;scrollbar-width:none;z-index:3}
.nx .side a,.nx .side button.navbtn{position:relative;flex:none;width:76px;padding:8px 0 6px;display:flex;flex-direction:column;align-items:center;gap:5px;font-size:.82em;line-height:1.2;border:0;border-radius:var(--r);background:none;color:inherit;text-decoration:none;text-align:center;cursor:pointer;opacity:.9;transition:opacity .15s,background .15s}
.nx .side .ni{display:grid;place-items:center;width:20px;height:20px}
.nx .side a:hover,.nx .side button.navbtn:hover{opacity:1;background:color-mix(in srgb,var(--nx-sidebar-text) 9%,transparent)}
.nx .side a[aria-current=page],.nx .side .navbtn[aria-expanded=true]{opacity:1;background:var(--nx-nav-active)}.nx .side a[aria-current=page] .ni{color:var(--nx-mark,var(--nx-accent))}
.nx .navcount{position:absolute;top:3px;right:12px;min-width:17px;padding:0 4px;border-radius:99px;font-style:normal;font-size:.84em;line-height:17px;font-variant-numeric:tabular-nums;background:color-mix(in srgb,var(--nx-sidebar-text) 16%,var(--nx-sidebar))}
.nx .brand{display:grid;place-items:center;flex:none;margin:0 0 16px}.nx .brand>span:last-child{display:none}
.nx .side h3{display:none}.nx .side .pins{display:flex;flex-direction:column;align-items:center;gap:1px;margin-top:8px;padding-top:9px;border-top:1px solid color-mix(in srgb,var(--nx-sidebar-text) 16%,transparent)}
.nx .side .pins a>span:last-child{max-width:72px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.nx .side .foot{margin:auto 0 0;padding-top:10px;display:flex;flex-direction:column;align-items:center;gap:3px}
.nx .behind{position:absolute;inset:0;width:100%;height:100%;z-index:-1;opacity:.62;pointer-events:none;-webkit-mask-image:linear-gradient(transparent 38%,#000 72%,#0006 86%);mask-image:linear-gradient(transparent 38%,#000 72%,#0006 86%)}.nx[data-nx-base=light] .behind{opacity:.38}
.nx[data-nx-tone=art] .side .foot,.nx[data-nx-tone=art] .rail .ritem:nth-last-child(-n+3){text-shadow:0 0 8px var(--nx-sidebar),0 0 3px var(--nx-sidebar)}
.nx .shell.nav-wide{grid-template-columns:var(--nx-nav-w,192px) minmax(0,1fr)}.nx .nav-wide .side{align-items:stretch;padding:20px 12px 16px;gap:2px}.nx .nav-wide .side a,.nx .nav-wide .side button.navbtn{width:100%;flex-direction:row;gap:11px;padding:calc(8px*var(--s)) 11px;font-size:1em;text-align:left}
.nx .nav-wide .navcount{position:static;margin-left:auto;line-height:19px}.nx .nav-wide .brand{display:flex;gap:10px;align-items:center;justify-content:flex-start;padding:0 11px}.nx .nav-wide .brand>span:last-child{display:inline}.nx .nav-wide .side .pins{align-items:stretch}.nx .nav-wide .side .pins a>span:last-child{max-width:none}.nx .nav-wide .side .foot{align-items:stretch}
.nx .shell.nav-compact{grid-template-columns:60px minmax(0,1fr)}.nx .shell.nav-float{grid-template-columns:94px minmax(0,1fr)}
.nx :is(.nav-compact,.nav-float) .side a>span:not(.ni):not(.dot),.nx :is(.nav-compact,.nav-float) .side .navbtn>span:not(.ni){position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0)}.nx :is(.nav-compact,.nav-float) .side :is(a,.navbtn){width:42px;padding:11px 0}.nx :is(.nav-compact,.nav-float) .navcount{top:2px;right:0}
.nx .nav-float .side{top:16px;margin:16px 0 16px 16px;width:62px;height:min(calc(100vh - 32px),680px);border-radius:max(min(var(--rl),26px),4px);box-shadow:0 8px 26px -10px color-mix(in srgb,var(--nx-text) 34%,transparent),0 0 0 1px var(--nx-border)}
.nx .shell.nav-top{grid-template-columns:minmax(0,1fr);grid-template-rows:auto 1fr}.nx .nav-top .side{height:auto;min-height:56px;flex-direction:row;flex-wrap:wrap;padding:6px 40px;gap:2px;overflow:visible}.nx .nav-top .brand{margin:0 16px 0 0}.nx .nav-top .side :is(a,.navbtn){width:auto;flex-direction:row;gap:7px;padding:8px 12px;font-size:.96em}.nx .nav-top .navcount{position:static}.nx .nav-top .side .ni,.nx .nav-top .side .ni svg{width:17px;height:17px}
.nx .nav-top .side .pins{flex-direction:row;margin:0;padding:0 0 0 6px;border:0;border-left:1px solid color-mix(in srgb,var(--nx-sidebar-text) 16%,transparent)}.nx .nav-top .side .foot{margin:0 0 0 auto;padding:0;flex-direction:row}.nx .nav-top .main{margin:0 auto}.nx .nav-top .behind{-webkit-mask-image:linear-gradient(90deg,#0003,#0003 60%,#000);mask-image:linear-gradient(90deg,#0003,#0003 60%,#000);object-fit:cover}
.nx .shell.nav-hidden{grid-template-columns:minmax(0,1fr)}.nx .shell.nav-hidden .main{padding-top:60px;margin:0 auto}.nx .shell.nav-hidden .side{position:fixed;left:0;top:0;bottom:0;width:92px;z-index:30;padding-top:60px;box-shadow:0 0 30px rgba(0,0,0,.35)}
.nx .menutoggle{position:fixed;left:12px;top:12px;z-index:31}.nx .menutoggle.floating{position:static;box-shadow:0 2px 10px rgba(0,0,0,.3)}
.nx .newline{display:flex;gap:6px 12px;align-items:center;flex-wrap:wrap;font-size:.9em;border:1px solid color-mix(in srgb,var(--nx-accent) 40%,var(--nx-border));background:color-mix(in srgb,var(--nx-accent) 9%,var(--nx-surface));border-radius:var(--rl);padding:6px 8px 6px 14px;margin-bottom:calc(14px*var(--s))}
.nx .newline>span{flex:1 1 240px;min-width:0}.nx .newline.reply{animation:nxsettle .42s cubic-bezier(.2,.8,.2,1)}.nx .newline.reply .ico{flex:none;color:var(--nx-accent)}.nx .newline.reply>span{white-space:pre-line;overflow-wrap:anywhere}.nx .newline.reply small{display:block}
/* Workspace: the tools you keep */
.nx .toolrow{display:flex;gap:13px;align-items:center;padding:calc(10px*var(--s)) 0;cursor:pointer}
.nx .toolrow+.toolrow{border-top:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent)}
.nx .toolrow .ti{width:34px;height:34px;border-radius:var(--r);display:grid;place-items:center;flex:none;background:var(--nx-surface2);color:var(--nx-text-muted)}
.nx .toolrow.on .ti{background:color-mix(in srgb,var(--nx-accent) 18%,var(--nx-surface));color:var(--nx-accent)}
.nx .toolrow .tx{flex:1;min-width:0;display:flex;flex-direction:column}.nx .toolrow .tx small{color:var(--nx-text-muted)}
.nx input.switch{appearance:none;-webkit-appearance:none;width:36px;height:21px;border-radius:99px;background:color-mix(in srgb,var(--nx-text) 22%,transparent);position:relative;cursor:pointer;flex:none;margin:0;transition:background .16s}
.nx input.switch::after{content:"";position:absolute;width:17px;height:17px;border-radius:50%;background:#fff;top:2px;left:2px;box-shadow:0 1px 3px rgba(0,0,0,.35);transition:transform .16s}
.nx input.switch:checked{background:var(--nx-accent)}.nx input.switch:checked::after{transform:translateX(15px)}
.nx .brandmark{display:inline-flex;flex:none}.nx .nxmark{display:block;fill:currentColor}.nx .nxmark .slant{opacity:.5}.nx .nxmark .dot{fill:var(--nx-mark,var(--nx-accent))}
.nx .main{padding:calc(28px*var(--s)) calc(44px*var(--s)) calc(56px*var(--s));max-width:var(--nx-content-w,1180px);width:100%;min-width:0;margin:0 auto;position:relative;isolation:isolate}
.nx .head{display:flex;justify-content:space-between;align-items:flex-start;gap:12px;margin-bottom:calc(18px*var(--s));flex-wrap:wrap}
.nx{--r:var(--nx-radius);--rl:var(--nx-card-radius,8px);--shadow:var(--nx-shadow,none);--nx-raise:color-mix(in srgb,var(--nx-text) 5.5%,var(--nx-bg));--nx-line:color-mix(in srgb,var(--nx-text) 11%,var(--nx-bg))}
.nx .card{background:var(--nx-card,var(--nx-surface));border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:var(--rl);padding:calc(16px*var(--s));box-shadow:var(--shadow)}
.nx .card.flat{background:var(--nx-surface2)}
/* What a page is mostly made of (a chart, the list of courses, the calendar, what-if) stands on the background. The Cards color is for single things. */
.nx .card:is(.sheet,.gpahero,.gpalist,.insights-summary,.gradescovered){background:var(--nx-sheet,var(--nx-bg))}
.nx .card h2,.nx .card h3{margin-bottom:calc(8px*var(--s))}
.nx .btn{display:inline-flex;align-items:center;justify-content:center;gap:7px;padding:calc(7px*var(--s)*var(--nx-control,1)) calc(13px*var(--s)*var(--nx-control,1));border:var(--nx-border-w,1px) solid transparent;border-radius:var(--r);background:var(--nx-raise);cursor:pointer;text-decoration:none;color:var(--nx-text);transition:background .14s,transform .14s}
.nx .btn:hover:not(:disabled){background:var(--nx-line)}.nx .btn:active:not(:disabled){transform:scale(.98)}
.nx .btn.primary,.nx .btn.primary:hover:not(:disabled){background:var(--nx-accent);color:var(--nx-on-accent,#fff);font-weight:500}.nx .btn.primary:hover:not(:disabled){filter:brightness(1.06)}
.nx .btn.danger{color:color-mix(in srgb,var(--nx-danger) 88%,var(--nx-text));background:color-mix(in srgb,var(--nx-danger) 9%,var(--nx-bg))}
.nx .btn.quiet{background:none;color:var(--nx-text-muted)}
.nx .btn.quiet:hover:not(:disabled){color:var(--nx-text);background:var(--nx-hover)}
.nx .btn.quiet.flush{padding-left:0;padding-right:0}
.nx .btn.quiet.flush:hover:not(:disabled){background:none;text-decoration:underline}
.nx .btn.link{border:0;background:none;padding:0;color:var(--nx-link,var(--nx-accent));text-decoration:underline;text-underline-offset:2px}
.nx .btn:disabled{opacity:.5;cursor:default}
.nx input[type=text],.nx input[type=url],.nx input[type=email],.nx input[type=search],.nx input[type=number],.nx input[type=date],.nx input[type=time],.nx select,.nx textarea{padding:calc(6px*var(--s)*var(--nx-control,1)) 10px;border:1px solid var(--nx-border);border-radius:calc(var(--r) + 2px);background:var(--nx-surface);min-width:0}
.nx input[type=file]{font-size:.9em;color:var(--nx-text-muted);max-width:100%}
.nx input[type=file]::file-selector-button{font:inherit;color:var(--nx-text);background:var(--nx-surface);border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:var(--r);padding:calc(5px*var(--s)) 11px;margin-right:10px;cursor:pointer}
.nx input[type=file]::file-selector-button:hover{background:var(--nx-surface2)}
.nx textarea{width:100%;min-height:90px;resize:vertical}
.nx input[type=color]{width:42px;height:30px;padding:0;border:1px solid var(--nx-border);border-radius:6px;background:none}
.nx label.field{display:grid;gap:3px}.nx label.field>span{font-size:.85em;color:var(--nx-text-muted)}
.nx .bullets{list-style:disc;padding-left:18px}.nx .bullets>li+li{margin-top:4px}
.nx .chips{display:flex;gap:6px;flex-wrap:wrap}
.nx .chip{padding:5px 11px;border:1px solid transparent;border-radius:var(--r);background:var(--nx-raise);cursor:pointer;font-size:.92em}.nx .chip:hover{background:var(--nx-line)}
.nx .chip[aria-pressed=true]{background:var(--nx-text);color:var(--nx-bg)}
.nx .badge{display:inline-block;padding:0;font-size:.82em;color:var(--nx-text-muted);white-space:nowrap}
.nx .badge.ok{color:var(--nx-positive)}.nx .badge.warn{color:var(--nx-warning)}.nx .badge.bad{color:var(--nx-danger);font-weight:500}
.nx .dot{width:9px;height:9px;border-radius:50%;flex:none}
.nx .list>li{display:flex;gap:10px;align-items:flex-start;padding:calc(9px*var(--s)) 0;border-top:1px solid var(--nx-border)}
.nx .list>li:first-child{border-top:0}
.nx .list .grow{flex:1;min-width:0}
.nx .list .title{overflow-wrap:anywhere}
.nx .notice{padding:10px 12px;border-radius:var(--nx-radius);border:1px solid var(--nx-warning);background:color-mix(in srgb,var(--nx-warning) 10%,var(--nx-surface))}
.nx .notice.info{border-color:var(--nx-border);background:var(--nx-surface2)}
.nx .notice.bad{border-color:var(--nx-danger)}
.nx table{border-collapse:collapse;width:100%}.nx th,.nx td{text-align:left;padding:calc(6px*var(--s)) 8px;border-bottom:1px solid var(--nx-border);vertical-align:middle}
.nx th{font-size:.8em;color:var(--nx-text-muted);font-weight:500}
.nx .tablewrap{overflow-x:auto}
.nx td.num,.nx th.num{text-align:right;font-variant-numeric:tabular-nums}
.nx .big{font-size:2em;font-weight:400;font-variant-numeric:tabular-nums}
.nx .legend{display:flex;gap:6px 16px;flex-wrap:wrap}.nx .legend label{display:flex;gap:6px;align-items:center;cursor:pointer}
.nx .readings td{font-variant-numeric:tabular-nums}
.nx .sim{background:color-mix(in srgb,var(--nx-warning) 12%,var(--nx-surface))}
.nx mark{background:color-mix(in srgb,var(--nx-warning) 26%,transparent);color:var(--nx-text);border-radius:3px}
.nx .tabs{display:flex;gap:2px;margin:0 0 calc(20px*var(--s)) -11px;flex-wrap:wrap}
.nx .tabs button,.nx .views button{background:none;border:0;padding:7px 11px;border-radius:var(--r);cursor:pointer;color:color-mix(in srgb,var(--nx-text-muted) 78%,var(--nx-text))}.nx :is(.tabs,.views) button:hover{background:var(--nx-raise);color:var(--nx-text)}
.nx .tabs button[aria-selected=true],.nx .views button[aria-pressed=true]{color:var(--nx-text);background:var(--nx-line)}
.nx .knock{position:fixed;right:18px;bottom:18px;width:min(92vw,380px);z-index:2147482500;box-shadow:0 18px 50px -14px rgba(0,0,0,.5);animation:nx-knock .28s cubic-bezier(.2,.9,.3,1)}.nx .knock p{margin:0}.nx.flow .knock{position:absolute;top:12px;right:12px;bottom:auto}
.nx .toast{animation:nx-toast .28s cubic-bezier(.2,.9,.3,1);max-width:min(92vw,620px);box-shadow:0 12px 34px -12px rgba(0,0,0,.45);position:fixed;bottom:18px;left:50%;transform:translateX(-50%);background:var(--nx-text);color:var(--nx-bg);padding:8px 16px;border-radius:var(--nx-radius);z-index:2147482600;display:flex;gap:14px;align-items:center}.nx .toast button{border:0;background:none;padding:0;color:inherit;font-weight:500;text-decoration:underline;text-underline-offset:3px;cursor:pointer}
.nx .sr{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0);white-space:nowrap}
.nx .swatch{display:inline-grid;grid-template-columns:repeat(4,12px);gap:0;border:1px solid var(--nx-border);border-radius:5px;overflow:hidden;height:12px}
.nx .palette{position:fixed;inset:0;background:rgba(0,0,0,.45);display:flex;justify-content:center;align-items:flex-start;padding-top:12vh;z-index:2147483000}
.nx .palette .box{width:min(640px,92vw);max-height:70vh;overflow:auto;background:var(--nx-surface);color:var(--nx-text);border:1px solid var(--nx-border);border-radius:calc(var(--nx-radius) + 4px);padding:14px;box-shadow:0 12px 40px rgba(0,0,0,.35)}
.nx .palette input{width:100%;font-size:1.1em}
.nx .palette[data-nx-onboarding]{align-items:center;padding-top:0}.nx .palette[data-nx-onboarding] .box{max-height:94vh}
.nx .palette li{padding:8px;border-radius:var(--nx-radius);cursor:pointer;display:flex;gap:8px;align-items:baseline}
.nx .palette li[aria-selected=true]{background:var(--nx-surface2);outline:1px solid var(--nx-accent)}
.nx.overlay{position:fixed;inset:0;z-index:2147482000;overflow:auto}
.nx.popup{width:340px;padding:12px}

.nx .ico{flex:none;vertical-align:middle}
.nx .check{display:flex;gap:10px;align-items:flex-start;cursor:pointer}
.nx .check input{margin:3px 0 0;flex:none;width:16px;height:16px;accent-color:var(--nx-accent)}
.nx .seg{display:flex;background:var(--nx-line);border-radius:calc(var(--r) + 2px);padding:2px;gap:0;margin-top:4px}
.nx .seg .chip{flex:1;border:0;background:none;text-align:center;border-radius:var(--r);padding:6px 10px;white-space:nowrap}
.nx .seg .chip,.nx .seg button:not([aria-pressed=true]):not([aria-selected=true]){color:color-mix(in srgb,var(--nx-text-muted) 78%,var(--nx-text))}.nx .seg .chip[aria-pressed=true]{background:var(--nx-bg);color:var(--nx-text);box-shadow:0 1px 3px rgba(0,0,0,.14)}
.nx .list a{text-decoration:none}.nx .list a:hover{text-decoration:underline}
.nx .themedots{display:flex;gap:8px;flex-wrap:wrap;padding-top:6px}
.nx .themedot{width:26px;height:26px;border-radius:50%;border:2px solid var(--nx-border);cursor:pointer;padding:0;position:relative;overflow:hidden}
.nx .themedot[aria-pressed=true]{outline:2px solid var(--nx-accent);outline-offset:2px}
.nx .themedot i{position:absolute;inset:0;clip-path:polygon(100% 0,100% 100%,0 100%)}
.nx.popup .hero{display:flex;gap:12px;align-items:center}
.nx.popup .hero img{width:40px;height:40px;border-radius:11px;flex:none}
.nx.popup .banner{padding:10px 12px;border-radius:var(--rl);background:color-mix(in srgb,var(--nx-warning) 14%,var(--nx-surface));border:1px solid var(--nx-warning)}
.nx.popup .links{display:flex;gap:4px;flex-wrap:wrap}
.nx.popup .links .btn{flex:1;justify-content:center;padding:6px 8px}
.nx.rail{background:transparent;width:100%;height:100%}
.nx .rail{position:relative;isolation:isolate;display:flex;flex-direction:column;align-items:center;gap:3px;height:100%;padding:16px 0 12px;background:var(--nx-sidebar);color:var(--nx-sidebar-text);overflow:hidden auto;scrollbar-width:none}
.nx .rail .logo{width:36px;height:36px;margin:0 0 10px;color:inherit;display:grid;place-items:center;flex:none;text-decoration:none}
.nx .rail .ritem{display:flex;flex:none;flex-direction:column;align-items:center;gap:5px;width:74px;padding:8px 0 6px;border-radius:var(--r);color:inherit;text-decoration:none;background:none;border:0;cursor:pointer;font-size:11.5px;line-height:1.2;opacity:.9;text-align:center;transition:opacity .15s,background .15s}
.nx .rail .ritem:hover{opacity:1;background:color-mix(in srgb,var(--nx-sidebar-text) 9%,transparent)}
.nx .rail .ritem[aria-current=page],.nx .rail .ritem[aria-pressed=true]{opacity:1;background:var(--nx-nav-active)}.nx .rail .ritem[aria-current=page] svg{color:var(--nx-mark,var(--nx-accent))}
.nx .rail .grow{flex:1;min-height:8px}.nx .rpins{display:flex;flex-direction:column;align-items:center;gap:1px;margin-top:6px;padding-top:7px;border-top:1px solid color-mix(in srgb,var(--nx-sidebar-text) 16%,transparent);flex:none}.nx .rail .rpins .ritem{gap:4px}.nx .rail .rpins .ritem span:last-child{max-width:70px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.nx .rail.wide .rpins{align-items:stretch}.nx .rail.wide .rpins .ritem span:last-child{max-width:none}.nx .rail.wide .rpins .dot{margin:0 6px}.nx .rail.top .rpins{flex-direction:row;margin:0;padding:0 0 0 6px;border:0;border-left:1px solid color-mix(in srgb,var(--nx-sidebar-text) 16%,transparent)}
.nx .rail:not(.top) .rpins{flex:0 1 auto;min-height:96px;justify-content:flex-start;overflow:hidden auto;scrollbar-width:none}.nx .shell:not(.nav-top) .side .pins{flex:0 1 auto;min-height:96px;overflow:hidden auto;scrollbar-width:none}
@media (max-height:740px){.nx .rail:not(.top):not(.wide) .ritem{padding-top:5px;padding-bottom:4px;gap:3px}.nx .rail:not(.top){gap:1px}}
.nx .rail.tight .ritem{padding-top:5px;padding-bottom:4px;gap:3px}.nx .rail.tight{gap:0}.nx .side.tight :is(a,.navbtn){padding-top:5px!important;padding-bottom:4px!important;gap:3px}.nx .side.tight{gap:0}.nx .nav-wide .side.tight :is(a,.navbtn){gap:11px}.nx .rail.wide.tight .ritem{gap:11px}
.nx .rail.float{height:auto;max-height:100%;border-radius:max(min(var(--rl),26px),4px);box-shadow:0 8px 26px -10px rgba(0,0,0,.4),0 0 0 1px var(--nx-border)}
.nx .rail.wide{align-items:stretch;padding:16px 12px 12px}.nx .rail.wide .ritem{width:100%;flex-direction:row;gap:11px;padding:9px 11px;font-size:14px;text-align:left}.nx .rail.wide .logo{margin-left:4px}
.nx .rail.float{margin:12px 0 12px 14px;width:58px;max-height:calc(100% - 24px);padding:12px 0}
.nx .rail.top{flex-direction:row;height:56px;padding:0 24px;gap:2px;overflow:auto hidden}.nx .rail.top .logo{margin:0 10px 0 0}.nx .rail.top .ritem{width:auto;flex-direction:row;gap:7px;padding:8px 11px;font-size:13.5px;white-space:nowrap}.nx .rail.top .behind{-webkit-mask-image:linear-gradient(90deg,#0003,#0003 60%,#000);mask-image:linear-gradient(90deg,#0003,#0003 60%,#000)}
@media (max-width:1080px){.nx .rail.top .ritem span:not(.dot){position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0)}}@media (max-width:900px){.nx .rail.wide{padding:12px 0}.nx .rail.wide .ritem{width:42px;margin:0 auto;padding:10px 0;justify-content:center}.nx .rail.wide .ritem span:not(.dot){position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0)}}
.nx .rail:is(.compact,.float) .ritem{width:42px;padding:10px 0}.nx .rail:is(.compact,.float) .ritem span:not(.dot){position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0)}
@media (max-width:760px){.nx .rail .ritem{width:42px;padding:10px 0}.nx .rail .ritem span:not(.dot){position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0)}}

.nx.flow{background:transparent}
.nx .page{max-width:calc(var(--nx-content-w,1100px) + 180px);margin:0 auto;padding:calc(22px*var(--s)) calc(28px*var(--s)) calc(48px*var(--s))}
/* A window wider than that, or a page zoomed far out: Home and Courses fill it, and pictures and side column grow with it. The chosen content width still counts: the wider it is, the less stays free at the sides. */
.nx .page:has(.today,.cgrid){max-width:max(calc(var(--nx-content-w,1100px) + 180px),calc(100% - (1800px - var(--nx-content-w,1100px))*.25))}@media (min-width:1700px){.nx .page:has(.today,.cgrid){--grow:calc((100vw - 1700px)*.09)}.nx .page .cgrid{--w:calc(clamp(140px,calc(var(--nx-card-min,232px) - 32px),380px) + var(--grow)*1.8)}.nx .page .daycols{grid-template-columns:minmax(0,1fr) calc(var(--side,300px) + var(--grow))}.nx .page .daycols.flip{grid-template-columns:calc(var(--side,300px) + var(--grow)) minmax(0,1fr)}.nx .page .cgrid .cover{height:calc(var(--nx-cover-h,132px) + var(--grow))}}
.nx .cgrid{--w:clamp(140px,calc(var(--nx-card-min,232px) - 32px),380px);display:grid;gap:calc(24px*var(--s)) calc(20px*var(--s));grid-template-columns:repeat(auto-fill,minmax(min(var(--w),100%),1fr))}
.nx .ccard{position:relative;display:flex;flex-direction:column;min-width:0;border-radius:var(--rl)}
.nx .ccard.drop{outline:2px dashed var(--nx-accent);outline-offset:2px}
.nx .ccard.dragging{opacity:.5}
.nx .cover{height:var(--nx-cover-h,132px);border-radius:var(--rl);position:relative;background-size:cover;background-position:center;display:flex;align-items:flex-end;padding:12px 14px;overflow:hidden;color:#fff}
.nx .cover .glyph{font-size:34px;line-height:1;position:relative;text-shadow:0 1px 2px rgba(0,0,0,.25)}
.nx .cimg{position:absolute;inset:0;overflow:hidden;pointer-events:none}
.nx .cimg img,.nx .cimg canvas{width:100%;height:100%;display:block}
.nx .cimg.failed{display:none}
.nx .cshade{position:absolute;inset:0;pointer-events:none}
.nx .cover>*:not(.cimg):not(.cshade):not(.menubtn):not(.pinned),.nx .cheader .banner>*:not(.cimg):not(.cshade){position:relative}
.nx .cover .menubtn{position:absolute}
.nx .modalback{position:fixed;inset:0;background:rgba(0,0,0,.5);display:grid;place-items:center;z-index:2147483000;padding:16px}
.nx .modal{background:var(--nx-surface);color:var(--nx-text);border-radius:calc(var(--rl) + 4px);box-shadow:0 24px 64px rgba(0,0,0,.4);width:min(860px,100%);max-height:calc(100vh - 32px);overflow:auto;padding:18px 20px;display:flex;flex-direction:column;gap:14px;outline:0}
.nx .covermodal{width:min(1160px,100%);height:min(860px,calc(100vh - 32px));overflow:hidden}
.nx .coveredit{display:grid;grid-template:minmax(0,1fr)/minmax(0,1fr) 300px;gap:22px;flex:1;min-height:0}.nx .coveredit>.library{display:flex;flex-direction:column;gap:8px;min-height:0}
.nx .cside{display:flex;flex-direction:column;gap:14px;overflow:hidden auto;min-height:0;scrollbar-width:thin;padding:2px}
.nx .cpreview{border-radius:var(--nx-card-radius);user-select:none}.nx .cpreview.can{cursor:grab;touch-action:none}.nx .cpreview.can:active{cursor:grabbing}.nx .cpreview:focus-visible{outline:3px solid var(--nx-focus);outline-offset:2px}
.nx .cpreview .cover{height:132px}.nx .cpreview .cbody{padding:10px 14px}
.nx .cadjust{display:flex;flex-direction:column;gap:8px}.nx .cslide{display:grid;grid-template-columns:78px 1fr;align-items:center;font-size:.9em}.nx .cslide input{width:100%;min-width:0;accent-color:var(--nx-accent)}.nx .cside .swatches{gap:5px}
.nx .cown{margin-top:auto;gap:8px}.nx .curl{flex-wrap:nowrap}.nx .curl input{flex:1;min-width:0;width:0}
.nx .dropzone.small{flex-direction:row;justify-content:center;gap:8px;padding:10px;color:inherit;font:inherit;font-weight:500;width:100%}
@media (max-width:820px){.nx .covermodal{height:calc(100vh - 32px);height:calc(100dvh - 32px);padding:14px}.nx .coveredit{display:flex;flex-direction:column;gap:12px}.nx .coveredit>.library{flex:1 1 0;min-height:0}
.nx .cside{order:-1;flex:none;max-height:50%;gap:10px}.nx .cown{margin:0;display:flex;flex-wrap:wrap}.nx .cown .dropzone{flex:1 1 90px;width:auto;padding:7px}.nx .cown .curl{flex:2 1 190px}.nx .covermodal .btn{padding-left:10px;padding-right:10px}.nx .cown .notice{flex:1 0 100%}.nx .cpreview .cover{height:92px}.nx .cpreview .cbody{display:none}.nx .cadjust{display:grid;grid-template-columns:1fr 1fr;gap:6px 14px}}
@media (max-width:820px) and (max-height:640px){.nx .coveredit{overflow:hidden auto}.nx .cside{max-height:none}.nx .coveredit>.library{flex:none}.nx .coveredit .lgrid.art{flex:none;height:56vh}}
.nx .cpreview .ccard{pointer-events:none}
.nx .dropzone{border:2px dashed var(--nx-border);border-radius:var(--rl);padding:16px;display:flex;flex-direction:column;align-items:center;gap:4px;text-align:center;cursor:pointer;background:var(--nx-surface2)}
.nx .dropzone:hover,.nx .dropzone.over,.nx .dropzone:focus-visible{border-color:var(--nx-accent)}
.nx .notice{border:1px solid var(--nx-accent);border-radius:var(--rl);padding:12px 14px;background:color-mix(in srgb,var(--nx-accent) 8%,var(--nx-surface))}
.nx .field.sl{display:grid;grid-template-columns:130px 1fr 54px;align-items:center;gap:8px}
.nx .adv{border:1px solid var(--nx-border);border-radius:var(--rl);padding:8px 12px}
.nx .adv summary{cursor:pointer;font-weight:500}
.nx .cover .menubtn{position:absolute;top:8px;right:8px;left:auto;bottom:auto;background:rgba(0,0,0,.6);color:#fff;border:1px solid rgba(255,255,255,.35);border-radius:var(--r);width:30px;height:30px;display:grid;place-items:center;cursor:pointer;z-index:2;padding:0}
.nx .cover .photobtn{right:46px}
.nx .cover .menubtn:hover{background:rgba(0,0,0,.8)}
.nx .cover .menubtn:focus-visible{outline:2px solid #fff;outline-offset:2px;box-shadow:0 0 0 4px rgba(0,0,0,.6)}
.nx .ctasks{list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:4px}
.nx .ctasks li{display:flex;gap:8px;align-items:flex-start;font-size:.92em}
.nx .ctasks input{margin-top:3px}
.nx .ctasks a{color:var(--nx-text)}
.nx .ctasks .done a{text-decoration:line-through;color:var(--nx-muted)}
.nx .cdone summary{cursor:pointer;font-size:.85em;color:var(--nx-muted)}
.nx .cchips{position:absolute!important;top:9px;left:9px;right:52px;display:flex;gap:6px;align-items:center;z-index:1}.nx .cover .cchips .pinned{position:static;background:rgba(0,0,0,.45);border-radius:var(--r);padding:2px 7px;font-size:.78em;z-index:1}
.nx .cbody{padding:9px 2px 0;flex:1;display:flex;flex-direction:column;gap:2px}
.nx .cbody h3{font-size:1.08em;line-height:1.25;margin:0;text-wrap:pretty}.nx .cbody h3 a{color:var(--nx-text);text-decoration:none}.nx .cbody h3 a:hover{text-decoration:underline}
.nx .cbody .next{font-size:.88em}
.nx .cactions{display:flex;gap:2px;margin:6px 0 0 -7px}
.nx .cactions a{display:flex;gap:6px;justify-content:center;align-items:center;padding:4px 7px;border-radius:var(--r);color:var(--nx-text-muted);text-decoration:none;font-size:.9em}.nx .cactions a:hover{background:var(--nx-raise);color:var(--nx-text)}
.nx .swatches{display:flex;gap:6px;flex-wrap:wrap}
.nx .swatch-btn{width:22px;height:22px;border-radius:50%;border:2px solid transparent;cursor:pointer;padding:0}
.nx .swatch-btn[aria-pressed=true]{border-color:var(--nx-text)}
.nx .swatch-btn.rainbow{background:conic-gradient(from 0deg,#f43f5e,#f59e0b,#eab308,#22c55e,#06b6d4,#3b82f6,#8b5cf6,#ec4899,#f43f5e)}
.nx .help{display:inline-grid;place-items:center;width:16px;height:16px;margin-left:8px;border:1px solid var(--nx-border);border-radius:50%;color:var(--nx-text-muted);font:600 10px/1 system-ui,sans-serif;cursor:help;vertical-align:middle;flex:none;padding:0;background:transparent;position:relative}
.nx .help::after{content:'';position:absolute;inset:-5px;border-radius:50%}
.nx .helpbubble{position:fixed;z-index:2147483600;box-sizing:border-box;width:max-content;max-width:min(320px,calc(100vw - 16px));padding:10px 12px;border:1px solid var(--nx-border);border-radius:var(--r);background:var(--nx-surface);color:var(--nx-text);box-shadow:0 10px 28px rgba(0,0,0,.24);font:400 13px/1.45 system-ui,sans-serif;text-align:left;text-transform:none;letter-spacing:normal;white-space:normal}
.nx .help:hover,.nx .help:focus-visible{color:var(--nx-accent);border-color:var(--nx-accent)}
.nx .cpwrap{display:contents}
.nx .cpop{position:fixed;z-index:2147483600;display:flex;flex-direction:column;gap:14px;width:min(360px,calc(100vw - 24px));max-height:calc(100vh - 24px);overflow:auto;padding:16px;border:1px solid var(--nx-border);border-radius:calc(var(--r) + 4px);background:var(--nx-surface);color:var(--nx-text);box-shadow:0 18px 48px rgba(0,0,0,.28),0 2px 6px rgba(0,0,0,.18);box-sizing:border-box;cursor:default}
.nx .cpop[hidden]{display:none}
.nx .cpop-head{display:flex;align-items:center;justify-content:space-between;gap:8px}.nx .cpop-head h3{margin:0;font-size:1.05em}
.nx .cp-sv{position:relative;height:200px;border-radius:var(--r);cursor:crosshair;touch-action:none;outline-offset:2px;flex:none}
.nx .cp-knob{position:absolute;width:18px;height:18px;margin:-9px 0 0 -9px;border-radius:50%;border:3px solid #fff;box-shadow:0 0 0 1px rgba(0,0,0,.5),0 1px 4px rgba(0,0,0,.4);pointer-events:none}
.nx .cp-row{display:grid;grid-template-columns:84px 1fr auto;gap:10px;align-items:center;font-size:.92em}
.nx .cp-row input[type=range]{width:100%;min-width:0;height:22px;margin:0;cursor:pointer}
.nx .cp-row input[type=text]{grid-column:2/4}
.nx .cp-rgb{display:flex;gap:8px;grid-column:2/4;min-width:0}.nx .cp-rgb input{flex:1;min-width:0;width:0;padding:6px 8px;text-align:center}
.nx .cp-hue{-webkit-appearance:none;appearance:none;height:16px!important;border-radius:8px;background:linear-gradient(to right,#f00,#ff0,#0f0,#0ff,#00f,#f0f,#f00)}
.nx .cp-hue::-webkit-slider-thumb{-webkit-appearance:none;width:22px;height:22px;border-radius:50%;background:#fff;border:2px solid rgba(0,0,0,.45);box-shadow:0 1px 4px rgba(0,0,0,.35)}
.nx .cp-hue::-moz-range-thumb{width:20px;height:20px;border-radius:50%;background:#fff;border:2px solid rgba(0,0,0,.45)}
.nx .cp-preview{display:grid;grid-template-columns:1fr 1fr;border-radius:var(--r);overflow:hidden;border:1px solid var(--nx-border);flex:none}.nx .cp-preview span{display:flex;align-items:flex-end;height:48px;padding:4px 8px;font-size:.78em;font-weight:500;color:#fff;text-shadow:0 1px 2px rgba(0,0,0,.6)}
.nx .cp-preview b{display:none}
.nx .cp-recent,.nx .cp-presets{display:flex;gap:8px;align-items:center;flex-wrap:wrap}.nx .cp-recent>.small,.nx .cp-presets>.small{flex:0 0 100%}
.nx .cpop .swatch-btn{width:26px;height:26px}
.nx .cp-actions{display:flex;gap:8px;flex-wrap:wrap;align-items:center;position:sticky;bottom:-16px;margin:0 -16px -16px;padding:12px 16px;background:var(--nx-surface);border-top:1px solid var(--nx-border);z-index:1}.nx .cp-actions .grow{flex:1}

.nx .gpapanel .row{gap:calc(24px*var(--s))}
.nx .gpapanel p{margin:calc(6px*var(--s)) 0 0}
.nx .status{display:flex;gap:10px;align-items:center;flex-wrap:wrap}
.nx .progressbar{height:4px;border-radius:4px;background:var(--nx-surface2);overflow:hidden;min-width:120px;flex:1}
.nx .progressbar>span{display:block;height:100%;width:35%;background:var(--nx-accent);border-radius:4px}
@media (prefers-reduced-motion:no-preference){.nx .progressbar>span{animation:nxslide 1.4s ease-in-out infinite}}
@keyframes nxslide{0%{margin-left:-35%}100%{margin-left:100%}}
.nx .cheader{background:var(--nx-sheet,var(--nx-bg));border:1px solid var(--nx-border);border-radius:calc(var(--rl) + 2px);box-shadow:var(--shadow);overflow:hidden}
.nx .cheader .banner{min-height:96px;padding:16px 20px;color:#fff;background-size:cover;background-position:center;display:flex;gap:14px;align-items:flex-end;position:relative;overflow:hidden}
.nx .cheader h1{color:#fff;text-shadow:0 1px 3px rgba(0,0,0,.35);position:relative}
.nx .cheader .links{display:flex;gap:2px;padding:0 10px;flex-wrap:wrap;align-items:center}
.nx .cheader .links a{display:flex;gap:7px;align-items:center;padding:10px 12px;color:var(--nx-text);text-decoration:none;border-bottom:2px solid transparent}
.nx .cheader .links a:hover{background:var(--nx-hover)}
.nx .cheader .links form{margin-left:auto;padding:6px 4px}
.nx .zpick summary{display:flex;align-items:center;gap:12px;min-height:36px;cursor:pointer;list-style:none}
.nx .zpick summary::-webkit-details-marker{display:none}
.nx .zpick summary::after{content:'';width:7px;height:7px;border:solid var(--nx-muted);border-width:0 1.5px 1.5px 0;transform:rotate(45deg);margin:-4px 4px 0 0}
.nx .zpick[open] summary::after{transform:rotate(225deg);margin-top:4px}
.nx .zpick summary span:nth-child(2){margin-left:auto}
.nx .zpick input{width:100%;margin:8px 0}
.nx .zlist{max-height:300px;overflow:auto;border:1px solid var(--nx-border);border-radius:var(--nx-radius)}
.nx .zlist p{margin:0;padding:12px}
.nx .zrow{display:flex;align-items:center;gap:12px;width:100%;min-height:46px;padding:6px 12px;border:0;border-top:1px solid var(--nx-border);background:none;color:var(--nx-text);font:inherit;text-align:left;cursor:pointer}
.nx .zrow:first-child{border-top:0}
.nx .zrow:hover,.nx .zrow:focus-visible{background:var(--nx-hover)}
.nx .zrow[aria-pressed=true]{background:color-mix(in srgb,var(--nx-accent) 14%,transparent)}
.nx .zrow>span{display:flex;flex-direction:column;min-width:0}
.nx .zrow .zright{margin-left:auto;align-items:flex-end;white-space:nowrap;font-variant-numeric:tabular-nums}
.nx .errorbox{border:1px solid var(--nx-danger);border-radius:var(--nx-radius);padding:12px;background:color-mix(in srgb,var(--nx-danger) 8%,var(--nx-surface))}
.nx .skel{background:var(--nx-surface2);border-radius:8px;min-height:120px}

.nx .missed ul{margin:4px 0 4px 18px;list-style:disc}
@media (max-width:760px){.nx .shell,.nx .shell.nav-compact{grid-template-columns:minmax(0,1fr);align-content:start}.nx .main{padding:16px}
.nx .shell .side{position:static;height:auto;flex-direction:row;flex-wrap:wrap;gap:2px;padding:8px;border-right:0;border-bottom:1px solid var(--nx-border)}
.nx .shell .side .brand{width:100%;padding:2px 8px 6px}.nx .shell .side a,.nx .shell .side .navbtn{width:auto;gap:6px;padding:5px 8px}.nx .shell .side .foot{margin:0;padding:0}.nx .shell .side h3{display:none}
.nx .topline{margin-top:0}}
@media (prefers-reduced-motion:no-preference){.nx .btn,.nx .chip{transition:background .12s}}
.nx[data-nx-blur] .card,.nx[data-nx-blur] .ccard,.nx[data-nx-blur] .side{backdrop-filter:blur(var(--nx-blur));-webkit-backdrop-filter:blur(var(--nx-blur))}
.nx[data-nx-texture=grain] .shell,.nx[data-nx-texture=grain] .page{background-image:radial-gradient(color-mix(in srgb,var(--nx-text) 9%,transparent) .6px,transparent .7px);background-size:5px 5px}
.nx[data-nx-texture=dots] .shell{background-image:radial-gradient(color-mix(in srgb,var(--nx-text) 16%,transparent) 1px,transparent 1.5px);background-size:14px 14px}
.nx[data-nx-texture=ruled] .shell{background-image:repeating-linear-gradient(0deg,transparent 0 27px,color-mix(in srgb,var(--nx-text) 10%,transparent) 27px 28px)}
.nx[data-nx-texture=grid] .shell{background-image:linear-gradient(color-mix(in srgb,var(--nx-text) 9%,transparent) 1px,transparent 1px),linear-gradient(90deg,color-mix(in srgb,var(--nx-text) 9%,transparent) 1px,transparent 1px);background-size:24px 24px}
.nx[data-nx-texture=stripes] .shell{background-image:repeating-linear-gradient(135deg,color-mix(in srgb,var(--nx-text) 6%,transparent) 0 2px,transparent 2px 10px)}
.nx[data-nx-motion=reduced] *{transition:none!important;animation:none!important}
.nx .bglayer{position:fixed;inset:0;pointer-events:none;background-size:var(--nx-bg-fit,cover);background-position:var(--nx-bg-pos,center);opacity:var(--nx-bg-opacity);filter:blur(var(--nx-bg-blur))}
.nx .bgwrap{position:absolute;inset:0;clip-path:inset(0);pointer-events:none}.nx .bgwrap+*{position:relative}
/* ---------- Home: type and space do the arranging; color means a course. */
.nx .cactions{flex-wrap:wrap}
.nx .nx-visit{margin-bottom:18px}
/* On a phone a row of choices is one row that slides, not a stack that pushes the page down. */
@media (max-width:760px){.nx.nx :is(.tabs,.views,.ltabs,.lchips,.cheader .links){flex-wrap:nowrap;overflow:auto hidden;scrollbar-width:none;overscroll-behavior-x:contain}
.nx.nx :is(.tabs,.views,.ltabs,.lchips,.cheader .links)>*{flex:none;white-space:nowrap;margin-bottom:0}}
.nx .pagehead{display:flex;align-items:flex-start;gap:10px 4px;margin-bottom:calc(24px*var(--s))}
.nx .headsay{flex:1;min-width:0}.nx .headsay h1{text-wrap:balance}.nx .headline{color:var(--nx-text-muted);display:flex;flex-wrap:wrap;gap:0 14px;align-items:center;margin-top:2px;min-height:28px}
.nx .facts{display:inline-flex;flex-wrap:wrap;gap:0 14px}.nx .facts:empty{display:none}
.nx .fact{background:none;border:0;padding:0;color:inherit;cursor:pointer;font-variant-numeric:tabular-nums}.nx button.fact:hover{color:var(--nx-text);text-decoration:underline;text-decoration-thickness:1px;text-underline-offset:3px}
.nx .fact.bad{color:var(--nx-danger)}.nx .fact.schoolclock{cursor:help}
.nx .headline .status{gap:0 8px}.nx .headline .status .btn{background:none;color:inherit;padding:4px}
.nx .headacts{display:flex;gap:4px;align-items:center;flex:none}.nx .headacts .btn{height:36px;padding-top:0;padding-bottom:0}.nx .headacts .icon{width:36px;padding:0;background:none}.nx .headacts .icon:hover{background:var(--nx-line)}
.nx .headacts .find{min-width:150px;justify-content:flex-start;color:var(--nx-text-muted)}.nx .headacts .make{margin-left:6px}.nx .headacts .make svg{transition:transform .3s cubic-bezier(.3,1.6,.5,1)}.nx .headacts .make:hover svg{transform:rotate(-16deg) translateY(-1px)}
.nx .panel{min-width:0}
.nx .sechead{display:flex;justify-content:space-between;align-items:baseline;gap:10px;margin-bottom:calc(10px*var(--s))}
.nx .sechead h2{display:flex;align-items:baseline;gap:8px}
.nx .sechead .btn{padding:0 0 0 6px;font-size:.94em}.nx .sechead .btn.quiet:hover:not(:disabled){background:none;text-decoration:underline;text-decoration-thickness:1px;text-underline-offset:3px}
.nx .count{font-family:var(--nx-font);font-size:.8em;font-weight:400;color:var(--nx-text-muted);font-variant-numeric:tabular-nums}
.nx :is(.today,.withbar){--side:300px}.nx :is(.today,.withbar)[data-nx-side=narrow]{--side:248px}.nx :is(.today,.withbar)[data-nx-side=wide]{--side:390px}.nx .toprow{display:flex;flex-direction:column;gap:calc(28px*var(--s));margin-bottom:calc(32px*var(--s))}.nx .toprow .nowpanel,.nx .daycols .nowpanel{margin-bottom:0}.nx .bare{padding:40px 0;display:flex;flex-direction:column;align-items:flex-start;gap:6px}
.nx .daycols{display:grid;grid-template-columns:minmax(0,1fr) var(--side,300px);gap:calc(34px*var(--s)) calc(52px*var(--s));align-items:start}
.nx .daycols.flip{grid-template-columns:var(--side,300px) minmax(0,1fr)}.nx .daycols.flip>.aside{order:-1}
.nx .daycols.one{grid-template-columns:minmax(0,1fr)}
.nx .daycols>.aside,.nx .daycols>.maincol{display:flex;flex-direction:column;gap:calc(30px*var(--s));min-width:0}
.nx .hiddenlist{margin-top:22px}.nx .hiddenlist summary{cursor:pointer;color:var(--nx-text-muted)}
.nx :is(.maincol,.toprow) .todo .grps{columns:2 300px;column-gap:52px}.nx :is(.maincol,.toprow) .todo .wrow,.nx :is(.maincol,.toprow) .todo h3{break-inside:avoid}.nx :is(.maincol,.toprow) .todo h3{break-after:avoid}.nx :is(.maincol,.toprow) .graderail ul{columns:2 260px;column-gap:52px}.nx :is(.maincol,.toprow) .graderail li{break-inside:avoid}.nx :is(.maincol,.toprow) .weekline{max-width:640px}
/* the school day: a line, not a row of boxes */
.nx .nowpanel{margin-bottom:calc(32px*var(--s))}
.nx .now{display:flex;flex-wrap:wrap;gap:2px 14px;align-items:baseline;margin-bottom:12px}.nx .now .sub{color:var(--nx-text-muted)}.nx .now .left{color:var(--nx-text);font-variant-numeric:tabular-nums}.nx .now .left b{font-weight:500}
.nx .dayline{display:flex;gap:7px;list-style:none}
.nx .dayline .blk{flex:var(--w,1) 1 0;min-width:0;position:relative;padding-top:14px;color:var(--nx-text);text-decoration:none}
.nx .dayline .blk::before{content:"";position:absolute;left:0;right:0;top:0;height:5px;border-radius:9px;background:var(--c)}
.nx .dayline .blk.plain::before{background:var(--nx-line)}.nx .dayline .blk.past::before{opacity:.36}
.nx .dayline .blk>:is(b,small){display:block;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-size:.97em;line-height:1.4;font-weight:400}.nx .dayline .blk>small{font-size:.9em;color:var(--nx-text-muted)}
.nx .dayline .blk:is(.past,.plain)>b{color:var(--nx-text-muted)}.nx .dayline .blk.cur>b{font-weight:500;color:var(--nx-text)}.nx .dayline a.blk:hover>b{text-decoration:underline;text-decoration-thickness:1px;text-underline-offset:3px}
.nx .dayline .blk.cur::before{background:linear-gradient(90deg,var(--c) var(--done),color-mix(in srgb,var(--c) 30%,var(--nx-bg)) var(--done))}.nx .dayline .blk.plain.cur::before{background:linear-gradient(90deg,var(--nx-text-muted) var(--done),var(--nx-line) var(--done))}
.nx .dayline .nowmark{position:absolute;left:var(--done);top:2.5px;width:18px;height:18px;margin:-9px;border-radius:50%;background:var(--nx-accent);box-shadow:0 0 0 3px var(--nx-bg);transition:left .6s linear}
.nx[data-nx-set=popup] .nowmark{background:radial-gradient(circle,#f9c64d 0 5.5px,transparent 6px),repeating-conic-gradient(#ee8a4e 0 30deg,#0000 30deg 60deg);background-color:var(--nx-bg);width:22px;height:22px;margin:-11px;box-shadow:0 0 0 2px var(--nx-bg);animation:nxturn 40s linear infinite}@keyframes nxturn{to{transform:rotate(1turn)}}
.nx[data-nx-set=nocturne] .nowmark{background:radial-gradient(circle at 34% 36%,#0002 0 2.5px,#0000 3px),radial-gradient(circle at 64% 64%,#0002 0 3.5px,#0000 4px),#f8efd6;width:20px;height:20px;margin:-10px;box-shadow:0 0 0 2px var(--nx-bg),0 0 20px 5px #f8efd655}.nx[data-nx-set=nocturne][data-nx-base=light] .nowmark{box-shadow:0 0 0 2px var(--nx-bg),0 0 0 3.5px color-mix(in srgb,var(--nx-text) 45%,var(--nx-bg))}
.nx[data-nx-set=glass] .nowmark{border-radius:2px;width:14px;height:14px;margin:-7px;rotate:45deg;background:linear-gradient(135deg,#ff8fa0,#d6455a 48%,#8a1f3c 52%,#e2566a);box-shadow:0 0 0 2px #17141b,0 0 14px 2px #e2566a88}
.nx[data-nx-set=chart] .nowmark{border-radius:0;width:22px;height:22px;margin:-11px;background:conic-gradient(from 45deg,#8a6426 25%,#f6dc9c 0 50%,#8a6426 0 75%,#f6dc9c 0);clip-path:polygon(50% 0,60% 40%,100% 50%,60% 60%,50% 100%,40% 60%,0 50%,40% 40%);box-shadow:none}
.nx[data-nx-set=print] .nowmark{width:20px;height:20px;margin:-10px;background:linear-gradient(90deg,#ee5038 50%,#3157d6 0);box-shadow:0 0 0 3px var(--nx-bg)}
.nx[data-nx-set=marble] .nowmark{background:radial-gradient(circle at 32% 28%,#fff3cf,#e6bf63 38%,#a8762a 90%);width:16px;height:16px;margin:-8px}
.nx .dayline .duemark{display:block;font-size:.9em;color:var(--nx-text);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.nx .dayline .duemark::before{content:"";display:inline-block;width:7px;height:7px;border-radius:50%;background:var(--c);margin-right:5px}
.nx .dayline a{color:inherit;text-decoration:none}.nx .dayline .blk:hover a{text-decoration:underline;text-decoration-thickness:1px;text-underline-offset:3px}.nx .todo .weekline+.grps{margin-top:14px}
.nx .rest small{color:var(--nx-text-muted);margin:0 6px;white-space:nowrap}.nx .rest i.gone{opacity:.45}.nx .rest{display:flex;gap:5px;align-items:center;height:20px;max-width:760px}.nx .rest i{flex:1;height:5px;border-radius:9px;background:var(--nx-line)}.nx .rest i.on{background:var(--nx-accent);height:11px}
.nx .cicon{margin-right:6px}
@media (max-width:1120px){.nx .daycols{gap:calc(28px*var(--s)) 34px;grid-template-columns:minmax(0,1fr) min(264px,var(--side,264px))}.nx .daycols.flip{grid-template-columns:min(264px,var(--side,264px)) minmax(0,1fr)}.nx .headacts .find{min-width:0}.nx .headacts .find .lbl{display:none}.nx .cgrid{--w:clamp(130px,calc(var(--nx-card-min,232px) - 72px),380px)}}
@media (max-width:860px){.nx .daycols,.nx .daycols.flip{grid-template-columns:minmax(0,1fr)}.nx .today .daycols>.aside:has(.todo){order:-1}.nx .barfold{right:0}.nx .pagehead{flex-wrap:wrap}.nx .headsay{flex:1 0 100%}}
@media (max-width:760px){.nx .shell:not(.nav-hidden){grid-template-columns:minmax(0,1fr);grid-template-rows:auto 1fr}.nx .shell:not(.nav-hidden) .side{position:sticky;top:0;margin:0;width:auto;height:auto;border-radius:0;flex-direction:row;justify-content:flex-start;padding:6px 10px;gap:2px;overflow:auto hidden}.nx .shell:not(.nav-hidden) .side :is(a,.navbtn){width:42px;padding:10px 0}.nx .shell:not(.nav-hidden) .side :is(a,.navbtn)>span:not(.ni):not(.dot){position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0)}.nx .shell:not(.nav-hidden) .brand{margin:0 8px 0 4px}.nx .shell:not(.nav-hidden) .brand>span:last-child{display:none}.nx .shell:not(.nav-hidden) .side .foot{margin:0 0 0 auto;padding:0;flex-direction:row}.nx .shell:not(.nav-hidden) .side .pins{flex-direction:row;margin:0;padding:0;border:0}
.nx .main{padding:16px 18px 40px}.nx .dayline{flex-direction:column;gap:9px}.nx .dayline .blk{flex:none;display:flex;gap:10px;align-items:baseline;padding:1px 0 1px 15px}.nx .dayline .blk::before{top:2px;bottom:2px;right:auto;width:5px;height:auto}.nx .dayline .blk>b{flex:1}.nx .dayline .blk.past{display:none}.nx .dayline .nowmark{left:2.5px;top:var(--done)}.nx .dayline .blk.cur::before{background:linear-gradient(var(--c) var(--done),color-mix(in srgb,var(--c) 30%,var(--nx-bg)) var(--done))}}
/* courses as a list: a small picture, the name, the grade */
.nx.nx .today[data-nx-form=list] .cgrid{grid-template-columns:repeat(auto-fill,minmax(min(270px,100%),1fr));gap:4px 34px}
.nx.nx .today[data-nx-form=list] .ccard{display:grid;grid-template-columns:58px minmax(0,1fr);gap:0 13px;align-items:center;padding:7px 0;border:0;background:none;box-shadow:none;border-radius:0;overflow:visible;transform:none}
.nx.nx .today[data-nx-form=list] .cover{width:58px;height:40px;min-height:0;border-radius:min(var(--r),9px)}.nx.nx .today[data-nx-form=list] .cover :is(.photobtn,.pinned,.glyph){display:none}.nx.nx .today[data-nx-form=list] .cover .menubtn{inset:0;margin:auto}
.nx.nx .today[data-nx-form=list] .cbody{position:static;translate:none;max-width:none;opacity:1;pointer-events:auto;padding:0;background:none;min-width:0}.nx.nx .today[data-nx-form=list] .cbody .next{display:flex}.nx.nx .today[data-nx-form=list] .cactions{display:none}.nx.nx .today[data-nx-form=list] .cardmenu{grid-column:1/-1}
/* the school day standing in the side column: its classes under each other */
.nx .daycols:not(.one)>.aside .dayline{flex-direction:column;gap:9px}.nx .daycols:not(.one)>.aside .dayline .blk{flex:none;display:flex;gap:10px;align-items:baseline;padding:1px 0 1px 15px}.nx .daycols:not(.one)>.aside .dayline .blk::before{top:2px;bottom:2px;right:auto;width:5px;height:auto}.nx .daycols:not(.one)>.aside .dayline .blk>b{flex:1}.nx .daycols:not(.one)>.aside .dayline .nowmark{left:2.5px;top:var(--done)}.nx .daycols:not(.one)>.aside .dayline .blk.cur::before{background:linear-gradient(var(--c) var(--done),color-mix(in srgb,var(--c) 30%,var(--nx-bg)) var(--done))}
/* to do */
.nx .todo .grp>h3{font-family:var(--nx-font);font-weight:var(--nx-body-weight,400);font-size:.9em;color:var(--nx-text-muted);margin:calc(15px*var(--s)) 0 3px;border-radius:4px}.nx .todo .grp:first-of-type>h3{margin-top:2px}
.nx .todo .grp.bad>h3{color:var(--nx-danger)}.nx .todo .grp>h3.hit{animation:nxhit .9s}@keyframes nxhit{30%{color:var(--nx-accent)}}
.nx .todo ul{list-style:none;margin:0;padding:0}
.nx .wrow{display:flex;gap:12px;align-items:flex-start;padding:calc(6px*var(--s)) 0;min-width:0}
.nx .wrow .tick{margin-top:2px;align-self:flex-start}
.nx .star{appearance:none;background:none;border:0;padding:3px;margin:-2px 0;border-radius:var(--r);cursor:pointer;color:var(--nx-text-muted);display:inline-grid;place-items:center;flex:none;opacity:.6;transition:color .12s,opacity .12s,transform .09s}
.nx .star.btn{display:inline-flex;gap:6px;opacity:1;padding:4px 8px}
.nx .star:hover,.nx .star:focus-visible{opacity:1;color:var(--nx-star)}.nx .star:active{transform:scale(.86)}
.nx .star[aria-pressed=true]{opacity:1;color:var(--nx-star)}.nx .star[aria-pressed=true] svg{fill:currentColor}
.nx .star.btn[aria-pressed=true] span{color:var(--nx-text)}
.nx .starred{color:var(--nx-star);display:inline-grid;flex:none}.nx .starred svg{fill:currentColor}
.nx .todo .grp.gold>h3{color:var(--nx-text);display:flex;gap:6px;align-items:center}
.nx .eye{display:inline-flex;align-items:center;gap:6px;white-space:nowrap}@media (max-width:640px){.nx .headacts .eye span{display:none}}
.nx .acts{display:inline-flex;align-items:center;gap:4px}
.nx .covered{letter-spacing:.12em;color:var(--nx-text-muted)}
.nx .gradescovered{display:flex;gap:16px;align-items:center;justify-content:space-between;flex-wrap:wrap}
.nx .panelrow{display:flex;align-items:center;gap:8px}
.nx .panelrow .toolrow{flex:1;min-width:0}.nx .panelrow .moves{display:flex;flex:none}.nx .panelrow .moves .btn{padding:5px}
.nx .colname{font-size:.9em;color:var(--nx-text-muted);margin:calc(10px*var(--s)) 0 0}
.nx .wrow .what{display:flex;flex-direction:column;gap:1px;min-width:0;flex:1}
.nx .wrow .t{overflow-wrap:anywhere;font-size:1.03em;line-height:1.35}
.nx .wrow .t a{color:var(--nx-text);text-decoration:none}.nx .wrow .t a:hover{text-decoration:underline}
.nx .wrow .meta{display:flex;flex-wrap:wrap;gap:0 10px;align-items:center;font-size:.9em;color:var(--nx-text-muted)}
.nx .todo .wrow .meta:not(:has(.badge)){flex-wrap:nowrap}.nx .todo .wrow .meta>:not(.cname){flex:none}.nx .wrow .cname{display:block;min-width:0;max-width:100%;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.nx .graderail .dot{background:var(--c)}
.nx .todo .donelist{margin-top:10px}.nx .todo .donelist>summary{cursor:pointer;color:var(--nx-text-muted);font-size:.86em}
.nx .todo .donelist .t{text-decoration:line-through;color:var(--nx-text-muted);font-weight:400}
.nx .clear{display:flex;gap:14px;align-items:center;padding:calc(14px*var(--s)) 0}
.nx .clear p{color:var(--nx-text-muted);font-size:.9em;margin-top:2px}
.nx .clearmark{width:42px;height:42px;border-radius:50%;display:grid;place-items:center;flex:none;background:color-mix(in srgb,var(--nx-positive) 16%,transparent);color:var(--nx-positive)}
.nx .tick{appearance:none;-webkit-appearance:none;width:18px;height:18px;border:2px solid var(--c,var(--nx-text-muted));border-radius:50%;background:color-mix(in srgb,var(--c,var(--nx-text-muted)) 14%,transparent);cursor:pointer;margin:1px 0 0;flex:none;display:grid;place-items:center;transition:background .15s,transform .2s;position:relative}
.nx .tick::before{content:"";position:absolute;inset:-9px}
.nx .tick:hover{background:color-mix(in srgb,var(--c,var(--nx-accent)) 45%,transparent)}.nx .tick:active{transform:scale(.88)}
.nx .tick:checked{background:var(--c,var(--nx-accent));animation:nxpop .4s cubic-bezier(.3,1.7,.5,1)}@keyframes nxpop{0%{box-shadow:0 0 0 0 color-mix(in srgb,var(--c,var(--nx-accent)) 55%,transparent)}40%{transform:scale(1.2)}100%{box-shadow:0 0 0 9px transparent}}
.nx .tick::after{content:"";opacity:0;width:8px;height:4px;border-left:2px solid var(--c,var(--nx-text-muted));border-bottom:2px solid var(--c,var(--nx-text-muted));transform:rotate(-45deg) translate(1px,-1px);transition:opacity .15s}.nx .wrow:hover .tick:not(:checked)::after{opacity:.6}.nx .wrow .tick:not(:checked):hover::after,.nx .tick:focus-visible::after{opacity:1}
@keyframes nx-knock{from{opacity:0;transform:translateY(14px)}}@keyframes nx-toast{from{opacity:0;transform:translate(-50%,14px)}}
.nx .bulk{padding:2px 0 10px}
.nx .tick:checked::after{opacity:1;content:"";width:8px;height:4px;border-left:2px solid var(--nx-bg);border-bottom:2px solid var(--nx-bg);transform:rotate(-45deg) translate(1px,-1px)}
.nx .quietline{padding-top:8px;font-size:.88em}.nx .quietline .btn{padding-left:0}
/* seven days */
.nx .weekline .days{display:flex}
.nx .weekline .wk{flex:1;min-width:0;display:grid;justify-items:center;gap:3px;padding:2px 0;background:none;border:0;border-radius:var(--r);cursor:pointer;color:var(--nx-text)}
.nx .weekline .wk .wd{font-size:.84em;color:var(--nx-text-muted)}
.nx .weekline .wk b{width:29px;height:29px;display:grid;place-items:center;border-radius:50%;font-weight:400;font-variant-numeric:tabular-nums}
.nx .weekline .wk:hover b{box-shadow:0 0 0 1.5px var(--nx-border)}.nx .weekline .wk.today b{background:var(--nx-accent);color:var(--nx-on-accent,#fff)}
.nx .weekline .pips{display:flex;gap:2px;height:7px;align-items:center}
.nx .weekline .pips i{width:5px;height:5px;border-radius:50%;background:var(--c)}
.nx .weekline .pips em{font-style:normal;font-size:.72em;color:var(--nx-text-muted)}
.nx .weeknote{font-size:.9em;color:var(--nx-text-muted);margin-top:8px}
/* grades */
.nx .graderail ul{list-style:none;margin:0;padding:0}
.nx .graderail li button{display:flex;gap:10px;align-items:center;width:100%;background:none;border:0;border-radius:var(--r);padding:calc(5px*var(--s)) 0;cursor:pointer;text-align:left}
.nx .graderail li button:hover .n{text-decoration:underline}
.nx .graderail .n{flex:1;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.nx .graderail .v{font-variant-numeric:tabular-nums;white-space:nowrap}
.nx .graderail .spark{flex:none;opacity:.85}
.nx .gradepill.derived,.nx .graderail .v.derived{text-decoration:underline dotted;text-decoration-thickness:1px;text-underline-offset:3px}
.nx .gradepill{max-width:100%;overflow:hidden;text-overflow:ellipsis}
@media (max-width:640px){.nx .graderail .spark{display:none}}
/* courses */
.nx .ccard .cover.art{background-size:cover;background-position:center}.nx .ccard .cover.px{image-rendering:pixelated}
.nx .ctitle{display:flex;gap:10px;align-items:baseline;justify-content:space-between}
.nx .ctitle h3{min-width:0;overflow-wrap:anywhere;display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:2;overflow:hidden}
.nx .gradepill{flex:none;font-size:.96em;font-variant-numeric:tabular-nums;text-decoration:none;color:var(--nx-text-muted);white-space:nowrap}.nx .gradepill:hover{color:var(--nx-text);text-decoration:underline}
.nx .ccard .ctasks{list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:3px}
.nx .ccard .ctasks li{display:flex;gap:8px;align-items:center;min-width:0;font-size:.9em}
.nx .ccard .ctasks li>span{display:flex}
.nx .ccard .ctasks .t{flex:1;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;display:block}
.nx .ccard .ctasks .when{flex:none;color:var(--nx-text-muted);font-size:.9em}
.nx .ccard .ctasks .done .t{text-decoration:line-through;color:var(--nx-text-muted)}
.nx .hiddenlist{margin-top:14px}.nx .hiddenlist summary{cursor:pointer;color:var(--nx-text-muted)}
.nx .ctasks a{text-decoration:none}.nx .ctasks a:hover{text-decoration:underline}
.nx .cover .menubtn{opacity:0;transition:opacity .15s}
.nx .ccard:hover .menubtn,.nx .ccard:focus-within .menubtn,.nx .cover .menubtn[aria-expanded=true]{opacity:1}
@media (hover:none){.nx .cover .menubtn{opacity:1}}
.nx .ccard .next{display:flex;gap:8px;justify-content:space-between;color:var(--nx-text-muted)}.nx .ccard .next a,.nx .ccard .next .t{min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:inherit;text-decoration:none}.nx .ccard .next a:hover{text-decoration:underline;color:var(--nx-text)}.nx .ccard .next .muted{flex:none}
/* what you can do with a course shows when you reach for it */
@media (hover:hover){.nx[data-nx-names=on] .today .cactions{position:absolute;left:6px;right:6px;top:calc(var(--nx-cover-h,132px) + var(--grow,0px) - 38px);margin:0;height:32px;justify-content:space-around;align-items:center;background:color-mix(in srgb,var(--nx-bg) 94%,transparent);border-radius:max(calc(min(var(--rl),18px) - 4px),0px);opacity:0;transform:translateY(5px);transition:opacity .16s,transform .22s cubic-bezier(.2,.8,.2,1)}
.nx[data-nx-names=on] .today .ccard:hover .cactions,.nx[data-nx-names=on] .today .ccard:focus-within .cactions{opacity:1;transform:none}}
/* A class is known by its color: its name, its tick, its count. What can be pressed looks it. */
.nx .cgrid .cactions{flex-wrap:nowrap;gap:4px;margin:7px 0 0 -7px}.nx .cgrid .cactions a{position:relative;padding:6px 9px}.nx .cgrid .cactions a>span{position:absolute;width:1px;height:1px;overflow:hidden;clip-path:inset(50%)}.nx .cgrid .cactions a:hover{color:var(--ink);background:color-mix(in srgb,var(--ink) 14%,transparent)}.nx .cgrid .cactions .ico{width:18px;height:18px;transition:scale .16s}.nx .cgrid .cactions a:hover .ico{scale:1.14}
.nx .cactions .num{min-width:16px;height:16px;padding:0 4px;border-radius:9px;background:var(--ink);color:var(--nx-bg);font-size:.72rem;line-height:16px;text-align:center;font-weight:700}.nx .today .cactions .num{position:absolute;left:21px;top:0}
.nx:not([data-nx-names=on]) .ccard .cbody h3,.nx:not([data-nx-names=on]) .ccard .cbody h3 a{color:var(--ink,var(--nx-text));font-weight:max(600,var(--nx-head-weight,600))}
.nx .cover .gradepill{padding:3px 9px;border-radius:99px;background:color-mix(in srgb,var(--nx-course,var(--nx-accent)) 12%,var(--nx-surface));color:var(--nx-text);font-weight:700;font-size:.88em;text-decoration:none;box-shadow:0 1px 5px rgba(0,0,0,.28);transition:scale .16s}.nx .cover .gradepill:hover{color:var(--nx-text);scale:1.07}
.nx .ccard .next{align-items:center}.nx .ccard .next>a,.nx .ccard .next>.t{flex:1}.nx .ccard .next .tick{flex:none;width:16px;height:16px;margin:0;border-width:1.5px}.nx .ccard .next.clear{justify-content:flex-start;gap:5px;color:var(--ink)}
/* Light: one lamp over Home in the theme's own color, where the sun would stand. Drawn once, never animated; the drawn-line themes go without. */
.nx:is([data-nx-skin=classic],[data-nx-skin=midnight],[data-nx-skin=pastel],[data-nx-skin=glass]) .today[data-nx-side]{position:relative;isolation:isolate}.nx:is([data-nx-skin=classic],[data-nx-skin=midnight],[data-nx-skin=pastel],[data-nx-skin=glass]) .today[data-nx-side]::before{content:"";position:absolute;z-index:-1;left:0;right:0;top:-28px;height:400px;pointer-events:none;-webkit-mask-image:linear-gradient(transparent,#000 90px);mask-image:linear-gradient(transparent,#000 90px);background:radial-gradient(40% 100% at var(--sun,50%) 0,color-mix(in srgb,var(--nx-accent) var(--lamp,17%),transparent),color-mix(in srgb,var(--nx-accent) calc(var(--lamp,17%)*.35),transparent) 50%,transparent)}.nx[data-nx-base=light]{--lamp:11%}
.nx .ccard .cover::after{content:"";position:absolute;inset:0;border-radius:inherit;pointer-events:none;box-shadow:inset 0 0 0 1px rgba(255,255,255,.07),inset 0 1px 0 rgba(255,255,255,.16)}.nx .ccard .cover{transition:box-shadow .28s}
.nx .calm{display:flex;align-items:center;gap:9px;padding:4px 2px 12px;font-weight:600}.nx .calm .ico,.nx .rest .ringsay .ico{color:var(--nx-positive)}.nx .ringbox.rest{opacity:.9;height:auto;display:block}.nx .ringbox.rest .ringsay span{font-size:11.5px;color:var(--nx-text-muted)}.nx .progress .rest+.weeknote{text-align:center;margin-top:10px}
.nx .nowpanel.away{margin:0}.nx .nowpanel.away .now{align-items:center;margin-bottom:9px}.nx .nowpanel.away .acts{margin-left:auto;display:flex;align-items:center;gap:4px}.nx .nowpanel.away .acts .btn{padding:2px 6px}.nx .nowpanel.away [aria-expanded=true] .ico{transform:rotate(180deg)}.nx .nowpanel.away .rest{margin-bottom:0!important;max-width:none}.nx .nowpanel.away .dayline{margin-top:14px}
.nx .daycols>.maincol>.pagehead{margin-bottom:0}@media (max-width:860px){.nx .today .daycols:has(>.maincol>.pagehead)>.maincol{display:contents}.nx .today .daycols>.maincol>.pagehead{order:-3}.nx .today .daycols>.maincol>.nowpanel{order:-2}}
.nx :is(.btn,.cactions a,.tabs button,.views button):active:not(:disabled){scale:.97}.nx .side :is(a,.navbtn) .ni{transition:scale .18s cubic-bezier(.3,1.6,.5,1)}.nx .side :is(a,.navbtn):hover .ni{scale:1.12}.nx .side :is(a,.navbtn):active .ni{scale:.94}
@media (prefers-reduced-motion:no-preference){@keyframes nxsettle{from{opacity:0;transform:translateY(10px)}}@keyframes nxfade{from{opacity:0}}
.nx .arrive>:not(.today){animation:nxfade .2s ease-out}.nx .arrive .today :is(.pagehead,.nowpanel,.aside>*){animation:nxsettle .42s cubic-bezier(.2,.8,.2,1) backwards}.nx .arrive .today .aside>*{animation-delay:.12s}.nx .arrive .today .cgrid>* .ccard{animation:nxsettle .46s cubic-bezier(.2,.8,.2,1) backwards;animation-delay:.32s}.nx .arrive .today .cgrid>:nth-child(1) .ccard{animation-delay:40ms}.nx .arrive .today .cgrid>:nth-child(2) .ccard{animation-delay:75ms}.nx .arrive .today .cgrid>:nth-child(3) .ccard{animation-delay:110ms}.nx .arrive .today .cgrid>:nth-child(4) .ccard{animation-delay:145ms}.nx .arrive .today .cgrid>:nth-child(5) .ccard{animation-delay:180ms}.nx .arrive .today .cgrid>:nth-child(6) .ccard{animation-delay:215ms}.nx .arrive .today .cgrid>:nth-child(7) .ccard{animation-delay:250ms}.nx .arrive .today .cgrid>:nth-child(8) .ccard{animation-delay:285ms}}
.nx .pagepop{width:264px;max-height:min(70vh,560px);overflow:auto;padding:14px 16px 16px;background:var(--nx-surface);color:var(--nx-text);border:1px solid var(--nx-border);border-radius:max(min(var(--rl),18px),4px);box-shadow:0 14px 40px -12px rgba(0,0,0,.5)}.nx .pagepop.bar{position:absolute;left:calc(100% + 10px);bottom:12px;z-index:5}.nx .rail.top~.pagepop.bar{left:auto;right:16px;top:64px;bottom:auto}.nx .pagepop>.stack>.btn{width:100%}
.nx :is(.tabs,.views,.seg,.todotabs){position:relative;isolation:isolate}.nx .glide{position:absolute;z-index:-1;pointer-events:none;margin:0;padding:0}.nx .leaf{position:fixed!important;z-index:40;margin:0!important;pointer-events:none;box-sizing:border-box}
@media (prefers-reduced-motion:no-preference){.nx .fold::details-content{opacity:0;translate:0 -5px;transition:opacity .18s,translate .18s cubic-bezier(.2,.8,.2,1)}.nx .fold[open]::details-content{opacity:1;translate:0}.nx .cactions .ico,.nx .ritem svg,.nx .star .ico{transition:transform .18s cubic-bezier(.3,1.6,.5,1),color .15s}.nx .cactions a:hover .ico{transform:translateY(-1.5px)}.nx .ritem:hover svg{transform:scale(1.1)}.nx .ritem:active svg{transform:scale(.94)}.nx .today .ccard:has(>.cover:active){scale:.985}}
.nx .today .ccard{transition:transform .2s cubic-bezier(.2,.8,.2,1)}@media (hover:hover) and (prefers-reduced-motion:no-preference){.nx .today .ccard:hover{transform:translateY(-3px)}}@media (hover:hover){.nx .today .ccard:hover .cover{box-shadow:0 16px 28px -16px color-mix(in srgb,var(--nx-course) 75%,#000)}}
.nx .gpahero .check{align-self:center;white-space:nowrap}.nx.nx .check input.switch{width:36px;height:21px}.nx.nx.nx.nx.nx .gpacard .cover{box-shadow:none;background-image:var(--gpa)!important;background-color:var(--nx-raise)!important;color:var(--nx-text);text-decoration:none;align-items:flex-start}.nx .gpacard .cover{flex:1;height:auto;min-height:var(--nx-cover-h,132px);display:flex;flex-direction:column;align-items:flex-start;gap:1px;padding:13px 15px 12px;border-radius:inherit}.nx .gpacard .gpaname{font-weight:600;font-size:.95em;color:var(--nx-text-muted)}.nx .gpacard .gpanum{font-family:var(--nx-head-font,var(--nx-font));font-size:clamp(38px,calc(var(--nx-cover-h,132px)*.4),68px);line-height:1;font-weight:800;letter-spacing:-.03em;font-variant-numeric:tabular-nums}.nx .gpacard .gpafoot{margin-top:5px;display:flex;flex-direction:column;font-size:.88em;line-height:1.4;color:var(--nx-text-muted)}.nx.nx .today[data-nx-form=list] .gpanum{display:none}
.nx .today .sechead h2,.nx .withbar .sechead h2{color:var(--nx-text);font-weight:max(600,var(--nx-head-weight,600))}.nx .pagehead h1{font-size:2.05em;font-weight:max(650,var(--nx-head-weight,650));letter-spacing:-.025em}.nx .pagehead .headline{margin:0 0 3px;min-height:0;gap:0 12px;line-height:1.5}.nx .pagehead .dateline{font-weight:600;color:var(--nx-accent);font-size:.95em}
.nx :is(.btn.primary,.btn.addtask){box-shadow:inset 0 -3px 0 rgba(0,0,0,.2);font-weight:650;transition:transform .08s,filter .12s}.nx :is(.btn.primary,.btn.addtask):active:not(:disabled){transform:translateY(2px);box-shadow:inset 0 -1px 0 rgba(0,0,0,.2)}
.nx .cover>.pic,.nx .cover .cimg canvas,.nx .cover .cimg img{transition:scale .8s cubic-bezier(.2,.7,.2,1)}@media (hover:hover){.nx .ccard:hover :is(.cover>.pic,.cimg canvas,.cimg img){scale:1.045}}
.nx .pic{position:absolute;inset:0;width:100%;height:100%;object-fit:cover;display:block}
@media (prefers-reduced-motion:reduce){.nx *,.nx *::before,.nx *::after{animation-duration:.01ms!important;transition-duration:.01ms!important}}
.nx{accent-color:var(--nx-accent)}
.nx .lpick .lt-frame{position:relative;display:block}.nx .lt-art{position:absolute;inset:0;background:center/cover;transition:transform .5s cubic-bezier(.2,.7,.2,1)}.nx .lpick:hover .lt-art{transform:scale(1.05)}
.nx .lt-frame .mkside{position:absolute;left:0;bottom:0;width:18px;height:46px;padding:6px 5px}.nx .lt-frame .mkside i{width:8px;height:8px}
.nx .lt-frame .mkin{position:absolute;left:18px;right:0;bottom:0;height:46px;padding:0 8px 0 10px;flex-direction:row;align-items:center;justify-content:space-between;gap:8px;background:var(--nx-bg)}
.nx .lt-frame .mkin b{font-size:1.12em;line-height:1.15;min-width:0;overflow:hidden;text-overflow:ellipsis}.nx .lt-frame .mkpics{flex:none;display:flex;gap:4px}.nx .lt-frame .mkpics i{flex:none;width:40px;height:28px;border-radius:min(4px,var(--nx-radius))!important}
@media (prefers-reduced-motion:reduce){.nx .lt-art{transition:none}}
.nx .lgrid.mini .lt-frame .mkin{height:32px}.nx .lgrid.mini .lt-frame .mkside{height:32px}.nx .lgrid.mini .lt-frame .mkin b{font-size:1em}.nx .lgrid.mini .mkpics{display:none}
/* first run: the chosen world on the left, one question at a time on the right */
.nx .palette[data-nx-onboarding]{background:rgba(6,6,14,.62)}
.nx .welcome{width:min(980px,94vw);height:min(620px,94vh);display:grid;grid-template-columns:minmax(0,5fr) minmax(0,6fr);background:var(--nx-surface);color:var(--nx-text);border-radius:max(var(--rl),6px);overflow:hidden;box-shadow:0 30px 90px -20px rgba(0,0,0,.6)}
.nx .wart .wpic{position:absolute;inset:0;width:100%;height:100%;object-fit:cover;object-position:32% 50%}.nx .wart{position:relative;overflow:hidden;display:flex;align-items:flex-end;padding:30px;color:#fff}.nx .wart p{z-index:1}.nx .wart::before{content:"";z-index:1;position:absolute;inset:0;background:linear-gradient(transparent 35%,rgba(4,4,12,.78))}
.nx .wart p{position:relative;font-family:var(--nx-head-font);font-weight:var(--nx-heading-weight,650);font-size:2.3em;line-height:1.05;letter-spacing:-.01em;text-wrap:balance;margin:0}.nx .wart .mark{z-index:1;position:absolute;top:26px;left:30px;font-weight:700;letter-spacing:.01em}
.nx .wask{display:flex;flex-direction:column;min-height:0}.nx .wbody{flex:1;min-height:0;overflow:auto;padding:34px 34px 14px;display:flex;flex-direction:column;gap:14px}.nx .wbody>*{flex:none}.nx .wbody h1{font-size:1.75em;line-height:1.12}
.nx .wfoot{display:flex;justify-content:space-between;align-items:center;gap:12px;padding:16px 34px 22px}.nx .wdots{display:flex;gap:7px;margin:0}.nx .wdots i{width:22px;height:4px;border-radius:4px;background:color-mix(in srgb,var(--nx-text) 18%,transparent)}.nx .wdots i.on{background:var(--nx-accent)}
.nx .palette .wbody .list{margin:0}.nx .palette .wbody .list li{cursor:default;padding:7px 0}.nx .wworlds{display:grid;grid-template-columns:1fr 1fr;gap:12px;padding:4px}.nx .wworlds .lt-frame .mkin b{font-size:1.1em}
.nx .whomes{display:grid;grid-template-columns:auto auto 1fr;gap:4px 14px;align-items:center}.nx .whomes .small{grid-column:2/-1}.nx .whomes .seg{margin:0;width:max-content}
.nx .palette .wbody .switch{width:38px;font-size:1em}.nx .wopt{display:flex;gap:14px;justify-content:space-between;align-items:flex-start;padding:12px 0;border-top:1px solid var(--nx-line);cursor:pointer}.nx .wopt b{display:block}.nx .wopt .switch{flex:none;margin-top:2px}
@media (max-width:760px){.nx .welcome{grid-template-columns:1fr;grid-template-rows:120px minmax(0,1fr)}.nx .wart{padding:18px}.nx .wart p{font-size:1.5em}.nx .wart .mark{display:none}.nx .wbody{padding:20px 20px 8px}.nx .wfoot{padding:12px 20px 16px}}
.nx .jump{display:grid;grid-template-columns:repeat(auto-fill,minmax(230px,1fr));gap:8px}.nx .jump a{display:flex;gap:10px;align-items:center;padding:11px 12px;border-radius:var(--r);color:var(--nx-text);text-decoration:none;background:var(--nx-card,var(--nx-surface));border:1px solid var(--nx-border);min-width:0}.nx .jump a:hover{border-color:var(--nx-accent)}.nx .jump a span:nth-child(2){flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.nx .studiocall{display:flex;justify-content:space-between;align-items:center;gap:16px;flex-wrap:wrap}
/* ---------- work, grades, calendar, settings */
.nx .work .head{align-items:baseline;margin-bottom:14px}
.nx .views{display:flex;flex-wrap:wrap;gap:2px;margin:0 0 14px -11px;align-items:center}
.nx .fold{border-top:1px solid var(--nx-line)}.nx .folds>.fold:last-child,.nx .gradeRow .fold:last-child{border-bottom:0}.nx .folds{min-width:0}
.nx .fold>summary{display:flex;align-items:center;gap:12px;min-height:calc(46px*var(--s));padding:6px 4px;cursor:pointer;list-style:none;border-radius:var(--r)}.nx .fold>summary::-webkit-details-marker,.nx .popmenu>summary::-webkit-details-marker{display:none}.nx .fold>summary:hover{background:var(--nx-raise)}
.nx .fold>summary>.ftitle{flex:1;min-width:0;display:flex;flex-wrap:wrap;align-items:center;gap:0 8px;font-weight:500;overflow-wrap:anywhere}.nx .fold>summary>.fnote{display:flex;align-items:center;gap:16px;color:var(--nx-text-muted);font-variant-numeric:tabular-nums}.nx .fnote b{color:var(--nx-text);font-weight:500;min-width:76px;text-align:right}
.nx .fold>summary>.ico,.nx .rowfold .ico,.nx .work .grp>h3 .ico{flex:none;color:var(--nx-text-muted);transition:transform .16s}.nx .fold[open]>summary>.ico,.nx .rowfold[aria-expanded=true] .ico,.nx .work .grp>h3 [aria-expanded=true] .ico{transform:rotate(180deg)}
.nx .fold>.fbody{padding:4px 4px calc(18px*var(--s))}.nx .cats .fold>.fbody{padding-left:16px}.nx .cats .fold>.fbody .list>li{padding:6px 0;border:0}.nx .gradeRow{display:block!important;padding:0!important}.nx .gradeRow>.fold{border:0}.nx .gradeRow .cats{margin:0 0 6px 20px}.nx .gradeRow>.fold>.fbody>.row{margin-left:24px}
.nx .popmenu{position:relative}.nx .popmenu>summary{list-style:none}.nx .popmenu>.partpop{right:0;top:36px;width:240px;outline:0}
.nx .coursegrade{display:grid;grid-template-columns:minmax(0,1fr) 320px;gap:calc(20px*var(--s)) 48px;align-items:start}.nx .coursegrade>.stack{min-width:0}.nx .coursegrade .pickcourse{font-size:1.1em;font-weight:500;field-sizing:content;max-width:min(100%,420px)}.nx .coursegrade>.stack>div>.big{display:flex;align-items:center;gap:8px;font-size:2.6em;line-height:1.15;font-weight:400}.nx .out .ico{transform:rotate(-45deg)}
/* the what-if stands beside the scores it follows */
.nx .whatif{position:sticky;top:16px;max-height:calc(100vh - 32px);overflow:hidden auto;scrollbar-width:thin;padding:18px 20px 6px;border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:max(var(--rl),6px);background:var(--nx-sheet,var(--nx-bg))}.nx .whatif h2{font-weight:max(600,var(--nx-head-weight,600))}.nx .whatnow{padding:8px 0 16px}.nx .whatnow .row{margin-top:12px;flex-wrap:nowrap}.nx .whatnow .row input{flex:1;min-width:0;width:0}.nx .whatnow .row .btn{flex:none}
.nx .whatbig{display:flex;align-items:baseline;gap:10px;font-size:2.3em;line-height:1.2;font-weight:600;font-variant-numeric:tabular-nums}.nx .whatbig.sim{background:none;color:var(--nx-accent)}.nx .whatbig b{font-weight:inherit}.nx .whatdiff{font-size:.44em;padding:2px 9px;border-radius:99px;color:var(--nx-text-muted);background:var(--nx-line)}.nx .whatdiff[data-dir=up]{color:var(--nx-positive);background:color-mix(in srgb,var(--nx-positive) 16%,transparent)}.nx .whatdiff[data-dir=down]{color:var(--nx-danger);background:color-mix(in srgb,var(--nx-danger) 16%,transparent)}
.nx .whatlist{margin-top:10px!important;border-top:1px solid var(--nx-line)}.nx .whatlist:empty{display:none}.nx .whatlist li{display:flex;flex-wrap:wrap;align-items:center;gap:2px 8px;padding:7px 0}.nx .whatlist .n{flex:1 1 90px;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}.nx .whatlist .v{font-variant-numeric:tabular-nums}.nx .whatlist .btn{padding:0 2px}.nx .whatadd{display:flex;flex-direction:column;gap:8px}.nx .whatadd :is(input,select){width:100%;min-width:0}.nx .whatadd .row{flex-wrap:nowrap}
.nx .whatedit{display:inline-flex;align-items:center;gap:7px;font-variant-numeric:tabular-nums;white-space:nowrap}.nx li:has(>.whatedit){align-items:center}.nx .whatedit>input{width:64px;padding:4px 8px;text-align:right;border-radius:8px;-moz-appearance:textfield;appearance:textfield}.nx .whatedit>input::-webkit-inner-spin-button{display:none}.nx .whatedit .of{min-width:40px;color:var(--nx-text-muted)}.nx .whatedit.on>input{border-color:var(--nx-accent);background:color-mix(in srgb,var(--nx-accent) 12%,var(--nx-surface));font-weight:600}.nx .whatedit.gone>:not(.skip){opacity:.45;text-decoration:line-through}
.nx .whatedit .skip{display:inline-flex;align-items:center;gap:5px;margin-right:6px;color:var(--nx-text-muted);font-size:.9em;cursor:pointer;transition:opacity .12s}@media (hover:hover){.nx .whatedit:not(.gone) .skip{opacity:0}.nx li:is(:hover,:focus-within)>.whatedit .skip{opacity:1}}
@media (max-width:1060px){.nx .coursegrade{grid-template-columns:minmax(0,1fr)}.nx .whatif{position:static;max-height:none;order:-1}}
.nx .withbar{position:relative}.nx .withbar .maincol>*{max-width:none}.nx .barfold{position:absolute;right:-26px;top:3px;width:24px;height:28px;padding:0;color:var(--nx-text-muted);z-index:2}.nx .barfold .ico{transform:rotate(-90deg)}.nx .withbar.shut .barfold .ico{transform:rotate(90deg)}
.nx .rowfold{flex:none;width:26px;height:22px;align-self:flex-start;display:grid;place-items:center;padding:0;border:0;border-radius:7px;background:none;color:inherit;cursor:pointer}.nx .rowfold:hover{background:var(--nx-line)}.nx .wrow:has(>.wmore){flex-wrap:wrap}.nx .wmore{flex:1 0 100%;display:flex;flex-direction:column;gap:9px;padding:4px 0 8px 32px}.nx .wmore p{margin:0;font-size:.94em}.nx .wmore textarea{width:100%;max-width:560px;resize:vertical}
.nx .workbar{display:flex;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:8px 18px;margin-bottom:12px}.nx .workbar :is(.views,.filters){margin-bottom:0}.nx .workbar .filters{flex-wrap:nowrap;gap:6px}.nx .workbar .filters input{flex:0 1 130px;min-width:90px}.nx .workbar .filters select{max-width:128px}.nx .workbar .views button{padding:7px 9px}
.nx .work .grp>h3 button{display:flex;align-items:center;gap:7px;padding:2px 0;border:0;background:none;color:inherit;font:inherit;cursor:pointer}.nx .work .grp>h3 .n{opacity:.75;font-variant-numeric:tabular-nums}.nx .work .ledger .grp.shut{min-height:44px}
.nx .views .n{color:color-mix(in srgb,var(--nx-text-muted) 78%,var(--nx-text));font-variant-numeric:tabular-nums;font-size:.9em}
.nx .views select.moreviews{border:0;background:transparent;width:auto;field-sizing:content;flex:none;color:var(--nx-text-muted);padding:7px 6px}
.nx .views select.moreviews.on{color:var(--nx-text);background:var(--nx-line)}
.nx .filters{display:flex;flex-wrap:wrap;gap:8px;margin-bottom:8px}
.nx .filters input{flex:1 1 200px;max-width:320px}
.nx .work .ledger .grp{display:grid;grid-template-columns:130px minmax(0,1fr);border-bottom:1px solid var(--nx-line)}
.nx .work .ledger .grp>h3{font-size:.86em;font-weight:500;color:var(--nx-text-muted);padding-top:calc(11px*var(--s))}.nx .work .ledger .grp.hot>h3{color:var(--nx-text);font-weight:500}
@media (max-width:640px){.nx .work .ledger .grp{grid-template-columns:minmax(0,1fr)}}
.nx .ledger ul.list>li.wrow{padding:calc(9px*var(--s)) 8px;gap:11px;align-items:flex-start;border-top:0}
.nx .ledger ul.list>li.wrow+li.wrow{border-top:1px solid color-mix(in srgb,var(--nx-border) 60%,transparent)}
.nx .ledger .grp.plain{grid-template-columns:minmax(0,1fr)}
.nx .work .ledger .grp>h3{font-family:var(--nx-font)}
.nx .month{display:grid;grid-template-columns:repeat(7,minmax(0,1fr));border-bottom:1px solid var(--nx-border)}
.nx .month .wd{font-size:.78em;color:var(--nx-text-muted);padding:0 6px 6px}
.nx .month>div:not(.wd){border-top:1px solid var(--nx-border);min-height:96px;padding:6px 5px;min-width:0}
.nx .month .num{font-size:.82em;color:var(--nx-text-muted);width:22px;height:22px;display:grid;place-items:center;border-radius:50%;font-variant-numeric:tabular-nums}
.nx .month .today .num{background:var(--nx-text);color:var(--nx-bg);font-weight:500}
.nx .month .ev{font-size:.76em;line-height:1.3;padding:3px 5px;margin-top:3px;border-radius:4px;background:color-mix(in srgb,var(--c) 12%,var(--nx-surface));border-left:3px solid var(--c);overflow:hidden;display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:2;overflow-wrap:anywhere}
.nx .gpahero{display:flex;justify-content:space-between;align-items:flex-end;gap:16px 24px;flex-wrap:wrap;margin:6px 0 18px}
.nx .gpahero.card{margin:0;padding:calc(16px*var(--s)) calc(18px*var(--s))}
.nx .gpafigs{display:flex;gap:28px;flex-wrap:wrap;align-items:flex-end}
.nx .gpafig .figure{font-size:3.2em;font-weight:300;line-height:1.05;letter-spacing:-.03em;font-variant-numeric:tabular-nums}
.nx .figure{font-size:4.6em;font-weight:300;line-height:1.05;letter-spacing:-.03em;font-variant-numeric:tabular-nums}
.nx .overview>ul.list{border-top:1px solid var(--nx-border);border-bottom:1px solid var(--nx-border);margin-bottom:12px}
.nx .gradeRow{align-items:center!important}
/* the dated list, the month and the course grades sit on the same surface as Home's panels */
.nx .overview>ul.list{border-color:var(--nx-line)}
.nx .work .ledger .grp:last-child,.nx .overview>ul.list>li:last-child{border-bottom:0}
.nx .month .today .num{background:var(--nx-accent);color:var(--nx-on-accent,#fff)}
.nx .gradeRow .grow>a{text-decoration:none;color:var(--nx-text)}.nx .gradeRow .grow>a:hover{text-decoration:underline}
.nx .gradeRow .grow>a b{font-weight:500}
.nx .gradeRow .right{text-align:right;min-width:116px}
.nx .gradeRow .big.small-big{font-size:1.3em;font-weight:500}
.nx .gradeRow .spark{flex:none;opacity:.85}
/* GPA calculator rows and aligned columns */
.nx .gpalist{padding:4px calc(16px*var(--s))}
.nx .gpahead,.nx .gpaRow{display:grid;grid-template-columns:20px minmax(150px,1fr) auto;gap:8px 14px;align-items:center}
.nx .gpahead{padding:8px 0 6px;border-bottom:1px solid var(--nx-border);font-size:.8em;color:var(--nx-text-muted);font-weight:500}
.nx .gpaRow{padding:calc(9px*var(--s)) 0;border-top:1px solid color-mix(in srgb,var(--nx-border) 75%,transparent)}
.nx .gpaRow.first{border-top:0}
.nx .gpaRow.off{opacity:.55}
.nx .gpaRow input[type=checkbox]{margin:0;width:16px;height:16px;accent-color:var(--nx-accent)}
.nx .gpaControls{display:flex;gap:8px;align-items:center;flex-wrap:nowrap}
.nx .gpaControls .gpa-grade{width:76px}
.nx .gpaControls .gpa-level{width:114px}
.nx .gpaControls .gpa-credits{width:68px;text-align:right;font-variant-numeric:tabular-nums}
.nx .gpaControls .gpa-period{width:128px}
.nx .gpaControls .gpa-rm{width:68px;text-align:right}
.nx .gpa-level-row input[type=text]{width:min(220px,100%)}
.nx .gpa-level-row input[type=number]{width:80px;text-align:right;font-variant-numeric:tabular-nums}
/* Grade Insights */
.nx .insights-summary{display:flex;justify-content:space-between;align-items:center;gap:12px 24px;flex-wrap:wrap}
.nx .insights-nums{display:flex;gap:28px;align-items:baseline;flex-wrap:wrap}
.nx .insights-num .big{font-size:2.1em;font-weight:300;line-height:1.1;letter-spacing:-.02em}
.nx .insights-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:calc(14px*var(--s));align-items:start}
/* Grade History */
.nx .gchart{display:block;width:100%;height:auto}
.nx .gcontrols{align-items:flex-end;gap:12px}.nx .gcontrols .seg{margin:0}
.nx .glead{display:flex;align-items:baseline;gap:18px;flex-wrap:wrap}.nx .glead p{margin:0;flex:1 1 260px;color:var(--nx-text-muted);max-width:62ch}
.nx .gnow{font-family:var(--nx-head-font);font-size:2.6em;line-height:1;letter-spacing:-.01em;border-bottom:4px solid var(--c);padding-bottom:6px}
.nx .ghistoff{max-width:640px}.nx .gheld{opacity:.6}
.nx .chart-readout{min-height:1.45em;color:var(--nx-text-muted);font-variant-numeric:tabular-nums}
.nx .chart-readout.active{color:var(--nx-text)}
.nx .readings td.grade-cell,.nx .readings td.num{white-space:nowrap;font-variant-numeric:tabular-nums}
@media (min-width:640px){.nx .readings td:first-child{white-space:nowrap}}
/* Settings & Overview ruled sections */
.nx .settings .card,.nx .overview .card,.nx .ruled-sec{background:transparent;box-shadow:none;border-width:1px 0 0;border-style:solid;border-color:var(--nx-border);border-radius:0;padding:calc(16px*var(--s)) 0}
.nx .settings>div>.stack>.card:first-child,.nx .settings>div>.card:first-child{border-top-width:0}
.nx .settings .card h2,.nx .ruled-sec h2{font-size:1.02em}
.nx .settings .stack>.field>select,.nx .settings .stack>.field>input[type=text]{max-width:420px}
.nx .settings .field.sl{max-width:520px}
.nx .settings>div>.stack>:is(.panel,.card:not(.studiocall)):not(:has(.applib,canvas,.lgrid)){max-width:860px}
.nx .settings-foot{padding-top:calc(14px*var(--s));border-top:1px solid var(--nx-border)}
.nx .datatable td:last-child{text-align:right;width:1%}
@media (max-width:860px){.nx .insights-grid{grid-template-columns:minmax(0,1fr)}}
@media (max-width:760px){
.nx .gpahead .gpaControls{display:none}
.nx .gpaRow{grid-template-columns:20px minmax(0,1fr);align-items:start}
.nx .gpaRow input[type=checkbox]{margin-top:3px}
.nx .gpaControls{grid-column:2/3;flex-wrap:wrap}
.nx .gpaControls .gpa-period{width:auto;flex:1 1 120px}
.nx .gpaControls .gpa-rm{width:auto}
}
@media (max-width:640px){.nx .badge{white-space:normal}}
@media (max-width:640px){.nx .gradeRow .spark{display:none}.nx .month>div:not(.wd){min-height:56px}.nx .month .ev{font-size:0;padding:2px;height:7px}}
/* ---------- appearance */
.nx .studiogrid{display:grid;grid-template-columns:minmax(0,300px) minmax(0,1fr);gap:28px;align-items:start}
.nx.themeprev{position:sticky;top:16px;border:1px solid var(--nx-border);border-radius:calc(var(--nx-radius) + 4px);padding:26px 24px 18px;overflow:hidden;pointer-events:none;box-shadow:0 14px 34px -22px rgba(0,0,0,.45)}
.nx.themeprev .dayline{margin-bottom:12px}
.nx.themeprev .ledger ul{list-style:none;margin:0;padding:0}.nx.themeprev .tick{display:inline-block}
.nx .layoutpicks{display:flex;flex-wrap:wrap;gap:10px}
.nx .layoutpick{flex:1 1 220px;max-width:340px;text-align:left;display:flex;flex-direction:column;gap:2px;padding:12px 14px;background:var(--nx-surface);border:1px solid var(--nx-border);border-radius:var(--nx-radius);cursor:pointer}
.nx .layoutpick[aria-pressed=true],.nx .layoutpick.on{border-color:var(--nx-text);box-shadow:inset 0 0 0 1px var(--nx-text)}
.nx .layoutpick small{color:var(--nx-text-muted)}
@media (max-width:860px){.nx .studiogrid{grid-template-columns:minmax(0,1fr)}.nx.themeprev{position:relative;top:0;order:-1}}
.nx img[src*="/media/pixel/"],.nx .bglayer[style*="/media/pixel/"]{image-rendering:pixelated}
.nx .sources{display:flex;gap:4px;flex-wrap:wrap;border-bottom:1px solid var(--nx-border)}
.nx .sources button{background:none;border:0;border-bottom:2px solid transparent;margin-bottom:-1px;padding:6px 8px;cursor:pointer;color:var(--nx-text-muted);font-size:.92em}
.nx .sources button[aria-pressed=true]{color:var(--nx-text);border-bottom-color:var(--nx-text);font-weight:500}
.nx .medcredit{display:block;font-size:.72em;color:var(--nx-text-muted);padding:0 5px 4px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
@media (forced-colors:active){.nx .card,.nx .btn,.nx .chip{border-color:CanvasText}.nx .chip[aria-pressed=true]{outline:2px solid Highlight}}
/* Calendar: month, week, day and agenda. Deadlines are hollow markers, events are filled, classes sit behind. */
.nx .cal{display:flex;flex-direction:column;gap:calc(12px*var(--s));position:relative;min-width:0}
.nx .calbar{display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:8px 16px}
.nx .caltitle{font-size:1.45em;font-variant-numeric:tabular-nums;margin-left:6px;letter-spacing:-.01em}
.nx .calnav .flip{display:inline-flex;transform:scaleX(-1)}
.nx .calbar .tabs{border:0;margin:0;background:var(--nx-line);padding:2px;border-radius:var(--r);gap:2px;flex-wrap:nowrap}
.nx .calbar .tabs button{border:0;margin:0;border-radius:calc(var(--r) - 2px);padding:5px 13px;color:color-mix(in srgb,var(--nx-text-muted) 78%,var(--nx-text))}
.nx .calbar .tabs button[aria-selected=true]{background:var(--nx-card,var(--nx-surface));color:var(--nx-text);box-shadow:0 1px 3px rgba(0,0,0,.18)}
.nx .calfilters{gap:6px}.nx .calfilters .chip{font-size:.84em;padding:3px 10px}
.nx .calpop{position:relative}
.nx .calmenu{position:absolute;top:calc(100% + 4px);left:0;z-index:30;background:var(--nx-card,var(--nx-surface));border:1px solid var(--nx-border);border-radius:var(--r);box-shadow:0 12px 32px rgba(0,0,0,.28);padding:8px 10px;min-width:230px;max-height:280px;overflow:auto;display:flex;flex-direction:column;gap:6px}
.nx .calcheck{display:flex;gap:8px;align-items:center;cursor:pointer;font-size:.92em}
.nx .cal input[type=text],.nx .cal input[type=date],.nx .cal input[type=time],.nx .cal input[type=number],.nx .cal select,.nx .cal textarea,.nx .modal.evmodal input[type=text],.nx .modal.evmodal input[type=date],.nx .modal.evmodal input[type=time],.nx .modal.evmodal input[type=number],.nx .modal.evmodal select,.nx .modal.evmodal textarea{background:var(--nx-surface2);border:1px solid var(--nx-border);border-radius:var(--r);padding:6px 8px;min-width:0;width:100%;color:var(--nx-text)}
.nx .evmodal input[type=number].tiny,.nx .cal input[type=number].tiny{width:68px}
.nx .evmodal input[type=checkbox],.nx .cal input[type=checkbox]{width:auto;accent-color:var(--nx-accent)}
.nx .q-title{font-size:1.05em;padding:9px 10px}
.nx .nowrap{flex-wrap:nowrap}.nx .grid2{display:grid;grid-template-columns:1fr 1fr;gap:12px}
.nx .whenrow{display:grid;grid-template-columns:1fr;gap:10px}.nx .whenrow .field{display:grid;grid-template-columns:56px minmax(0,1fr);align-items:center;gap:8px}.nx .whenrow .nowrap input{width:auto;flex:1 1 0;min-width:0}.nx .whenrow .nowrap input[type=time]{flex:0 0 130px}
.nx .evmodal .warn{color:var(--nx-danger);min-height:1.2em}
.nx .cal .ev{display:flex;gap:5px;align-items:baseline;width:100%;margin-top:2px;padding:2px 6px;border:0;border-left:3px solid var(--c);border-radius:3px;background:color-mix(in srgb,var(--c) 13%,var(--nx-surface));color:var(--nx-text);font-size:.77em;line-height:1.35;text-align:left;cursor:grab;overflow:hidden;touch-action:none}
.nx .cal .ev span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;min-width:0}
.nx .cal .ev small{font-variant-numeric:tabular-nums;color:var(--nx-text-muted);flex:none}
.nx .cal .ev:hover{background:color-mix(in srgb,var(--c) 28%,var(--nx-surface))}
.nx .cal .ev.banner{background:color-mix(in srgb,var(--c) 30%,var(--nx-surface));font-weight:500}
.nx .cal .ev.cont{border-left-color:transparent;border-top-left-radius:0;border-bottom-left-radius:0}
.nx .cal .ev.more{border-top-right-radius:0;border-bottom-right-radius:0}
.nx .cal .ev.dragging{opacity:.45}
.nx .cal .due{display:flex;gap:6px;align-items:center;margin-top:2px;padding:1px 4px;font-size:.77em;line-height:1.35;color:var(--nx-text);text-decoration:none;overflow:hidden;border-radius:4px}
.nx .cal .due i{width:8px;height:8px;border:2px solid var(--c);border-radius:2px;flex:none;box-sizing:border-box}
.nx .cal .due span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;min-width:0}
.nx .cal .due small{color:var(--nx-text-muted);flex:none;font-variant-numeric:tabular-nums}
.nx .cal .due:hover{background:color-mix(in srgb,var(--c) 12%,transparent)}
.nx .cal .due.done{opacity:.55;text-decoration:line-through}.nx .cal .due.done i{background:var(--c)}
.nx .cal .closed{font-size:.72em;color:var(--nx-text-muted);background:repeating-linear-gradient(135deg,transparent 0 5px,color-mix(in srgb,var(--nx-text-muted) 14%,transparent) 5px 6px);border-radius:4px;padding:1px 6px;margin-top:2px;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.nx .cal .schoolnote{font-size:.72em;color:var(--nx-text-muted);margin-top:1px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.nx .calmonth{display:grid;grid-template-columns:repeat(7,minmax(0,1fr));background:var(--nx-sheet,var(--nx-bg));border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:var(--rl);box-shadow:var(--shadow);overflow:hidden}
.nx .calmonth .wd{font-size:.76em;color:var(--nx-text-muted);padding:8px 8px 6px;border-bottom:1px solid var(--nx-border);}
.nx .calmonth .cell{min-height:max(104px,calc((100vh - 300px)/var(--rows,5)));padding:4px 5px 5px;border-right:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent);border-bottom:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent);min-width:0;cursor:pointer;display:flex;flex-direction:column}
.nx .calmonth .cell:hover{background:color-mix(in srgb,var(--nx-text) 3.5%,transparent)}
.nx .calmonth .cell.out{background:color-mix(in srgb,var(--nx-text) 2.5%,transparent)}.nx .calmonth .cell.out .num{color:var(--nx-text-muted)}
.nx .calmonth .cellhead{display:flex;align-items:center;justify-content:space-between;gap:4px;min-height:24px}
.nx .calmonth .num{font-size:.84em;color:var(--nx-text);width:24px;height:24px;display:grid;place-items:center;border-radius:50%;font-variant-numeric:tabular-nums;border:0;background:none;cursor:pointer}
.nx .calmonth .num:hover{background:var(--nx-surface2)}
.nx .calmonth .cell.today .num{background:var(--nx-accent);color:var(--nx-on-accent,#fff);font-weight:500}
.nx .calmonth .rot{font-size:.7em;color:var(--nx-text-muted);border:1px solid var(--nx-border);border-radius:99px;padding:0 6px;line-height:1.5}
.nx .calmonth .rot:empty{display:none}
.nx .calmonth .moreitems{align-self:flex-start;margin-top:2px;background:none;border:0;padding:1px 4px;font-size:.74em;color:var(--nx-text-muted);cursor:pointer;border-radius:4px}
.nx .calmonth .moreitems:hover{color:var(--nx-text);background:var(--nx-surface2)}
.nx .tg{background:var(--nx-sheet,var(--nx-bg));border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:var(--rl);box-shadow:var(--shadow);overflow:hidden;display:flex;flex-direction:column;height:max(460px,calc(100vh - 250px))}
.nx .tghead{display:grid;grid-template-columns:52px repeat(var(--days),minmax(0,1fr));border-bottom:1px solid var(--nx-border);padding-right:15px}
.nx .tgday{padding:6px;border-left:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent);min-width:0;max-height:150px;overflow:hidden auto}
.nx .tgday .dayname{display:flex;gap:6px;align-items:baseline;background:none;border:0;padding:2px 4px;cursor:pointer;color:var(--nx-text-muted);font-size:.82em;border-radius:6px}
.nx .tgday .dayname b{font-size:1.25em;font-weight:500;color:var(--nx-text);font-variant-numeric:tabular-nums;min-width:30px;height:30px;display:grid;place-items:center;border-radius:50%}
.nx .tgday.today .dayname b{background:var(--nx-accent);color:var(--nx-on-accent,#fff)}
.nx .tgbody{overflow:auto;flex:1;min-height:0;overscroll-behavior:contain}
.nx .tgscroll{display:grid;grid-template-columns:52px repeat(var(--days),minmax(0,1fr));position:relative}
.nx .tg .gutter{position:relative}
.nx .tg .hr{position:absolute;right:8px;transform:translateY(-50%);font-size:.7em;color:var(--nx-text-muted);font-variant-numeric:tabular-nums;white-space:nowrap}
.nx .tgcol{position:relative;border-left:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent);background-image:linear-gradient(to bottom,transparent 47px,color-mix(in srgb,var(--nx-border) 65%,transparent) 47px);background-size:100% 48px;cursor:cell}
.nx .tgcol.today{background-color:color-mix(in srgb,var(--nx-accent) 4%,transparent)}
.nx .tgcol .cls{position:absolute;left:0;right:0;padding:2px 6px;overflow:hidden;font-size:.72em;line-height:1.3;color:var(--nx-text-muted);background:color-mix(in srgb,var(--c) 9%,transparent);border-left:3px solid color-mix(in srgb,var(--c) 55%,transparent);pointer-events:none;display:flex;flex-direction:column}
.nx .tgcol .cls b{color:color-mix(in srgb,var(--nx-text) 78%,var(--c));font-weight:500;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.nx .tgcol .cls small{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-variant-numeric:tabular-nums}
.nx .tgcol .cls.quiet{background:none;border-left-style:dashed;opacity:.8}
.nx .tgcol .blockev{position:absolute;display:block;margin:0;padding:3px 6px;overflow:hidden;z-index:2;box-shadow:0 1px 2px rgba(0,0,0,.18);font-size:.78em;width:auto}
.nx .tgcol .blockev b{display:block;font-weight:500;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.nx .tgcol .blockev small{display:block;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.nx .tgcol .dueat{position:absolute;z-index:2;height:22px;box-sizing:border-box;display:flex;gap:5px;align-items:center;padding:0 5px;overflow:hidden;font-size:.74em;text-decoration:none;color:var(--nx-text);background:var(--nx-card,var(--nx-surface));border:1px dashed var(--c);border-top:2px solid var(--c);border-radius:0 0 5px 5px}
.nx .tgcol .dueat span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;min-width:0;font-weight:500}
.nx .tgcol .dueat small{flex:none;color:var(--nx-text-muted);font-variant-numeric:tabular-nums}
.nx .tgcol .dueat.done{opacity:.55;text-decoration:line-through}
.nx .tgcol .grip{position:absolute;left:0;right:0;bottom:0;height:7px;cursor:ns-resize}
.nx .tgcol .now{position:absolute;left:0;right:0;height:2px;background:var(--nx-accent);z-index:3;pointer-events:none}
.nx .tgcol .now::before{content:"";position:absolute;left:-4px;top:-3px;width:8px;height:8px;border-radius:50%;background:var(--nx-accent)}
.nx .cal .ghost{position:absolute;pointer-events:none;z-index:60;border:2px dashed var(--c);background:color-mix(in srgb,var(--c) 30%,transparent);border-radius:5px;font-size:.72em;padding:1px 5px;color:var(--nx-text)}
.nx .calhint{text-align:center;padding:4px}
.nx .agenda{display:flex;flex-direction:column;gap:calc(10px*var(--s))}
.nx .agday{background:var(--nx-sheet,var(--nx-bg));border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:var(--rl);box-shadow:var(--shadow);padding:10px 14px 8px}
.nx .agday header{display:flex;gap:10px;align-items:baseline;margin-bottom:4px}.nx .agday header b{font-size:1.02em}
.nx .agday.today header b{color:var(--nx-accent)}
.nx .agday .tag{font-size:.74em;border:1px solid var(--nx-border);border-radius:99px;padding:0 8px;color:var(--nx-text-muted)}
.nx .agday .ag{display:grid;grid-template-columns:96px minmax(0,1fr);gap:8px;align-items:center;padding:1px 0}
.nx .agday .time{font-size:.8em;color:var(--nx-text-muted);font-variant-numeric:tabular-nums}
.nx .agday .ag .ev,.nx .agday .ag .due{margin-top:0;font-size:.88em}
.nx .agday .clsrow{display:flex;gap:8px;align-items:center;font-size:.88em;color:var(--nx-text-muted);padding:2px 0}.nx .agday .clsrow i{width:3px;height:15px;background:var(--c);border-radius:2px;flex:none}
.nx .evmodal{width:min(560px,100%)}.nx .modal.scope{width:min(380px,100%)}.nx .question .modal{width:min(420px,100%)}.nx .question .modal p{margin:0;overflow-wrap:anywhere}.nx .question .row{justify-content:flex-end}
.nx .quick{position:fixed;left:50%;bottom:28px;transform:translateX(-50%);width:min(540px,calc(100% - 28px));background:var(--nx-card,var(--nx-surface));border:1px solid var(--nx-border);border-radius:var(--rl);box-shadow:0 18px 48px rgba(0,0,0,.34);padding:12px;z-index:2147482000;display:flex;flex-direction:column;gap:10px}
.nx .quick input{background:var(--nx-surface2);border:1px solid var(--nx-border);border-radius:var(--r);padding:9px 10px;color:var(--nx-text);width:100%}
.nx .caltoast{position:fixed;left:50%;bottom:28px;transform:translateX(-50%);z-index:2147482500;background:var(--nx-text);color:var(--nx-bg);padding:8px 14px;border-radius:99px;box-shadow:0 8px 24px rgba(0,0,0,.3);font-size:.9em;display:flex;gap:6px;align-items:center}
.nx .caltoast .btn{color:inherit;background:none;border:0;text-decoration:underline;padding:0 4px;font-weight:500}
@media (max-width:760px){.nx .calmonth .cell{min-height:70px}.nx .calmonth .ev :is(span,small),.nx .calmonth .rot,.nx .calmonth .schoolnote{display:none}.nx .calmonth .ev{height:7px;padding:0;margin-top:3px}.nx .calmonth .due span{display:none}.nx .grid2{grid-template-columns:1fr}.nx .tghead,.nx .tgscroll{grid-template-columns:40px repeat(var(--days),minmax(0,1fr))}}
.nx .grid3{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:12px}
.nx .schedpane input[type=text],.nx .schedpane input[type=date],.nx .schedpane input[type=time],.nx .schedpane input[type=number],.nx .schedpane select,.nx .schedpane textarea{background:var(--nx-surface2);border:1px solid var(--nx-border);border-radius:var(--r);padding:6px 8px;min-width:0;color:var(--nx-text);width:100%}
.nx .schedpane .row input,.nx .schedpane .row select{width:auto}
.nx .schedpane input[type=color]{width:34px;height:30px;padding:2px;cursor:pointer}
.nx .perlist,.nx .blklist,.nx .offlist{display:flex;flex-direction:column;gap:6px}
.nx .blklist{max-width:720px}
.nx .perrow{display:grid;grid-template-columns:80px minmax(140px,1.3fr) 34px minmax(90px,.65fr) auto;gap:8px;align-items:center}
.nx .perlabel,.nx .blklabel{font-size:.92em;color:var(--nx-text-muted)}
.nx .blkrow{display:grid;grid-template-columns:minmax(100px,1fr) 128px 176px auto;gap:8px;align-items:center}
.nx .blk-times{display:contents}
.nx .blkrow .clash{grid-column:1/-1;margin:-2px 0 4px;font-size:.88em;color:var(--nx-danger)}
.nx .blkrow.clashing select[data-time]{border-color:var(--nx-danger)}
.nx .schedpane .blkrow input.blklabel{color:var(--nx-text)}
.nx .offrow{display:grid;grid-template-columns:minmax(140px,1.3fr) auto auto auto;gap:6px 12px;align-items:center;padding:6px 0;border-top:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent)}
.nx .offrow:first-child{border-top:0}
.nx .termrow{display:grid;grid-template-columns:minmax(120px,1fr) auto auto auto;gap:8px 10px;align-items:center;padding:6px 0;border-top:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent)}
.nx .termrow:first-child{border-top:0}
.nx .termdates{display:flex;gap:6px;align-items:center;flex-wrap:wrap}
.nx .termdates input[type=date]{width:auto}
.nx .nogap{gap:0}
.nx .fillbox summary{cursor:pointer;color:var(--nx-text-muted);font-size:.9em;margin-bottom:8px}
.nx .addoff{border-top:1px solid var(--nx-border);padding-top:12px}
@media (max-width:760px){
.nx .perrow{grid-template-columns:68px minmax(0,1fr) auto;gap:6px 8px}
.nx .perrow input[type=color]{justify-self:end}
.nx .perrow .perroom{grid-column:2/3}
.nx .perrow .row.nogap{grid-column:3/4;justify-self:end;flex-wrap:nowrap}
.nx .grid3{grid-template-columns:1fr}
.nx .blkrow{grid-template-columns:minmax(0,1fr) auto;gap:6px 8px}
.nx .blkrow>button{grid-column:2/3;grid-row:1;justify-self:end}
.nx .blk-times{display:grid;grid-template-columns:1fr 1fr;gap:8px;grid-column:1/-1;grid-row:2}
.nx .offrow{grid-template-columns:minmax(0,1fr) auto;gap:4px 8px}
.nx .offrow>span:nth-child(2),.nx .offrow>span:nth-child(3){grid-column:1/2}
.nx .offrow>button{grid-column:2/3;grid-row:1;align-self:start}
.nx .termrow{grid-template-columns:minmax(0,1fr) auto;gap:6px 8px}
.nx .termrow .termdates,.nx .termrow>span.small{grid-column:1/2}
.nx .termrow>button{grid-column:2/3;grid-row:1}
}
@media (forced-colors:active){.nx .cal .ev{border:1px solid CanvasText}.nx .cal .due i{border-color:CanvasText}}
`;

  const CHOICES = `
.nx[data-nx-skin=retro] .panel{padding:0 12px 12px}.nx[data-nx-skin=retro] .sechead .btn{padding:0 6px}.nx[data-nx-skin=retro] .nowpanel .sechead{margin:0 0 6px}
.nx[data-nx-skin=terminal] .panel{padding:8px 12px}.nx[data-nx-skin=terminal] .wrow{gap:8px}.nx[data-nx-skin=terminal] .wrow .tick{width:3ch;flex:none;margin:0;box-shadow:none}.nx[data-nx-skin=terminal] .tick svg{display:none}.nx[data-nx-skin=terminal] .tick::before{position:static;transform:none}.nx[data-nx-skin=terminal] .rail .ritem[aria-current=page] svg{color:inherit}.nx[data-nx-skin=terminal] .btn.icon{width:auto}
.nx[data-nx-skin=paper] .todo .sechead{margin-bottom:10px}
/* ---------- choices: where a name stands, the shape of a cover, how the day is drawn */
.nx[data-nx-names=on] .cgrid .cbody{position:absolute;left:8px;top:calc(var(--nx-cover-h,132px) + var(--grow,0px) - 8px);translate:0 -100%;max-width:calc(100% - 16px);padding:6px 11px 7px;background:var(--nx-bg);border-radius:max(calc(min(var(--rl),18px) - 4px),0px);transition:opacity .15s;flex:none}.nx[data-nx-names=on] .cgrid .cbody :is(.next,p,.row){display:none}
@media (hover:hover){.nx[data-nx-names=on] .today .ccard:is(:hover,:focus-within) .cbody{opacity:0;pointer-events:none}}
.nx[data-nx-names=boxed] .ccard{background:var(--nx-card,var(--nx-surface));border:var(--nx-border-w,1px) solid var(--nx-border);box-shadow:var(--shadow);overflow:hidden;transition:transform .16s,box-shadow .16s}.nx[data-nx-names=boxed] .ccard:hover{transform:translateY(-2px);box-shadow:0 10px 24px -14px rgba(0,0,0,.45)}
.nx[data-nx-names=boxed] .ccard .cover{border-radius:0}.nx[data-nx-names=boxed] .ccard .cbody{padding:10px 13px 13px}.nx[data-nx-names=boxed] .ccard .cactions{margin-left:6px;margin-bottom:8px}.nx[data-nx-names=boxed] .cgrid .cactions{margin:0 6px 7px}
.nx[data-nx-cardshape=arch] .cgrid .cover{border-radius:50% 50% min(var(--rl),12px) min(var(--rl),12px)/78% 78% min(var(--rl),12px) min(var(--rl),12px)}.nx[data-nx-cardshape=arch][data-nx-names=boxed] .ccard{border-radius:min(calc(var(--nx-cover-h,132px)*.78),50%) min(calc(var(--nx-cover-h,132px)*.78),50%) 12px 12px}
.nx[data-nx-cardshape=arch] .cover .menubtn{top:auto;bottom:8px}.nx[data-nx-cardshape=arch] .cover .cchips{left:50%;right:auto;translate:-50%;top:16px}
.nx[data-nx-schedule=blocks] .dayline .blk{padding:12px 10px 9px;border-radius:var(--r);background:color-mix(in srgb,var(--c) 11%,var(--nx-bg));overflow:hidden}.nx[data-nx-schedule=blocks] .dayline .blk.plain{background:none;box-shadow:inset 0 0 0 1px var(--nx-line)}.nx[data-nx-schedule=blocks] .dayline .blk::before{height:4px;border-radius:0}.nx[data-nx-schedule=blocks] .dayline .blk.cur{background:linear-gradient(90deg,color-mix(in srgb,var(--c) 34%,var(--nx-bg)) var(--done),color-mix(in srgb,var(--c) 18%,var(--nx-bg)) var(--done))}.nx[data-nx-schedule=blocks] .dayline .nowmark{display:none}.nx[data-nx-schedule=blocks] .dayline .blk.past{opacity:.75}
/* words on a strong picture get a page of their own to stand on */
.nx[data-nx-backed='1'] :is(.pagehead,.nowpanel,.today .panel,.withbar .panel,.coursestrip,.cal,.work,.overview,.settings){background:color-mix(in srgb,var(--nx-bg) 88%,transparent);border-radius:max(var(--rl),8px);padding:14px 18px}
@media (max-width:760px){.nx[data-nx-schedule=blocks] .dayline .blk{padding:9px 12px 9px 15px}.nx[data-nx-schedule=blocks] .dayline .blk::before{width:4px;height:auto}}
`;

  const ALL = () => CSS + ((root.NexusSkins && root.NexusSkins.CSS) || '') + CHOICES + ((root.NexusStudioStyles) || '') + (root.NexusViewsServiceStyles || '') + ((root.NexusLibraryStyles) || '') + ((root.NexusPartsStyles) || '') + ((root.NexusProgressStyles) || '') + ((root.NexusMakeStyles) || '');

  /** One sheet for every panel of a page. It grows when the screens' own styles have arrived (see `load` in page.js). */
  const sheets = new WeakMap();
  function sheetOf(view) {
    let s = sheets.get(view); const css = ALL();
    if (!s) { s = { sheet: new view.CSSStyleSheet(), size: 0 }; sheets.set(view, s); }
    if (s.size !== css.length) { s.sheet.replaceSync(css); s.size = css.length; }
    return s.sheet;
  }
  /** Adds the stylesheet to a document or shadow root once. */
  function install(target) {
    const doc = target.ownerDocument || target;
    try {
      if (target.adoptedStyleSheets !== undefined && typeof CSSStyleSheet !== 'undefined') {
        const sheet = sheetOf(doc.defaultView || root);
        if (!target.__nxStyled) target.adoptedStyleSheets = [...target.adoptedStyleSheets, sheet];
        target.__nxStyled = true;
        return;
      }
    } catch (_) { /* fall back to a style element */ }
    if (target.__nxStyled) return;
    target.__nxStyled = true;
    const style = doc.createElement('style'); style.textContent = ALL();
    (target.head || target).appendChild(style);
  }

  /** Applies a resolved theme's variables to an element (not the page) so Schoology is left alone. */
  /** Gold for a star, deep or light enough to be seen on this theme's own surfaces (3:1, as for any mark that means something). */
  const GOLDS = ['#f2b01e', '#d99400', '#b87a00', '#946200', '#6f4900', '#ffd766', '#ffe9a8'];
  const starColour = (theme) => GOLDS.find((g) => ['surface', 'surface2', 'bg'].every((s) => !theme.colors[s] || root.NexusThemes.contrast(g, theme.colors[s]) >= 3)) || theme.colors.text;
  /** Another theme: for a quarter of a second the colors run from the old one into the new. They are properties the browser can blend, so nothing is drawn twice. */
  const BLENDS = ['accent', 'bg', 'surface', 'surface2', 'text', 'text-muted', 'border', 'sidebar', 'sidebar-text'].map((n) => '--nx-' + n); let blends = 0;
  function shift(el, theme) {
    const was = el.__nxWorn, w = el.ownerDocument.defaultView; el.__nxWorn = theme.id; if (!was || was === theme.id || !el.isConnected || root.NexusKit.still(el)) return;
    if (!blends) { blends = 1; for (const name of BLENDS) try { w.CSS.registerProperty({ name, syntax: '<color>', inherits: true, initialValue: 'transparent' }); } catch (e) { if (e.name !== 'InvalidModificationError') blends = 2; } }
    if (blends === 2) return;
    el.style.transition = BLENDS.map((n) => n + ' .26s ease-out').join(','); w.clearTimeout(el.__nxShift); el.__nxShift = w.setTimeout(() => { el.style.transition = ''; }, 320);
  }
  function themeElement(el, theme) {
    shift(el, theme);
    const vars = root.NexusThemes.variables(theme);
    for (const [k, v] of Object.entries(vars)) el.style.setProperty(k, v);
    if (root.NexusType) root.NexusType.need(el.ownerDocument, root.NexusThemes.FONTS[theme.font] + root.NexusThemes.FONTS[theme.headingFont]);
    el.style.setProperty('--nx-on-accent', root.NexusThemes.contrast('#ffffff', theme.colors.accent) >= 4.5 ? '#ffffff' : '#000000');
    el.style.setProperty('--nx-star', starColour(theme));
    el.style.colorScheme = theme.base;
    el.setAttribute('data-nx-skin', theme.skin || 'classic');
    el.setAttribute('data-nx-base', theme.base);
    el.setAttribute('data-nx-texture', theme.texture || 'none');
    for (const [key, v] of Object.entries(root.NexusThemes.choices(theme))) el.setAttribute('data-nx-' + key.toLowerCase(), v);
    el.setAttribute('data-nx-backed', theme.background && theme.background.enabled && ['picture', 'library'].includes(theme.background.kind) && theme.background.opacity > .3 ? '1' : '0');
    el.style.setProperty('--nx-mark', root.NexusThemes.contrast(theme.colors.accent, theme.colors.sidebar) >= 3 ? theme.colors.accent : 'currentColor');
    el.toggleAttribute('data-nx-blur', theme.blur > 0 && theme.surfaceAlpha < 1);
    if (theme.motion === 'reduced') el.setAttribute('data-nx-motion', 'reduced'); else el.removeAttribute('data-nx-motion');
  }

  /** After the screens arrived: the panels already drawn get their styles too. */
  const refresh = (doc) => { try { sheetOf(doc.defaultView || root); } catch (_) { /* no constructable sheets */ } };

  root.NexusStyles = { shift, CSS, install, refresh, themeElement, starColour };
})(globalThis);
