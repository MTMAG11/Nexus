// One stylesheet for every Nexus screen (the app page, the popup and the in-page panels). It only reads the
// --nx-* variables, so a theme changes all of them at once. Colours are never the only signal, focus is always
// visible, and motion is off when the system asks for less.
(function (root) {
  'use strict';
  const CSS = `
:host,.nx{all:initial}
.nx,.nx *{box-sizing:border-box}
.nx{display:block;font-synthesis:style;font-family:var(--nx-font);font-weight:var(--nx-body-weight,400);letter-spacing:var(--nx-tracking,0);font-size:calc(14px*var(--nx-font-scale,1));line-height:1.45;color:var(--nx-text);background:var(--nx-bg);--s:var(--nx-space,1);position:relative}
.nx h1,.nx h2,.nx h3,.nx p,.nx ul,.nx ol,.nx dl,.nx dd{margin:0;padding:0}
.nx ul,.nx ol{list-style:none}
.nx h1,.nx h2,.nx h3{font-family:var(--nx-head-font,var(--nx-font))}
.nx h1{font-size:2em;font-weight:var(--nx-head-weight,700);letter-spacing:calc(var(--nx-tracking,0em) - .015em);line-height:1.25;padding-top:1px}.nx h2{font-size:1.05em;font-weight:calc(var(--nx-head-weight,700) - 50);line-height:1.3}.nx h3{font-size:1em;font-weight:calc(var(--nx-head-weight,700) - 100);line-height:1.35}
.nx a{color:var(--nx-link,var(--nx-accent));text-decoration:underline;text-underline-offset:2px}
.nx button,.nx input,.nx select,.nx textarea{font:inherit;color:inherit}
.nx :focus-visible{outline:2px solid var(--nx-accent);outline-offset:2px}
.nx .muted{color:var(--nx-text-muted)}.nx .small{font-size:.85em}
.nx .row{display:flex;gap:calc(8px*var(--s));align-items:center;flex-wrap:wrap}
.nx label.row:has(>input[type=radio],>input[type=checkbox]){flex-wrap:nowrap}.nx label.row>input[type=radio],.nx label.row>input[type=checkbox]{flex:none;width:auto}
.nx .row.between{justify-content:space-between}
.nx .stack>*+*{margin-top:calc(10px*var(--s))}
.nx .grid{display:grid;gap:calc(14px*var(--s));grid-template-columns:repeat(auto-fill,minmax(var(--nx-card-min,250px),1fr))}
.nx .shell{display:grid;grid-template-columns:var(--nx-nav-w,220px) minmax(0,1fr);min-height:100vh}
.nx .side{background:var(--nx-sidebar);color:var(--nx-sidebar-text);padding:calc(18px*var(--s)) calc(10px*var(--s)) calc(14px*var(--s));position:sticky;top:0;height:100vh;overflow:auto;display:flex;flex-direction:column;gap:2px;border-right:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent)}
.nx .side a,.nx .side button.navbtn{display:flex;flex:none;gap:10px;align-items:center;width:100%;padding:calc(7px*var(--s)) 10px;border-radius:var(--r);color:inherit;text-decoration:none;background:none;border:0;cursor:pointer;text-align:left}
.nx .side a:hover,.nx .side button.navbtn:hover{background:color-mix(in srgb,var(--nx-sidebar-text) 12%,transparent)}
.nx .side a[aria-current=page]{background:var(--nx-nav-active);font-weight:600}
.nx .side .ni,.nx .side .foot .ico{width:24px;height:24px;border-radius:calc(var(--r) - 1px);display:grid;place-items:center;flex:none;background:color-mix(in srgb,var(--nx-sidebar-text) 11%,transparent);transition:background .14s,color .14s}
.nx .side .foot .ico{padding:4.5px;box-sizing:border-box}
.nx .side a[aria-current=page] .ni{background:var(--nx-accent);color:var(--nx-on-accent,#fff)}
.nx .navcount{margin-left:auto;font-style:normal;font-size:.76em;font-weight:600;background:color-mix(in srgb,var(--nx-sidebar-text) 14%,transparent);border-radius:99px;padding:0 7px;font-variant-numeric:tabular-nums}
.nx .shell.nav-compact .side h3,.nx .shell.nav-compact .navcount{display:none}
.nx .shell.nav-compact .side a span.ni{position:static;width:28px;height:28px;clip:auto;overflow:visible}
.nx .newline{display:flex;gap:6px 12px;align-items:center;flex-wrap:wrap;font-size:.9em;border:1px solid color-mix(in srgb,var(--nx-accent) 40%,var(--nx-border));background:color-mix(in srgb,var(--nx-accent) 9%,var(--nx-surface));border-radius:var(--rl);padding:6px 8px 6px 14px;margin-bottom:calc(14px*var(--s))}
.nx .newline>span{flex:1 1 240px;min-width:0}
/* Workspace: the tools you keep */
.nx .toolrow{display:flex;gap:13px;align-items:center;padding:calc(10px*var(--s)) 0;cursor:pointer}
.nx .toolrow+.toolrow{border-top:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent)}
.nx .toolrow .ti{width:34px;height:34px;border-radius:var(--r);display:grid;place-items:center;flex:none;background:var(--nx-surface2);color:var(--nx-text-muted)}
.nx .toolrow.on .ti{background:color-mix(in srgb,var(--nx-accent) 18%,var(--nx-surface));color:var(--nx-accent)}
.nx .toolrow .tx{flex:1;min-width:0;display:flex;flex-direction:column}.nx .toolrow .tx small{color:var(--nx-text-muted)}
.nx input.switch{appearance:none;-webkit-appearance:none;width:36px;height:21px;border-radius:99px;background:color-mix(in srgb,var(--nx-text) 22%,transparent);position:relative;cursor:pointer;flex:none;margin:0;transition:background .16s}
.nx input.switch::after{content:"";position:absolute;width:17px;height:17px;border-radius:50%;background:#fff;top:2px;left:2px;box-shadow:0 1px 3px rgba(0,0,0,.35);transition:transform .16s}
.nx input.switch:checked{background:var(--nx-accent)}.nx input.switch:checked::after{transform:translateX(15px)}
.nx .side h3{font-size:.75em;text-transform:uppercase;letter-spacing:.06em;opacity:.7;margin:calc(14px*var(--s)) 10px 4px}
.nx .brand{display:flex;gap:9px;align-items:center;padding:2px 10px 16px;font-weight:650;font-size:1.02em}
.nx .brandmark{display:inline-flex;flex:none}.nx .nxmark{display:block;fill:currentColor}.nx .nxmark .slant{opacity:.5}.nx .nxmark .dot{fill:var(--nx-accent)}.nx .rail .logo .dot{fill:currentColor}
.nx .side .foot{margin-top:auto;padding-top:12px}
.nx .main{padding:calc(32px*var(--s)) calc(48px*var(--s)) calc(56px*var(--s));max-width:var(--nx-content-w,1100px);width:100%;min-width:0}
.nx .head{display:flex;justify-content:space-between;align-items:flex-start;gap:12px;margin-bottom:calc(18px*var(--s));flex-wrap:wrap}
.nx{--r:var(--nx-radius);--rl:var(--nx-card-radius,8px);--shadow:var(--nx-shadow,none)}
.nx .card{background:var(--nx-card,var(--nx-surface));border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:var(--rl);padding:calc(16px*var(--s));box-shadow:var(--shadow)}
.nx .card.flat{background:var(--nx-surface2)}
.nx .card h2,.nx .card h3{margin-bottom:calc(8px*var(--s))}
.nx .btn{display:inline-flex;align-items:center;justify-content:center;gap:6px;padding:calc(6px*var(--s)*var(--nx-control,1)) calc(12px*var(--s)*var(--nx-control,1));border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:var(--r);background:var(--nx-surface);cursor:pointer;text-decoration:none;color:var(--nx-text)}
.nx .btn:hover:not(:disabled){background:var(--nx-surface2)}
.nx .btn.primary{background:var(--nx-accent);border-color:var(--nx-accent);color:var(--nx-on-accent,#fff)}
.nx .btn.danger{border-color:var(--nx-danger);color:var(--nx-danger)}
.nx .btn.quiet{border-color:transparent;background:none;color:var(--nx-text-muted)}
.nx .btn.quiet:hover:not(:disabled){color:var(--nx-text);background:var(--nx-hover)}
.nx .btn.quiet.flush{padding-left:0;padding-right:0}
.nx .btn.quiet.flush:hover:not(:disabled){background:none;text-decoration:underline}
.nx .btn.link{border:0;background:none;padding:0;color:var(--nx-link,var(--nx-accent));text-decoration:underline;text-underline-offset:2px}
.nx .btn:disabled{opacity:.5;cursor:default}
.nx input[type=text],.nx input[type=url],.nx input[type=search],.nx input[type=number],.nx input[type=date],.nx select,.nx textarea{padding:calc(6px*var(--s)*var(--nx-control,1)) 10px;border:1px solid var(--nx-border);border-radius:calc(var(--r) + 2px);background:var(--nx-surface);min-width:0}
.nx input[type=file]{font-size:.9em;color:var(--nx-text-muted);max-width:100%}
.nx input[type=file]::file-selector-button{font:inherit;color:var(--nx-text);background:var(--nx-surface);border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:var(--r);padding:calc(5px*var(--s)) 11px;margin-right:10px;cursor:pointer}
.nx input[type=file]::file-selector-button:hover{background:var(--nx-surface2)}
.nx textarea{width:100%;min-height:90px;resize:vertical}
.nx input[type=color]{width:42px;height:30px;padding:0;border:1px solid var(--nx-border);border-radius:6px;background:none}
.nx label.field{display:grid;gap:3px}.nx label.field>span{font-size:.85em;color:var(--nx-text-muted)}
.nx .bullets{list-style:disc;padding-left:18px}.nx .bullets>li+li{margin-top:4px}
.nx .chips{display:flex;gap:6px;flex-wrap:wrap}
.nx .chip{padding:5px 11px;border:1px solid var(--nx-border);border-radius:var(--r);background:var(--nx-surface);cursor:pointer;font-size:.9em}
.nx .chip[aria-pressed=true]{background:var(--nx-accent);border-color:var(--nx-accent);color:var(--nx-on-accent,#fff)}
.nx .badge{display:inline-block;padding:0;font-size:.82em;color:var(--nx-text-muted);white-space:nowrap}
.nx .badge.ok{color:var(--nx-positive)}.nx .badge.warn{color:var(--nx-warning)}.nx .badge.bad{color:var(--nx-danger);font-weight:650}
.nx .dot{width:9px;height:9px;border-radius:2px;flex:none;border:1px solid color-mix(in srgb,#000 25%,transparent)}
.nx .list>li{display:flex;gap:10px;align-items:flex-start;padding:calc(9px*var(--s)) 0;border-top:1px solid var(--nx-border)}
.nx .list>li:first-child{border-top:0}
.nx .list .grow{flex:1;min-width:0}
.nx .list .title{font-weight:560;overflow-wrap:anywhere}
.nx .notice{padding:10px 12px;border-radius:var(--nx-radius);border:1px solid var(--nx-warning);background:color-mix(in srgb,var(--nx-warning) 10%,var(--nx-surface))}
.nx .notice.info{border-color:var(--nx-border);background:var(--nx-surface2)}
.nx .notice.bad{border-color:var(--nx-danger)}
.nx table{border-collapse:collapse;width:100%}.nx th,.nx td{text-align:left;padding:calc(6px*var(--s)) 8px;border-bottom:1px solid var(--nx-border);vertical-align:middle}
.nx th{font-size:.8em;color:var(--nx-text-muted);font-weight:600}
.nx .tablewrap{overflow-x:auto}
.nx td.num,.nx th.num{text-align:right;font-variant-numeric:tabular-nums}
.nx .big{font-size:2em;font-weight:700;font-variant-numeric:tabular-nums}
.nx .legend{display:flex;gap:6px 16px;flex-wrap:wrap}.nx .legend label{display:flex;gap:6px;align-items:center;cursor:pointer}
.nx .readings td{font-variant-numeric:tabular-nums}
.nx .sim{background:color-mix(in srgb,var(--nx-warning) 12%,var(--nx-surface))}
.nx mark{background:color-mix(in srgb,var(--nx-warning) 26%,transparent);color:var(--nx-text);border-radius:3px}
.nx .tabs{display:flex;gap:4px;border-bottom:1px solid var(--nx-border);margin-bottom:calc(14px*var(--s));flex-wrap:wrap}
.nx .tabs button{background:none;border:0;padding:8px 12px;cursor:pointer;border-bottom:2px solid transparent;margin-bottom:-1px}
.nx .tabs button[aria-selected=true]{border-bottom-color:var(--nx-accent);font-weight:650}
.nx .toast{position:fixed;bottom:18px;left:50%;transform:translateX(-50%);background:var(--nx-text);color:var(--nx-bg);padding:8px 16px;border-radius:var(--nx-radius);z-index:10}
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
.nx .seg{display:flex;background:var(--nx-surface2);border-radius:calc(var(--r) + 3px);padding:3px;gap:2px;margin-top:4px}
.nx .seg .chip{flex:1;border:0;background:none;text-align:center;border-radius:var(--r);padding:6px 10px;white-space:nowrap}
.nx .seg .chip[aria-pressed=true]{background:var(--nx-accent);color:var(--nx-on-accent,#fff);box-shadow:0 1px 3px rgba(0,0,0,.25)}
.nx .lookpanel{gap:12px}.nx .lookpanel h2{margin:0}
.nx .lkline{display:grid;grid-template-columns:86px minmax(0,1fr);align-items:center;gap:4px 10px}.nx .lkline>span{font-size:.88em;color:var(--nx-text-muted)}.nx .lkline .seg{margin:0}
.nx .lkline .seg .chip{padding:5px 4px;font-size:.88em}.nx .lkline .swatches{margin:0;gap:7px}.nx .lkline .swatch-btn{width:22px;height:22px}
.nx .lkchecks{display:flex;flex-wrap:wrap;gap:6px 18px;font-size:.92em}
.nx .list a{text-decoration:none}.nx .list a:hover{text-decoration:underline}
.nx .lookpop{position:fixed;z-index:2147483300;width:min(410px,calc(100vw - 24px));max-height:calc(100vh - 24px);overflow:auto;background:var(--nx-surface);color:var(--nx-text);border:1px solid var(--nx-border);border-radius:calc(var(--rl) + 4px);padding:16px;box-shadow:0 18px 50px rgba(0,0,0,.32)}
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
.nx .rail{display:flex;flex-direction:column;align-items:stretch;gap:2px;height:100%;padding:10px 8px;background:var(--nx-sidebar);color:var(--nx-sidebar-text);overflow-y:auto;overflow-x:hidden}
.nx .rail .logo{width:36px;height:36px;margin:4px auto 10px;border-radius:var(--r);background:var(--nx-accent);color:var(--nx-on-accent,#fff);display:grid;place-items:center;font-weight:800;font-size:19px;text-decoration:none}
.nx .rail .ritem{display:flex;flex-direction:column;align-items:center;gap:3px;padding:8px 2px;border-radius:calc(var(--r) + 4px);color:inherit;text-decoration:none;background:none;border:0;cursor:pointer;font-size:11px;line-height:1.15;opacity:.92;text-align:center;width:100%}
.nx .rail .ritem:hover{opacity:1;background:color-mix(in srgb,var(--nx-sidebar-text) 12%,transparent)}
.nx .rail .ritem[aria-current=page],.nx .rail .ritem[aria-pressed=true]{opacity:1;background:color-mix(in srgb,var(--nx-sidebar-text) 20%,transparent);font-weight:650;letter-spacing:-.02em}
.nx .rail .grow{flex:1;min-height:8px}
@media (max-width:760px){.nx .rail .ritem span{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0)}.nx .rail .logo{width:34px;height:34px}}

.nx.flow{background:transparent}
.nx .page{max-width:calc(var(--nx-content-w,1100px) + 180px);margin:0 auto;padding:calc(22px*var(--s)) calc(28px*var(--s)) calc(48px*var(--s))}
.nx .dash{display:grid;grid-template-columns:minmax(0,1fr) 340px;gap:calc(16px*var(--s));align-items:start}
@media (max-width:1060px){.nx .dash{grid-template-columns:minmax(0,1fr)}}
.nx .cgrid{display:grid;gap:calc(14px*var(--s));grid-template-columns:repeat(auto-fill,minmax(var(--nx-card-min,232px),1fr))}
.nx .ccard{background:var(--nx-card,var(--nx-surface));border:var(--nx-border-w,1px) solid var(--nx-border);box-shadow:var(--shadow);border-radius:var(--rl);transition:border-color .12s,transform .16s,box-shadow .16s;overflow:hidden;display:flex;flex-direction:column;position:relative}
.nx .ccard:hover{border-color:color-mix(in srgb,var(--nx-course,var(--nx-text)) 65%,var(--nx-border));transform:translateY(-2px);box-shadow:0 10px 24px -14px rgba(0,0,0,.45)}
.nx .ccard.drop{outline:2px dashed var(--nx-accent);outline-offset:2px}
.nx .ccard.dragging{opacity:.5}
.nx .cover{height:var(--nx-cover-h,112px);position:relative;background-size:cover;background-position:center;display:flex;align-items:flex-end;padding:12px 14px;overflow:hidden;color:#fff}
.nx .cover .glyph{font-size:34px;line-height:1;position:relative;text-shadow:0 1px 2px rgba(0,0,0,.25)}
.nx .cimg{position:absolute;inset:0;overflow:hidden;pointer-events:none}
.nx .cimg img,.nx .cimg canvas{width:100%;height:100%;display:block}
.nx .cimg.failed{display:none}
.nx .cshade{position:absolute;inset:0;pointer-events:none}
.nx .cover>*:not(.cimg):not(.cshade):not(.menubtn):not(.pinned),.nx .cheader .banner>*:not(.cimg):not(.cshade){position:relative}
.nx .cover .menubtn,.nx .cover .pinned{position:absolute}
.nx .modalback{position:fixed;inset:0;background:rgba(0,0,0,.5);display:grid;place-items:center;z-index:2147483000;padding:16px}
.nx .modal{background:var(--nx-surface);color:var(--nx-text);border-radius:calc(var(--rl) + 4px);box-shadow:0 24px 64px rgba(0,0,0,.4);width:min(860px,100%);max-height:calc(100vh - 32px);overflow:auto;padding:18px 20px;display:flex;flex-direction:column;gap:14px;outline:0}
.nx .covermodal{width:min(1160px,100%);height:min(860px,calc(100vh - 32px));overflow:hidden}
.nx .coveredit{display:grid;grid-template:minmax(0,1fr)/minmax(0,1fr) 300px;gap:22px;flex:1;min-height:0}.nx .coveredit>.library{display:flex;flex-direction:column;gap:8px;min-height:0}
.nx .cside{display:flex;flex-direction:column;gap:14px;overflow:hidden auto;min-height:0;scrollbar-width:thin;padding:2px}
.nx .cpreview{border-radius:var(--nx-card-radius);user-select:none}.nx .cpreview.can{cursor:grab;touch-action:none}.nx .cpreview.can:active{cursor:grabbing}.nx .cpreview:focus-visible{outline:3px solid var(--nx-focus);outline-offset:2px}
.nx .cpreview .cover{height:132px}.nx .cpreview .cbody{padding:10px 14px}
.nx .cadjust{display:flex;flex-direction:column;gap:8px}.nx .cslide{display:grid;grid-template-columns:78px 1fr;align-items:center;font-size:.9em}.nx .cslide input{width:100%;min-width:0;accent-color:var(--nx-accent)}.nx .cside .swatches{gap:5px}
.nx .cown{margin-top:auto;gap:8px}.nx .curl{flex-wrap:nowrap}.nx .curl input{flex:1;min-width:0;width:0}
.nx .dropzone.small{flex-direction:row;justify-content:center;gap:8px;padding:10px;color:inherit;font:inherit;font-weight:600;width:100%}
@media (max-width:820px){.nx .covermodal{height:calc(100vh - 32px);height:calc(100dvh - 32px);padding:14px}.nx .coveredit{display:flex;flex-direction:column;gap:12px}.nx .coveredit>.library{flex:1 1 0;min-height:0}
.nx .cside{order:-1;flex:none;max-height:50%;gap:10px}.nx .cown{margin:0;display:flex;flex-wrap:wrap}.nx .cown .dropzone{flex:1 1 90px;width:auto;padding:7px}.nx .cown .curl{flex:2 1 190px}.nx .covermodal .btn{padding-left:10px;padding-right:10px}.nx .cown .notice{flex:1 0 100%}.nx .cpreview .cover{height:92px}.nx .cpreview .cbody{display:none}.nx .cadjust{display:grid;grid-template-columns:1fr 1fr;gap:6px 14px}}
@media (max-width:820px) and (max-height:640px){.nx .coveredit{overflow:hidden auto}.nx .cside{max-height:none}.nx .coveredit>.library{flex:none}.nx .coveredit .lgrid.art{flex:none;height:56vh}}
.nx .cpreview .ccard{pointer-events:none}
.nx .dropzone{border:2px dashed var(--nx-border);border-radius:var(--rl);padding:16px;display:flex;flex-direction:column;align-items:center;gap:4px;text-align:center;cursor:pointer;background:var(--nx-surface2)}
.nx .dropzone:hover,.nx .dropzone.over,.nx .dropzone:focus-visible{border-color:var(--nx-accent)}
.nx .notice{border:1px solid var(--nx-accent);border-radius:var(--rl);padding:12px 14px;background:color-mix(in srgb,var(--nx-accent) 8%,var(--nx-surface))}
.nx .field.sl{display:grid;grid-template-columns:130px 1fr 54px;align-items:center;gap:8px}
.nx .adv{border:1px solid var(--nx-border);border-radius:var(--rl);padding:8px 12px}
.nx .adv summary{cursor:pointer;font-weight:600}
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
.nx .cover .pinned{position:absolute;top:10px;left:12px;background:rgba(0,0,0,.45);border-radius:var(--r);padding:2px 7px;font-size:.78em;z-index:1}
.nx .cbody{padding:calc(12px*var(--s)) calc(14px*var(--s)) calc(8px*var(--s));flex:1;display:flex;flex-direction:column;gap:5px}
.nx .cbody h3{font-size:1.02em;margin:0}.nx .cbody h3 a{color:var(--nx-text);text-decoration:none}.nx .cbody h3 a:hover{text-decoration:underline}
.nx .cbody .next{font-size:.88em}
.nx .cactions{display:flex;border-top:1px solid var(--nx-border)}
.nx .cactions a{flex:1;display:flex;gap:6px;justify-content:center;align-items:center;padding:calc(7px*var(--s)) 4px;color:var(--nx-text-muted);text-decoration:none;font-size:.88em}
.nx .cactions a+a{border-left:1px solid var(--nx-border)}
.nx .cactions a:hover{background:var(--nx-hover);color:var(--nx-text)}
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
.nx .cp-preview{display:grid;grid-template-columns:1fr 1fr;border-radius:var(--r);overflow:hidden;border:1px solid var(--nx-border);flex:none}.nx .cp-preview span{display:flex;align-items:flex-end;height:48px;padding:4px 8px;font-size:.78em;font-weight:600;color:#fff;text-shadow:0 1px 2px rgba(0,0,0,.6)}
.nx .cp-preview b{display:none}
.nx .cp-recent,.nx .cp-presets{display:flex;gap:8px;align-items:center;flex-wrap:wrap}.nx .cp-recent>.small,.nx .cp-presets>.small{flex:0 0 100%}
.nx .cpop .swatch-btn{width:26px;height:26px}
.nx .cp-actions{display:flex;gap:8px;flex-wrap:wrap;align-items:center;position:sticky;bottom:-16px;margin:0 -16px -16px;padding:12px 16px;background:var(--nx-surface);border-top:1px solid var(--nx-border);z-index:1}.nx .cp-actions .grow{flex:1}

.nx .gpapanel h2{display:flex;justify-content:space-between;align-items:center;margin:0}
.nx .gpapanel .row{gap:calc(24px*var(--s))}
.nx .gpapanel p{margin:calc(6px*var(--s)) 0 0}
.nx .status{display:flex;gap:10px;align-items:center;flex-wrap:wrap}
.nx .progressbar{height:4px;border-radius:4px;background:var(--nx-surface2);overflow:hidden;min-width:120px;flex:1}
.nx .progressbar>span{display:block;height:100%;width:35%;background:var(--nx-accent);border-radius:4px}
@media (prefers-reduced-motion:no-preference){.nx .progressbar>span{animation:nxslide 1.4s ease-in-out infinite}}
@keyframes nxslide{0%{margin-left:-35%}100%{margin-left:100%}}
.nx .cheader{background:var(--nx-surface);border:1px solid var(--nx-border);border-radius:calc(var(--rl) + 2px);box-shadow:var(--shadow);overflow:hidden}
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

.nx .rail.compact{padding:10px 6px}
.nx .rail.compact .ritem span,.nx .shell.nav-compact .side .ritem span,.nx .shell.nav-compact .side a span,.nx .shell.nav-compact .side .navbtn span{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0)}
.nx .shell.nav-compact{grid-template-columns:56px minmax(0,1fr)}
.nx .shell.nav-compact .side .brand span:not(.brandmark){display:none}
.nx .shell.nav-compact .side{padding:12px 6px}
.nx .shell.nav-compact .side a,.nx .shell.nav-compact .side .navbtn{justify-content:center;padding:10px 0}
.nx .shell.nav-compact .side h3,.nx .shell.nav-compact .brand{font-size:0;justify-content:center}
.nx .shell.nav-compact .brand span{font-size:16px}
.nx .shell.nav-hidden{grid-template-columns:minmax(0,1fr)}
.nx .shell.nav-hidden .main{padding-top:56px;margin:0 auto}
.nx .shell.nav-hidden .side{position:fixed;left:0;top:0;bottom:0;width:220px;z-index:30;padding-top:56px;box-shadow:0 0 30px rgba(0,0,0,.35)}
.nx .menutoggle{position:fixed;left:12px;top:12px;z-index:31}
.nx .menutoggle.floating{position:static;box-shadow:0 2px 10px rgba(0,0,0,.3)}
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
/* ---------- Home. Panels are surfaces: things sit on something, and colour still means a course. */
.nx .topline{display:flex;justify-content:flex-end;align-items:center;gap:6px 14px;flex-wrap:wrap;margin:0 0 calc(4px*var(--s));min-height:30px}
.nx .topline:first-child{margin-top:calc(-14px*var(--s))}
.nx .topline .status{gap:4px 10px;justify-content:flex-end}
@media (max-width:760px){.nx .topline,.nx .topline .status{justify-content:flex-start}}
.nx .nx-visit{margin-bottom:18px}
/* On a phone a row of choices is one row that slides, not a stack that pushes the page down. */
@media (max-width:760px){.nx.nx :is(.tabs,.views,.ltabs,.lchips,.cheader .links){flex-wrap:nowrap;overflow:auto hidden;scrollbar-width:none;overscroll-behavior-x:contain}
.nx.nx :is(.tabs,.views,.ltabs,.lchips,.cheader .links)>*{flex:none;white-space:nowrap;margin-bottom:0}}
.nx .kicker{font-size:.86em;color:var(--nx-text-muted);margin:0 0 2px}
.nx .pagehead{display:flex;justify-content:space-between;align-items:flex-end;gap:12px 24px;flex-wrap:wrap;margin-bottom:calc(20px*var(--s))}
.nx .pagehead h1{font-size:1.85em}
.nx .facts{display:flex;flex-wrap:wrap;gap:6px;margin-top:10px}
.nx .fact.schoolclock{cursor:help;border-style:dashed}
.nx .fact{background:var(--nx-surface);border:1px solid var(--nx-border);border-radius:99px;padding:4px 11px;font-size:.86em;cursor:pointer;color:var(--nx-text);font-variant-numeric:tabular-nums}
.nx .fact:hover{border-color:color-mix(in srgb,var(--nx-accent) 60%,var(--nx-border))}
.nx .fact.hot{background:color-mix(in srgb,var(--nx-accent) 14%,var(--nx-surface));border-color:color-mix(in srgb,var(--nx-accent) 45%,transparent);font-weight:600}
.nx .fact.bad{background:color-mix(in srgb,var(--nx-danger) 12%,var(--nx-surface));border-color:color-mix(in srgb,var(--nx-danger) 45%,transparent);color:var(--nx-danger);font-weight:600}
.nx .fact.add{border-style:dashed;background:none;color:var(--nx-text-muted)}
.nx .headacts{display:flex;gap:8px}.nx .headacts .btn{display:inline-flex;gap:7px;align-items:center}
.nx .panel{background:var(--nx-card,var(--nx-surface));border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:var(--rl);box-shadow:var(--shadow);padding:calc(14px*var(--s)) calc(16px*var(--s));min-width:0}
.nx .sechead{display:flex;justify-content:space-between;align-items:center;gap:10px;min-height:24px;margin-bottom:calc(8px*var(--s))}
.nx .sechead h2{font-size:1em;display:flex;align-items:center;gap:8px}
.nx .sechead .btn{padding:0 0 0 6px;font-size:.84em}
.nx .count{font-size:.78em;font-weight:600;background:var(--nx-surface2);border-radius:99px;padding:1px 8px;color:var(--nx-text-muted);font-variant-numeric:tabular-nums}
.nx .daycols{display:grid;grid-template-columns:minmax(0,1fr) clamp(280px,30%,340px);gap:calc(16px*var(--s));align-items:start;margin-bottom:calc(28px*var(--s))}
.nx .daycols.one{grid-template-columns:minmax(0,1fr)}
.nx .daycols>.aside,.nx .daycols>.maincol{display:flex;flex-direction:column;gap:calc(16px*var(--s));min-width:0}
.nx .daycols .cgrid{grid-template-columns:repeat(auto-fill,minmax(min(var(--nx-card-min,208px),216px),1fr))}
.nx .daycols .hiddenlist{margin-top:0}
.nx .daycols:empty{display:none}
/* the live school day */
.nx .nowpanel{margin-bottom:calc(16px*var(--s))}
.nx .now{display:flex;justify-content:space-between;align-items:flex-end;gap:24px;margin-bottom:calc(10px*var(--s))}
.nx .now>div{min-width:0}
.nx .now .lead{border-left:5px solid var(--c,var(--nx-accent));border-radius:2px;padding-left:14px}
.nx .now h2{font-size:1.8em;letter-spacing:-.018em;line-height:1.15;overflow-wrap:anywhere}
.nx .now .sub{color:var(--nx-text-muted);margin-top:3px}
.nx .now .left{text-align:right;flex:none}
.nx .now .left b{display:block;font-size:2.9em;font-weight:300;line-height:1;font-variant-numeric:tabular-nums;letter-spacing:-.03em}
.nx .now .left span{color:var(--nx-text-muted);font-size:.86em}
.nx .upnext{margin:0;font-size:.86em;color:var(--nx-text-muted)}
.nx .dayline{position:relative;height:calc(var(--nx-blk) + 64px);margin-bottom:0}
.nx .dayline:not(:has(.duemark)){height:calc(var(--nx-blk) + 44px)}
.nx .cicon{margin-right:6px}
.nx .dayline .blk{z-index:1;position:absolute;overflow:hidden;border-radius:var(--r);background:color-mix(in srgb,var(--c) 12%,var(--nx-surface));box-shadow:inset 0 3px 0 var(--c);padding:10px 9px 8px;color:var(--nx-text);text-decoration:none;display:flex;flex-direction:column;gap:1px;container-type:inline-size}
.nx .dayline .blk>b,.nx .dayline .blk>small{position:relative;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;flex:none}
.nx .dayline .blk>b{font-size:.88em;font-weight:600;white-space:normal;display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:2;line-height:1.25}
.nx .dayline .blk>small{font-size:.76em;color:color-mix(in srgb,var(--nx-text-muted) 60%,var(--nx-text))}
.nx .dayline a.blk:hover{background:color-mix(in srgb,var(--c) 20%,var(--nx-surface))}
.nx .dayline .blk.plain{background:none;box-shadow:none;border:1px dashed color-mix(in srgb,var(--nx-text-muted) 45%,transparent)}
.nx .dayline .blk.plain.cur{background:var(--nx-surface2);border-style:solid}.nx .dayline .blk.plain.cur>i{top:0;background:color-mix(in srgb,var(--nx-text) 10%,transparent);border-right-color:var(--nx-text-muted)}
.nx .dayline .blk.past{opacity:.72}
/* the marker is a fine line with a head on the ground of the day; the block under way fills behind it */
.nx .dayline .nowmark::after{content:"";position:absolute;left:-3px;top:-1px;width:8px;height:8px;border-radius:50%;background:inherit;box-shadow:0 0 0 3px color-mix(in srgb,var(--nx-text) 16%,transparent)}
.nx .dayline .blk.cur{background:color-mix(in srgb,var(--c) 24%,var(--nx-surface));box-shadow:inset 0 3px 0 var(--c),0 8px 22px -12px var(--c)}
.nx .dayline .blk.cur>i{position:absolute;left:0;top:3px;bottom:0;background:color-mix(in srgb,var(--c) 26%,transparent);transition:width .6s linear}
@container (max-width:44px){.nx .dayline .blk>b,.nx .dayline .blk>small{visibility:hidden}}
.nx .dayline .hour{position:absolute;top:calc(var(--nx-blk) + 24px);transform:translateX(-50%);font-size:.76em;color:var(--nx-text-muted);font-variant-numeric:tabular-nums}
.nx .dayline .nowmark{position:absolute;top:8px;height:calc(var(--nx-blk) + 16px);width:2px;margin-left:-1px;background:var(--nx-text);z-index:0;pointer-events:none;transition:left .6s linear}
.nx .dayline .nowmark span{position:absolute;top:100%;left:50%;transform:translateX(-50%);background:var(--nx-text);color:var(--nx-bg);font-size:.72em;line-height:1;padding:3px 6px;border-radius:9px;white-space:nowrap;font-variant-numeric:tabular-nums}
.nx .dayline .duemark{position:absolute;top:calc(var(--nx-blk) + 40px);width:8px;height:8px;margin-left:-4px;border-radius:50%;background:var(--c);z-index:1}
.nx .dayline .duemark span{position:absolute;top:-4px;left:14px;white-space:nowrap;font-size:.78em;color:var(--nx-text-muted)}
/* to do */
.nx .todo{container-type:inline-size}
@container (min-width:520px){
.nx .todo .wrow{padding-top:calc(5px*var(--s));padding-bottom:calc(5px*var(--s))}
.nx .todo .wrow .what{flex-direction:row;align-items:baseline;gap:14px}
.nx .todo .wrow .t{flex:1;min-width:0}
.nx .todo .wrow .meta{flex:none;flex-wrap:nowrap;justify-content:flex-end;max-width:55%;white-space:nowrap}
.nx .todo .wrow .cname{min-width:0;overflow:hidden;text-overflow:ellipsis}
}
.nx .todo .grp>h3{font-size:.76em;font-weight:650;text-transform:uppercase;letter-spacing:.05em;color:var(--nx-text-muted);margin:calc(10px*var(--s)) 0 2px}
.nx .todo .grp.hot>h3{color:var(--nx-accent)}.nx .todo .grp.bad>h3{color:var(--nx-danger)}
.nx .todo ul{list-style:none;margin:0;padding:0}
.nx .wrow{margin:0;display:flex;gap:11px;align-items:flex-start;padding:calc(7px*var(--s)) 8px;margin:0 -8px;border-radius:var(--r);min-width:0;transition:background .12s}
.nx .wrow:hover{background:var(--nx-hover)}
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
.nx .panelrow{display:flex;align-items:center;gap:8px}.nx .panelrow+.panelrow{border-top:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent)}
.nx .panelrow .toolrow{flex:1;min-width:0}.nx .panelrow .moves{display:flex;flex:none}.nx .panelrow .moves .btn{padding:5px}
.nx .colname{font-size:.76em;font-weight:650;text-transform:uppercase;letter-spacing:.05em;color:var(--nx-text-muted);margin:calc(10px*var(--s)) 0 0}
.nx .wrow .what{display:flex;flex-direction:column;gap:1px;min-width:0;flex:1}
.nx .wrow .t{overflow-wrap:anywhere;font-weight:550}
.nx .wrow .t a{color:var(--nx-text);text-decoration:none}.nx .wrow .t a:hover{text-decoration:underline}
.nx .wrow .meta{display:flex;flex-wrap:wrap;gap:2px 10px;align-items:center;font-size:.82em;color:var(--nx-text-muted)}
.nx .wrow .cname{display:inline-flex;gap:5px;align-items:center}
.nx .wrow .dot,.nx .graderail .dot{width:8px;height:8px;border-radius:3px;background:var(--c);flex:none}
.nx .todo .donelist{margin-top:10px}.nx .todo .donelist>summary{cursor:pointer;color:var(--nx-text-muted);font-size:.86em}
.nx .todo .donelist .t{text-decoration:line-through;color:var(--nx-text-muted);font-weight:400}
.nx .clear{display:flex;gap:14px;align-items:center;padding:calc(14px*var(--s)) 0}
.nx .clear p{color:var(--nx-text-muted);font-size:.9em;margin-top:2px}
.nx .clearmark{width:42px;height:42px;border-radius:50%;display:grid;place-items:center;flex:none;background:color-mix(in srgb,var(--nx-positive) 16%,transparent);color:var(--nx-positive)}
.nx .tick{appearance:none;-webkit-appearance:none;width:17px;height:17px;border:1.5px solid color-mix(in srgb,var(--nx-text) 38%,transparent);border-radius:50%;background:transparent;cursor:pointer;margin:0;flex:none;display:grid;place-items:center;transition:background .12s,border-color .12s,transform .09s}
.nx .tick:hover{border-color:var(--c,var(--nx-accent));background:color-mix(in srgb,var(--c,var(--nx-accent)) 18%,transparent)}
.nx .tick:active{transform:scale(.86)}
.nx .tick:checked{background:var(--c,var(--nx-accent));border-color:var(--c,var(--nx-accent))}
.nx .tick:checked::after{content:"";width:8px;height:4px;border-left:2px solid #fff;border-bottom:2px solid #fff;transform:rotate(-45deg) translate(1px,-1px)}
.nx .undo{font-size:.88em;padding-top:8px}
.nx .quietline{padding-top:8px;font-size:.88em}.nx .quietline .btn{padding-left:0}
/* seven days */
.nx .weekline .days{display:grid;grid-template-columns:repeat(7,minmax(0,1fr));gap:4px}
.nx .weekline .wk{display:flex;flex-direction:column;align-items:center;gap:1px;padding:7px 0 6px;border:1px solid transparent;border-radius:var(--r);background:var(--nx-surface2);color:var(--nx-text);cursor:pointer;min-width:0;transition:border-color .12s,transform .09s}
.nx .weekline .wk:hover{border-color:color-mix(in srgb,var(--nx-accent) 55%,transparent)}
.nx .weekline .wk:active{transform:scale(.96)}
.nx .weekline .wk .wd{font-size:.72em;color:color-mix(in srgb,var(--nx-text-muted) 60%,var(--nx-text))}
.nx .weekline .wk b{font-size:1.02em;font-weight:600;font-variant-numeric:tabular-nums}
.nx .weekline .wk.weekend{background:color-mix(in srgb,var(--nx-surface2) 45%,transparent)}
.nx .weekline .wk.today{background:color-mix(in srgb,var(--nx-accent) 20%,var(--nx-surface));border-color:color-mix(in srgb,var(--nx-accent) 55%,transparent)}
.nx .weekline .pips{display:flex;gap:2px;height:7px;align-items:center}
.nx .weekline .pips i{width:6px;height:6px;border-radius:50%;background:var(--c)}
.nx .weekline .pips em{font-style:normal;font-size:.66em;color:var(--nx-text-muted)}
.nx .weeknote{font-size:.86em;color:var(--nx-text-muted);margin-top:8px}
/* grades */
.nx .graderail ul{list-style:none;margin:0;padding:0}
.nx .graderail li+li{border-top:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent)}
.nx .graderail li button{display:flex;gap:10px;align-items:center;width:100%;background:none;border:0;border-radius:var(--r);padding:calc(8px*var(--s)) 0;cursor:pointer;text-align:left}
.nx .graderail li button:hover .n{text-decoration:underline}
.nx .graderail .n{flex:1;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.nx .graderail .v{font-weight:650;font-variant-numeric:tabular-nums;white-space:nowrap}
.nx .graderail .spark{flex:none;opacity:.85}
.nx .gradepill.derived,.nx .graderail .v.derived{text-decoration:underline dotted;text-decoration-thickness:1px;text-underline-offset:3px}
.nx .gradepill{max-width:100%;overflow:hidden;text-overflow:ellipsis}
@media (max-width:640px){.nx .graderail .spark{display:none}}
/* courses */
.nx .coursestrip>.sechead h2{font-size:1.15em}
.nx .dash{margin-bottom:calc(20px*var(--s))}
.nx .dashside{display:flex;flex-direction:column;gap:calc(16px*var(--s));min-width:0}.nx .dashside>*+*{margin-top:0}
.nx .ccard .cover.art{background-size:cover;background-position:center}.nx .ccard .cover.px{image-rendering:pixelated}
.nx .ctitle{display:flex;gap:8px;align-items:flex-start;justify-content:space-between}
.nx .ctitle h3{min-width:0;overflow-wrap:anywhere}
.nx .gradepill{flex:none;font-size:.82em;font-weight:650;font-variant-numeric:tabular-nums;text-decoration:none;color:var(--nx-text);background:color-mix(in srgb,var(--nx-course,var(--nx-accent)) 22%,var(--nx-surface));border-radius:99px;padding:2px 9px;white-space:nowrap}
.nx .ccard .ctasks{list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:3px}
.nx .ccard .ctasks li{display:flex;gap:8px;align-items:center;min-width:0;font-size:.9em}
.nx .ccard .ctasks li>span{display:flex}
.nx .ccard .ctasks .t{flex:1;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;display:block}
.nx .ccard .ctasks .when{flex:none;color:var(--nx-text-muted);font-size:.9em}
.nx .ccard .ctasks .done .t{text-decoration:line-through;color:var(--nx-text-muted)}
.nx .hiddenlist{margin-top:14px}.nx .hiddenlist summary{cursor:pointer;color:var(--nx-text-muted)}
.nx .foot{margin-top:18px}
.nx .dash.wide{grid-template-columns:minmax(0,1fr)}
.nx .ctasks a{text-decoration:none}.nx .ctasks a:hover{text-decoration:underline}
.nx .cover .menubtn{opacity:0;transition:opacity .15s}
.nx .ccard:hover .menubtn,.nx .ccard:focus-within .menubtn,.nx .cover .menubtn[aria-expanded=true]{opacity:1}
@media (hover:none){.nx .cover .menubtn{opacity:1}}
.nx .pagehead.talks{margin-bottom:calc(14px*var(--s));align-items:flex-start}.nx .pagehead.talks h1{font-size:clamp(1.9em,3.4vw,2.9em);line-height:1.08;text-wrap:balance}
.nx .pagehead .kicker{color:var(--nx-text-muted);font-weight:600;margin-bottom:4px}.nx .headsay{min-width:0}.nx .headline{display:flex;flex-wrap:wrap;align-items:center;gap:2px 14px;margin-bottom:4px;min-height:30px}.nx .headline .kicker{margin:0}.nx .headline .status{gap:4px 8px}.nx .headline .status .btn{border-color:transparent;background:none;color:var(--nx-text-muted);padding:4px}
.nx .facts:empty{display:none}
.nx .nowpanel .now{align-items:baseline;margin-bottom:0;gap:14px;justify-content:flex-start}.nx .nowpanel .now h2{font-size:1.15em;display:inline}.nx .nowpanel .now>div:first-child{display:flex;gap:4px 12px;align-items:baseline;flex-wrap:wrap}
.nx .nowpanel .now .lead{border-left:0;padding-left:0}.nx .nowpanel .now .lead h2::before{content:"";display:inline-block;width:.62em;height:.62em;border-radius:50%;background:var(--c);margin-right:9px}
.nx .nowpanel .now .sub{margin:0}.nx .nowpanel .now .left{display:flex;gap:6px;align-items:baseline;order:-1;text-align:left}.nx .nowpanel .now .left b{font-size:1.15em;font-weight:700;letter-spacing:0}.nx .nowpanel .now .left span{font-size:1em}
/* cards: the picture, the name, the next thing. What you can do shows when you reach for it */
.nx .ccard{position:relative}.nx .ccard .next{display:flex;gap:8px;justify-content:space-between;color:var(--nx-text-muted)}.nx .ccard .next a,.nx .ccard .next .t{min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:var(--nx-text);text-decoration:none}.nx .ccard .next a:hover{text-decoration:underline}.nx .ccard .next .muted{flex:none}
@media (hover:hover){.nx .daycols .cactions,.nx .dash .cactions{position:absolute;left:0;right:0;top:calc(var(--nx-cover-h,112px) - 34px);border:0;padding:0 8px;gap:6px;opacity:0;transform:translateY(4px);transition:opacity .14s,transform .14s}
.nx .daycols .cactions a,.nx .dash .cactions a{flex:none;border:0;border-radius:99px;padding:4px 11px;background:rgba(8,8,16,.74);color:#fff}.nx .daycols .cactions a:hover,.nx .dash .cactions a:hover{background:rgba(8,8,16,.94);color:#fff}
.nx .ccard:hover .cactions,.nx .ccard:focus-within .cactions{opacity:1;transform:none}.nx .daycols .ccard .cbody,.nx .dash .ccard .cbody{padding-bottom:calc(13px*var(--s))}}
@media (prefers-reduced-motion:reduce){.nx .cactions{transition:none!important}}
.nx{accent-color:var(--nx-accent)}.nx.making .daycols{grid-template-columns:minmax(0,1fr) minmax(210px,30%)}.nx.making .daycols .cgrid{grid-template-columns:repeat(auto-fill,minmax(min(var(--nx-card-min,170px),170px),1fr))}.nx.making .headacts{display:none}
.nx .lpick .lt-frame{position:relative;display:block}.nx .lt-art{position:absolute;inset:0;background:center/cover;transition:transform .5s cubic-bezier(.2,.7,.2,1)}.nx .lpick:hover .lt-art{transform:scale(1.05)}
.nx .lt-frame .mkside{position:absolute;left:0;bottom:0;width:18px;height:46px;padding:6px 5px}.nx .lt-frame .mkside i{width:8px;height:8px}
.nx .lt-frame .mkin{position:absolute;left:18px;right:0;bottom:0;height:46px;padding:0 8px 0 10px;flex-direction:row;align-items:center;justify-content:space-between;gap:8px;background:var(--nx-bg)}
.nx .lt-frame .mkin b{font-size:1.12em;line-height:1.15;min-width:0;overflow:hidden;text-overflow:ellipsis}.nx .lt-frame .mkpics{flex:none;display:flex;gap:4px}.nx .lt-frame .mkpics i{flex:none;width:40px;height:28px;border-radius:min(4px,var(--nx-radius))!important}
@media (prefers-reduced-motion:reduce){.nx .lt-art{transition:none}}
.nx .lgrid.mini .lt-frame .mkin{height:32px}.nx .lgrid.mini .lt-frame .mkside{height:32px}.nx .lgrid.mini .lt-frame .mkin b{font-size:1em}.nx .lgrid.mini .mkpics{display:none}
/* first run: the chosen world on the left, one question at a time on the right */
.nx .palette[data-nx-onboarding]{background:rgba(6,6,14,.62)}
.nx .welcome{width:min(980px,94vw);height:min(620px,94vh);display:grid;grid-template-columns:minmax(0,5fr) minmax(0,6fr);background:var(--nx-surface);color:var(--nx-text);border-radius:max(var(--rl),6px);overflow:hidden;box-shadow:0 30px 90px -20px rgba(0,0,0,.6)}
.nx .wart{position:relative;background-size:cover;background-position:center;display:flex;align-items:flex-end;padding:30px;color:#fff}.nx .wart::before{content:"";position:absolute;inset:0;background:linear-gradient(transparent 35%,rgba(4,4,12,.78))}
.nx .wart p{position:relative;font-family:var(--nx-head-font);font-weight:var(--nx-heading-weight,650);font-size:2.3em;line-height:1.05;letter-spacing:-.01em;text-wrap:balance;margin:0}.nx .wart .mark{position:absolute;top:26px;left:30px;font-weight:700;letter-spacing:.01em}
.nx .wask{display:flex;flex-direction:column;min-height:0}.nx .wbody{flex:1;min-height:0;overflow:auto;padding:34px 34px 14px;display:flex;flex-direction:column;gap:14px}.nx .wbody>*{flex:none}.nx .wbody h1{font-size:1.75em;line-height:1.12}
.nx .wfoot{display:flex;justify-content:space-between;align-items:center;gap:12px;padding:16px 34px 22px}.nx .wdots{display:flex;gap:7px;margin:0}.nx .wdots i{width:22px;height:4px;border-radius:4px;background:color-mix(in srgb,var(--nx-text) 18%,transparent)}.nx .wdots i.on{background:var(--nx-accent)}
.nx .palette .wbody .list{margin:0}.nx .palette .wbody .list li{cursor:default;padding:7px 0}.nx .wworlds{display:grid;grid-template-columns:1fr 1fr;gap:12px;padding:4px}.nx .wworlds .lt-frame .mkin b{font-size:1.1em}
.nx .palette .wbody .switch{width:38px;font-size:1em}.nx .wrow{margin:0;display:flex;gap:14px;justify-content:space-between;align-items:flex-start;padding:12px 0;border-top:1px solid var(--nx-border);cursor:pointer}.nx .wrow b{display:block}.nx .wrow .switch{flex:none;margin-top:2px}
@media (max-width:760px){.nx .welcome{grid-template-columns:1fr;grid-template-rows:120px minmax(0,1fr)}.nx .wart{padding:18px}.nx .wart p{font-size:1.5em}.nx .wart .mark{display:none}.nx .wbody{padding:20px 20px 8px}.nx .wfoot{padding:12px 20px 16px}}
.nx .jump{display:grid;grid-template-columns:repeat(auto-fill,minmax(230px,1fr));gap:8px}.nx .jump a{display:flex;gap:10px;align-items:center;padding:11px 12px;border-radius:var(--r);color:var(--nx-text);text-decoration:none;background:var(--nx-card,var(--nx-surface));border:1px solid var(--nx-border);min-width:0}.nx .jump a:hover{border-color:var(--nx-accent)}.nx .jump a span:nth-child(2){flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.nx .studiocall{display:flex;justify-content:space-between;align-items:center;gap:16px;flex-wrap:wrap}
@media (max-width:980px){.nx .daycols{grid-template-columns:minmax(0,1fr)}}
@media (max-width:640px){
.nx .now{align-items:flex-start;flex-direction:column;gap:8px}.nx .now .left{text-align:left;display:flex;gap:8px;align-items:baseline}.nx .now .left b{font-size:2.4em}.nx .now h2{font-size:1.5em}
.nx .dayline,.nx .dayline:not(:has(.duemark)){height:auto;display:flex;flex-direction:column;gap:4px}.nx .dayline .blk{flex:none;position:relative!important;left:0!important;top:0!important;width:auto!important;height:auto!important;min-height:0;flex-direction:row;align-items:baseline;gap:10px;padding:9px 12px}.nx .dayline .blk>b{flex:1 1 auto;-webkit-line-clamp:1}.nx .dayline .blk>small+small{display:none}.nx .dayline .blk.past{display:none}.nx .dayline .hour,.nx .dayline .nowmark,.nx .dayline .duemark{display:none}
}
/* ---------- work, grades, calendar, settings */
.nx .work .head{align-items:baseline;margin-bottom:14px}
.nx .views{display:flex;flex-wrap:wrap;gap:2px 4px;border-bottom:1px solid var(--nx-border);margin-bottom:10px;align-items:center}
.nx .views button{background:none;border:0;border-bottom:2px solid transparent;margin-bottom:-1px;padding:7px 10px;cursor:pointer;color:var(--nx-text-muted)}
.nx .views button:hover{color:var(--nx-text)}
.nx .views button[aria-pressed=true]{color:var(--nx-text);border-bottom-color:var(--nx-text);font-weight:600}
.nx .views .n{font-weight:400;color:var(--nx-text-muted);font-variant-numeric:tabular-nums;font-size:.9em}
.nx .views select.moreviews{border:0;background:transparent;width:auto;field-sizing:content;flex:none;color:var(--nx-text-muted);padding:4px}
.nx .views select.moreviews.on{color:var(--nx-text);font-weight:600}
.nx .filters{display:flex;flex-wrap:wrap;gap:8px;margin-bottom:8px}
.nx .filters input{flex:1 1 200px;max-width:320px}
.nx .work .ledger .grp{display:grid;grid-template-columns:110px minmax(0,1fr);border-bottom:1px solid var(--nx-border)}
.nx .work .ledger .grp>h3{font-size:.86em;font-weight:500;color:var(--nx-text-muted);padding-top:calc(11px*var(--s))}.nx .work .ledger .grp.hot>h3{color:var(--nx-text);font-weight:650}
@media (max-width:640px){.nx .work .ledger .grp{grid-template-columns:minmax(0,1fr)}}
.nx .ledger ul.list>li.wrow{padding:calc(9px*var(--s)) 8px;gap:11px;align-items:flex-start;border-top:0}
.nx .ledger ul.list>li.wrow+li.wrow{border-top:1px solid color-mix(in srgb,var(--nx-border) 60%,transparent)}
.nx .ledger .grp.plain{grid-template-columns:minmax(0,1fr)}
.nx .work .ledger .grp>h3{font-family:var(--nx-font)}
.nx .month{display:grid;grid-template-columns:repeat(7,minmax(0,1fr));border-bottom:1px solid var(--nx-border)}
.nx .month .wd{font-size:.78em;color:var(--nx-text-muted);padding:0 6px 6px}
.nx .month>div:not(.wd){border-top:1px solid var(--nx-border);min-height:96px;padding:6px 5px;min-width:0}
.nx .month .num{font-size:.82em;color:var(--nx-text-muted);width:22px;height:22px;display:grid;place-items:center;border-radius:50%;font-variant-numeric:tabular-nums}
.nx .month .today .num{background:var(--nx-text);color:var(--nx-bg);font-weight:650}
.nx .month .ev{font-size:.76em;line-height:1.3;padding:3px 5px;margin-top:3px;border-radius:4px;background:color-mix(in srgb,var(--c) 12%,var(--nx-surface));border-left:3px solid var(--c);overflow:hidden;display:-webkit-box;-webkit-box-orient:vertical;-webkit-line-clamp:2;overflow-wrap:anywhere}
.nx .gpahero{display:flex;justify-content:space-between;align-items:flex-end;gap:16px 24px;flex-wrap:wrap;margin:6px 0 18px}
.nx .gpahero.card{margin:0;padding:calc(16px*var(--s)) calc(18px*var(--s))}
.nx .gpafigs{display:flex;gap:28px;flex-wrap:wrap;align-items:flex-end}
.nx .gpafig .figure{font-size:3.2em;font-weight:300;line-height:1.05;letter-spacing:-.03em;font-variant-numeric:tabular-nums}
.nx .figure{font-size:4.6em;font-weight:300;line-height:1.05;letter-spacing:-.03em;font-variant-numeric:tabular-nums}
.nx .overview>ul.list{border-top:1px solid var(--nx-border);border-bottom:1px solid var(--nx-border);margin-bottom:12px}
.nx .gradeRow{align-items:center!important}
/* the dated list, the month and the course grades sit on the same surface as Home's panels */
.nx .work .ledger,.nx .month,.nx .overview>ul.list{background:var(--nx-card,var(--nx-surface));border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:var(--rl);box-shadow:var(--shadow);padding:2px calc(16px*var(--s))}
.nx .month{padding:10px 8px 2px}
.nx .work .ledger .grp:last-child,.nx .overview>ul.list>li:last-child{border-bottom:0}
.nx .month .today .num{background:var(--nx-accent);color:var(--nx-on-accent,#fff)}
.nx .gradeRow .grow>a{text-decoration:none;color:var(--nx-text)}.nx .gradeRow .grow>a:hover{text-decoration:underline}
.nx .gradeRow .grow>a b{font-weight:560}
.nx .gradeRow .right{text-align:right;min-width:116px}
.nx .gradeRow .big.small-big{font-size:1.3em;font-weight:650}
.nx .gradeRow .spark{flex:none;opacity:.85}
/* GPA calculator rows and aligned columns */
.nx .gpalist{padding:4px calc(16px*var(--s))}
.nx .gpahead,.nx .gpaRow{display:grid;grid-template-columns:20px minmax(150px,1fr) auto;gap:8px 14px;align-items:center}
.nx .gpahead{padding:8px 0 6px;border-bottom:1px solid var(--nx-border);font-size:.8em;color:var(--nx-text-muted);font-weight:600}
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
.nx.themeprev .now h1{font-size:2em}.nx.themeprev .now .left b{font-size:2.8em}.nx.themeprev .dayline{height:calc(var(--nx-blk) + 20px);margin-bottom:12px}
@media (max-width:640px){.nx.themeprev .dayline{height:auto}}
.nx.themeprev .ledger ul{list-style:none;margin:0;padding:0}.nx.themeprev .tick{display:inline-block}
.nx .layoutpicks{display:flex;flex-wrap:wrap;gap:10px}
.nx .layoutpick{flex:1 1 220px;max-width:340px;text-align:left;display:flex;flex-direction:column;gap:2px;padding:12px 14px;background:var(--nx-surface);border:1px solid var(--nx-border);border-radius:var(--nx-radius);cursor:pointer}
.nx .layoutpick[aria-pressed=true],.nx .layoutpick.on{border-color:var(--nx-text);box-shadow:inset 0 0 0 1px var(--nx-text)}
.nx .layoutpick small{color:var(--nx-text-muted)}
@media (max-width:860px){.nx .studiogrid{grid-template-columns:minmax(0,1fr)}.nx.themeprev{position:relative;top:0;order:-1}}
.nx img[src*="/media/pixel/"],.nx .bglayer[style*="/media/pixel/"]{image-rendering:pixelated}
.nx .sources{display:flex;gap:4px;flex-wrap:wrap;border-bottom:1px solid var(--nx-border)}
.nx .sources button{background:none;border:0;border-bottom:2px solid transparent;margin-bottom:-1px;padding:6px 8px;cursor:pointer;color:var(--nx-text-muted);font-size:.92em}
.nx .sources button[aria-pressed=true]{color:var(--nx-text);border-bottom-color:var(--nx-text);font-weight:600}
.nx .medcredit{display:block;font-size:.72em;color:var(--nx-text-muted);padding:0 5px 4px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
@media (forced-colors:active){.nx .card,.nx .btn,.nx .chip{border-color:CanvasText}.nx .chip[aria-pressed=true]{outline:2px solid Highlight}}
/* Calendar: month, week, day and agenda. Deadlines are hollow markers, events are filled, classes sit behind. */
.nx .cal{display:flex;flex-direction:column;gap:calc(12px*var(--s));position:relative;min-width:0}
.nx .calbar{display:flex;justify-content:space-between;align-items:center;flex-wrap:wrap;gap:8px 16px}
.nx .caltitle{font-size:1.45em;font-variant-numeric:tabular-nums;margin-left:6px;letter-spacing:-.01em}
.nx .calnav .flip{display:inline-flex;transform:scaleX(-1)}
.nx .calbar .tabs{border:0;margin:0;background:var(--nx-surface2);padding:2px;border-radius:var(--r);gap:2px;flex-wrap:nowrap}
.nx .calbar .tabs button{border:0;margin:0;border-radius:calc(var(--r) - 2px);padding:5px 13px;color:var(--nx-text-muted)}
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
.nx .cal .ev{display:flex;gap:5px;align-items:baseline;width:100%;margin-top:2px;padding:2px 6px;border:0;border-left:3px solid var(--c);border-radius:5px;background:color-mix(in srgb,var(--c) 17%,var(--nx-surface));color:var(--nx-text);font-size:.77em;line-height:1.35;text-align:left;cursor:grab;overflow:hidden;touch-action:none}
.nx .cal .ev span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;min-width:0}
.nx .cal .ev small{font-variant-numeric:tabular-nums;color:var(--nx-text-muted);flex:none}
.nx .cal .ev:hover{background:color-mix(in srgb,var(--c) 28%,var(--nx-surface))}
.nx .cal .ev.banner{background:color-mix(in srgb,var(--c) 30%,var(--nx-surface));font-weight:600}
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
.nx .calmonth{display:grid;grid-template-columns:repeat(7,minmax(0,1fr));background:var(--nx-card,var(--nx-surface));border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:var(--rl);box-shadow:var(--shadow);overflow:hidden}
.nx .calmonth .wd{font-size:.76em;color:var(--nx-text-muted);padding:8px 8px 6px;border-bottom:1px solid var(--nx-border);text-transform:uppercase;letter-spacing:.04em}
.nx .calmonth .cell{min-height:max(104px,calc((100vh - 300px)/var(--rows,5)));padding:4px 5px 5px;border-right:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent);border-bottom:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent);min-width:0;cursor:pointer;display:flex;flex-direction:column}
.nx .calmonth .cell:hover{background:color-mix(in srgb,var(--nx-text) 3.5%,transparent)}
.nx .calmonth .cell.out{background:color-mix(in srgb,var(--nx-text) 2.5%,transparent)}.nx .calmonth .cell.out .num{color:var(--nx-text-muted)}
.nx .calmonth .cellhead{display:flex;align-items:center;justify-content:space-between;gap:4px;min-height:24px}
.nx .calmonth .num{font-size:.84em;color:var(--nx-text);width:24px;height:24px;display:grid;place-items:center;border-radius:50%;font-variant-numeric:tabular-nums;border:0;background:none;cursor:pointer}
.nx .calmonth .num:hover{background:var(--nx-surface2)}
.nx .calmonth .cell.today .num{background:var(--nx-accent);color:var(--nx-on-accent,#fff);font-weight:650}
.nx .calmonth .rot{font-size:.7em;color:var(--nx-text-muted);border:1px solid var(--nx-border);border-radius:99px;padding:0 6px;line-height:1.5}
.nx .calmonth .rot:empty{display:none}
.nx .calmonth .moreitems{align-self:flex-start;margin-top:2px;background:none;border:0;padding:1px 4px;font-size:.74em;color:var(--nx-text-muted);cursor:pointer;border-radius:4px}
.nx .calmonth .moreitems:hover{color:var(--nx-text);background:var(--nx-surface2)}
.nx .tg{background:var(--nx-card,var(--nx-surface));border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:var(--rl);box-shadow:var(--shadow);overflow:hidden;display:flex;flex-direction:column;height:max(460px,calc(100vh - 250px))}
.nx .tghead{display:grid;grid-template-columns:52px repeat(var(--days),minmax(0,1fr));border-bottom:1px solid var(--nx-border);padding-right:15px}
.nx .tgday{padding:6px;border-left:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent);min-width:0;max-height:150px;overflow:hidden auto}
.nx .tgday .dayname{display:flex;gap:6px;align-items:baseline;background:none;border:0;padding:2px 4px;cursor:pointer;color:var(--nx-text-muted);font-size:.82em;border-radius:6px}
.nx .tgday .dayname b{font-size:1.25em;font-weight:600;color:var(--nx-text);font-variant-numeric:tabular-nums;min-width:30px;height:30px;display:grid;place-items:center;border-radius:50%}
.nx .tgday.today .dayname b{background:var(--nx-accent);color:var(--nx-on-accent,#fff)}
.nx .tgbody{overflow:auto;flex:1;min-height:0;overscroll-behavior:contain}
.nx .tgscroll{display:grid;grid-template-columns:52px repeat(var(--days),minmax(0,1fr));position:relative}
.nx .tg .gutter{position:relative}
.nx .tg .hr{position:absolute;right:8px;transform:translateY(-50%);font-size:.7em;color:var(--nx-text-muted);font-variant-numeric:tabular-nums;white-space:nowrap}
.nx .tgcol{position:relative;border-left:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent);background-image:linear-gradient(to bottom,transparent 47px,color-mix(in srgb,var(--nx-border) 65%,transparent) 47px);background-size:100% 48px;cursor:cell}
.nx .tgcol.today{background-color:color-mix(in srgb,var(--nx-accent) 4%,transparent)}
.nx .tgcol .cls{position:absolute;left:0;right:0;padding:2px 6px;overflow:hidden;font-size:.72em;line-height:1.3;color:var(--nx-text-muted);background:color-mix(in srgb,var(--c) 9%,transparent);border-left:3px solid color-mix(in srgb,var(--c) 55%,transparent);pointer-events:none;display:flex;flex-direction:column}
.nx .tgcol .cls b{color:color-mix(in srgb,var(--nx-text) 78%,var(--c));font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.nx .tgcol .cls small{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-variant-numeric:tabular-nums}
.nx .tgcol .cls.quiet{background:none;border-left-style:dashed;opacity:.8}
.nx .tgcol .blockev{position:absolute;display:block;margin:0;padding:3px 6px;overflow:hidden;z-index:2;box-shadow:0 1px 2px rgba(0,0,0,.18);font-size:.78em;width:auto}
.nx .tgcol .blockev b{display:block;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.nx .tgcol .blockev small{display:block;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.nx .tgcol .dueat{position:absolute;z-index:2;height:22px;box-sizing:border-box;display:flex;gap:5px;align-items:center;padding:0 5px;overflow:hidden;font-size:.74em;text-decoration:none;color:var(--nx-text);background:var(--nx-card,var(--nx-surface));border:1px dashed var(--c);border-top:2px solid var(--c);border-radius:0 0 5px 5px}
.nx .tgcol .dueat span{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;min-width:0;font-weight:600}
.nx .tgcol .dueat small{flex:none;color:var(--nx-text-muted);font-variant-numeric:tabular-nums}
.nx .tgcol .dueat.done{opacity:.55;text-decoration:line-through}
.nx .tgcol .grip{position:absolute;left:0;right:0;bottom:0;height:7px;cursor:ns-resize}
.nx .tgcol .now{position:absolute;left:0;right:0;height:2px;background:var(--nx-accent);z-index:3;pointer-events:none}
.nx .tgcol .now::before{content:"";position:absolute;left:-4px;top:-3px;width:8px;height:8px;border-radius:50%;background:var(--nx-accent)}
.nx .cal .ghost{position:absolute;pointer-events:none;z-index:60;border:2px dashed var(--c);background:color-mix(in srgb,var(--c) 30%,transparent);border-radius:5px;font-size:.72em;padding:1px 5px;color:var(--nx-text)}
.nx .calhint{text-align:center;padding:4px}
.nx .agenda{display:flex;flex-direction:column;gap:calc(10px*var(--s))}
.nx .agday{background:var(--nx-card,var(--nx-surface));border:var(--nx-border-w,1px) solid var(--nx-border);border-radius:var(--rl);box-shadow:var(--shadow);padding:10px 14px 8px}
.nx .agday header{display:flex;gap:10px;align-items:baseline;margin-bottom:4px}.nx .agday header b{font-size:1.02em}
.nx .agday.today header b{color:var(--nx-accent)}
.nx .agday .tag{font-size:.74em;border:1px solid var(--nx-border);border-radius:99px;padding:0 8px;color:var(--nx-text-muted)}
.nx .agday .ag{display:grid;grid-template-columns:96px minmax(0,1fr);gap:8px;align-items:center;padding:1px 0}
.nx .agday .time{font-size:.8em;color:var(--nx-text-muted);font-variant-numeric:tabular-nums}
.nx .agday .ag .ev,.nx .agday .ag .due{margin-top:0;font-size:.88em}
.nx .agday .clsrow{display:flex;gap:8px;align-items:center;font-size:.88em;color:var(--nx-text-muted);padding:2px 0}.nx .agday .clsrow i{width:3px;height:15px;background:var(--c);border-radius:2px;flex:none}
.nx .evmodal{width:min(560px,100%)}.nx .modal.scope{width:min(380px,100%)}
.nx .quick{position:fixed;left:50%;bottom:28px;transform:translateX(-50%);width:min(540px,calc(100% - 28px));background:var(--nx-card,var(--nx-surface));border:1px solid var(--nx-border);border-radius:var(--rl);box-shadow:0 18px 48px rgba(0,0,0,.34);padding:12px;z-index:2147482000;display:flex;flex-direction:column;gap:10px}
.nx .quick input{background:var(--nx-surface2);border:1px solid var(--nx-border);border-radius:var(--r);padding:9px 10px;color:var(--nx-text);width:100%}
.nx .caltoast{position:fixed;left:50%;bottom:28px;transform:translateX(-50%);z-index:2147482500;background:var(--nx-text);color:var(--nx-bg);padding:8px 14px;border-radius:99px;box-shadow:0 8px 24px rgba(0,0,0,.3);font-size:.9em;display:flex;gap:6px;align-items:center}
.nx .caltoast .btn{color:inherit;background:none;border:0;text-decoration:underline;padding:0 4px;font-weight:650}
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

  const ALL = () => CSS + ((root.NexusSkins && root.NexusSkins.CSS) || '') + ((root.NexusStudioStyles) || '') + ((root.NexusLibraryStyles) || '') + ((root.NexusMakeStyles) || '');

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
  function themeElement(el, theme) {
    const vars = root.NexusThemes.variables(theme);
    for (const [k, v] of Object.entries(vars)) el.style.setProperty(k, v);
    if (root.NexusType) root.NexusType.need(el.ownerDocument, root.NexusThemes.FONTS[theme.font] + root.NexusThemes.FONTS[theme.headingFont]);
    el.style.setProperty('--nx-on-accent', root.NexusThemes.contrast('#ffffff', theme.colors.accent) >= 4.5 ? '#ffffff' : '#000000');
    el.style.setProperty('--nx-star', starColour(theme));
    el.style.colorScheme = theme.base;
    el.setAttribute('data-nx-skin', theme.skin || 'classic');
    el.setAttribute('data-nx-base', theme.base);
    el.setAttribute('data-nx-texture', theme.texture || 'none');
    el.toggleAttribute('data-nx-blur', theme.blur > 0 && theme.surfaceAlpha < 1);
    if (theme.motion === 'reduced') el.setAttribute('data-nx-motion', 'reduced'); else el.removeAttribute('data-nx-motion');
  }

  /** After the screens arrived: the panels already drawn get their styles too. */
  const refresh = (doc) => { try { sheetOf(doc.defaultView || root); } catch (_) { /* no constructable sheets */ } };

  root.NexusStyles = { CSS, install, refresh, themeElement, starColour };
})(globalThis);
