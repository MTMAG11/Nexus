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
.nx h1{font-size:1.5em;font-weight:650}.nx h2{font-size:1.15em;font-weight:650}.nx h3{font-size:1em;font-weight:650}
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
.nx .side a,.nx .side button.navbtn{display:flex;gap:8px;align-items:center;width:100%;padding:calc(7px*var(--s)) 10px;border-radius:var(--nx-radius);color:inherit;text-decoration:none;background:none;border:0;cursor:pointer;text-align:left}
.nx .side a:hover,.nx .side button.navbtn:hover{background:color-mix(in srgb,var(--nx-sidebar-text) 12%,transparent)}
.nx .side a[aria-current=page]{background:color-mix(in srgb,var(--nx-sidebar-text) 20%,transparent);font-weight:650}
.nx .side h3{font-size:.75em;text-transform:uppercase;letter-spacing:.06em;opacity:.7;margin:calc(14px*var(--s)) 10px 4px}
.nx .brand{display:flex;gap:8px;align-items:center;padding:4px 10px 10px;font-weight:700}
.nx .main{padding:calc(24px*var(--s)) calc(32px*var(--s));max-width:1100px;width:100%}
.nx .head{display:flex;justify-content:space-between;align-items:flex-start;gap:12px;margin-bottom:calc(18px*var(--s));flex-wrap:wrap}
.nx .card{background:var(--nx-surface);border:1px solid var(--nx-border);border-radius:var(--nx-radius);padding:calc(14px*var(--s))}
.nx .card.flat{background:var(--nx-surface2)}
.nx .card h2,.nx .card h3{margin-bottom:calc(8px*var(--s))}
.nx .btn{display:inline-flex;align-items:center;gap:6px;padding:calc(6px*var(--s)) calc(12px*var(--s));border:1px solid var(--nx-border);border-radius:var(--nx-radius);background:var(--nx-surface);cursor:pointer;text-decoration:none;color:var(--nx-text)}
.nx .btn:hover:not(:disabled){background:var(--nx-surface2)}
.nx .btn.primary{background:var(--nx-accent);border-color:var(--nx-accent);color:var(--nx-on-accent,#fff)}
.nx .btn.danger{border-color:var(--nx-danger);color:var(--nx-danger)}
.nx .btn.quiet{border-color:transparent;background:none}
.nx .btn:disabled{opacity:.5;cursor:default}
.nx input[type=text],.nx input[type=search],.nx input[type=number],.nx input[type=date],.nx select,.nx textarea{padding:calc(6px*var(--s)) 10px;border:1px solid var(--nx-border);border-radius:var(--nx-radius);background:var(--nx-surface);min-width:0}
.nx textarea{width:100%;min-height:90px;resize:vertical}
.nx input[type=color]{width:42px;height:30px;padding:0;border:1px solid var(--nx-border);border-radius:6px;background:none}
.nx label.field{display:grid;gap:3px}.nx label.field>span{font-size:.85em;color:var(--nx-text-muted)}
.nx .chips{display:flex;gap:6px;flex-wrap:wrap}
.nx .chip{padding:3px 10px;border:1px solid var(--nx-border);border-radius:999px;background:var(--nx-surface);cursor:pointer;font-size:.9em}
.nx .chip[aria-pressed=true]{background:var(--nx-accent);border-color:var(--nx-accent);color:var(--nx-on-accent,#fff)}
.nx .badge{display:inline-block;padding:1px 8px;border-radius:999px;font-size:.78em;border:1px solid var(--nx-border);background:var(--nx-surface2);white-space:nowrap}
.nx .badge.ok{border-color:var(--nx-positive);color:var(--nx-positive)}.nx .badge.warn{border-color:var(--nx-warning);color:var(--nx-warning)}.nx .badge.bad{border-color:var(--nx-danger);color:var(--nx-danger)}
.nx .dot{width:10px;height:10px;border-radius:50%;flex:none;border:1px solid color-mix(in srgb,#000 25%,transparent)}
.nx .list>li{display:flex;gap:10px;align-items:flex-start;padding:calc(9px*var(--s)) 0;border-top:1px solid var(--nx-border)}
.nx .list>li:first-child{border-top:0}
.nx .list .grow{flex:1;min-width:0}
.nx .list .title{font-weight:560;overflow-wrap:anywhere}
.nx .notice{padding:10px 12px;border-radius:var(--nx-radius);border:1px solid var(--nx-warning);background:color-mix(in srgb,var(--nx-warning) 10%,var(--nx-surface))}
.nx .notice.info{border-color:var(--nx-border);background:var(--nx-surface2)}
.nx .notice.bad{border-color:var(--nx-danger)}
.nx table{border-collapse:collapse;width:100%}.nx th,.nx td{text-align:left;padding:calc(6px*var(--s)) 8px;border-bottom:1px solid var(--nx-border);vertical-align:middle}
.nx th{font-size:.8em;color:var(--nx-text-muted);font-weight:600}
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
.nx .palette li{padding:8px;border-radius:var(--nx-radius);cursor:pointer;display:flex;gap:8px;align-items:baseline}
.nx .palette li[aria-selected=true]{background:var(--nx-surface2);outline:1px solid var(--nx-accent)}
.nx.overlay{position:fixed;inset:0;z-index:2147482000;overflow:auto}
.nx.popup{width:340px;padding:12px}
@media (max-width:760px){.nx .shell{grid-template-columns:1fr}.nx .side{position:static;height:auto}.nx .main{padding:16px}}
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
