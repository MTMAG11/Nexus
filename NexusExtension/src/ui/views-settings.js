// Settings, the theme editor, data and privacy, the Nexus Desk module, and first-run setup.
(function (root) {
  'use strict';
  const { make, ago } = root.NexusKit;
  const T = root.NexusThemes, S = root.NexusSettings, U = root.NexusUtil;

  const MODE_INFO = S.MODE_INFO;
  const FEATURE_INFO = {
    navigation: ['Course rail and quick navigation', 'Pinned and recent courses beside Schoology pages.'],
    courseAppearance: ['Course nicknames and colors', 'Applied on this device only.'],
    assignments: ['Assignment dashboard', 'Views, filters and the “done by me” tick.'],
    search: ['Search and command palette', 'Searches what is already collected. Press Ctrl+K (⌘K on Mac) on Schoology pages.'],
    bookmarks: ['Bookmarks', 'Saved Schoology pages.'],
    notes: ['Private notes', 'Notes on assignments, stored on this device.'],
    grades: ['Grades and GPA tools', 'Calculators built on the scores Schoology showed.'],
    gradeHistory: ['Remember grade changes', 'Keeps a local list of grades it saw change. Off by default.'],
    notifications: ['Grade notifications', 'A browser notification when a grade changes. Off by default; needs a permission.'],
    desk: ['Nexus Desk link', 'Send collected work to the Nexus Desk Mac app. Optional.'],
  };

  const download = (doc, name, text) => {
    const url = URL.createObjectURL(new Blob([text], { type: 'application/json' }));
    const a = doc.createElement('a'); a.href = url; a.download = name; doc.body.append(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(url), 2000);
  };

  /** Shrinks a chosen picture to a modest data URL. The image never leaves the device. */

  /** Turns the Nexus Desk link on or off. The permission is only asked for here, on an extension page, where Chrome can show its prompt. */
  async function setDesk(ctx, on) {
    if (on) {
      if (ctx.env === 'page' || !ctx.act.requestPermission) { ctx.act.toast && ctx.act.toast('To link Nexus Desk, open Nexus from the toolbar icon, then Settings › Nexus Desk.'); return ctx.act.rerender(); }
      const granted = await ctx.act.requestPermission('nativeMessaging');
      if (!granted) { ctx.act.toast('The link needs that permission, so it stays off.'); return ctx.act.rerender(); }
    } else if (ctx.env !== 'page' && ctx.act.dropPermission) await ctx.act.dropPermission('nativeMessaging');
    return ctx.act.settings({ features: { desk: on } });
  }

  const TOOLS = S.FEATURES.filter((f) => f !== 'desk' || !U.STORE);
  const FEATURE_ICONS = { navigation: 'courses', courseAppearance: 'palette', assignments: 'assignments', search: 'search', bookmarks: 'bookmark', notes: 'materials', grades: 'grades', gradeHistory: 'activity', notifications: 'info', desk: 'refresh' };

  /** Which tools make up your workspace. Switching one off hides it and keeps everything it saved. */
  function workspace(ctx, k) {
    const { h } = k; const s = ctx.settings;
    const patchFeature = async (f, on) => {
      if (f === 'notifications' && on) {
        const granted = await ctx.act.requestPermission('notifications');
        if (!granted) { ctx.act.toast('Notifications were not allowed, so they stay off.'); return ctx.act.rerender(); }
      }
      if (f === 'desk') return setDesk(ctx, on);
      ctx.act.settings({ features: { [f]: on } });
    };
    const row = (icon, name, line, on, change) => h('label', { class: 'toolrow' + (on ? ' on' : '') }, h('span', { class: 'ti', 'aria-hidden': 'true' }, k.ico(icon, 18)),
      h('span', { class: 'tx' }, h('b', {}, name), h('small', {}, line)), h('input', { type: 'checkbox', class: 'switch', checked: on, on: { change: (e) => change(e.target.checked) } }));
    const card = (title, note, on, total, rows) => h('div', { class: 'panel' }, h('div', { class: 'sechead' }, h('h2', {}, title), h('span', { class: 'count' }, `${on} of ${total} on`)), h('p', { class: 'small muted' }, note), rows);
    return h('div', { class: 'stack' },
      h('div', { class: 'panel' }, h('div', { class: 'sechead' }, h('h2', {}, 'Home'), h('span', { class: 'acts' }, k.btn('Open Studio', () => root.NexusViewsMake.open(ctx, 'layout'), { kind: 'quiet', title: 'The same, with your page beside it' }))),
        root.NexusViewsParts.homeList(k, s, (p) => ctx.act.settings(p), { open: ctx.ui.partOpen, onOpen: (id) => { ctx.ui.partOpen = id; ctx.act.rerender(); } }),
        S.homeNow(s) === 'recommended' ? null : h('div', { class: 'row' }, k.btn('Back to the recommended Home', () => { const was = s.dashboard; ctx.act.settings({ dashboard: S.homePatch(s, 'recommended') }); ctx.act.toast('Your Home is back to the recommended one.', ['Undo', () => ctx.act.settings({ dashboard: was })]); }, { kind: 'quiet flush' }))),
      h('div', { class: 'panel' }, h('div', { class: 'sechead' }, h('h2', {}, 'Side bar')), root.NexusViewsParts.navList(k, s, (p) => ctx.act.settings(p)), h('div', { class: 'ptopts' }, root.NexusViewsParts.navOptions(k, s, (p) => ctx.act.settings(p)))),
      s.features.grades ? h('div', { class: 'panel', 'data-nx-privacy': '1' }, h('div', { class: 'sechead' }, h('h2', {}, 'Grade privacy')), h('p', { class: 'small muted' }, 'For when others can see your screen. Grades are still read, and your history is kept.'),
        row('eyeOff', 'Hide all grades', 'Covers every grade and GPA in Nexus, not on Schoology’s own pages. The eye on Home and Grades does the same.', s.grades.hidden, (on) => ctx.act.settings({ grades: { hidden: on } })),
        row('courses', 'Grades on course cards', 'The small grade beside a course’s name.', s.grades.cards, (on) => ctx.act.settings({ grades: { cards: on } }))) : null,
      card('Tools', 'Turning a tool off hides it. It never deletes what you saved.', TOOLS.filter((f) => s.features[f]).length, TOOLS.length,
        TOOLS.map((f) => row(FEATURE_ICONS[f] || 'info', FEATURE_INFO[f][0], FEATURE_INFO[f][1], s.features[f], (on) => patchFeature(f, on)))));
  }

  function general(ctx, k) {
    const { h, btn } = k; const s = ctx.settings;
    return h('div', { class: 'stack' },
      h('div', { class: 'card stack' }, h('h2', {}, 'Appearance mode', k.help('Switching modes never deletes anything. Your notes, bookmarks, themes and settings are the same in every mode.')),
        h('div', { class: 'layoutpicks' }, S.MODES.map((m) => h('label', { class: 'layoutpick' + (s.mode === m ? ' on' : '') },
          h('div', { class: 'row' }, h('input', { type: 'radio', name: 'mode', checked: s.mode === m, on: { change: () => ctx.act.settings({ mode: m }) } }), h('b', {}, MODE_INFO[m][0])), h('small', {}, MODE_INFO[m][1]))))),
      h('div', { class: 'card stack' }, h('h2', {}, 'Safety', k.help('You can also press “Show original” in the Nexus button on any Schoology page, or switch to Classic mode.')),
        h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: !s.enabled, on: { change: (e) => ctx.act.settings({ enabled: !e.target.checked }) } }), h('span', {}, h('b', {}, 'Turn all Schoology changes off'), ' — Schoology looks as your school made it. Nothing is deleted.')),
        h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: s.safeMode, on: { change: (e) => ctx.act.settings({ safeMode: e.target.checked }) } }), h('span', {}, h('b', {}, 'Safe mode'), ' — Also stops Nexus from adding its button. Use it if a page looks wrong.'))),
      s.features.notifications ? h('div', { class: 'card' }, h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: s.notifications.hideValues, on: { change: (e) => ctx.act.settings({ notifications: { hideValues: e.target.checked } }) } }), h('span', {}, 'Hide the grade itself in notifications (recommended on shared screens)'))) : null,
      refreshing(ctx, k),
      h('div', { class: 'card row between' }, h('div', {}, h('b', {}, 'Welcome tour'), h('div', { class: 'small muted' }, 'Walk through what Nexus reads, mode and look again.')), btn('Restart', () => ctx.act.settings({ onboarded: false, onboardingStep: 0 }), { kind: 'quiet' })));
  }

  const manifest = () => ((root.chrome && chrome.runtime && chrome.runtime.getManifest) ? chrome.runtime.getManifest() : {});
  const versionName = () => manifest().version_name || manifest().version || '';
  const BUILD = '';      // date and commit, written into the package by scripts/package.sh: the number stays the same from build to build
  /** What the student has seen of What's new: the number, and the date of its newest entry. */
  const newsId = () => (versionName() ? versionName() + (CHANGES[0][2] ? '-' + CHANGES[0][2] : '') : '');

  /** A short, honest history. Newest first. */
  const CHANGES = [
    ['1.5.0, December 31, 2026', ['Found a bug or have an idea? Press Feedback in the side bar. The form shows everything that goes along, and the answer appears at the top of Home.', 'A safer Nexus: on Schoology, your work, notes and grades are now shown where the page itself cannot look.', 'A complete backup can be locked with a password. Your older backups still open.', 'Signing out of Schoology closes Nexus in every tab.', 'If your school does not say who is signed in, Nexus waits and shows nothing until it does.'], '2026-12-31'],
    ['1.5.0, December 30, 2026', ['A new collection of moving covers: eight woodblock prints by Hokusai and Hiroshige, with two themes made for them, Floating World and Moonlit Road.', 'Home shows your progress: a ring for each class, for a week, two weeks or a month, with confetti when you finish something. Turn either off with the ⋯ beside it.', 'The to-do list has cards, a Done tab and Add task, for things that are not on Schoology.', 'Your own tasks now travel to Nexus Desk and your phone, and theirs come here.', 'Gardens, Hanami and the other garden themes have their own covers again.', 'Customize always opens Studio. Choosing a cover collection now offers to use it for every class, and keeps the pictures you uploaded.', 'Version numbers start again at 1.5.0 for the beta. This is newer than 1.7.0, and everything you saved is still here.'], '2026-12-30'],
    ['1.7.0 (earlier beta)', ['Finished something? Press the circle beside it. It leaves the list, the next thing moves up, and Undo waits in the message. This is your own mark: nothing is sent to Schoology.', 'Studio has more room: themes fill the whole column, their descriptions can be read, and collections are chosen from a list. Saving, sharing and your earlier looks are under Save or share.', 'Point at any part of your page while customizing and it says what it is. Press it to change it.', 'Past work that Schoology never confirmed can be marked done all at once, in Assignments under Check status.']],
    ['1.6.1 (earlier beta)', ['The side bar no longer covers Studio, or lies in front of a dialog.']],
    ['1.6.0 (earlier beta)', ['Home is yours to arrange. The ⋯ beside each part moves it, hides it or changes what it shows. Start again from Recommended, Simple or Planner whenever you like.', 'The side bar holds the places you use, in your order. The rest wait under More.', 'Studio: press Customize, then Studio, for your whole page beside every theme, color, font and layout, with before and after. Your last looks are kept there.', 'Nothing of yours has changed: your theme, covers, layout and grades are as you left them.']],
    ['1.5.0 (earlier beta)', ['A calmer Nexus on every page. Home opens with today’s schedule, your courses and your to-do list.', 'Six new themes with artwork that moves: Pop-up, Nocturne, Marbled, Stained glass, Observatory and Overprint. Your own theme, covers and settings stay as they are.', 'Customize opens a drawer under your page: press a theme, color, font, cover or layout to see it on your own Home, then press Done.']],
    ['1.4.50', ['Themes are worlds now: each has its own pictures, type and shapes, and every course wears a different picture from it. Covers you chose stay.', 'Make it yours changes your page while you look at it: worlds, covers, color, type, shape, layout and backdrop, with Undo.', 'Course pictures play while you can see them. Settings, Appearance has When pointed at and Never.', 'Your theme and course pictures can differ between your devices.']],
    ['1.4.19', ['The eye on Home and Grades hides every grade. Star an assignment to put it first in To do. Home’s panels can be moved in Settings, Workspace.']],
    ['1.4.18', ['Your school schedule is quicker to set up: choose your courses and times from lists, start from UPrep’s timetable, and see which entries overlap. A color no longer resets when you add another class, and copied times let the periods carry on.']],
    ['1.4.16', ['Schoology’s own pages open faster with Nexus, most of all on a slower computer. Tabs in the background rest until you look at them.']],
    ['1.4.15', ['Themes show what they look like before you pick one, right in the Appearance panel. Choosing a course picture is one large gallery that moves, with your own pictures in it; drag the preview to place it.']],
    ['1.4.14.1', ['Every class of the day shows in a narrow window.']],
    ['1.4.14', ['Nexus now says what it reads before it reads anything, and Settings › Data and privacy can stop it. An event edited in two places keeps both changes. Course pictures show in every theme.']],
    ['1.4.7', ['Find your school’s time zone by city, state, PST or GMT+5:30. Pictures on course cards move when you point at them; Settings, Appearance has Always and Never.']],
    ['1.4.6', ['An appearance library: 32 themes and 48 moving artworks, your own pictures beside them, and stars for the ones you like. Breaks, short days and cancelled classes, also from your school’s calendar. Bookmark the page you are on, and search that is ready to type in. Fields and buttons are easy to read in every theme.']],
    ['1.4.4', ['The calendar holds on to what you drag: across midnight, with a quick pull, and Escape puts it back. Drag over empty time to add an event, and see work marked at the minute it is due. Nexus Desk has a new calendar with day, week, month and list, and its events keep their time wherever you are.']],
    ['1.4.3.1', ['The “?” marks now open their explanation when pressed. Nexus Desk can open links in the Chrome profile you choose, keeps a date-only deadline on the same date in every time zone, and has a clearer sidebar and better contrast.']],
    ['1.4.3', ['Connecting to Nexus Desk is now one button, and looks, themes, course pictures and (only if you choose) grades follow you between the extension and the Desk app. Desk has a new Today with your school day, course pictures and a calmer layout; most explanatory captions are gone from both apps.']],
    ['1.4.2.5', ['Quieter, more consistent Schedule, Insights, GPA, History and Settings pages: controls that reflow on narrow windows, aligned GPA columns, a clearer History chart, and explanations moved into help icons.']],
    ['1.4.2.4', ['What-if is always on, with no switch: the report on the left, a results panel on the right wherever Schoology nests the report, listing every course’s grade from the start. On narrow windows a “Show results panel” button opens it.',
      'Each assignment has one score box, filled with the posted score and editable, over the maximum your teacher set. Projected grades, category changes, differences and resets live only in the panel.']],
    ['1.4.2.3', ['What-if on the grade report is now a workspace: the report on the left and a sticky panel on the right showing, per changed course, the recorded grade, the projected grade and letter, the point difference, affected categories and changed assignments, with Undo and resets. On small windows the panel collapses.',
      'Quieter wording across Nexus: explanations moved into small help tooltips, fewer repeated labels, a compact grade status line, and percentage plus letter shown together by default.',
      'When Nexus’s calculation differs from the grade Schoology records, the what-if panel measures why (rubric items without points, Missing work, categories already off) instead of guessing.',
      'The color picker’s buttons stay visible in short windows.']],
    ['1.4.2.2', ['What-if mode on the grade report is redesigned: the what-if score sits beside the real one, a known maximum stays out of the way, and a summary shows each course’s current grade, projected grade and the difference in points.',
      'The custom color picker is now a roomy floating panel with a large spectrum, hex and RGB entry, recent and preset colors, and it no longer resizes your course cards or drags them when you use its sliders.',
      'Letter grades appear beside percentages on the dashboard even if you have not set up a grading scale yet; they use a standard scale (shown dotted) until you set yours.',
      'On an assignment page, Nexus’s summary, completion mark and notes now sit below Schoology’s own content, and private notes start collapsed.']],
    ['1.4.2.1', ['What-if mode on Schoology’s own grade report: turn it on at the top of the Grades page, type hypothetical scores (and a maximum for work that has none), exclude assignments, and see the category, period and course grades change. Nothing is sent to Schoology, saved or added to grade history, and one tap resets it.',
      'Pick any color for a course: a rainbow button next to the swatches opens a spectrum with saturation and brightness, hex and RGB entry, a preview, recent colors and Reset to default.',
      'Grades now show the percentage and the letter together (97% – A). A letter worked out from your grading scale is marked as derived.',
      'Home, the calendar and Next 7 days now always agree on today, even when you travel; when the school’s clock differs from this device a small note says so.']],
    ['1.4.2', ['Your calendar now belongs to the Schoology account that made it, so two students sharing one Chrome profile no longer see each other’s events. Events saved before this version are not assumed to be anyone’s: the calendar offers to add them to your account, and they stay where they are either way.',
      'Grades: courses and grading periods that disappear from Schoology’s grade report are kept as earlier records, and a short report says why rows were left out. The grading scale menu shows the preset you are using. Today, the calendar and Home follow your school’s clock when you travel. The Terminal theme is a real text-mode screen.']],
    ['1.4.1', ['Nexus Extension and Nexus Desk now share one version number. Nothing else changed.']],
    ['1.4.0', ['A real calendar: month, week, day and agenda, with your own events (repeating, all day, several days), quick add, drag to reschedule and Undo. Schoology deadlines are shown too but are never changed.',
      'Settings, School schedule: set up periods, times, A/B or rotating days, early dismissals, days off and terms once. Home’s Day Line and the calendar follow it.',
      'Events and schedules can be shared with Nexus Desk, both ways, from Settings, Nexus Desk. Off until you turn it on.']],
    ['1.3.8', ['Your To Do list is back, Home is rebuilt around your work and courses, and Settings, Workspace lets you switch tools on or off.',
      'To do lists every unfinished assignment on both home screens, even ones a course card also shows.',
      'Course cards are smaller, show the grade and next tasks, and have pixel-art scenes until you add your own picture.',
      '12 new pixel-art GIFs (school, animals and more). Command or Control K opens Search.']],
    ['1.3.7', ['A new home screen, the Day Line: your school day as one line in your course colors, with the time left and what is due. Without a school calendar file it shows your week. Prefer cards? Settings, Appearance, Courses First.',
      'Courses, assignments, grades, the calendar and settings have been redrawn to match, and the six featured themes have their own character. Every theme you had is still there.',
      '46 new pixel-art GIFs for course covers and backgrounds, plus public-domain space footage and paintings shown only if you allow pictures from the internet.',
      'Your grades, history, pictures, notes, colors and themes are unchanged.']],
    ['1.3.6', ['Sixteen themes with their own type, shapes and surfaces. Preview one before you apply it, then adjust colors, fonts, layout, corners and background (Settings, Appearance).',
      '170 original course pictures, many of them animated, stored on this device. Nothing is downloaded.',
      'Grade history can show all courses on one chart, in your course colors. Letters no longer carry “(converted)” beside every grade.',
      'Your current look, colors, pictures and history are unchanged.']],
    ['1.3.5', ['Your Schoology grades are used for GPA ahead of estimates an earlier version saved. “Use Schoology grade” hands back one you entered.',
      'Settings › Data and privacy can export a complete backup, including grade history and pictures, and restore it. Restoring never deletes.',
      'A discussion and an assignment with the same number can no longer share ticks or notes.',
      'Removing a course link you made now sets its history aside instead of deleting it.']],
    ['1.3.4', ['Grades has an Insights view: what pulls a grade down most, category by category and score by score, and whether that matches Schoology’s own grade.',
      'Choose how grades are shown: as Schoology gives them, percentage, letter, or both.',
      'With grade history on, changes between readings of your grade report are listed. History is never trimmed to make room.',
      'One GPA everywhere, using your credits, levels and exclusions.',
      'A grade report entry listed under two courses is no longer used, and the countdown refuses time zones it does not know.']],
    ['1.3.3', ['A passed deadline alone no longer counts as overdue. Only missing or confirmed unfinished work does; older unconfirmed work is listed separately to check.',
      'Submitted, waiting-for-grade, graded and exempt work is recognized from your grade report.',
      'Unread pages are explained by kind, and diagnostic information is easier to find.',
      'Navigation can be full, icons only or hidden (Settings, Appearance). Calmer course covers, corners and type.',
      'Optional class countdown from a school calendar file you import.']],
    ['1.3.2', ['Courses whose grade report uses a different number than the course list now show their official grade, matched by name and section or by shared assignments.',
      'A report entry Nexus cannot place safely is listed under Grades, where you can link it yourself.',
      'Optional GPA panel on the dashboard: turn it on under Settings, Appearance.']],
    ['1.3.1', ['Fixes “Nexus cannot tell which account this is” on Schoology’s current header.',
      'If you have notes, pictures or course settings from an earlier version, press “Add to this account” on the dashboard.']],
    ['1.3.0', ['Official grades are read from your Schoology grade report: course and period grades, category weights and assessments, with letter-only grades kept as letters.',
      'Academic data is shown and saved only for a confirmed account. Signing out hides it without deleting it.',
      'Saved work is safer: one storage limit for everything, clear messages when something cannot be saved, and older materials resume where they stopped.',
      'An Appearance button on Schoology pages in Enhanced, and Open Nexus no longer changes the look you chose.']],
    ['1.2.0', ['Grades is one workspace: overview, a page per course, GPA, history and scales. GPA moved into it (old links still work).',
      'Letter-only grades are kept as letters. A letter is never turned into a percentage, and an unknown grade is never counted as zero.',
      'Official grades (typed from Schoology) are kept apart from calculated estimates and what-ifs, and labelled so.',
      'GPA: weighted GPA is optional and off by default; levels, credits, periods and both scales are yours to set. A calculated GPA is never called official.',
      'Optional grade history with a graph, kept only on this device.',
      'Course cards: three-dot menu in the upper right, adjustable cover height, linked upcoming assignments with done checkboxes, and course codes hidden by default.']],
    ['1.1.0', ['Much faster first start: your courses appear as soon as Schoology lists them, and upcoming work follows within seconds. You can use Schoology and Nexus meanwhile.',
      'Older materials are read slowly in the background, a few folders at a time, and can be paused. The refresh button only checks recent work.',
      'The status says when Schoology was last checked and never claims to be up to date. A refresh that stalls can be retried or cancelled, and cached data is kept.',
      'One refresh at a time for the whole browser, safe across tabs, restarts and account changes. A longer full scan is still available under More.',
      'Copy diagnostic information now includes request counts and timings, with no names or private data.']],
    ['1.0.3', ['Course covers can come from a link (https only, off until you allow pictures from the internet) as well as a file, a drop or a paste.',
      'A cover editor with a live preview: zoom, position, fill or whole picture, brightness and a text-readability overlay.',
      'Pictures from files are kept in their own storage, with a larger 2 MB limit for animated GIFs, and unused ones are cleaned up.',
      'Animation preference: follow your system, always, or never. Covers can be limited to the dashboard.',
      'What’s new, and a Copy diagnostic information button (nothing is sent anywhere).']],
    ['1.0.2', ['Nexus Desk link is optional and off by default; the extension works without the app.', 'Course pictures and animated GIFs, a side rail with an Activity tab, and a quick Appearance panel.']],
  ];

  /** A small dismissible notice after an update. Never shown during the welcome tour or to someone who has seen it. */
  function whatsNew(ctx, k) {
    const v = newsId();
    if (!v || !ctx.settings.onboarded || ctx.settings.seenVersion === v) return null;
    const { h, btn } = k; const first = CHANGES[0];
    return h('div', { class: 'newline', role: 'region', 'aria-label': 'What is new' },
      h('span', {}, h('strong', {}, 'What’s new in Nexus: '), first[1][0]),
      btn('See everything', () => { ctx.act.settings({ seenVersion: v }); ctx.act.go('settings', { tab: 'about' }); }, { kind: 'quiet' }),
      btn('Dismiss', () => ctx.act.settings({ seenVersion: v }), { kind: 'quiet' }));
  }

  /** An answer to the student's own feedback, where What's new stands, until they say they have seen it. Home asks for it once in a while; nobody who sent nothing asks anything. */
  function answered(ctx, k) {
    if (!ctx.scope || !ctx.settings.onboarded || !root.NexusViewsService) return null;
    const { h, btn } = k, now = ctx.ui.replies && ctx.ui.replies.scope === ctx.scope ? ctx.ui.replies : (ctx.ui.replies = { scope: ctx.scope, at: 0, items: [] });
    if (Date.now() - now.at > 300000) { now.at = Date.now(); Promise.resolve(ctx.act.service('nxFeedback', { action: 'replies' })).then((r) => { if (!r || !r.ok || ctx.ui.replies !== now) return; const was = now.items.map((x) => x.id).join(); now.items = r.items || []; if (now.items.map((x) => x.id).join() !== was) ctx.act.rerender(); }).catch(() => {}); }
    const x = now.items[0]; if (!x) return null;
    return h('div', { class: 'newline reply', role: 'region', 'aria-label': 'An answer to your feedback' }, k.ico('chat', 20),
      h('span', {}, h('strong', {}, 'We answered your feedback: '), x.reply, h('small', { class: 'muted' }, 'You wrote: ' + x.text)),
      btn('Got it', () => { now.items = now.items.filter((y) => y !== x); ctx.act.service('nxFeedback', { action: 'read', id: x.id }); ctx.act.rerender(); }, { kind: 'quiet' }));
  }

  /** Version, browser and which features are on. No names, grades, courses, notes, account ids or addresses. */
  function diagnostics(ctx) {
    const m = manifest(); const s = ctx.settings;
    const chromeVer = (/Chrome\/([\d.]+)/.exec((ctx.doc.defaultView.navigator || {}).userAgent || '') || [])[1] || 'unknown';
    const builtin = T.BUILTIN.some((t) => t.id === s.themeId) || s.themeId === 'system';
    return ['Nexus for School ' + (m.version_name || m.version || '') + ' (' + (BUILD || 'from source') + ')', 'Chrome ' + chromeVer, 'Mode: ' + s.mode, 'Theme: ' + (builtin ? s.themeId : 'custom'),
      'On: ' + S.FEATURES.filter((f) => s.features[f]).join(', '), 'Pictures from the internet: ' + (s.images.remote ? 'allowed' : 'off') + '; animation: ' + s.images.animate + '; covers: ' + s.images.covers,
      'Page: rounded ' + s.page.rounded + ', zoom ' + s.page.zoom, 'Welcome tour finished: ' + s.onboarded, ...syncDiagnostics(ctx)].join('\n');
  }

  /** Counts, timings and error categories only: no names, grades, course or assignment titles, account ids or addresses. */
  function syncDiagnostics(ctx) {
    const s = ctx.settings, last = ctx.lastSync, st = (last && last.stats) || {}, idx = ctx.index, sy = ctx.sync;
    const kinds = {};
    for (const x of (last && last.skipped) || []) {
      const r = String(x.reason || '');
      const k = /did not allow/.test(r) ? 'access denied' : /error 5\d\d/.test(r) ? 'server error' : /error 4\d\d/.test(r) ? 'page error' : /could not be reached/.test(r) ? 'no answer' : /redirect/.test(r) ? 'redirect' : /too large/.test(r) ? 'too large' : /nested|limit/.test(r) ? 'limit reached' : /list could not be read/.test(r) ? 'course list unreadable' : 'other';
      kinds[k] = (kinds[k] || 0) + 1;
    }
    const beat = sy && sy.running ? Math.round((Date.now() - (sy.heartbeat || 0)) / 1000) : null;
    const rs = ctx.report && ctx.report.saved && ctx.report.stats;
    return [rs ? `Grade report: ${rs.courses} courses; matched by number ${rs.direct}, name and section ${rs.title}, shared assignments ${rs.assessments}, earlier match ${rs.saved}, your choice ${rs.user}; not linked ${rs.unresolved} (conflicting ${rs.conflicting})` : 'Grade report: not read',
      'Sync: auto-check ' + (s.sync.auto ? 'on' : 'off') + ', background indexing ' + (s.sync.index ? 'on' : 'off'),
      'Now: ' + (sy && sy.running ? sy.mode + ' (last progress ' + beat + 's ago)' : 'idle'),
      'Courses: ' + ctx.courseViews.length + ', assignments: ' + ctx.rows.length,
      'Assignment status: ' + (Object.entries(ctx.rows.reduce((n, r) => ({ ...n, [r.official]: (n[r.official] || 0) + 1 }), {})).map(([a, b]) => a + ' ' + b).join(', ') || 'none'),
      'Shown as: ' + (Object.entries(ctx.rows.reduce((n, r) => ({ ...n, [r.state]: (n[r.state] || 0) + 1 }), {})).map(([a, b]) => a + ' ' + b).join(', ') || 'none') + ', conflicts ' + ctx.rows.filter((r) => r.conflict || r.discrepancy).length,
      'Grade report read: ' + (ctx.report && ctx.report.state ? (ctx.report.state.ok ? 'ok' : ctx.report.state.why || 'running') : 'not tried'),
      'Problems: ' + (root.NexusKit.problems(last).map((p) => p.kind + ' x' + p.count + (p.retry ? ' (retryable)' : '')).join(', ') || 'none'),
      'Coverage: ' + (last && last.coverage ? Object.entries(last.coverage).map(([a, b]) => a + ' ' + b).join(', ') : 'unknown'),
      last ? 'Last run: ' + last.mode + ', ' + last.status + ', ' + (st.seconds || 0) + 's, ' + (st.requests || 0) + ' requests, ' + (st.failed || 0) + ' failed, ' + (st.timeouts || 0) + ' timed out, checked ' + Math.round((Date.now() - last.at) / 60000) + ' min ago' : 'Last run: none',
      'Errors: ' + (Object.keys(kinds).length ? Object.entries(kinds).map(([a, b]) => a + ' x' + b).join(', ') : 'none'),
      'Older materials: ' + (idx ? idx.status + ', ' + (idx.done || 0) + ' folders read, ' + (idx.queue || []).length + ' waiting' + (idx.reason ? ', ' + idx.reason : '') : 'not started')];
  }

  function refreshing(ctx, k) {
    const { h } = k; const s = ctx.settings; const set = (patch) => ctx.act.settings({ sync: patch });
    return h('div', { class: 'card stack' }, h('h2', {}, 'Refreshing from Schoology', k.help('The refresh button checks recent work. A full scan of everything is under More on the dashboard.')),
      h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: s.sync.auto, on: { change: (e) => set({ auto: e.target.checked }) } }),
        h('span', {}, h('b', {}, 'Look for courses and recent work when Schoology opens'), h('br'), h('span', { class: 'small muted' }, 'Reads your course list and upcoming work using your signed-in session, once for the browser every few hours.'))),
      h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: s.sync.index, on: { change: (e) => set({ index: e.target.checked }) } }),
        h('span', {}, h('b', {}, 'Slowly read older materials in the background'), h('br'), h('span', { class: 'small muted' }, 'Makes search cover older folders with pauses between requests.'))),
      zonePicker(ctx, k));
  }

  /** The school's clock: what it follows now, and a search for another by city, state, country, abbreviation or offset. */
  function zonePicker(ctx, k) {
    const { h } = k, Z = root.NexusZones, now = ctx.now || Date.now(), chosen = ctx.settings.sync.timeZone, mine = Z.find(chosen);
    let here = ''; try { here = Intl.DateTimeFormat().resolvedOptions().timeZone; } catch (_) { /* a browser that does not say */ }
    const pick = (id) => { input.blur(); return ctx.act.settings({ sync: { timeZone: id } }); };      // the page never redraws under a field somebody is in
    const clock = (id) => { try { return new Intl.DateTimeFormat(undefined, { hour: 'numeric', minute: '2-digit', timeZone: id }).format(now); } catch (_) { return ''; } };
    const row = (id, name, detail, right) => h('button', { type: 'button', class: 'zrow', 'aria-pressed': String((mine ? mine.id : '') === id), on: { click: () => pick(id) } },
      h('span', {}, h('b', {}, name), detail ? h('span', { class: 'small muted' }, detail) : null), right ? h('span', { class: 'small muted zright' }, ...right.map((x) => h('span', {}, x))) : null);
    const place = (p) => row(p.id, p.city, Z.detail(p, now), [clock(p.id), Z.offsetText(p, now)]);
    const list = h('div', { class: 'zlist' }), input = h('input', { type: 'search', placeholder: 'City, state, PST or GMT+5:30', 'aria-label': 'Find a time zone', autocomplete: 'off', spellcheck: 'false' });
    const fill = () => {
      const q = input.value.trim(), found = q ? Z.search(q, now).slice(0, 60) : Z.suggested([chosen, here]);
      NexusUtil.setChildren(list, ...(q ? [] : [row('', 'Work it out from Schoology', '')]), ...found.map(place), ...(q && !found.length ? [h('p', { class: 'small muted' }, 'Nothing found.')] : []));
    };
    input.addEventListener('input', fill);
    input.addEventListener('keydown', (e) => {
      const first = list.querySelector('.zrow'); if (!first) return;
      if (e.key === 'Enter' && input.value.trim()) { e.preventDefault(); first.click(); } else if (e.key === 'ArrowDown') { e.preventDefault(); first.focus(); }
    });
    list.addEventListener('keydown', (e) => {
      const at = e.target.closest('.zrow'); if (!at || (e.key !== 'ArrowDown' && e.key !== 'ArrowUp')) return;
      e.preventDefault(); if (e.key === 'ArrowDown') (at.nextElementSibling || at).focus(); else (at.previousElementSibling || input).focus();
    });
    return h('details', { class: 'zpick', on: { toggle: (e) => { if (e.target.open && !list.firstChild) { fill(); input.focus(); } } } },
      h('summary', {}, h('span', {}, 'School time zone'), h('span', { class: 'muted' }, mine ? Z.short(mine, now) : 'Worked out from Schoology')), input, list);
  }

  function pictures(ctx, k) {
    const { h, btn } = k; const s = ctx.settings; const set = (patch) => ctx.act.settings({ images: patch });
    const usage = h('span', {}, '…');
    ctx.act.bytes().then((n) => { usage.textContent = n === null ? 'unknown' : (n / 1048576).toFixed(2) + ' MB of about 10 MB'; });
    const seg = (key, items) => h('div', { class: 'seg', role: 'group' }, items.map(([v, label]) => h('button', { type: 'button', class: 'chip', 'aria-pressed': String(s.images[key] === v), on: { click: () => set({ [key]: v }) } }, label)));
    return h('div', { class: 'card stack' }, h('h2', {}, 'Course pictures', k.help('Covers belong to your account on this device and are never part of a shared theme. Browsers pause or slow GIFs in background tabs.')),
      h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: s.images.remote, on: { change: (e) => set({ remote: e.target.checked }) } }),
        h('span', {}, h('b', {}, 'Allow pictures from the internet'), h('br'), h('span', { class: 'small muted' }, 'Needed for linked covers. Your browser contacts the hosting site directly, which can see your internet address; no Schoology information or referrer is sent. Off: linked covers show your course color while keeping the link.'))),
      h('div', {}, h('div', { class: 'small muted' }, 'Animated covers'), seg('animate', MOTION)),
      h('div', {}, h('div', { class: 'small muted' }, 'Show cover pictures'), seg('covers', [['everywhere', 'Dashboard and course pages'], ['dashboard', 'Dashboard only']])),
      h('div', { class: 'row between' }, h('span', { class: 'small muted' }, 'Storage used: ', usage), btn('Remove unused pictures', async () => { const r = await ctx.act.sweepImages(); ctx.act.toast(r && r.ok ? (r.removed ? r.removed + ' unused picture' + (r.removed === 1 ? '' : 's') + ' removed.' : 'Nothing unused to remove.') : 'Could not check.'); }, { kind: 'quiet' })));
  }

  /** The complete backup: save it, look inside one, put it back. */
  function backups(ctx, k) {
    const { h, btn } = k;
    const title = h('h2', {}, 'Back up and restore');
    if (ctx.env === 'page') return h('div', { class: 'card stack' }, title, h('p', {}, 'Backups are made and restored on the extension’s own page, not inside Schoology.'),
      h('div', { class: 'row' }, btn('Open backup and restore', () => ctx.act.openPage('app/app.html#settings?' + encodeURIComponent(JSON.stringify({ tab: 'data' }))), { kind: 'primary' })));
    const out = h('div', { class: 'stack', 'aria-live': 'polite' });
    const say = (text, alert) => U.setChildren(out, h('p', { class: alert ? 'notice' : 'small', role: alert ? 'alert' : 'status' }, text));
    const everyone = h('input', { type: 'checkbox' });
    const stamp = () => new Date().toISOString().slice(0, 10), word = (label) => h('input', { type: 'password', autocomplete: 'new-password', maxlength: 200, 'aria-label': label, placeholder: 'Password' });
    const one = word('Password for the backup'), two = word('The same password again'); two.placeholder = 'Again';
    const save = async () => {
      if (one.value !== two.value) return say('The two passwords are not the same.', true);
      if (one.value && one.value.length < root.NexusLocked.LEAST) return say(`Use at least ${root.NexusLocked.LEAST} characters.`, true);
      if (!one.value && !await ctx.act.confirm('Save without a password? Anyone who gets this file can read your notes and grades.')) return;
      say('Preparing the backup…');
      const r = await ctx.act.backup(everyone.checked);
      if (!r || !r.ok) return say((r && r.error) || 'The backup could not be made.', true);
      let text = r.text; const lock = !!one.value; if (lock) try { text = await root.NexusLocked.lock(text, one.value); } catch (e) { return say(String(e.message || e), true); }
      one.value = two.value = '';
      download(ctx.doc, `nexus-backup-${stamp()}${lock ? '-locked' : ''}.json`, text);
      say(`Backup saved to your downloads. ${lock ? 'Keep the password: without it nobody can open the file, not even Nexus.' : 'Keep it somewhere safe: anyone who has it can read your notes and grades.'}${r.others && !everyone.checked ? ` ${r.others} other account saved in this browser is not in it.` : ''}`);
      return r;
    };
    const names = { setAside: 'set-aside history readings', gradeHistory: 'grade history readings', gradeChanges: 'recorded grade changes', notes: 'notes', bookmarks: 'bookmarks', completed: 'completion marks', tasks: 'tasks of your own', starred: 'prioritized assignments', courses: 'customised courses', sims: 'courses with what-ifs', gradeConfig: 'courses with grade setups', gpaCourses: 'GPA entries', officialGrades: 'entered official grades' };
    const show = (text, s) => {
      const withSettings = h('input', { type: 'checkbox', checked: true });
      const prefer = h('select', { 'aria-label': 'Where this device and the backup differ' }, h('option', { value: 'here' }, 'keep what is on this device'), h('option', { value: 'file' }, 'use what is in the backup'));
      const restore = async () => {
        if (prefer.value === 'file' && !await ctx.act.confirm('Where the two differ, the backup will replace what is on this device. Nothing is deleted and history is combined. Save a backup of this device first if you are unsure. Continue?')) return;
        say('Restoring…');
        const r = await ctx.act.restore({ text, prefer: prefer.value, settings: withSettings.checked });
        if (!r || !r.ok) return say((r && r.error) || 'Nothing was restored.', true);
        // The restored data redraws this screen, so the outcome is remembered for the redrawn one.
        ctx.ui.restored = s.accounts.some((a) => a.current) ? 'Restored and checked.' : 'Restored and checked. It appears once you sign in to that school account on Schoology.';
        ctx.act.rerender();
      };
      U.setChildren(out,
        h('p', {}, `Backup from ${s.createdAt ? new Date(s.createdAt).toLocaleString() : 'an unknown date'}${s.product ? ', Nexus ' + s.product : ''}, with ${s.pictures} picture${s.pictures === 1 ? '' : 's'}.`),
        s.accounts.map((a) => h('p', { class: 'small' }, h('strong', {}, `${a.school}${a.current ? ' (the account signed in now)' : ' (not the account signed in now)'}: `),
          Object.entries(a.counts).filter(([, n]) => n).map(([f, n]) => `${n} ${names[f]}`).join(', ') || 'no records')),
        s.notes.map((n) => h('p', { class: 'notice small' }, n)),
        h('div', { class: 'row' }, h('span', {}, 'Where the two differ,'), prefer),
        h('label', { class: 'row' }, withSettings, h('span', {}, 'Also restore appearance and preferences')),
        h('div', { class: 'row' }, btn('Restore this backup', restore, { kind: 'primary' }), btn('Cancel', () => U.setChildren(out))));
    };
    const file = h('input', { type: 'file', accept: '.json,application/json', 'aria-label': 'Restore from a backup file' });
    file.addEventListener('change', async () => {
      const f = file.files && file.files[0];
      if (!f) return;
      if (f.size > root.NexusLocked.MOST) return say('That file is too large to be a Nexus backup.', true);
      ctx.ui.restored = '';
      say('Reading…');
      const text = await f.text(), lockedFile = root.NexusLocked.read(text), look = async (t) => { const r = await ctx.act.readBackup(t); if (!r || !r.ok) return say((r && r.error) || 'That file could not be read.', true); show(t, r.summary); };
      file.value = '';
      if (!lockedFile) return look(text);
      const pass = word('Password of this backup'), wrong = h('p', { class: 'small', role: 'alert' }); pass.autocomplete = 'off'; let busy = false;
      const open = async () => { if (busy || !pass.value) return; busy = true; wrong.textContent = 'Opening\u2026'; try { await look(await root.NexusLocked.unlock(lockedFile, pass.value)); } catch (e) { wrong.textContent = e.message; } busy = false; };
      pass.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); open(); } });
      U.setChildren(out, h('p', {}, 'This backup has a password.'), h('div', { class: 'row' }, pass, btn('Open', open, { kind: 'primary' }), btn('Cancel', () => U.setChildren(out))), wrong); pass.focus();
    });
    return h('div', { class: 'card stack' }, title,
      h('p', {}, 'A complete backup is one file with your grade history, grades and GPA setup, notes, bookmarks, completion marks, course pictures, calendar, themes and settings. It does not hold the pages collected from Schoology (a refresh brings them back), your password or any sign-in.'),
      U.STORE ? null : h('label', { class: 'row' }, everyone, h('span', {}, 'Include other Schoology accounts saved in this browser')),
      h('div', { class: 'row' }, one, two, h('span', { class: 'small muted' }, 'With a password, nobody else can open it.')),
      h('div', { class: 'row' }, btn('Export complete backup', save, { kind: 'primary' })),
      h('div', { class: 'row' }, h('span', {}, 'Restore backup: '), file), out,
      ctx.ui.restored ? h('p', { class: 'small', role: 'status' }, ctx.ui.restored) : null);
  }

  function data(ctx, k) {
    const { h, btn } = k; const d = ctx.data;
    const counts = [['Assignments collected from Schoology', Object.keys(ctx.items).length, null], ['Courses collected', ctx.courses.length, null], ['Notes', Object.keys(d.notes).length, 'clearNotes'],
      ['Bookmarks', d.bookmarks.length, 'clearBookmarks'], ['Assignments marked done by me', Object.keys(d.completed).length, 'clearCompleted'], ['Prioritized assignments', Object.keys(d.starred).length, 'clearStarred'], ['My own tasks', Object.keys(d.tasks).length, 'clearTasks'], ['What-if scenarios', Object.values(d.sims).reduce((n, l) => n + l.length, 0), 'clearSims'],
      ['Remembered grade changes', d.history.length, 'clearHistory'], ['Recent searches and pages', d.searches.length + d.recent.length, 'clearSearches']];
    const bytes = h('span', {}, '…');
    const mb = (n) => (n / 1048576).toFixed(2) + ' MB';
    const full = h('p', { class: 'notice', role: 'alert', hidden: true }, 'Storage is nearly full. Remove a picture or clear collected pages, so that new notes and history can still be saved.');
    ctx.act.storage().then((u) => {
      bytes.textContent = !u ? 'unknown' : `${mb(u.total)} of about ${mb(u.quota)}: ${mb(u.collected)} collected from Schoology, ${mb(u.pictures)} pictures, ${mb(u.other)} your notes, history and settings`;
      if (u && u.total > u.quota * 0.85) full.hidden = false;
    });
    return h('div', { class: 'stack' },
      h('div', { class: 'card stack' }, h('h2', {}, 'What this extension keeps on this device'),
        h('div', { class: 'row between' }, h('span', { class: 'small' }, U.agreed(ctx.settings) ? 'Nexus reads your Schoology' + (ctx.settings.agreement.at ? ', as you agreed on ' + new Date(ctx.settings.agreement.at).toLocaleDateString() : '') + '.' : 'Nexus is not reading your Schoology.'),
          U.agreed(ctx.settings) ? btn('Stop reading', async () => { if (await ctx.act.confirm('Stop reading Schoology? What was read so far stays until you clear or erase it. Themes keep working.')) ctx.act.settings({ agreement: { v: 0, at: 0 } }); }, { kind: 'quiet' }) : btn('See what it reads', () => ctx.act.go('home'), { kind: 'primary' })),
        h('div', { class: 'tablewrap' }, h('table', { class: 'datatable' }, h('tbody', {}, counts.map(([label, n, op]) => h('tr', {}, h('td', {}, label), h('td', { class: 'num' }, String(n)), h('td', {}, op ? btn('Clear', async () => { if (await ctx.act.confirm(`Delete ${label.toLowerCase()}? This cannot be undone.`)) ctx.act.op(op, {}); }, { kind: 'quiet', disabled: !n }) : null)))))),
        h('details', {}, h('summary', {}, 'How it is kept'), h('ul', { class: 'bullets small' },
          h('li', {}, U.STORE ? 'Everything is stored on this computer, in Chrome extension storage, encrypted with AES-256. The key is on this computer too, so anyone who can use this browser profile can still see it. No accounts, ads or analytics.' : 'Everything is stored on this computer, in Chrome extension storage, and is not encrypted: anyone with access to this browser profile could read it. No accounts, ads or analytics.'),
          h('li', {}, U.STORE ? 'Nothing leaves this browser except in files you save yourself, such as a backup.' : 'Nothing leaves this browser except to the Nexus Desk app on this Mac, if you connect it, and from there to the devices you pair with it. Grades go only if you choose, one way: Desk shows them and can never change them or anything in Schoology.'),
          h('li', {}, 'What-if scores, themes and pictures never change Schoology or your real record. Theme files hold only colors, fonts, sizes and shapes.'),
          h('li', {}, 'A linked picture is loaded by your browser from the website that hosts it, which can see your internet address. Nexus sends it nothing about you or your school.'),
          h('li', {}, 'Pictures stay on this device and are in your complete backup, not in exported themes. Restoring a backup adds what is missing and never deletes.'))),
        h('div', { class: 'row between' },
          h('div', { class: 'stack', style: { gap: '2px' } },
            h('p', { class: 'small muted' }, 'Storage used: ', bytes, '.'),
            h('p', { class: 'small muted' }, root.NexusScope.isVerified(ctx.scope) ? 'Data is kept separately for each Schoology account and school (' + ctx.scope.replace(/\|.*/, '') + ').' : 'No Schoology account is confirmed yet, so no academic data is shown.')),
          btn('Clear collected pages', async () => { if (await ctx.act.confirm('Clear what was collected from Schoology? Your notes, completion marks, history, pictures and settings are kept. The next refresh collects it again.')) ctx.act.clearCollected(); }, { kind: 'quiet' })),
        full),
      backups(ctx, k),
      h('div', { class: 'card stack' }, h('h2', {}, 'Preferences only, or erase'),
        h('div', { class: 'row' },
          btn('Export preferences only', () => download(ctx.doc, 'nexus-preferences.json', JSON.stringify({ format: 'nexus-extension-preferences', version: 1, settings: ctx.settings }, null, 2))),
          btn('Erase everything this extension stores', async () => { if (await ctx.act.confirm('Erase all settings, notes, bookmarks, grade history and collected data from this extension? This cannot be undone. Export a complete backup first if you may want any of it. Nothing in Schoology is touched.' + (U.STORE ? '' : ' Grades already shared with Nexus Desk are erased there too; if the app is closed, that happens as soon as it can be reached.'))) ctx.act.eraseAll(); }, { kind: 'danger' })),
        ),
      h('div', { class: 'card stack' }, h('h2', {}, 'What the extension is allowed to do'), h('ul', { class: 'bullets small' },
        h('li', {}, 'Read and add to pages on schoology.com, to collect your assignments and apply your theme.'),
        h('li', {}, 'Store data on this device (storage).'), h('li', {}, 'Run a background timer for optional automatic refresh (alarms) and read pages in a hidden document (offscreen).'), h('li', {}, 'Put its own screens into a Schoology page when you open them (scripting).'),
        U.STORE ? null : h('li', {}, 'Talk to the Nexus Desk Mac app (nativeMessaging, optional and requested only when you enable the link).'), h('li', {}, 'Show grade notifications (notifications), only if you allow it.'))));
  }

  /** Keeping "done" the same here and in Nexus Desk. Nothing is shared until you have seen what would change. */
  /**
   * One card for the whole connection. Not connected: a single Connect button that asks Chrome for the permission, switches the link
   * on, checks the app answers, links this Schoology account and does the first sync. Connected: one status line, Sync now and
   * Disconnect. A confirmation appears only when connecting would remove marks made here.
   */
  function doneSync(ctx, k, linkedChanged = () => {}) {
    const { h, btn } = k;
    const box = h('div', { class: 'card stack donesync' });
    const say = h('p', { class: 'small', role: 'status' });
    const body = h('div', { class: 'stack' });
    box.append(body, say);
    if (ctx.env === 'page') {
      body.append(h('h2', {}, 'Connect to Nexus Desk'), h('p', { class: 'small' }, 'Chrome only lets Nexus ask for this from its own window, not from a Schoology page.'), btn('Open Nexus settings', () => ctx.act.openPage('app/app.html#settings?%7B%22tab%22%3A%22desk%22%7D'), { kind: 'primary' }));
      return box;
    }
    const count = (n, one) => `${n} ${one}${n === 1 ? '' : 's'}`;
    const failure = (r, fallback) => (r && (r.error || r.why)) || fallback;
    const finish = async (wantGrades) => {
      say.textContent = 'Linking and syncing…';
      // The choice about grades, yes or no, is applied before linking starts anything: a no withdraws what an earlier yes shared.
      const before = ctx.settings.deskShare.grades === true;
      if (before !== wantGrades) await ctx.act.settings({ deskShare: { grades: wantGrades } });
      const linked = await ctx.act.deskSync('link');
      if (!linked || !linked.ok) {
        if (before !== wantGrades) await ctx.act.settings({ deskShare: { grades: before } });      // nothing was connected: the earlier choice stands
        say.textContent = failure(linked, 'Nexus Desk did not answer.'); return render();
      }
      await ctx.act.deskSync('now');
      say.textContent = '';
      render();
    };
    const connect = async (wantGrades) => {
      say.textContent = 'Connecting…';
      if (!ctx.settings.features.desk) {
        if (!ctx.act.requestPermission) { say.textContent = 'Open Nexus from the toolbar icon to connect.'; return; }
        const granted = await ctx.act.requestPermission('nativeMessaging');
        if (!granted) { say.textContent = 'Nexus needs that permission to talk to the app on this Mac. Nothing was changed.'; return; }
        await ctx.act.settings({ features: { desk: true } });
      }
      const ready = await ctx.act.nativeReady();
      if (!ready || !ready.ready) {
        // Chrome lets this page use the permission at once but the background worker only after a restart.
        say.textContent = 'Finishing the connection: Nexus restarts once. Open Settings › Nexus Desk again and it carries on by itself.';
        return ctx.act.restart(wantGrades);
      }
      const ping = await ctx.act.pingDesk();
      if (!ping || !ping.ok) { say.textContent = `${failure(ping, 'Nexus Desk did not answer.')} Open Nexus Desk, then press Connect again.`; return render(); }
      say.textContent = 'Checking what will be shared…';
      const p = await ctx.act.deskSync('preview');
      if (!p || !p.ok) { say.textContent = failure(p, 'Nexus Desk did not answer.'); return render(); }
      if (p.untick) { say.textContent = ''; return confirmStep(p, wantGrades); }
      return finish(wantGrades);
    };
    const confirmStep = (p, wantGrades) => {
      body.textContent = '';
      body.append(h('h2', {}, 'One thing to check'),
        h('p', { class: 'small' }, `${count(p.untick, 'mark')} made here will be removed, because Nexus Desk has a later choice for ${p.untick === 1 ? 'it' : 'them'}.`),
        h('p', { class: 'small muted' }, `${count(p.there, 'assignment')} will become done in Nexus Desk and ${count(p.here, 'assignment')} here. This copy of Nexus Desk will belong to the Schoology account you are signed in to here.`),
        h('div', { class: 'row' }, btn('Connect', () => finish(wantGrades), { kind: 'primary' }), btn('Cancel', () => render(), { kind: 'quiet' })));
    };
    const render = async () => {
      body.textContent = '';
      const on = ctx.settings.features.desk;
      const s = on ? await ctx.act.deskSync('status') : null;
      if (on) { const pend = await ctx.act.connectPending(false); if (pend && pend.pending && (await ctx.act.nativeReady()).ready) { await ctx.act.connectPending(true); return connect(pend.pending.grades === true); } }
      const isLinked = !!(on && s && s.ok && s.account && s.linked);
      linkedChanged(isLinked);
      if (isLinked) {
        const st = s.status || {};
        const line = st.state === 'attention' ? `Needs attention: ${st.why}`
          : s.waiting || st.state === 'waiting' ? `Connected. Waiting for Nexus Desk${s.waiting ? `: ${count(s.waiting, 'change')} to send` : ''}. Open the app.`
          : st.at ? `Connected and in sync. Checked ${new Date(st.at).toLocaleString([], { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' })}.` : 'Connected.';
        body.append(h('h2', {}, 'Nexus Desk is connected'), h('p', { class: st.state === 'attention' ? 'notice' : 'small', role: 'status' }, line));
        if (st.presetsWaiting) body.append(h('p', { class: 'notice info small', role: 'status' }, `${count(st.presetsWaiting, 'saved theme')} from Nexus Desk ${st.presetsWaiting === 1 ? 'is' : 'are'} waiting: Nexus keeps at most ${T.MAX_CUSTOM}. Delete one here to make room.`));
        const changed = (st.overridden || []).slice(0, 5);
        if (changed.length) body.append(h('p', { class: 'small muted' }, 'Changed in both places while apart. The later choice was kept:'),
          h('ul', { class: 'list small' }, changed.map((o) => h('li', {}, `${(ctx.items[o.id] && ctx.items[o.id].title) || 'An assignment'}: ${o.done ? 'done' : 'not done'}`))));
        body.append(h('div', { class: 'row' }, btn('Sync now', async () => { say.textContent = 'Syncing…'; const r = await ctx.act.deskSync('now'); say.textContent = r && !r.ok && !r.off ? failure(r, '') : ''; render(); }),
          btn('Disconnect', async () => { if (!await ctx.act.confirm('Disconnect from Nexus Desk? Done marks stay as they are in both places, and grades are removed from Nexus Desk.')) return; await ctx.act.deskSync('off'); render(); }, { kind: 'quiet' })));
        return;
      }
      body.append(h('h2', {}, 'Connect to Nexus Desk'),
        h('p', { class: 'small' }, 'Keep done marks, looks and themes the same in the Nexus Desk app on this Mac.'));
      if (on && s && s.ok && !s.account) body.append(h('p', { class: 'small muted' }, 'Open Schoology while signed in first, so Nexus knows which account this is.'));
      const grades = h('input', { type: 'checkbox', checked: ctx.settings.deskShare.grades === true });
      body.append(h('label', { class: 'check' }, grades, h('span', {}, 'Also share my grades and their recorded history with Nexus Desk (one way: Desk can show them, never change them)')),
        h('div', { class: 'row' }, btn('Connect', () => connect(grades.checked), { kind: 'primary' })));
    };
    render();
    return box;
  }

  /** Grades in Nexus Desk: off until the student chooses, one way, and removable. */
  function gradeShare(ctx, k) {
    const { h } = k; const on = ctx.settings.deskShare.grades === true;
    return h('div', { class: 'card stack' }, h('h2', {}, 'Grades in Nexus Desk'),
      h('p', { class: 'small' }, 'Show your current grades and their recorded history in Nexus Desk. They go to the app on this computer, one way; Desk has its own switch before a paired device gets them. Off by default.'),
      h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: on, on: { change: (e) => ctx.act.settings({ deskShare: { grades: e.target.checked } }) } }), h('b', {}, 'Share my grades with Nexus Desk')),
      on ? h('p', { class: 'small muted' }, 'Shared. Turn this off and Nexus Desk erases them.') : null);
  }

  /** A file for trying Nexus Desk on real data without linking anything (Desk must be using its own test data to take it). */
  function snapshotCard(ctx, k) {
    const { h, btn } = k; const status = h('p', { class: 'small muted', role: 'status' }, '');
    const withGrades = h('input', { type: 'checkbox' }), stamp = () => new Date().toISOString().slice(0, 10);
    return h('div', { class: 'card stack' }, h('h2', {}, 'Test copy for Nexus Desk'),
      h('p', { class: 'small' }, 'Save a read-only copy of your courses, work, schedule and looks as a file, to try a Nexus Desk build with its own test data.'),
      h('label', { class: 'check' }, withGrades, h('span', {}, 'Include my grades')),
      h('div', { class: 'row' }, btn('Save snapshot file', async () => {
        status.textContent = 'Preparing…';
        const r = await ctx.act.snapshot(withGrades.checked);
        if (!r || !r.ok) { status.textContent = (r && r.error) || 'Could not prepare the file.'; return; }
        download(ctx.doc, `nexus-desk-snapshot-${stamp()}.json`, JSON.stringify(r.snapshot));
        status.textContent = 'Saved to your downloads. In Nexus Desk: Settings › Data › Import Snapshot.';
      })), status);
  }

  function desk(ctx, k) {
    const { h, btn } = k; const on = ctx.settings.features.desk;
    const status = h('p', { class: 'small muted', role: 'status' }, '');
    const advanced = h('details', { class: 'card stack' }, h('summary', {}, h('b', {}, 'More')),
      h('div', { class: 'row' },
        on ? btn('Check connection', async () => { status.textContent = 'Checking…'; const r = await ctx.act.pingDesk(); status.textContent = r.ok ? 'Connected to Nexus Desk.' : (r.error || 'Nexus Desk did not answer.'); }) : null,
        on ? btn('Open sync and review', () => ctx.act.openPage('manage.html#review')) : null,
        on ? btn('Open sync panel', () => ctx.act.openPage('desk.html')) : null),
      status,
      on ? h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: true, on: { change: (e) => setDesk(ctx, e.target.checked) } }), h('span', {}, 'The Nexus Desk link is on. Untick to switch it off completely.')) : null,
      snapshotCard(ctx, k));
    // What can be shared is chosen once connected (the Connect card has the grades choice before that).
    const extras = h('div', { class: 'stack' }, on ? gradeShare(ctx, k) : null, on ? root.NexusViewsSchedule.calendarSync(ctx, k) : null);
    extras.hidden = true;
    return h('div', { class: 'stack' }, doneSync(ctx, k, (linked) => { extras.hidden = !linked; }), extras, advanced);
  }

  /** The long panes as a list of names: each part opens where it stands, the first one already. */
  const FOLDED = ['workspace', 'general', 'data', 'about'];
  function shelve(ctx, k, tab, pane) {
    [...pane.children].filter((el) => el.matches('.card,.panel')).forEach((el, i) => {
      const head = el.firstElementChild, h2 = head && (head.matches('h2') ? head : head.matches('.sechead') ? head.querySelector('h2') : null); if (!h2) return;
      const count = head.querySelector(':scope>.count'), note = count ? count.textContent : null; if (count) count.remove();
      h2.remove(); if (!head.childElementCount) head.remove();
      const fold = k.fold(ctx, 'set:' + tab + ':' + i, h2, [...el.childNodes], { open: !i, note, cls: 'setfold' }); Object.assign(fold.dataset, el.dataset); fold.querySelector('.fbody').classList.add('stack'); el.replaceWith(fold);
    });
    pane.classList.add('folds'); pane.classList.remove('stack'); return pane;
  }

  function settings(ctx, params) {
    const k = make(ctx.doc); const { h, tabs } = k;
    const tab = (params && params.tab) || 'appearance';
    const panes = { workspace, devices: (c, kk) => root.NexusViewsService.devices(c, kk), schedule: (c, kk) => root.NexusViewsSchedule.pane(c, kk), general, appearance: (c, kk) => kk.h('div', { class: 'stack' }, kk.h('div', { class: 'card studiocall' }, kk.h('div', {}, kk.h('h2', {}, 'Customize'), kk.h('p', { class: 'small muted' }, 'Themes, colors, fonts, covers, layout and the side bar, tried on your own page.')), kk.btn('Open Studio', () => { root.NexusViewsMake.open(c); }, { kind: 'primary' }), c.act.original ? kk.btn('Show original Schoology', () => c.act.original(), { kind: 'quiet', title: 'On this tab, until you turn Nexus on again' }) : null), root.NexusViewsLibrary.page(c, kk), togetherCard(c, kk), kk.h('details', { class: 'card advanced', open: c.ui.advanced ? true : null, on: { toggle: (e) => { if (e.target.classList.contains('advanced')) c.ui.advanced = e.target.open; } } }, kk.h('summary', {}, kk.h('h2', {}, 'Fine-tune')), kk.h('div', { class: 'stack' }, root.NexusViewsStudio.studio(c, kk), homeCard(c, kk), navCard(c, kk), cards(c, kk), pictures(c, kk), scheduleCard(c, kk)))), data, desk: (c, kk) => desk(c, kk), about };
    return h('div', { class: 'stack settings' }, h('div', { class: 'head' }, h('h1', {}, 'Settings')),
      tabs([['appearance', 'Appearance'], ['workspace', 'Workspace'], ['schedule', 'School schedule'], ['general', 'General'], ['data', 'Data and privacy'], ...(U.STORE ? [] : [['desk', 'Nexus Desk']]), ...(ctx.service || tab === 'devices' ? [['devices', 'Devices']] : []), ['about', 'About and feedback']], tab, (t) => ctx.act.go('settings', { tab: t }), 'Settings sections'),
      h('div', {}, FOLDED.includes(tab) ? shelve(ctx, k, tab, panes[tab](ctx, k)) : panes[tab](ctx, k)),
      tab === 'general' ? h('div', { class: 'settings-foot row' }, k.btn('Reset all settings', async () => { if (await ctx.act.confirm('Reset every setting to its default? Your notes and bookmarks are kept.')) ctx.act.resetSettings(); }, { kind: 'danger' })) : null);
  }

  /** The ready-made Homes, wherever one is offered. Each says what it is for; the theme and everything else stay. */
  const HOME_WORDS = { recommended: ['Recommended', 'Your classes, then what’s due.'], simple: ['Simple', 'A short list of each. Nothing else.'], planner: ['Planner', 'What’s due comes first.'] };
  const homes = (ctx, k) => k.h('div', { class: 'layoutpicks', role: 'group', 'aria-label': 'What Home shows' }, Object.keys(HOME_WORDS).map((id) => k.h('button', { type: 'button', class: 'layoutpick', 'aria-pressed': String(S.homeNow(ctx.settings) === id), on: { click: () => ctx.act.settings({ dashboard: S.homePatch(ctx.settings, id) }) } }, k.h('b', {}, HOME_WORDS[id][0]), k.h('small', {}, HOME_WORDS[id][1]))));

  /** Which home screen: a choice of its own, whatever the theme. */
  function homeCard(ctx, k) {
    const { h } = k;
    return h('div', { class: 'card stack' }, h('h2', {}, 'Home screen'), homes(ctx, k),
      h('div', { class: 'row between' },
        h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: ctx.settings.dashboard.defaultArt !== 'lines', on: { change: (e) => ctx.act.settings({ dashboard: { defaultArt: e.target.checked ? '' : 'lines' } }) } }),
          h('span', {}, 'Pictures from your theme on courses without one')),
        h('button', { type: 'button', class: 'btn quiet', on: { click: () => ctx.act.go('settings', { tab: 'workspace' }) } }, 'Choose and move Home’s panels')),
      h('label', { class: 'row' }, h('span', {}, 'Studio’s own look'), h('select', { on: { change: (e) => ctx.act.settings({ studioLook: e.target.value }) } }, root.NexusViewsMake.LOOKS.map(([id, name]) => h('option', { value: id, selected: id === ctx.settings.studioLook }, name)))));
  }

  /** With other devices connected: whether they wear the same theme and pictures as this browser. Apart, each keeps its own. */
  function togetherCard(ctx, k) {
    const { h, btn } = k; if (!ctx.settings.features.desk) return null;
    const line = (what, name, on, off) => {
      const now = ctx.settings.share[what], ask = h('div', { class: 'row small', role: 'status' });
      const set = async (to, how) => { const r = await ctx.act.share(what, to, how); if (!r || !r.ok) { ask.textContent = 'That could not be saved. Try again.'; return; }
        if (!r.differs) return;
        root.NexusUtil.setChildren(ask, h('span', {}, 'They look different now. Use:'), btn('This browser’s', () => set(true, 'give')), btn('My other devices’', () => set(true, 'take')), btn('Cancel', () => ctx.act.rerender(), { kind: 'quiet' })); };
      return h('div', { class: 'stack' }, h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: now, on: { change: (e) => set(e.target.checked) } }), h('span', {}, h('b', {}, name), h('br'), h('span', { class: 'small muted' }, now ? on : off))), ask);
    };
    return h('div', { class: 'card stack' }, h('h2', {}, 'Across your devices'),
      line('theme', 'Same theme everywhere', 'Change it here or there and the others follow.', 'This browser keeps its own theme.'),
      line('art', 'Same course pictures everywhere', 'A picture you choose shows on every device.', 'This browser keeps its own pictures.'));
  }

  const navCard = (ctx, k) => k.h('div', { class: 'card stack' }, k.h('h2', {}, 'Navigation'), navLayout(ctx, k),
    k.h('label', { class: 'check' }, k.h('input', { type: 'checkbox', checked: ctx.settings.page.schoolLogo, on: { change: (e) => ctx.act.settings({ page: { schoolLogo: e.target.checked } }) } }), k.h('span', {}, 'Show school logo in Schoology’s header')),
    );

  /** The optional class countdown: a calendar file from the school, read on this device. */
  function scheduleCard(ctx, k) {
    const { h, btn } = k; const S2 = root.NexusSchedule; const sched = ctx.data.schedule; const d = ctx.settings.dashboard;
    if (ctx.restricted) return null;
    const msg = h('p', { class: 'small', role: 'status' }, ctx.ui.scheduleNote || '');
    const file = h('input', { type: 'file', accept: '.ics,text/calendar', 'aria-label': 'Import a school calendar file', on: { change: async (e) => {
      const f = e.target.files[0]; if (!f) return;
      if (f.size > S2.LIMITS.fileChars) { msg.textContent = 'That file is too large.'; return; }
      const r = S2.parse(await f.text());
      if (!r.ok) { msg.textContent = r.why; return; }
      ctx.ui.scheduleNote = `Imported ${r.events.length} calendar entr${r.events.length === 1 ? 'y' : 'ies'}${r.skipped ? `; ${r.skipped} were left out (no usable time, an unknown time zone, or a repeat Nexus does not read)` : ''}${r.partial ? `; ${r.partial} list extra one-off dates, which are not shown` : ''}.`;
      await ctx.act.op('setSchedule', { events: r.events });
    } } });
    const courses = ctx.courseViews;
    return h('div', { class: 'card stack' }, h('h2', {}, 'Class countdown'),
      h('p', { class: 'small muted' }, 'Shows the current period and the time left on your dashboard. It needs a calendar file (.ics) of your school day with start and end times. The file is read on this device and no address is fetched.'),
      file, msg,
      sched ? h('div', { class: 'stack' },
        h('label', { class: 'row' }, h('input', { type: 'checkbox', checked: d.showPeriod, on: { change: (e) => ctx.act.settings({ dashboard: { ...d, showPeriod: e.target.checked } }) } }), h('span', {}, 'Show the countdown on the dashboard')),
        h('details', {}, h('summary', {}, 'Which course is each period?'), h('ul', { class: 'list' }, S2.names(sched).map((name) => {
          const current = S2.courseFor(sched, name, courses);
          return h('li', {}, h('div', { class: 'grow' }, name), h('select', { 'aria-label': 'Course for ' + name, on: { change: (e) => ctx.act.op('setPeriodCourse', { name, courseId: e.target.value }) } },
            h('option', { value: '', selected: !current }, 'Not a course'), courses.map((c) => h('option', { value: c.id, selected: c.id === current }, c.name))));
        }))),
        h('div', { class: 'row' }, btn('Remove this calendar', () => ctx.act.op('clearSchedule', {}), { kind: 'quiet' }))) : null);
  }

  /** Course cards: the height of the cover and whether the school's course codes are shown. */
  function cards(ctx, k) {
    const { h, btn } = k; const d = ctx.settings.dashboard;
    const set = (patch) => ctx.act.settings({ dashboard: { ...d, ...patch } });
    const out = h('span', { class: 'small muted' }, d.coverHeight + ' px');
    return h('div', { class: 'card stack' }, h('h2', {}, 'Course cards', k.help('Applies to cards without their own cover height (set from a card’s ⋯ menu). Pictures are scaled by the browser, never changed.')),
      h('div', { class: 'row' }, [['Compact', 76], ['Default', 112], ['Large', 168]].map(([t, v]) => btn(t, () => set({ coverHeight: v }), { kind: d.coverHeight === v ? 'primary' : 'quiet', 'aria-pressed': String(d.coverHeight === v) }))),
      h('label', { class: 'field sl' }, h('span', {}, 'Cover height'), h('input', { type: 'range', min: 60, max: 320, step: 4, value: d.coverHeight, 'aria-label': 'Cover height for all course cards', on: { input: (e) => { out.textContent = e.target.value + ' px'; const st = e.target.closest('.nx') || e.target.getRootNode(); if (st && st.style) st.style.setProperty('--nx-cover-h', e.target.value + 'px'); }, change: (e) => set({ coverHeight: Number(e.target.value) }) } }), out),
      h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: d.showCodes, on: { change: (e) => set({ showCodes: e.target.checked }) } }), h('span', {}, 'Show course codes and section names on cards')),
      h('label', { class: 'check' }, h('input', { type: 'checkbox', checked: d.showGpa, on: { change: (e) => set({ showGpa: e.target.checked }) } }), h('span', {}, 'Show my GPA on the dashboard')));
  }

  function about(ctx, k) {
    const { h } = k; const m = (root.chrome && chrome.runtime && chrome.runtime.getManifest) ? chrome.runtime.getManifest() : {};
    const diag = h('p', { class: 'small', role: 'status' });
    const entry = ([v, list]) => h('div', { class: 'stack', style: { gap: '4px' } }, h('h3', {}, 'Version ' + v), h('ul', { class: 'bullets small muted' }, list.map((t) => h('li', {}, t))));
    const told = U.STORE ? CHANGES.filter(([v]) => /^1\.5\.0, /.test(v)).map(([v, l]) => [v, l.filter((t) => !/\bDesk\b|\bbeta\b/.test(t))]).filter(([, l]) => l.length) : CHANGES, recentChanges = told.slice(0, 3), olderChanges = told.slice(3);
    return h('div', { class: 'stack' }, root.NexusViewsService ? root.NexusViewsService.sent(ctx, k) : null, ctx.service ? root.NexusViewsService.published(ctx, k) : null,
      h('div', { class: 'card stack' }, h('h2', {}, 'Troubleshooting', k.help('Copies extension and browser versions, enabled features, and counts of read/missed items. Contains no names, grades, notes, account ids or web addresses, and sends nothing.')),
        h('div', { class: 'row' }, k.btn('Copy diagnostic information', async () => { try { await ctx.doc.defaultView.navigator.clipboard.writeText(diagnostics(ctx)); diag.textContent = 'Copied. Check it, then paste it where you are reporting the problem.'; } catch (_) { diag.textContent = diagnostics(ctx); } })), diag),
      h('div', { class: 'card stack' }, h('h2', {}, 'Nexus for School ' + (m.version_name || m.version || '')), h('p', { class: 'small muted' }, U.STORE ? 'Build ' + BUILD : BUILD ? 'Private beta, build ' + BUILD : 'Private beta, run from source'),
        h('p', { class: 'small muted' }, 'An independent project. Not affiliated with, endorsed by or sponsored by Schoology or PowerSchool, whose names are their owners’ trademarks.'),
        h('h3', {}, 'Known limits'), h('ul', { class: 'bullets small muted' },
          h('li', {}, 'It only knows what Schoology has shown it; unseen courses and scores are not searched or counted.'),
          h('li', {}, 'Grade calculations are estimates. Schoology’s own grade is the official one, and schools differ in how they calculate it.'),
          h('li', {}, 'Nexus reads your account number from Schoology’s page. If it cannot, it shows and saves nothing personal until it can.'),
          h('li', {}, 'It has not been verified against every school’s Schoology setup; pages Schoology changes may need an update.'),
          h('li', {}, 'Your teachers’ and school’s settings (such as hidden grades) are respected.')), root.NexusViewsService ? root.NexusViewsService.address(ctx, k) : null),
      h('div', { class: 'card stack' }, h('h2', {}, 'What’s new'),
        recentChanges.map(entry),
        olderChanges.length ? h('details', { class: 'fillbox' }, h('summary', {}, `Earlier versions (${olderChanges.length})`), h('div', { class: 'stack' }, olderChanges.map(entry))) : null));
  }

  // ---------- first run

  /**
   * The quick appearance panel: look, theme, accent and page style in one place. Used by the dashboard, the page
   * navigation and the toolbar popup, so changing how it looks never means digging through Settings.
   */
  const NAV_LAYOUTS = [['full', 'Full'], ['compact', 'Icons'], ['hidden', 'Hidden']];
  /** How much room the Nexus navigation takes. Nothing else changes with it. */
  function navLayout(ctx, k) {
    const { h, chip } = k; const nav = ctx.settings.nav;
    return h('div', {}, h('div', { class: 'small muted' }, 'Nexus navigation bar'),
      h('div', { class: 'seg', role: 'group', 'aria-label': 'Nexus navigation bar' }, NAV_LAYOUTS.map(([id, t]) => chip(t, nav.layout === id, () => ctx.act.settings({ nav: { ...nav, layout: id } })))),
      nav.layout === 'hidden' ? h('p', { class: 'small muted' }, 'A Menu button stays in the corner and opens everything.') : null);
  }
  const MOTION = [['system', 'Always'], ['hover', 'On hover'], ['never', 'Still']];
  const FIRST_LOOKS = ['popup', 'red-fuji', 'nocturne', 'marbled', 'system', 'after-hours', 'hanami', 'sky-islands', 'hearth', 'northern-lake', 'paper', 'mixtape', 'terminal'];
  /** What someone new starts with, unless they had already picked a theme. */
  const firstLook = (ctx) => (ctx.settings.themeId === 'system' ? { themeId: ctx.prefersDark ? 'nocturne' : 'popup' } : {});
  const STEPS = 4;
  /** What Nexus reads, why, and where it goes. Shown before anything is read; changing what it says raises NexusUtil.TERMS. */
  const terms = ({ h, ico }) => h('ul', { class: 'list', 'data-nx-terms': String(U.TERMS) }, [
    ['Your courses, assignments, due dates, files and grade report', 'Read from the Schoology pages you can open yourself, with your own sign-in. Nexus never sees your password.'],
    ['Your Schoology account number', 'So that two people who use this browser are kept apart.'],
    ['What you add', 'Notes, bookmarks, finished work, calculators, events and looks.'],
    ['Used only to show, search and calculate for you', 'It stays in this browser. No ads, no analytics; nobody else gets it.'],
    U.STORE ? ['It leaves this browser only if you say so', 'In a backup or another file you save yourself, or in feedback you write and send. A course picture you link to from the web is loaded from its website.'] : ['It leaves this browser only if you say so', 'When you connect the Nexus Desk app on your Mac, and the devices you pair with it, or in feedback you write and send. Off until you turn it on.'],
  ].map(([what, how]) => h('li', {}, ico('check', 16), h('span', {}, h('b', {}, what), h('div', { class: 'small muted' }, how)))));
  const agree = (ctx, more) => ctx.act.settings({ agreement: { v: U.TERMS, at: Date.now() }, ...more });
  /** In place of every screen that would show what was read, while the student has not agreed. */
  function askToRead(ctx, k) {
    const { h, btn } = k;
    return h('div', { class: 'card stack', role: 'region', 'aria-label': 'What Nexus reads' }, h('h1', {}, 'Nexus is not reading your Schoology yet'), terms(k),
      h('div', { class: 'row' }, btn('Agree and start', () => agree(ctx, { onboarded: true }), { kind: 'primary' })),
      h('p', { class: 'small muted' }, 'Themes work without it. You can stop at any time in Settings › Data and privacy.'));
  }

  /**
   * First-run tour. It works in every mode and is its own piece of state: where you are is saved in the settings
   * (onboardingStep), so choosing a theme or mode never sends you back to the start, and finishing or skipping is
   * remembered. Nothing in it needs the Mac app.
   */
  /** Two extensions restyling one page spoil each other. Nexus says so; only the student can switch the other one off. */
  const clashNote = (ctx, { h }) => h('p', { class: 'notice' + (ctx.clash ? '' : ' info') + ' small', 'data-nx-clash': ctx.clash || '' }, ctx.clash
    ? h('span', {}, h('b', {}, ctx.clash + ' is on as well. '), 'Both change the same pages, so things may overlap or look broken. Turn it off in Chrome’s menu, Extensions, Manage extensions, then reload Schoology.')
    : 'Using Schoology Plus or another extension that changes how Schoology looks? Turn it off first (Chrome’s menu, Extensions, Manage extensions). Two at once can overlap or look broken.');

  function onboarding(ctx) {
    const k = make(ctx.doc); const { h, btn } = k;
    const step = Math.min(Math.max(ctx.settings.onboardingStep || 0, 0), STEPS - 1), f = ctx.settings.features, yes = U.agreed(ctx.settings);
    const go = (n) => ctx.act.settings({ onboardingStep: n });
    const finish = () => ctx.act.settings({ onboarded: true, onboardingStep: 0, seenVersion: newsId() });
    const theme = T.resolve(ctx.settings, ctx.prefersDark), art = Object.values(root.NexusWorlds.wear(theme, ['a']))[0];
    const row = (title, words, on, change) => h('label', { class: 'wopt' }, h('span', {}, h('b', {}, title), h('span', { class: 'small muted' }, words)), h('input', { type: 'checkbox', class: 'switch', checked: on, on: { change: (e) => change(e.target.checked) } }));
    const pages = [
      ['School, but it feels like yours.', () => [h('h1', {}, 'Welcome to Nexus'), h('p', {}, 'Your classes, what’s due and your grades, all in one calm place on top of Schoology. To do that, Nexus reads:'), terms(k),
        ctx.clash ? clashNote(ctx, k) : null, yes ? null : h('p', { class: 'small muted' }, 'It also starts a private history of your grades, so you can see them move. You can switch that off in a moment.')]],
      ['Pick somewhere you’d like to be.', () => [h('h1', {}, 'Choose a theme'), h('p', { class: 'muted' }, 'Pictures, colors and fonts come with it. Every part can be changed later.'), h('div', { class: 'whomes' }, h('b', {}, 'Home shows'), h('div', { class: 'seg', role: 'group', 'aria-label': 'What Home shows' }, Object.keys(HOME_WORDS).map((id) => k.chip(HOME_WORDS[id][0], S.homeNow(ctx.settings) === id, () => ctx.act.settings({ dashboard: S.homePatch(ctx.settings, id) })))), h('span', { class: 'small muted' }, (HOME_WORDS[S.homeNow(ctx.settings)] || ['', ''])[1])),
        h('div', { class: 'wworlds' }, FIRST_LOOKS.map((id) => T.builtin(id) || { id: 'system', name: 'Match my system', system: true }).map((t) => root.NexusViewsLibrary.themeTile(ctx, k, t, { plain: true, selected: ctx.settings.themeId, choose: (id) => ctx.act.settings({ themeId: id }) })))]],
      ['Your grades stay your business.', () => [h('h1', {}, 'You decide what it keeps'),
        row('Show my grades', 'On your course cards and the Grades page.', f.grades, (on) => ctx.act.settings({ features: { grades: on } })),
        f.grades ? row('Keep a grade history', 'Whenever a grade changes, Nexus writes down the new one and the date. It stays in this browser. Sending it to another device is a separate choice that is off.', f.gradeHistory, (on) => ctx.act.settings({ features: { gradeHistory: on } })) : null,
        h('div', { class: 'wopt', style: { cursor: 'default' } }, h('span', {}, h('b', {}, 'How much of Schoology should change?'), h('span', { class: 'small muted' }, MODE_INFO[ctx.settings.mode][1]))),
        h('div', { class: 'seg', role: 'group', 'aria-label': 'Look on Schoology' }, S.MODES.map((m) => k.chip(MODE_INFO[m][0], ctx.settings.mode === m, () => ctx.act.settings({ mode: m }))))]],
      ['That’s it. Go have a look.', () => [h('h1', {}, 'You’re ready'),
        ctx.origin || ctx.env !== 'app' ? h('p', {}, 'Your courses fill in as Nexus reads them, usually within a minute.') : h('div', { class: 'stack' }, h('p', {}, 'Next, open Schoology and sign in the way you always do. Nexus takes it from there.'), h('div', {}, k.link('Find my school on Schoology', 'https://app.schoology.com/login', { same: false }))),
        h('ul', { class: 'list' }, [['calendar', 'Add your class times', 'and Home shows what’s on now and what’s next. Settings, School schedule.'], ['brush', 'Customize', 'is at the top of Home. Try anything on, press a part of the page to change it, and keep it only if you press Done. The ⋯ beside a part moves or hides it.'], ['page', 'Original', 'brings back plain Schoology at any time.'], ...(U.STORE ? [] : [['desk', 'Nexus Desk', 'shows the same things on your computer and phone. Optional; Settings, Nexus Desk.']])]
          .map(([icon, name, words]) => h('li', {}, k.ico(icon, 16), h('span', {}, h('b', {}, name + ' '), words)))),
        ctx.act.go ? h('div', {}, btn('Add my class times now', async () => { await finish(); ctx.act.go('settings', { tab: 'schedule' }); })) : null]],
    ];
    const [line, page] = pages[step];
    return h('div', { class: 'palette', role: 'dialog', 'aria-modal': 'true', 'aria-label': 'Welcome to Nexus', 'data-nx-onboarding': String(step) },
      h('div', { class: 'welcome' }, h('div', { class: 'wart' }, root.NexusPicture.moving(ctx, art, 'wpic'), h('span', { class: 'mark' }, 'Nexus'), h('p', {}, line)),
        h('div', { class: 'wask' }, h('div', { class: 'wbody' }, page()),
          h('div', { class: 'wfoot' }, h('p', { class: 'wdots', role: 'img', 'aria-label': `Step ${step + 1} of ${STEPS}` }, Array.from({ length: STEPS }, (_, i) => h('i', { class: i <= step ? 'on' : '' }))),
            h('span', { class: 'row' }, step > 0 ? btn('Back', () => go(step - 1), { kind: 'quiet' }) : null, step < STEPS - 1 ? btn(step === 0 && !yes ? 'Not now' : 'Skip', finish, { kind: 'quiet' }) : null,
              step === 0 && !yes ? btn('Agree and continue', () => agree(ctx, { onboardingStep: 1, ...firstLook(ctx), features: { gradeHistory: true } }), { kind: 'primary' }) : step < STEPS - 1 ? btn('Next', () => go(step + 1), { kind: 'primary' }) : btn('Finish', finish, { kind: 'primary' }))))));
  }

  root.NexusViewsSettings = { settings, onboarding, clashNote, askToRead, MODE_INFO, whatsNew, answered, diagnostics, CHANGES, version: versionName, newsId };
})(globalThis);
