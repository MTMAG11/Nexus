// What makes the presets look different beyond colour: shapes, surfaces, type treatments and how a course without a
// picture is drawn. One stylesheet, chosen by the data-nx-skin name on the themed element; a theme file picks a name and
// cannot add rules. Only theme variables and course colours are used, so what you change still applies.
(function (root) {
  'use strict';
  const S = (name, rules) => rules.replace(/&/g, `.nx[data-nx-skin=${name}]`);
  // Course cards, the course header and the miniature previews all share these treatments of the course colour.
  const cover = (name, style, extra = '') => `.nx[data-nx-skin=${name}] .cover:not(.img):not(.art),.nx[data-nx-skin=${name}] .cheader .banner:not(.img),.nx [data-nx-skin=${name}] .m-cover{${style}}${extra.replace(/&/g, `.nx[data-nx-skin=${name}]`)}`;
  const ON_SURFACE = 'color:var(--nx-text)!important';

  const CSS = [
    // ---- Minimal: type and space; rules instead of boxes
    S('minimal', `& .card{border:0;border-top:1px solid var(--nx-border);border-radius:0;padding-left:0;padding-right:0;background:transparent}
& .side{border-right:1px solid var(--nx-border)}& .side a[aria-current=page]{background:none;box-shadow:inset 2px 0 0 var(--nx-accent)}
& .main h1{font-size:1.5em}& .ccard{border-width:1px}& .btn{box-shadow:none}& .list.card{padding-top:0}`),
    cover('minimal', 'background-color:var(--nx-surface2)!important;box-shadow:inset 0 -4px 0 var(--nx-course,var(--nx-accent));' + ON_SURFACE),

    // ---- Neon: the page is the night, the pictures are the only lamps; no boxes round anything
    S('neon', `& .rail,& .side{background:linear-gradient(180deg,var(--nx-sidebar),var(--nx-bg) 85%) var(--nx-bg)!important;border-right:0}
& .ccard{background:transparent;border:0;box-shadow:none;border-radius:var(--rl)}& .ccard .cover{border-radius:var(--rl)}& .ccard:hover{transform:none}& .ccard:hover .cover{box-shadow:0 0 0 1px color-mix(in srgb,var(--nx-accent) 70%,transparent),0 0 34px -6px var(--nx-accent)}
& .ccard .cbody{padding-left:2px;padding-right:2px}& .ccard h3 a,& .ccard h3{color:color-mix(in srgb,var(--nx-course,var(--nx-accent)) 45%,#f3dcff)}
& .panel,& .card{background:transparent;border-color:var(--nx-border);box-shadow:none}& .main h1,& .page h1{text-shadow:0 0 22px color-mix(in srgb,var(--nx-accent) 55%,transparent)}`),

    // ---- Retro: a desk with windows on it
    S('retro', `& .main,& .page{background:var(--nx-surface);border:2px solid var(--nx-border);box-shadow:4px 4px 0 rgba(0,0,0,.3);margin:14px;width:auto;align-self:start}
& .shell{background-image:radial-gradient(rgba(0,0,0,.16) 1px,transparent 1px);background-size:4px 4px}
& .side{border-right:2px solid var(--nx-border)}& .side a,& .side .navbtn{border-radius:0}
& .side a[aria-current=page]{background:var(--nx-text);color:var(--nx-surface)}
& .card,& .ccard,& .modal{box-shadow:inset 1px 1px 0 rgba(255,255,255,.85),3px 3px 0 rgba(0,0,0,.28)}
& .card>h2:first-child{margin:calc(-16px*var(--s)) calc(-16px*var(--s)) 10px;padding:3px 10px;border-bottom:2px solid var(--nx-border);background:repeating-linear-gradient(0deg,var(--nx-surface2) 0 2px,var(--nx-surface) 2px 4px);font-size:.95em}
& .btn,& .chip{box-shadow:inset 1px 1px 0 #fff,inset -1px -1px 0 rgba(0,0,0,.4);background:var(--nx-surface2);border-color:var(--nx-border)}
& .btn:active:not(:disabled){box-shadow:inset -1px -1px 0 #fff,inset 1px 1px 0 rgba(0,0,0,.4)}
& .btn.quiet{box-shadow:none;background:none;text-decoration:underline}& .btn.primary,& .chip[aria-pressed=true]{background:var(--nx-accent)}
& input,& select,& textarea{box-shadow:inset 2px 2px 0 rgba(0,0,0,.2);background:#fffdf6}
&[data-nx-base=dark] :is(input,select,textarea){background-color:var(--nx-bg)}&[data-nx-base=dark] :is(.btn,.chip):not(:active){box-shadow:inset 1px 1px 0 rgba(255,255,255,.28),inset -1px -1px 0 rgba(0,0,0,.5)}&[data-nx-base=dark] :is(.card,.ccard,.modal){box-shadow:3px 3px 0 rgba(0,0,0,.4)}
& .tabs{border-bottom:2px solid var(--nx-border);gap:2px}& .tabs button{border:2px solid var(--nx-border);border-bottom:0;background:var(--nx-surface2);margin-bottom:0}
& .tabs button[aria-selected=true]{background:var(--nx-surface);box-shadow:0 2px 0 var(--nx-surface)}
& .cactions{border-top:2px solid var(--nx-border)}`),
    // the home screen is a desktop: a menu bar instead of a sidebar, and each part is a window
    S('retro', `& .shell{grid-template-columns:minmax(0,1fr);align-content:start;background-color:var(--nx-bg)}
& .shell .side{position:sticky;top:0;z-index:20;height:auto;flex-direction:row;flex-wrap:wrap;align-items:center;gap:2px;padding:3px 10px;border-right:0;border-bottom:2px solid var(--nx-border);background:var(--nx-surface)}
& .shell .side a,& .shell .side .navbtn{width:auto;padding:3px 9px;gap:6px}& .shell .side .brand{padding:0 14px 0 4px}& .shell .side .foot{margin:0 0 0 auto;padding:0}& .shell .side h3{display:none}
& .shell .main{margin:18px auto;width:calc(100% - 36px)}
& .main:has(>.today),& .main:has(>.coursesfirst){background:none;border:0;box-shadow:none;padding:0}
& .today>.topline{margin:0 0 8px}& .today>.topline .status,& .today>.topline .btn{background:var(--nx-surface);border:2px solid var(--nx-border);padding:2px 8px}& .today>.topline .status .btn{border:0;box-shadow:none}
& .panel,& .coursestrip{background:var(--nx-surface);border:2px solid var(--nx-border);box-shadow:4px 4px 0 rgba(0,0,0,.3)}
& .zz{margin-bottom:18px}

& .coursestrip{padding:8px 12px}
& .sechead{margin:0 -12px 4px;padding:3px 10px;border-bottom:2px solid var(--nx-border);background:repeating-linear-gradient(0deg,var(--nx-surface2) 0 2px,var(--nx-surface) 2px 4px)}
& .sechead h2{background:var(--nx-surface);padding:0 8px;font-size:.95em}& .sechead .btn{background:var(--nx-surface);text-decoration:underline}
& .dayline .blk,& .weekline .wk{border-radius:0;box-shadow:inset 0 0 0 2px var(--nx-border),inset 0 9px 0 var(--c);padding-top:13px}
& .dayline .blk.plain{border:2px solid var(--nx-border);box-shadow:none}& .dayline .nowmark span{border-radius:0}
& .tick{border-radius:0;border:2px solid var(--nx-border);background:#fffdf6}&[data-nx-base=dark] .tick:not(:checked){background:var(--nx-bg)}
& .settings .card,& .overview .card{background:var(--nx-surface);border:2px solid var(--nx-border);padding:16px}& .now .lead{border-left-width:10px}`),
    cover('retro', 'background-image:repeating-linear-gradient(0deg,rgba(255,255,255,.22) 0 2px,transparent 2px 6px)!important;border-bottom:2px solid var(--nx-border)'),

    // ---- Terminal: a character-cell screen. One typeface everywhere (controls and navigation included), square corners, a
    // single line weight, panes titled in their top rule, [bracketed] controls, inverse video for selection and focus, a
    // block cursor. Only theme variables and course colours are used, so what you change still applies.
    S('terminal', `&,& *{font-family:ui-monospace,"SF Mono",Menlo,Consolas,"Liberation Mono",monospace!important;font-variant-ligatures:none;border-radius:0!important;text-shadow:none!important}
& input,& select,& textarea,& button{font:inherit;letter-spacing:inherit}
& ::selection{background:var(--nx-accent);color:var(--nx-on-accent)}
& :focus-visible{outline:1px solid var(--nx-accent)!important;outline-offset:1px;background:color-mix(in srgb,var(--nx-accent) 22%,transparent)}
& h1::before{content:"$ ";color:var(--nx-accent)}& h1::after{content:"\\2588";color:var(--nx-accent);margin-left:.4ch}
& h2::before{content:"## ";color:var(--nx-text-muted);font-weight:400}& h3::before{content:"> ";color:var(--nx-text-muted);font-weight:400}
& .side{border-right:1px solid var(--nx-border);gap:0}& .side a,& .side .navbtn{text-align:left;padding:2px 6px;font-size:.82em;letter-spacing:0}
& .side a:hover,& .side .navbtn:hover{background:color-mix(in srgb,var(--nx-accent) 18%,transparent)}
& .side a[aria-current=page]{background:var(--nx-accent);color:var(--nx-on-accent)}& .side a[aria-current=page]::before{content:"> "}
& .rail .ritem{border-radius:0}& .rail .ritem[aria-current=page]{background:var(--nx-accent);color:var(--nx-on-accent)}
& .card,& .ccard,& .modal,& .panel{border:1px solid var(--nx-border);box-shadow:none;background:color-mix(in srgb,var(--nx-bg) 86%,transparent)}
& .card>h2:first-child{margin:calc(-16px*var(--s)) calc(-16px*var(--s)) 10px;padding:2px 1ch;border-bottom:1px solid var(--nx-border);background:var(--nx-surface2);font-size:.9em;font-weight:600;letter-spacing:.04em}
& .card>h2:first-child::before{content:"\\250C\\2500 ";color:var(--nx-accent)}
& .btn,& .chip{background:transparent;border:0;padding:0 1ch;color:var(--nx-text);box-shadow:none;min-height:0}
& .btn::before,& .chip::before{content:"[";color:var(--nx-text-muted)}& .btn::after,& .chip::after{content:"]";color:var(--nx-text-muted)}
& .btn:hover:not(:disabled),& .chip:hover{background:var(--nx-accent);color:var(--nx-on-accent)}& .btn:hover:not(:disabled)::before,& .btn:hover:not(:disabled)::after,& .chip:hover::before,& .chip:hover::after{color:inherit}
& .btn.quiet{color:var(--nx-accent)}& .btn.primary,& .chip[aria-pressed=true]{background:var(--nx-accent);color:var(--nx-on-accent)}
& .btn.primary::before,& .btn.primary::after,& .chip[aria-pressed=true]::before,& .chip[aria-pressed=true]::after{color:inherit}
& .btn:disabled{opacity:.45}
& input[type=text],& input[type=search],& input[type=number],& input[type=date],& input[type=time],& input[type=url],& input:not([type]),& select,& textarea{background:transparent;border:0;border-bottom:1px solid var(--nx-border);padding:2px 0;color:var(--nx-text);caret-color:var(--nx-accent)}
& input:focus,& select:focus,& textarea:focus{border-bottom-color:var(--nx-accent)}
& input[type=checkbox],& input[type=radio]{appearance:none;-webkit-appearance:none;width:3ch;height:1.3em;border:0;background:none;margin:0;display:inline-grid;place-items:center;vertical-align:middle;cursor:pointer;accent-color:var(--nx-accent)}
& input[type=checkbox]::before{content:"[ ]";color:var(--nx-text-muted)}& input[type=checkbox]:checked::before{content:"[x]";color:var(--nx-accent)}
& input[type=radio]::before{content:"( )";color:var(--nx-text-muted)}& input[type=radio]:checked::before{content:"(*)";color:var(--nx-accent)}
& .tick{appearance:none;width:3ch;height:1.3em;border:0;background:none;display:inline-grid;place-items:center;color:var(--nx-text-muted)}
& .tick::before{content:"[ ]"}& .tick:checked::before,& .tick[aria-checked=true]::before{content:"[x]";color:var(--nx-accent)}& .tick>*{display:none}
& .badge{border:0;padding:0}& .badge::before{content:"["}& .badge::after{content:"]"}
& .list>li{border-top:1px dashed var(--nx-border)}& .list>li:first-child{border-top:0}
& .tabs{border-bottom:1px solid var(--nx-border);gap:0}& .tabs button{border:0;background:none;padding:2px 1.5ch;color:var(--nx-text-muted)}
& .tabs button[aria-selected=true]{background:var(--nx-accent);color:var(--nx-on-accent);border:0}
& table{border-collapse:collapse}& th{text-transform:uppercase;letter-spacing:.08em;font-size:.8em;color:var(--nx-text-muted);border-bottom:1px solid var(--nx-border);font-weight:400}& td{border-bottom:1px dashed var(--nx-border)}
& .big,& .figure{font-weight:500}& .num,& td.num,& time,& .when{font-variant-numeric:tabular-nums}
& a{text-decoration:underline;text-underline-offset:2px}
& *{scrollbar-width:thin;scrollbar-color:var(--nx-border) transparent}
@media (prefers-reduced-motion:no-preference){& h1::after{animation:nxblink 1.1s steps(1) infinite}@keyframes nxblink{50%{opacity:0}}}`),
    S('terminal', `& .main h1,& .now h1,& h1{font-size:1.7em;font-weight:600}& .now .lead{border-left:0;padding-left:0}& .now .left b{font-weight:400}
& .now{border-bottom:1px solid var(--nx-border);padding-bottom:12px}
& .dayline .blk,& .weekline .wk{box-shadow:inset 0 0 0 1px color-mix(in srgb,var(--c) 70%,transparent);background:repeating-linear-gradient(135deg,color-mix(in srgb,var(--c) 14%,transparent) 0 4px,transparent 4px 8px)}
& .dayline .blk.cur{box-shadow:inset 0 0 0 2px var(--c);background:color-mix(in srgb,var(--c) 30%,transparent)}
& .sechead h2{text-transform:uppercase;letter-spacing:.14em;font-size:.82em}& .sechead,& .ledger .grp,& .graderail li{border-bottom:1px dashed var(--nx-border)}& .coursestrip{border-top:1px dashed var(--nx-border)}
& .dot,& .wrow .meta .dot{border-radius:0;width:1ch;height:1em}
& .cal .ev,& .cal .due{border-left-width:1ch}`),
    cover('terminal', 'background-color:var(--nx-surface2)!important;box-shadow:inset 1ch 0 0 var(--nx-course,var(--nx-accent));border-bottom:1px solid var(--nx-border);' + ON_SURFACE),

    // ---- Paper: editorial hierarchy on warm stock
    S('paper', `& .main h1{font-size:2em}& .head{border-bottom:3px double var(--nx-border);padding-bottom:10px}
& .card{box-shadow:0 1px 0 var(--nx-border),0 6px 16px -10px rgba(60,40,10,.35);border-color:transparent}
& .side{border-right:1px solid var(--nx-border)}& .side a,& .side .navbtn{border-radius:2px}
& .side a[aria-current=page]{background:var(--nx-surface);box-shadow:inset 3px 0 0 var(--nx-accent)}
& .side h3,& th,& .todo .grp>h3{font-variant:small-caps;text-transform:none;letter-spacing:.04em;font-size:.95em}
& .btn{background:transparent}& .btn.primary{background:var(--nx-accent)}
& .tabs button[aria-selected=true]{font-style:italic}`),
    S('paper', `& .now h1,& h1{font-weight:600;letter-spacing:-.005em}& .now h1{font-size:3em}& .now .left b{font-weight:400}
& .now{border-bottom:3px double var(--nx-text-muted);padding-bottom:16px}& .kicker{font-style:italic}
& .now .lead{border-left:0;padding-left:0}
& .dayline .blk,& .weekline .wk{border-radius:0;background:color-mix(in srgb,var(--c) 7%,var(--nx-surface));box-shadow:inset 3px 0 0 var(--c)}
& .dayline .blk.cur{box-shadow:inset 3px 0 0 var(--c),0 0 0 1px var(--c)}
& .sechead{border-bottom:3px double var(--nx-border)}& .sechead h2{font-variant:small-caps;letter-spacing:.08em;font-size:1.15em}
& .ledger .grp,& .graderail li{border-bottom-style:dotted}& .ledger .grp>h3{font-style:italic}`),
    cover('paper', 'background-image:linear-gradient(rgba(251,246,234,.28),rgba(251,246,234,.28)),repeating-linear-gradient(0deg,transparent 0 17px,rgba(43,36,24,.22) 17px 18px)!important'),

    // ---- Midnight: true black, type first, hairlines
    S('midnight', `& .card{border-width:0;border-top:1px solid var(--nx-border);border-radius:0}
& .side{border-right:1px solid var(--nx-border)}& .side a[aria-current=page]{background:var(--nx-surface2);color:var(--nx-accent)}
& .ccard{border-color:var(--nx-border)}& .big{font-weight:300;font-size:2.4em}& .main h1{font-weight:300;font-size:2.1em}
& .btn:not(.primary):not(.quiet){background:var(--nx-surface2);border-color:transparent}`),
    S('midnight', `& .main h1,& .now h1,& h1{font-weight:250;letter-spacing:-.02em}& .now h1{font-size:3.1em}& .now .left b{font-weight:200}
& .now .lead{border-left-width:2px}
& .dayline .blk,& .weekline .wk{background:none;box-shadow:inset 0 0 0 1px var(--nx-border),inset 0 2px 0 var(--c);border-radius:6px}
& .dayline .blk.cur{box-shadow:inset 0 0 0 1px var(--c)}& .dayline .blk.plain{border-color:var(--nx-border)}
& .graderail .v{font-weight:400}& .sechead h2{font-weight:500;color:var(--nx-text-muted)}`),
    cover('midnight', 'background-color:var(--nx-bg)!important;background-image:linear-gradient(180deg,transparent 30%,color-mix(in srgb,var(--nx-course,var(--nx-accent)) 60%,var(--nx-bg)))!important;box-shadow:inset 0 -2px 0 var(--nx-course,var(--nx-accent))'),

    // ---- Pastel: soft shapes, no outlines
    S('pastel', `& .side a,& .side .navbtn,& .btn,& .chip{border-radius:999px}& .card{border:0;background:var(--nx-card)}
& .ccard{border:0;box-shadow:0 8px 20px -14px rgba(60,40,100,.45)}& .btn:not(.primary):not(.quiet){background:var(--nx-surface2);border-color:transparent}
& .tabs{border:0;gap:6px}& .tabs button{border-radius:999px;border:0}& .tabs button[aria-selected=true]{background:var(--nx-surface2)}
& .cactions{border:0;padding:0 6px 6px}& .cactions a{border-radius:999px}& .cactions a+a{border:0}`),
    cover('pastel', 'background-color:color-mix(in srgb,var(--nx-course,var(--nx-accent)) 34%,#fff)!important;background-image:radial-gradient(120% 90% at 100% 0,rgba(255,255,255,.55) 0 38%,transparent 39%)!important;color:#241c36!important'),

    // ---- Y2K: chrome, gloss and pinstripes
    S('y2k', `& .shell{background-image:repeating-linear-gradient(135deg,rgba(255,255,255,.45) 0 1px,transparent 1px 7px)}
& .side{background-image:linear-gradient(90deg,rgba(255,255,255,.18),transparent 40%,rgba(0,0,0,.22));border-right:2px solid #c9d1ff}
& .side a,& .side .navbtn{border-radius:999px}& .side a[aria-current=page]{background:linear-gradient(180deg,#fff,#c6cdf5);color:#14184a}
& h1{text-shadow:1px 1px 0 #fff,2px 2px 0 rgba(43,63,214,.25)}
& .card{background-image:linear-gradient(180deg,rgba(255,255,255,.9),rgba(255,255,255,0) 46px);border-color:var(--nx-border);box-shadow:inset 0 0 0 1px #fff,0 6px 14px -8px rgba(20,24,74,.5)}
& .btn,& .chip{border-radius:999px;background:linear-gradient(180deg,#fff 0,#e6eafb 48%,#cbd3f0 52%,#dfe4f8 100%);border-color:#7d88bd;color:#12163a}
& .btn.quiet{background:none;border-color:transparent}
& .btn.primary,& .chip[aria-pressed=true]{background:linear-gradient(180deg,color-mix(in srgb,var(--nx-accent) 55%,#fff),var(--nx-accent) 52%,color-mix(in srgb,var(--nx-accent) 80%,#000));color:#fff;border-color:var(--nx-accent)}
& .tabs button[aria-selected=true]{border-radius:10px 10px 0 0;background:linear-gradient(180deg,#fff,var(--nx-surface2))}`),
    cover('y2k', 'background-image:linear-gradient(180deg,rgba(255,255,255,.55),rgba(255,255,255,.12) 48%,rgba(0,0,0,.08) 52%,rgba(255,255,255,.2)),repeating-linear-gradient(90deg,rgba(255,255,255,.14) 0 1px,transparent 1px 5px)!important;text-shadow:0 1px 2px rgba(0,0,0,.45)'),

    // ---- Glass: translucent panels over a soft field
    S('glass', `& .card,& .ccard{border-color:color-mix(in srgb,var(--nx-text) 17%,transparent)}& .ccard{background:var(--nx-card)}
& .side{background:color-mix(in srgb,var(--nx-sidebar) 68%,transparent);border-right:1px solid rgba(255,255,255,.12)}
& .btn:not(.primary){background:color-mix(in srgb,var(--nx-text) 7%,transparent);border-color:color-mix(in srgb,var(--nx-text) 18%,transparent)}& .btn.quiet{background:none;border-color:transparent}
& input,& select,& textarea{background-color:color-mix(in srgb,var(--nx-bg) 55%,transparent);border-color:color-mix(in srgb,var(--nx-text) 24%,transparent)}& .tick:not(:checked){background:transparent;border-color:color-mix(in srgb,var(--nx-text) 55%,transparent)}& select option{background:var(--nx-surface)}
& .modal,& .lookpop,& .palette .box{background:var(--nx-surface)}
@supports not (backdrop-filter:blur(1px)){& .card,& .ccard,& .side{background:var(--nx-surface)}}
@media (prefers-reduced-transparency:reduce){& .card,& .ccard,& .side{background:var(--nx-surface);backdrop-filter:none}}`),
    cover('glass', 'background-color:color-mix(in srgb,var(--nx-course,var(--nx-accent)) 62%,transparent)!important;background-image:linear-gradient(115deg,rgba(255,255,255,.28),rgba(255,255,255,0) 55%)!important'),

    // ---- Blueprint: a drafting sheet
    S('blueprint', `& h1,& h2{text-transform:uppercase;letter-spacing:.09em}& .main h1{font-size:1.45em}& h2{font-size:.92em}
& .card{background:color-mix(in srgb,var(--nx-surface) 88%,transparent);border-color:var(--nx-border)}
& .card>h2:first-child{border-bottom:1px solid var(--nx-border);padding-bottom:6px}
& .side{border-right:1px solid var(--nx-border)}& .side a,& .side .navbtn{border-radius:0}
& .side a[aria-current=page]{background:none;outline:1px solid var(--nx-accent);outline-offset:-3px;color:var(--nx-accent)}
& .btn,& .chip{background:transparent;border-color:var(--nx-border)}& .btn.primary,& .chip[aria-pressed=true]{background:var(--nx-accent)}& .btn.quiet{border-color:transparent}
& .list>li{border-top-style:dotted}& .ccard{border-color:var(--nx-border)}`),
    cover('blueprint', 'background-image:linear-gradient(rgba(255,255,255,.22) 1px,transparent 1px),linear-gradient(90deg,rgba(255,255,255,.22) 1px,transparent 1px)!important;background-size:16px 16px!important;border-bottom:1px solid var(--nx-border)'),

    // ---- Brutalist: heavy rules and hard shadows
    S('brutalist', `& .main h1{font-size:2.6em;text-transform:uppercase;line-height:1}& h2{text-transform:uppercase}
& .card,& .ccard,& .modal{border-color:var(--nx-border);box-shadow:6px 6px 0 var(--nx-border)}
& .side a,& .side .navbtn{border-radius:0;font-weight:700}& .side a[aria-current=page]{background:var(--nx-surface2);color:var(--nx-text)}
& .btn{box-shadow:3px 3px 0 var(--nx-border);font-weight:700}& .btn:active:not(:disabled){transform:translate(3px,3px);box-shadow:none}
& .btn.quiet{box-shadow:none;border-color:transparent;text-decoration:underline}
& .tabs{border-bottom:3px solid var(--nx-border)}& .tabs button[aria-selected=true]{background:color-mix(in srgb,var(--nx-border) 70%,var(--nx-text));color:var(--nx-surface)}
& .list>li{border-top:2px solid var(--nx-border)}& .list>li:first-child{border-top:0}& .cactions{border-top:3px solid var(--nx-border)}& .big{font-size:2.8em;font-weight:800}`),
    cover('brutalist', 'border-bottom:3px solid var(--nx-border);text-transform:uppercase;font-weight:800'),
  ].join('\n');

  root.NexusSkins = { CSS };
})(globalThis);
