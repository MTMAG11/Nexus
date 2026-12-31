// Fits Nexus to a phone in the Safari build: a bottom bar in place of the side rail, or none at all inside the app, which has its own.
// It only styles what the extension already draws and never reads or changes anything of the student's.
(() => {
  'use strict';
  if (window.top !== window) return;
  const html = document.documentElement, inApp = html.hasAttribute('data-nexus-app');
  // Schoology's pages say nothing about phones, so iOS lays them out 980 points wide and shrinks everything, Nexus too. Seen on a real one.
  const wide = () => {
    if (!document.head) return;
    let v = document.querySelector('meta[name=viewport]');
    if (v && /device-width/.test(v.content)) return;
    if (!v) { v = document.createElement('meta'); v.name = 'viewport'; document.head.prepend(v); }
    v.content = 'width=device-width, initial-scale=1, viewport-fit=cover';
  };
  const page = document.createElement('style');
  page.textContent = `
@media (max-width:760px){
html[data-nexus-mode][data-nexus-rail] body{margin-left:0!important}
html[data-nexus-rail]:not([data-nexus-app]) body{padding-bottom:calc(60px + env(safe-area-inset-bottom))!important}
html:not([data-nexus-app]) #nexus-ext-rail{top:auto!important;left:0!important;right:0!important;bottom:0!important;width:100%!important}
html body{-webkit-text-size-adjust:100%;min-width:0!important}
:is(#body,#wrapper,#container,#main,#main-inner,#content-wrapper,#main-content-wrapper,#center-wrapper,#center-inner,#center-top,#right-column,#right-column-inner,#sidebar-left,#sidebar-left-inner):not([data-nx-hidden]){display:block!important;float:none!important;position:static!important;width:auto!important;min-width:0!important;max-width:100vw!important;margin-left:0!important;margin-right:0!important;box-sizing:border-box}
/* What was opened comes first; the course's own menu, a screen high, after it. */
#container:not([data-nx-hidden]):has(>#sidebar-left){display:flex!important;flex-direction:column!important}
#container>#sidebar-left{order:1}
#center-inner{background-image:none!important}       /* the hairline between two columns: here it runs through the words */
#main,#right-column:not(#main *){padding-left:10px!important;padding-right:10px!important}
#main img,#main video,#main iframe{max-width:100%}
#header,#header header,#header nav{width:100%!important;min-width:0!important;max-width:100vw!important;box-sizing:border-box}
#header header,#header nav,#header nav>div,#header nav ul{flex-wrap:wrap!important;height:auto!important;min-width:0!important}
[data-nexus-fit]{position:fixed!important;left:8px!important;right:8px!important;top:var(--nexus-fit-top)!important;bottom:auto!important;width:auto!important;min-width:0!important;max-width:none!important;max-height:calc(100vh - var(--nexus-fit-top) - 12px)!important;overflow:auto!important;transform:none!important;margin:0!important;z-index:2147480000!important}
.popups-box{left:8px!important;right:8px!important;width:auto!important;min-width:0!important;max-width:none!important;margin-left:0!important;box-sizing:border-box}
.popups-box *{max-width:100%!important;box-sizing:border-box}
[data-nexus-wide]{display:block!important;overflow-x:auto!important;max-width:100%!important}
[data-nexus-below]{position:static!important;float:none!important;transform:none!important;margin:6px 0!important;width:max-content!important;max-width:100%!important}
[data-nexus-narrow]{min-width:0!important;max-width:100%!important;box-sizing:border-box!important}
/* Boxes inside boxes: a third of a phone's width went to their edges. Seen on a real course page, 2026-12-27. */
#container,#main-content-wrapper,#main:has(>#main-inner),#main #right-column,#right-column:has(>#right-column-inner){padding-left:0!important;padding-right:0!important}
#center-wrapper,#center-inner{border-left:0!important;border-right:0!important;border-radius:0!important}
#main-inner,#right-column-inner{padding:12px 16px!important}
#main:has(>#main-inner){padding-bottom:8px!important}
/* A course's top: its name with the whole width, and below it one quiet line. The course picker beside it says what every list of courses does. */
#center-top:has(.notification-settings){padding:12px 16px 4px!important}
#center-top:has(.notification-settings) .page-title{width:auto!important;max-width:100%!important}
#center-top .content-top-wrapper:has(.notification-settings){display:flex!important;flex-wrap:wrap;align-items:center;justify-content:space-between;gap:0 12px;padding:0!important}
#center-top .realm-top-right{position:static!important;width:auto!important;margin:0!important}
#center-top #sgy-material-assign-ui{flex-basis:100%}
#center-top #taught-courses-switcher{display:none!important}
#center-top .notification-settings-wrapper{float:none!important;margin:0!important}
#center-top a.notification-settings{display:flex!important;align-items:center;min-height:44px;padding:0!important;border:0!important;background:none!important;box-shadow:none!important;font-weight:400!important;color:var(--nx-accent,#0a6bb5)!important}
#center-top a.notification-settings>span:empty{display:none!important}
/* The choice of what to show had its place in a line of its own, over the first row. */
#course-profile-materials .materials-top{padding:0!important;margin:0!important}
#course-profile-materials .materials-filter-wrapper{position:relative!important;top:auto!important;right:auto!important;left:auto!important;width:max-content!important;margin:0 0 0 auto!important}
#course-profile-materials-folders{margin-top:0!important}
/* The course's own menu is a list to touch. */
#container:has(.course-materials-left-menu) #content-left-top{display:none!important}
#sidebar-left{padding:8px 16px 16px!important}
#left-nav,#left-nav #menu-s-main,#left-nav ul.menu,#content-left,#content-left #menu-s-apps,#content-left #menu-s-apps-list,#content-left .left-block-wrapper,#left-nav .link-wrapper{width:auto!important;float:none!important;margin-left:0!important;margin-right:0!important}
#left-nav ul.menu .link-wrapper>a,#content-left #menu-s-apps-list .app-link-wrapper>a{display:flex!important;align-items:center;min-height:44px;padding-top:0!important;padding-bottom:0!important;box-sizing:border-box;font-size:15px!important;color:var(--nx-text,#333)!important}
#content-left #menu-s-apps-list .app-link-wrapper{margin-top:0!important}
#left-nav ul.menu .materials-dropdown-arrow{order:1;margin-left:auto!important}       /* it comes before the word */
/* Notifications: each was a row of columns, a few letters wide. Here it is a sentence, with its time under it. */
.s-notifications-mini .edge-sentence{display:block!important;padding:0 0 0 26px!important;line-height:1.45!important}
.s-notifications-mini .edge-sentence>a,.s-notifications-mini .edge-sentence>.added-item{display:inline!important;width:auto!important;max-width:none!important;white-space:normal!important;overflow:visible!important}
.s-notifications-mini .edge-sentence>.edge-time{display:block!important;margin:2px 0 0!important}
.notif-page-wrapper #main-inner #notif-filter-page-wrapper{position:static!important;margin:0 0 4px!important}
.notif-page-wrapper .item-list{float:none!important;margin:0!important;width:auto!important}
#center-top:not(:has(.notification-settings))>.page-title{padding-left:16px!important;padding-right:16px!important}
/* Drawn for white paper: the tools for writing a post, and the few words under the course's menu. Seen on a dark theme, 2026-12-27. */
html[data-nexus-mode=dark] :is(.mceToolbar .mceIcon,.mceToolbar .mceOpen,.mceStatusbar .mceResize,#attachment-selector>li>a){filter:invert(1) hue-rotate(180deg)!important}
html[data-nexus-mode] .submit-buttons a.cancel-btn{background:none!important;color:var(--nx-text,#333)!important;border-color:var(--nx-border,#999)!important}
#content-left :is(h3,dt,dd){color:var(--nx-text-muted,#555)!important}
body input:not([type=checkbox]):not([type=radio]):not([type=submit]):not([type=button]),body textarea,body select{font-size:16px!important}
}
html[data-nexus-app][data-nexus-open] #header{display:none!important}
/* In the one app Schoology's menus are in the app's own; its header takes a third of a phone's height. A touch in that menu brings it back. */
@media (max-width:760px){html[data-nexus-app=one]:not([data-nexus-menu]) #header:not(:has(input[type=password])){display:none!important}}
/* There the app's own bar has the course's name, and its menu the course's notifications. */
@media (max-width:760px){html[data-nexus-app=one]:not([data-nexus-menu],[data-nexus-told]) #center-top:has(.notification-settings){display:none!important}}
@media (max-width:760px){html[data-nexus-app=one]:not([data-nexus-menu]) #center-top:has(+#content-wrapper>.notif-page-wrapper){display:none!important}}
html[data-nexus-app] #nexus-ext-rail,html[data-nexus-app] #nexus-ext-launcher{display:none!important}
html[data-nexus-app][data-nexus-mode] body,html[data-nexus-app][data-nexus-rail] body{margin-left:0!important}`;
  html.append(page);
  const RAIL = `@media (max-width:760px){.nx.nx{height:auto!important}
.nx .rail,.nx .rail.compact{flex-direction:row;height:auto;padding:4px 6px calc(4px + env(safe-area-inset-bottom));gap:0;overflow-x:auto;overflow-y:hidden;border-top:1px solid var(--nx-border)}
.nx .rail .logo,.nx .rail .grow{display:none}.nx .rail .ritem{flex:1 0 56px;min-height:48px;justify-content:center}
.nx .rail .ritem span{position:static;width:auto;height:auto;clip:auto;font-size:10px;white-space:nowrap}
.nx .lookpop{left:8px!important;right:8px;bottom:calc(64px + env(safe-area-inset-bottom))!important;max-width:none}}`;
  // What Nexus shows of its own is in frames, which get the same from src/app/frame.html (scripts/safari-extension.py). These are the small things on the page itself.
  const TOUCH = '@media (max-width:760px){.nx input,.nx select,.nx textarea{font-size:16px}.nx .btn,.nx .chip{min-height:40px}.nx .status[data-nx-status]{width:100%;justify-content:space-between}}';   // smaller text makes iOS zoom the page
  const dress = (id, css) => { const s = globalThis.__nexusRoots?.[id]; if (!s || s.__nexusPhone) return; s.__nexusPhone = true; const e = new CSSStyleSheet(); e.replaceSync(css); s.adoptedStyleSheets = [...s.adoptedStyleSheets, e]; };      // after the extension's own, so these win
  // Schoology's header drops its menus where a wide screen has room. One that would hang over the edge is given the width of the phone instead.
  const menus = () => {
    const head = document.getElementById('header'); if (!head || window.innerWidth > 760) return;
    for (const e of head.querySelectorAll('*')) {
      if (e.hasAttribute('data-nexus-fit')) continue;
      const r = e.getBoundingClientRect(); if (r.width < 120 || r.height < 60 || (r.right <= window.innerWidth + 1 && r.left >= -1)) continue;
      const p = getComputedStyle(e); if ((p.position !== 'absolute' && p.position !== 'fixed') || p.visibility === 'hidden') continue;
      e.style.setProperty('--nexus-fit-top', Math.max(8, Math.min(r.top, window.innerHeight / 2)) + 'px'); e.setAttribute('data-nexus-fit', '');
    }
  };
  document.addEventListener('click', (e) => { if (e.target.closest?.('#header')) for (const ms of [0, 80, 400, 1200]) setTimeout(menus, ms); }, true);      // some fill in late
  // Tables get their own sideways scroll, and whatever else is wider than the phone gives up its fixed width, so the page itself never slides about.
  let due = 0;
  const narrow = () => {
    due = 0; if (html.hasAttribute('data-nexus-open') || window.innerWidth > 760) return;
    const w = window.innerWidth, wide = (e) => e.getBoundingClientRect().right > w + 1;
    for (const t of document.querySelectorAll('#main table:not([data-nexus-wide]),.popups-box table:not([data-nexus-wide]),#main pre:not([data-nexus-wide])')) if (wide(t) && !t.closest('[data-nexus-wide],[contenteditable]')) t.setAttribute('data-nexus-wide', '');
    // A tool pinned to the right of a title has room there on a desk. Here the title runs under it: the tool gets a line of its own. Seen on the real
    // phone, 2026-12-28, with the school's reading aid on an assignment.
    const title = document.querySelector('#center-top h1, #main h1, .page-title');
    if (title) {
      const words = document.createRange(); words.selectNodeContents(title); const lines = [...words.getClientRects()];
      for (const e of document.querySelectorAll('#center-top *, #main-inner > *, #main > *')) {
        if (e.hasAttribute('data-nexus-below') || title.contains(e) || e.contains(title) || !/absolute|fixed/.test(getComputedStyle(e).position)) continue;
        const r = e.getBoundingClientRect(); if (r.width && lines.some((l) => l.right > r.left + 1 && l.left < r.right - 1 && l.bottom > r.top + 1 && l.top < r.bottom - 1)) e.setAttribute('data-nexus-below', '');
      }
    }
    if (document.documentElement.scrollWidth <= w + 1) return;
    let left = 1500;
    for (const e of document.querySelectorAll('#main div,#main form,#main section,#main fieldset,#main ul,#main input,#main textarea,#main iframe,#right-column div')) {
      if (!left--) break;
      if (!e.hasAttribute('data-nexus-narrow') && !e.closest('[data-nexus-wide]') && wide(e)) e.setAttribute('data-nexus-narrow', '');
    }
  };
  const soon = () => { if (!due) due = setTimeout(narrow, 250); };
  let color = null;
  const fit = () => {
    wide(); soon();
    // Inside the app its own bar leads to everything, Schoology's pages with their header included. It goes only once Nexus is really there.
    if (inApp) html.toggleAttribute('data-nexus-open', document.getElementById('nexus-ext-workspace')?.getAttribute('role') === 'region');
    if (!inApp) dress('nexus-ext-rail', RAIL);
    for (const e of html.querySelectorAll(':scope > [id^=nexus-ext-], body > [id^=nexus-ext-], [id^=nexus-ext-workspace]')) if (e.id !== 'nexus-ext-rail') dress(e.id, TOUCH);
    // The browser's own bars, and the app's, take the theme's ground.
    const bg = html.hasAttribute('data-nexus-mode') ? html.style.getPropertyValue('--nx-bg').trim() : '';
    if (bg !== color) { color = bg; let m = document.querySelector('meta[data-nexus-phone]'); if (!bg) { m?.remove(); return; } if (!m) { m = document.createElement('meta'); m.name = 'theme-color'; m.setAttribute('data-nexus-phone', ''); document.head?.prepend(m); } m.content = bg; }
  };
  new MutationObserver(fit).observe(html, { childList: true, subtree: true, attributes: true, attributeFilter: ['style', 'role', 'data-nexus-mode'] });
  fit();
  // Only the part after # changed and Nexus is not open here yet: it looks at the address when a page loads, so load it.
  if (inApp) window.addEventListener('hashchange', () => { if (/^#nexus\//.test(location.hash)) setTimeout(() => { if (!document.getElementById('nexus-ext-workspace')) location.reload(); }, 150); });
})();
