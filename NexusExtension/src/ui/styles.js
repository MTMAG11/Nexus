// One stylesheet for every Nexus screen (the app page, the popup and the in-page panels). It only reads the
// --nx-* variables, so a theme changes all of them at once. Colours are never the only signal, focus is always
// visible, and motion is off when the system asks for less.
(function (root) {
  'use strict';
  const CSS = `
:host,.nx{all:initial}
.nx,.nx *{box-sizing:border-box}
.nx{display:block;font-family:var(--nx-font);font-size:calc(14px*var(--nx-font-scale,1));line-height:1.45;color:var(--nx-text);background:var(--nx-bg);--s:var(--nx-space,1)}
.nx h1,.nx h2,.nx h3,.nx p,.nx ul,.nx ol,.nx dl,.nx dd{margin:0;padding:0}
.nx ul,.nx ol{list-style:none}
.nx h1{font-size:1.7em;font-weight:700;letter-spacing:-.015em;line-height:1.25;padding-top:1px}.nx h2{font-size:1.05em;font-weight:650;line-height:1.3}.nx h3{font-size:1em;font-weight:600;line-height:1.35}
.nx a{color:var(--nx-accent);text-decoration:underline;text-underline-offset:2px}
.nx button,.nx input,.nx select,.nx textarea{font:inherit;color:inherit}
.nx :focus-visible{outline:2px solid var(--nx-accent);outline-offset:2px}
.nx .muted{color:var(--nx-text-muted)}.nx .small{font-size:.85em}
.nx .row{display:flex;gap:calc(8px*var(--s));align-items:center;flex-wrap:wrap}
.nx .row.between{justify-content:space-between}
.nx .stack>*+*{margin-top:calc(10px*var(--s))}
.nx .grid{display:grid;gap:calc(14px*var(--s));grid-template-columns:repeat(auto-fill,minmax(250px,1fr))}
.nx .shell{display:grid;grid-template-columns:220px 1fr;min-height:100vh}
.nx .side{background:var(--nx-sidebar);color:var(--nx-sidebar-text);padding:calc(16px*var(--s)) calc(12px*var(--s));position:sticky;top:0;height:100vh;overflow:auto}
.nx .side a,.nx .side button.navbtn{display:flex;gap:8px;align-items:center;width:100%;padding:calc(8px*var(--s)) 12px;border-radius:calc(var(--r) + 4px);color:inherit;text-decoration:none;background:none;border:0;cursor:pointer;text-align:left}
.nx .side a:hover,.nx .side button.navbtn:hover{background:color-mix(in srgb,var(--nx-sidebar-text) 12%,transparent)}
.nx .side a[aria-current=page]{background:color-mix(in srgb,var(--nx-sidebar-text) 20%,transparent);font-weight:650}
.nx .side h3{font-size:.75em;text-transform:uppercase;letter-spacing:.06em;opacity:.7;margin:calc(14px*var(--s)) 10px 4px}
.nx .brand{display:flex;gap:8px;align-items:center;padding:4px 10px 10px;font-weight:700}
.nx .main{padding:calc(24px*var(--s)) calc(32px*var(--s));max-width:1100px;width:100%}
.nx .head{display:flex;justify-content:space-between;align-items:flex-start;gap:12px;margin-bottom:calc(18px*var(--s));flex-wrap:wrap}
.nx{--r:var(--nx-radius);--rl:calc(var(--nx-radius) + 2px);--shadow:none}
.nx .card{background:var(--nx-surface);border:1px solid color-mix(in srgb,var(--nx-border) 70%,transparent);border-radius:var(--rl);padding:calc(16px*var(--s));box-shadow:var(--shadow)}
.nx .card.flat{background:var(--nx-surface2)}
.nx .card h2,.nx .card h3{margin-bottom:calc(8px*var(--s))}
.nx .btn{display:inline-flex;align-items:center;gap:6px;padding:calc(6px*var(--s)) calc(12px*var(--s));border:1px solid var(--nx-border);border-radius:var(--r);background:var(--nx-surface);cursor:pointer;text-decoration:none;color:var(--nx-text)}
.nx .btn:hover:not(:disabled){background:var(--nx-surface2)}
.nx .btn.primary{background:var(--nx-accent);border-color:var(--nx-accent);color:var(--nx-on-accent,#fff)}
.nx .btn.danger{border-color:var(--nx-danger);color:var(--nx-danger)}
.nx .btn.quiet{border-color:transparent;background:none}
.nx .btn:disabled{opacity:.5;cursor:default}
.nx input[type=text],.nx input[type=search],.nx input[type=number],.nx input[type=date],.nx select,.nx textarea{padding:calc(6px*var(--s)) 10px;border:1px solid var(--nx-border);border-radius:calc(var(--r) + 2px);background:var(--nx-surface);min-width:0}
.nx textarea{width:100%;min-height:90px;resize:vertical}
.nx input[type=color]{width:42px;height:30px;padding:0;border:1px solid var(--nx-border);border-radius:6px;background:none}
.nx label.field{display:grid;gap:3px}.nx label.field>span{font-size:.85em;color:var(--nx-text-muted)}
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
.nx .sim{background:color-mix(in srgb,var(--nx-warning) 12%,var(--nx-surface))}
.nx mark{background:color-mix(in srgb,var(--nx-warning) 40%,transparent);color:inherit;border-radius:3px}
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
.nx .seg .chip{flex:1;border:0;background:none;text-align:center;border-radius:var(--r);padding:6px 8px}
.nx .seg .chip[aria-pressed=true]{background:var(--nx-accent);color:var(--nx-on-accent,#fff);box-shadow:0 1px 3px rgba(0,0,0,.25)}
.nx .tilegrid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:10px;margin-top:6px}
.nx .lookpanel h2{margin:0}
.nx .lookpanel .tilegrid{grid-template-columns:repeat(3,minmax(0,1fr));gap:8px}
.nx .lookpanel .tile .tcard,.nx .lookpanel .tile .tmuted{display:none}
.nx .lookpanel .tile .tname{font-size:.82em;padding:6px 8px}
.nx .list a{text-decoration:none}.nx .list a:hover{text-decoration:underline}
.nx .lookpop{position:fixed;z-index:2147483300;width:min(340px,calc(100vw - 24px));max-height:calc(100vh - 24px);overflow:auto;background:var(--nx-surface);color:var(--nx-text);border:1px solid var(--nx-border);border-radius:calc(var(--rl) + 4px);padding:16px;box-shadow:0 18px 50px rgba(0,0,0,.32)}
.nx .themedots{display:flex;gap:8px;flex-wrap:wrap}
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
.nx .rail .ritem{display:flex;flex-direction:column;align-items:center;gap:3px;padding:8px 2px;border-radius:calc(var(--r) + 4px);color:inherit;text-decoration:none;background:none;border:0;cursor:pointer;font-size:11px;line-height:1.15;opacity:.82;text-align:center;width:100%}
.nx .rail .ritem:hover{opacity:1;background:color-mix(in srgb,var(--nx-sidebar-text) 12%,transparent)}
.nx .rail .ritem[aria-current=page],.nx .rail .ritem[aria-pressed=true]{opacity:1;background:color-mix(in srgb,var(--nx-sidebar-text) 20%,transparent);font-weight:650}
.nx .rail .grow{flex:1;min-height:8px}
@media (max-width:760px){.nx .rail .ritem span{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0)}.nx .rail .logo{width:34px;height:34px}}

.nx.flow{background:transparent}
.nx .page{max-width:1280px;margin:0 auto;padding:calc(22px*var(--s)) calc(28px*var(--s)) calc(48px*var(--s))}
.nx .dash{display:grid;grid-template-columns:minmax(0,1fr) 320px;gap:calc(24px*var(--s));align-items:start}
@media (max-width:1060px){.nx .dash{grid-template-columns:minmax(0,1fr)}}
.nx .cgrid{display:grid;gap:calc(18px*var(--s));grid-template-columns:repeat(auto-fill,minmax(250px,1fr))}
.nx .ccard{background:var(--nx-surface);border:1px solid var(--nx-border);border-radius:var(--rl);transition:border-color .12s;overflow:hidden;display:flex;flex-direction:column;position:relative}
.nx .ccard:hover{border-color:color-mix(in srgb,var(--nx-text) 35%,var(--nx-border))}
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
.nx .coveredit{display:grid;grid-template-columns:minmax(0,1.2fr) minmax(0,1fr);gap:20px}
@media (max-width:720px){.nx .coveredit{grid-template-columns:1fr}}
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
.nx .cactions a{flex:1;display:flex;gap:6px;justify-content:center;align-items:center;padding:calc(9px*var(--s)) 4px;color:var(--nx-text-muted);text-decoration:none;font-size:.88em}
.nx .cactions a+a{border-left:1px solid var(--nx-border)}
.nx .cactions a:hover{background:var(--nx-hover);color:var(--nx-text)}
.nx .swatches{display:flex;gap:6px;flex-wrap:wrap}
.nx .swatch-btn{width:22px;height:22px;border-radius:50%;border:2px solid transparent;cursor:pointer;padding:0}
.nx .swatch-btn[aria-pressed=true]{border-color:var(--nx-text)}
.nx .todo{position:sticky;top:12px}
.nx .dashside{position:sticky;top:12px}
.nx .dashside .todo{position:static}
.nx .gpapanel h2{display:flex;justify-content:space-between;align-items:center;margin:0}
.nx .gpapanel .row{gap:calc(24px*var(--s))}
.nx .gpapanel p{margin:calc(6px*var(--s)) 0 0}
.nx .todo h2{display:flex;justify-content:space-between;align-items:center}
.nx .todo .grp{font-size:.78em;text-transform:uppercase;letter-spacing:.05em;color:var(--nx-text-muted);margin:calc(10px*var(--s)) 0 2px}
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
.nx .tile{display:block;text-align:left;border:2px solid var(--nx-border);border-radius:calc(var(--rl));overflow:hidden;cursor:pointer;background:var(--nx-bg);padding:0;color:var(--nx-text);width:100%}
.nx .tile[aria-pressed=true]{border-color:var(--nx-accent)}
.nx .tile .tbar{height:14px;background:var(--nx-sidebar)}
.nx .tile .tbody{padding:10px;display:grid;gap:6px;background:var(--nx-bg)}
.nx .tile .tcard{background:var(--nx-surface);border:1px solid var(--nx-border);border-radius:6px;padding:7px 9px;font-size:.85em}
.nx .tile .tbtn{display:inline-block;background:var(--nx-accent);color:var(--nx-on-accent,#fff);border-radius:5px;padding:2px 9px;font-size:.78em;justify-self:start}
.nx .tile .tname{padding:7px 10px;font-weight:600;background:var(--nx-surface);border-top:1px solid var(--nx-border)}
.nx .tile .tmuted{color:var(--nx-text-muted);font-size:.78em}
.nx .errorbox{border:1px solid var(--nx-danger);border-radius:var(--nx-radius);padding:12px;background:color-mix(in srgb,var(--nx-danger) 8%,var(--nx-surface))}
.nx .skel{background:var(--nx-surface2);border-radius:8px;min-height:120px}

.nx .rail.compact{padding:10px 6px}
.nx .rail.compact .ritem span,.nx .shell.nav-compact .side .ritem span,.nx .shell.nav-compact .side a span,.nx .shell.nav-compact .side .navbtn span{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0)}
.nx .shell.nav-compact{grid-template-columns:56px minmax(0,1fr)}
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
.nx .nowline{display:flex;gap:12px;flex-wrap:wrap;align-items:baseline;border-left:3px solid var(--nx-accent);padding:2px 0 2px 10px;margin-bottom:calc(14px*var(--s))}
@media (max-width:760px){.nx .shell,.nx .shell.nav-compact{grid-template-columns:1fr}.nx .side{position:static;height:auto}.nx .main{padding:16px}}
@media (prefers-reduced-motion:no-preference){.nx .btn,.nx .chip{transition:background .12s}}
@media (forced-colors:active){.nx .card,.nx .btn,.nx .chip{border-color:CanvasText}.nx .chip[aria-pressed=true]{outline:2px solid Highlight}}
`;

  /** Adds the stylesheet to a document or shadow root once. */
  function install(target) {
    const doc = target.ownerDocument || target;
    if (target.__nxStyled) return;
    target.__nxStyled = true;
    try {
      if (target.adoptedStyleSheets !== undefined && typeof CSSStyleSheet !== 'undefined') {
        const sheet = new CSSStyleSheet(); sheet.replaceSync(CSS);
        target.adoptedStyleSheets = [...target.adoptedStyleSheets, sheet];
        return;
      }
    } catch (_) { /* fall back to a style element */ }
    const style = doc.createElement('style'); style.textContent = CSS;
    (target.head || target).appendChild(style);
  }

  /** Applies a resolved theme's variables to an element (not the page) so Schoology is left alone. */
  function themeElement(el, theme) {
    const vars = root.NexusThemes.variables(theme);
    for (const [k, v] of Object.entries(vars)) el.style.setProperty(k, v);
    el.style.setProperty('--nx-on-accent', root.NexusThemes.contrast('#ffffff', theme.colors.accent) >= 4.5 ? '#ffffff' : '#000000');
    el.style.colorScheme = theme.base;
  }

  root.NexusStyles = { CSS, install, themeElement };
})(globalThis);
