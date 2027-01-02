# Nexus design language

**A personal academic command center: powerful, personal, informative and enjoyable.**

Read this before changing anything a student sees. It records what was decided, why, and what Nexus must not drift
into. It was written for the Extension (V1.3.7, revised for V1.3.8); the principles carry to Nexus Desk and later clients, the pixel values
need not. When a change conflicts with this document, change the change, or agree a new decision and record it here.

## Product principles: the student's own workspace (owner, 2026-12-30; permanent, for every feature)
Nexus had come to impose one person's idea of a good school day. BetterCampus was studied for *why* it feels natural, never for how it looks: its controls sit where a student is already
looking, a hidden thing can be brought back from the place it left, a choice shows on the real page and leaving keeps the old one. Those reasons are taken; nothing else is.

1. **Ownership.** The student decides what stands where, how much of it there is, and what is not there at all.
2. **Excellent defaults.** Nexus is complete for somebody who never opens a setting. No setup is ever required.
3. **Progressive disclosure.** The common change is one press away, where the thing itself is. The rest waits in Studio.
4. **Personalization without punishment.** Nothing a student may choose makes Nexus slow, unreadable or unreliable. What cannot be offered safely is not offered.
5. **Originality.** Learn from products, copy none.
6. **Clarity over decoration.** A line, box, sentence or animation that does not help is taken out.
7. **Every feature can be put away**, and putting it away keeps what it saved. Its screen stays reachable, and the way back is named.
8. **Never pressure.** No nagging, no feature that must be switched on, no choice undone by an update. A new default is for new students.

**Fun to use (owner, 2026-12-31).** Nexus should be enjoyed, not only useful; feel comes before another feature. In practice: a class's color is on everything that belongs to it, what can be pressed looks and moves like it, finishing something is satisfying, and the page opens with one sentence and not with labels.
What is needed only sometimes waits in the one dropdown (`k.fold`), never in a paragraph. The side column stands beside every list except Grades, whose side belongs to the what-if (owner, 2026-12-31), unless the student keeps it to Home. Plain themes wear one collection, One valley, in their own colors: covers on a page are one set, never a mix of styles. The page has one light, in the accent color, and moves once when a screen opens; no glowing borders, no glass, nothing that keeps moving besides the artwork. Still no mascot, no streaks.

Tests of a change: Can somebody who wants a plain Schoology ignore it? Can it be hidden, moved and brought back without reading anything? Is what it hides still reachable? Does Undo work?
Settings, Customize and Original can never be hidden: they are the way out of every arrangement.

## 1. Where it comes from

### Principles from the reference video
"Why Your Vibe-Coded App Looks Cheap (And How to Make It Premium)", Buildercult (youtu.be/w7k7Z-6Cg44). The video
itself could not be read during the design work, so this is the owner's summary of it, not a transcript.

- Generic products borrow surface traits from unrelated apps and end up with no point of view. A new colour or corner
  radius does not fix that; deciding what the product should feel like does.
- **Quiet:** neutral ground, restrained accent, type doing the work, large important values, and one signature moment.
- **Data:** one dominant value per screen, colour that means something, context that explains a number.
- **Atmosphere:** material and imagery that build a mood, never at the expense of reading.
- **Loud:** expressive personalisation on top of a disciplined, unchanging structure.
- **Character:** personality and satisfying feedback are worth having; a mascot or streaks are not needed here.
- Value that reaches people without opening the app (a glance) is a goal to design for now.
- What premium products share: one job per screen, one system of type, icons and space, natural motion, human words,
  and deliberately designed empty, loading, error and success states.

Nexus is **Quiet first, Data for academic information, Loud only as optional personalisation, Atmosphere where it
helps**. The aim is not extreme minimalism: it is the right amount of useful information, presented beautifully.

### Research (Phase A, December 2026)
Public pages of Things, Linear, Flighty, Structured, Partiful, Bevel and BetterCampus were studied. Taken: hierarchy
from type and space; one live value with plain status; a day readable as one line; expression living in content over a
disciplined page; explanation under a primary value. Left: dense tables, alarm styling, scores and rings, restyling the
school's own page. Not an exhaustive survey.

What was wrong in 1.3.6: ten themes on one wireframe; home said everything twice and never "now"; no hierarchy; boxes
everywhere; explanations standing in for design; skins that were finishes; a library of one ridge in five colours.

### The four concepts and the decision
| Concept | Owner's verdict |
|---|---|
| A · Day Line | **Approved.** "Feels really good." |
| B · Journal | "Too rich and overly stylized." |
| C · Instrument | "Too blocky and rigid." |
| D · Shelf | "Does not provide enough information." |

Borrow single strengths from the others (restraint, keyboard work, course art and large previews). Do not build four
layouts.

## The approved design, since Extension 1.5.0 (2026-12-30; this wins over everything below)
Approved by the owner as a preview (`design/next/`) and then carried to every page of the extension. Since 2027-01-02 it is the identity of the native apps too (owner): "The native apps", next.

- **Calm page, vivid pictures.** Text weights 400 and 500, few boxes, course names under their covers, a quiet side bar. The pictures carry the character.
- **Home names its parts.** "Today's schedule" stands above the thin line of the school day; "To do" is a list with round ticks, stars, Overdue, own tasks and a week of days. A cleaner page never costs a function.
- **The right column** is made of parts, never one thing called To do. Progress, the to-do cards, tabs and Add task follow BetterCampus's look closely, at the owner's express wish (2026-12-30), which overrides "learn, do not copy" for this column. Their logo, mascot, artwork and code are never used, and there is no streak.
- **Confetti answers finished work**, once, and never a page that loaded. It has a switch and respects reduced motion.
- **A theme is an artistic direction with artwork of its own**, never shared with another theme. Six are drawn live by the browser: Pop-up, Nocturne, Marbled, Overprint, Observatory and Stained Glass.
  No film files; they play while in sight, and stop for Reduce Motion, a hidden tab, the pause button or the student's choice. A new theme needs its own drawing, not new colours on an old one. Three good ones before fifty mediocre ones.
- **Customize is Studio**, from every page (owner, 2026-12-30: one interface, no drawer): subjects at the left, their options beside them, the student's real page at the right. Nothing is kept before Done; leaving goes back to the page it was opened from.
- **Finishing work** is one press on the circle beside it, on every screen that lists work. The row leaves, the next moves up, the message offers Undo and says that nothing was sent to Schoology. Marked work stays listed under Marked done. The mark is never shown as a submission.
- **Parts of Home** carry a small ⋯ with their own options, where they can stand, and Hide, which can be undone from its message. What a student hides is never lost: it stays listed, switched off, in Customize and in Settings, Workspace.
- In Customize, pressing a theme shows it on the whole page, pointing at one never does (owner, 2026-12-30: a page that changes under the pointer flickers); gallery pictures are still until pointed at; every part can be changed by itself. Plain words, not Inks or Backdrop.
- **The gallery is image first** (`core/gallery.js`): search, filters, favorites, loaded as it is scrolled, made for hundreds. A source of themes by others can be added there; a theme is data, never code.
- **Every old function stays.** `NexusExtension/docs/parity-1.5.0.md` is the list; `tests/e2e/parity.py` compares every control of two versions. A redesign does the same again.
- On a student's screen the extension writes American English (Colors, Favorites).

**Motion, artwork and atmosphere are part of what Nexus is** (owner, 2026-12-31), not decoration on top of it. The rules that keep them good:
- A movement answers something the student did, or is artwork. It takes under 0.3 seconds and nothing waits for it: the new state is there and usable from the first moment.
- One movement for one act. No movement with reduced motion or paused artwork. It may not raise what an idle page costs.
- Class colors follow the theme only where the student picked none, and that can be switched off.
- One way in: where the side bar stands, no other Nexus button floats over Schoology.

## The Nexus system (2027-01-02, second pass; for the Mac, Windows, iPhone, iPad and Android)
The owner reviewed the first pass: the Mac is the direction, and the rest felt like other people's versions of it. So one system, and each platform only decides how it is reached and touched.

**Every page** starts the same way: one fact in the accent, small (what day, how much is due, where it comes from), and under it the page's name, large, in the theme's own typeface. The page's tools stand at the right. No page begins with a toolbar title and nothing else.

| | Computer | Tablet | Phone |
|---|---|---|---|
| Page's name | 27 | 28 | 28 |
| Edge of a page | 36, 22 when narrow | 16-28 | 16 |
| Controls | 30-32 high | 44-48 to touch | 44-48 to touch |
| Between cards / sections | 20 / 30 | 14-16 / 18 | 8-14 / 18 |

- **Type:** the theme's heading typeface for names, its body typeface for everything else. Body 14 on a computer, 16 in the hand. What is less important is smaller and quieter, never both hidden and needed.
- **Surfaces:** the theme's panel, a hairline in its line color and its corner. In a light theme too: a card has to be seen without its shadow. The side bar wears the theme's own color for it.
- **Controls:** round, or square where the theme is. One filled button to a page. A choice of few is a trough with the chosen one lifted. A search is a round field with its glass.
- **Color means a course.** A task without one wears the accent, everywhere, the calendar too.
- **The course card** is the same on every page and platform: the cover, the grade on it in a light pill, the name in the course's color, what comes next. Courses can be large covers, small ones or a list.
- **Work** is a card with its course's edge: tick, title, course, when.
- **The day is one strip:** what is on with its picture and the minutes left, the rest beside it or under it, the whole day behind one touch. It never takes more than a fifth of a phone: what is due has to be seen without scrolling.
- **Progress** is rings, a bar for each course, or one line. The student picks it; held or in Customize. What is not filled is the course's own color at .34, a ring with nothing done yet has a full dot where it will start, and rings are .056 of the figure wide (`ProgressRings.swift` and its copies), so they read on white and on black.
- **Today belongs to the student:** six parts on every device, To do first after the day: Today's schedule, To do, Courses, Progress, Events, Projects (`HomeBlock`), shown or not and in the order they are dragged to. In the to-do list Prioritized, Overdue, Today and tomorrow, Coming up can be put away one by one (`TodoPart`). Where there is room for two columns the student can still have one. "Back to the usual layout" undoes all of it. It travels with the look. Nobody's order is changed by an update.
- **Side bar** (Mac, Windows, iPad, Android tablets), always in this order: New task; Today, Calendar; To do: Tasks, Projects, Focus; School: Inbox, Grades, Courses with each course under it; Customize and Settings at the bottom. Whole or only its symbols, as the student left it.
- **Customize is Studio beside the real page:** Themes, Today, Covers, Colors, Background, Text, Motion. Undo, redo, hold to compare, Surprise me. Cancel gives everything back; only Done keeps it.
- **The first screen** is six moving pictures and the same words on every device.
- **Movement** takes 0.15 to 0.25 seconds and answers something the student did. None with reduced motion. Pictures rest out of sight, in the background and in power saving; Windows and Android play four films at most.
- **Words:** Sign in to Schoology, I have Nexus on another device, See a sample, Customize, New task.

What stays each platform's own:

| | Getting around | Adding a task | Studio |
|---|---|---|---|
| Mac | Side bar, menus, keys | Button, key, a line in the to-do list | Beside a scaled-down window |
| Windows | Side bar, thin in a small window, Ctrl keys | Button in the side bar | Panel at the right |
| iPhone | Tab bar | Plus in the page's bar | Low sheet, page live above it |
| iPad | Side bar by the window's width; tabs when it shares the screen with another app and is narrow | In the side bar | Panel at the right, the side bar becomes symbols |
| Android | Bottom bar; side bar on a tablet | Plus in the middle of the bottom bar | Low panel; at the right on a tablet |

- **A course's page:** its cover with the name, when it meets next and how much is open, the grade as a white pill that leads to Grades, and a 3-point line in the course's color. Parts: Materials, Assignments, Grades, Updates, People. From about 760 points on, two columns: the chosen part, and beside it To do and Grade changes, unless the part says that itself.
- **Pages inside a course** (folder, discussion, assignment) begin with the same cover, lower, with the course's name over the title. An assignment: due date on the cover, what is known as small pills, one filled button (Mark done), what there is to read on the left; attachments, what was handed in, feedback and notes on the right. A phone has it in one column in that order.
- **Nothing floats over content.** What is new begins in a bar: iPhone in the page's own bar, Android in the middle of the bottom bar, Mac, Windows and tablets in the side bar or the list itself.
- **Words:** buttons say New task, New event. Only the line one types into says Add a task, like “essay Friday”. I have Nexus on another device; See a sample; People, never Members.

Still uneven: a phone keeps Grades beside Materials until the student pins other parts, as its bar has room for two. Each platform keeps its own capitals (Mark Done on a Mac).

## Worlds: the direction of 2026-12-29 (the approved design above wins where they differ)
The owner: Nexus had function and no personality, felt generic, and seemed made for people who like settings. Simple is not the same as having character, and easy is not the
same as having little to change. A new student should enjoy it without touching anything; somebody else should be able to spend an hour on it.

**Nexus turns the school day into a place, and the student decides what kind of place it is.**

- **A theme is a world:** its own family of pictures, its own typeface, shapes and materials. A theme that only changes colours is not finished.
- **Every course wears a picture of the world, each a different one.** It is worked out on every device (`NexusWorlds`, `Worlds` in Shared, examples in `Contracts/worlds.json`) and never
  stored or sent. Another world brings other pictures; a cover the student chose always stays.
- **Finished first.** Every world is complete when it is picked. "Make it yours" is beside the page, not in Settings: worlds, covers, colour, type, shape, layout and backdrop, each change
  seen on the student's own page at once, with Undo, Redo, Discard and Save.
- **One honest sentence** opens Home: what today asks and nothing else ("One thing today, then you're free."). No praise, no scolding, no exclamation marks, never a fact Nexus has not read.
- **The Day Line stays the signature.** The mark is an N whose right stem is the pin on that line, with its dot at now (`Artwork/shapes.py`; the same in every product, on the website, in every app icon of the Classic and Mono shelves).
- **No mascot, no companions, no points, streaks or rewards** (owner, 2026-12-29). Character comes from the pictures, the type, the words, the motion and the care in small things. It may be
  looked at again much later, if it makes sense then.
- **Course pictures play while they are in sight** (owner, 2026-12-29), and rest scrolled away, in a hidden tab, with Reduce Motion or with "Never". "When pointed at" remains a choice.
- **A background never comes with a theme.** It is a choice of its own, off until switched on.
- **Devices may look different.** Theme and course pictures each have a switch "same on all my devices"; brought together again, Nexus asks whose look to keep, and only if they differ (`docs/sync.md`).
- Five typefaces travel with Nexus, all under the SIL Open Font License: Bricolage Grotesque, Nunito, Fraunces, Space Grotesk, Pixelify Sans. They are for titles and worlds; long text
  stays in a face made for reading. Nothing is fetched.
- The website is the same place: picking a world there changes the page.

## Principles added in V1.3.8 (these win over anything older below)
The owner used 1.3.7 and found it looked like a wireframe and had become less useful. Vorssaint (a macOS utility app)
was studied for how depth and polish can coexist; ideas only, none of its code, art or wording.

- **Usefulness before minimalism.** Never remove a useful view of the student's work to make a screen calmer.
- **Quiet is not empty.** Aim for the density of a good workspace: a screen at a normal size should be working.
- **Repetition with a different job is fine.** A task on its course card answers "what is this course asking?"; the same
  task in To do answers "what do I do next?". Both must agree the moment either changes. What stays banned is saying the
  same thing twice for the same purpose.
- **Surfaces, not hairlines.** Sections are panels on a ground that differs from them. Pure black belongs to Midnight only.
- **Personalisation is visible.** A course has a picture by default, and the student's own always replaces it.
- **Modular.** Tools and Home panels can be switched off in Settings, Workspace. Off hides; it never deletes. A new tool
  arrives as something with a name, an icon, one sentence and a switch.
- **Interaction counts as much as the screenshot.** Hover, press and completion respond; controls sit where the thing is.
- **Sparse data is a real state.** A quiet week, one assignment, no timetable or no grades must still look finished.
- Columns flow on their own. Nothing in one column may push content in the other down.
- What the student picked stays picked. What Nexus picks follows the world (see Worlds).
- One product: the same panel, row and card look and behave the same on every screen and in both layouts.

## 2. The signature: the Day Line
The school day as one horizontal line in course colours, with a now-marker and the time left. Blocks are periods from the
imported timetable; widths are durations; dashed blocks are lunch and breaks.

- With a timetable it leads Home, above the work. Without one, Home leads with To do and a small seven-day view; no empty
  timetable scaffolding. The offer to import is one quiet chip.
- "Courses First" is the other layout: course cards lead, the same panels sit beside them. People who already had Nexus
  keep their choice; new installs start on the Day Line. Layout is separate from theme.

## 3. Identity and layout
- **Prioritized** leads To do, Assignments and a course's card in every product: a gold star at the end of a row, set and taken off by
  one press. Starred work is listed there and not again below, keeps its date, course and Overdue word, and leaves when it is done or handed in.
  The star stays until it is taken off. The gold is chosen per theme to reach 3:1; the word "Prioritized" always stands with it.
- **Grades can be covered.** One eye (Home, Grades) covers every grade and GPA in Nexus on this device until pressed again. It is about who
  can see the screen: reading, history and sharing are other switches and never change with it. Covered is `•••`, never an empty place.
- **Home panels can be moved** (Settings, Workspace) up, down and to the other column. The standard places are kept for whoever never moves one.
- **Home panels** (`ui/views-today.js`): header with today's date and a line of facts you can click; school day; **To do**
  (every unfinished assignment, grouped Missing or overdue, Today, Tomorrow, This week, Later); Next 7 days; Grades;
  Courses. Both layouts are built from these.
- **One job per screen.** Home: what is going on and what to do. Courses: get into a course. Assignments: everything owed.
  Grades: standing and change. Appearance: make it yours. Workspace: choose your tools.
- Panels and course cards are the only boxes. Never a box in a box.
- Course configuration lives in contextual controls (the card's menu).
- Side navigation is grouped (Academics, Tools, Nexus) with an icon tile per screen, the open one filled with the accent,
  and the number of unfinished items beside Assignments. It becomes a row below 760px. Content is capped at about 1180px.
- Command or Control K opens Search.

## 4. Type, space, colour
- System sans for reading, a world's own face for titles (packaged, no remote fonts). Page title about 1.85em; panel titles 1em semibold; body 14px; meta .82em, muted.
- One large light-weight number where time or standing matters (time left, GPA), tabular.
- Tabular numerals for every time and grade.
- Space steps: 4, 8, 12, 16, 24, 36, 56px.
- Default light: ground `#f2f2ef`, panels white. Default dark: ground `#161719`, panels `#202226`.
- The default accent is Nexus iris (`#5550d6` / `#9b97ff`). It marks actions, today and where you are.
- **Course colour means "which course".** A status always has a word as well.
- Line icons, one set, in navigation, controls and tool rows.

## 5. Components
- **Panel** (`.panel` with `.sechead`), **fact chip** (`.fact`), **task row** (`li.wrow`: tick, title, course, when),
  **day strip** (`.dayline`), **seven days** (`.weekline`), **grade row** (name, sparkline, official value).
- **Course card** (`.ccard`): cover, name, grade, up to two next tasks on one line each, Materials, Work, Grades.
  Without a picture of the student's it shows one from the world, a different one for each course, moving while in sight; "colour lines" is the
  other choice.
- **Switch row** (`.toolrow`) in Workspace.
- **Popover menu** for course options; **dialog** for the cover editor; Undo after completion.
- **Gallery** (themes, artwork; owner, 2026-12-28): the pictures are the screen. One bar above them: search, one row of filters that slides, shuffle. No
  second row of filters, no counts, no "show the library" step. A theme is always shown as a miniature of itself, never as an accent colour with a name.
- **Grade history**: steps, not slopes, since a grade holds until the next reading; dotted from the last change to the last time it was checked. Nothing is drawn where nothing was read.
- **Quick Appearance panel** (on Schoology's own pages): the same theme gallery, small, and under it only what is changed often, one line each: accent, when covers move, menu, size.
- **Cover picker**: the gallery fills the dialog; beside it the course's own card, playing, moved by dragging it. Uploads stand in the same gallery ("Mine").

## 6. Motion and feedback
Press 90ms, hover 120ms, popover 160ms, view 180ms, theme 240ms; progress moves linearly. Everything stops with
"reduce motion". Update in place (the minute tick changes text and widths, it does not rebuild the screen). Keep scroll
position. Every action shows its result; completion can be undone. No delay added for effect.

## 7. States
Before school, in class, passing, lunch or break, after school, evening, weekend, holiday, no classes, incomplete or
unreadable timetable, no timetable. After school, look ahead to coming work and the next school day in the file; never a
faded, empty line. Every screen has loading, empty, offline and error designs. Saved data shows first. Errors are plain:
what happened, what you are seeing instead, what to do.

## 8. Academic accuracy
- Never invent a time, room, period, deadline, grade, percentage, score or piece of advice.
- An assignment is **not** due "during" a class because it belongs to that course.
- Official grades come first and say their source; calculated values say Nexus calculated them; a letter-only grade stays
  a letter.
- History is drawn from recorded readings only, as steps.

## 9. Themes and personalisation
Order of layers: base, theme, the student's changes, course choices. A theme may change type, materials, controls,
navigation treatment, spacing and composition; it never changes what data is shown or where actions lead.

- Featured: Nexus Light and Dark (the default, to be excellent first), Midnight (true black, thin outlines), Paper (ruled,
  serif, small caps), Terminal (monospace, hatched blocks, no pretend commands), Retro (menu bar and windows, original
  drawing), plus System and the student's own.
- Every preset is in the one gallery and keeps working. Theme ids, overrides and saved themes are never removed or
  replaced.
- Feature a theme only when it is art-directed on every main screen; a colour swap is not a featured theme.
- Appearance shows a live preview of a real screen, marked as a sample, and applies only when asked.

## 10. Pictures and media
- Labels say what a thing is: **GIF** (a real GIF file), **pattern** (SVG drawn by the extension), still picture.
  Colour versions are one entry, never counted as separate artworks.
- Packaged: 58 original pixel-art GIF loops (`scripts/pixel-art.py`) and 34 patterns.
- Online: 30 public-domain or CC0 items on Wikimedia Commons, licence checked per item, credited, loaded only after the
  student allows pictures from the internet, without a referrer. Only the address is kept.
- Add only work that is original, public domain or clearly licensed for this use. Never scrape; never infer permission.
  A new media host, key, account or payment needs the owner's decision first.
- **Where pictures are chosen, every one in sight plays** (owner, 2026-12-28); scrolled away, in a hidden tab, behind another app, with Reduce Motion or "Never" it
  is a still. A device plays only as many films as it can decode; the rest wait as stills.
- Cards play while in sight, a student's own GIF too (see Worlds; the rule "one picture at a time" of 2026-12-26 is gone). The file itself is never changed.
- Nothing sits on a picture that could sit beside it: a course's icon stands by its name. A picture opens its card, with nothing above it.
- The focus timer is not on Today. It is reached from work, a link, a Shortcut or the menu, and its moving background is off until chosen.
- A long list of choices is searched, not scrolled (time zones: a few likely ones, then city, state, country, abbreviation or offset).
- Text never sits on a busy picture without a solid ground.

## 11. Accessibility
Keyboard reaches every action with a visible focus; controls have names; hover-only controls also appear on focus and on
touch; contrast is checked per theme; forced-colors keeps borders and selection; layouts hold at 200% zoom and narrow
widths; nothing depends on colour or motion alone.

## 12. Words
Short, human, specific. Explain once, on demand, not as a permanent note on a daily screen. No robotic or cheering
language.

## 13. Anti-patterns
Generic dashboard tiles; nested containers; a badge or button for every fact; the same thing said twice for the same
purpose; hiding useful information to look minimal; a large empty grid standing in for content; giant headings over little
content; decorative icons; meaningless rings and gauges; gradients and blur by habit; large settings forms on content
screens; finishes passed off as themes; padding a count with colour variants; an assignment attached to a class period.

## 14. Quality bar
Compare real screenshots with the approved direction: default and every featured theme, both layouts, a busy week, a
sparse week and an empty install, with and without a timetable, school day and weekend, narrow window, reduced motion,
keyboard. Passing tests is not evidence of good design. If a
screen is worse than the prototype, it is not finished.

## Calendar and schedule (V1.4)
- Three kinds of thing, never mixed: Schoology deadlines (hollow marker, read-only), the school day (quiet blocks behind),
  your own events (filled, draggable). Colour still means a course; own events use their kind's colour, not a course's.
- The grid is the product: a month that fills the window, a week and day with a time column that opens on the first
  class or event, not at midnight, and an agenda that lists only days that have something.
- Setting up is one page, top to bottom: shape, periods and classes, times, days off, terms. Every field saves as it is
  changed. Starters are blank skeletons, never a school's timetable. No timetable is ever required.
- Quick add is a single line at the bottom with "More options"; drag moves in 15-minute steps; every change offers Undo.
- Not in the calendar: estimated durations, suggested study time, automatic plans.
- Since V1.4.4: work due at a time is also marked in the hours, its top edge on the minute; work due at 23:59 is only listed above them. Desk's
  month leaves classes out of its cells and lists the chosen day beside it. Clicking work shows it with its tick; nothing opens a new screen by itself.

## Nexus Desk (V1.4.3)

Desk is native first: it follows the Mac (system materials, sidebar, controls, Settings window with ⌘,) and the Day Line is its signature.
A theme changes how it feels, not what it says: the same information in the same places, drawn with the theme's own skin.

- **One job per screen, no duplicated information.** Today points to Needs attention rather than repeating it; the sidebar count and
  the page subtitle say what the count is made of; a missing description or an empty project says nothing instead of a placeholder.
- **A skin is a set of treatments, not a tint.** Panels are cards, a hairline rule, a window (heavy line, hard shadow, striped
  title bar) or a bracket outline; titles are plain, uppercase, small caps, command (`## `) or a title bar; the selected row is a
  pill, a bar or inverse video. Square skins stay square whatever the radius says. Glass uses real material blur.
- **Colour still means a course.** A theme never recolours a course or changes data; the course colour is the only strong colour on a panel.
- **Legibility is a rule, tested:** text 4.5:1, quiet text 3:1 on both the page and its panels, the sidebar's text and quiet text on the
  sidebar colour, for every built-in theme (`ThemeContrastTests`). A coloured sidebar never borrows the page's quiet colour.
- **Backgrounds never fight the content.** Opacity and blur come from the theme; a texture is drawn once and never animated; an
  animated picture stops when Desk is in the background or the Mac asks for reduced motion; covers and the background never cost
  anything while nobody is looking.
- **Native adaptation over literal translation.** Where a web effect would look worse on a Mac (a CSS stripe, a CSS blur), Desk
  draws the intent with native means. The shared token table (`Contracts/theme-tokens.json`) is the contract; both products clamp to it.
- **The sidebar is its own system.** It does not take the reading boost: navigation type stays at the Mac's compact sizes
  (`DeskTheme.nav`, 12.5 rows, 10 caps headings), rows are 29 high with each section's symbol in a small tile; the selected row is a 16% tint with its tile filled in the
  accent (bar or inverse video where the skin says so), and a course shows a small still of its picture, edged in its colour. Order: the Nexus mark and name; Today, Schedule, Calendar; Work; one Courses heading that folds the list, with an
  "All" link to the overview; course rows with no indent, right-aligned counts and the full name as a tooltip. The
  class that is on, or today's next one, is a picture card above the footer, everywhere but on Today, which says it larger. The
  footer is one bar: a status dot (green synced, amber idle, grey not connected) with one short word, Settings and collapse; the
  timestamp lives in the tooltip. Width is resizable 188-300 (compact 60: symbols, a picture per course, a red dot for overdue).
  Native Nexus Light and Dark use the system sidebar material; other skins colour it themselves; no extra glass is added.
- **Say it once.** Reassurance and how-it-works prose does not sit under controls. How data is handled (local storage, one-way grades,
  what-ifs and themes never touching Schoology, linked pictures, backups) is stated in one place per product: Settings › Data and
  privacy in the extension, Settings › Data in Desk. Elsewhere text exists only to label a value, explain an empty or error state, warn
  before something destructive, or disclose a consent choice in one short line.
- **Room to read.** Desk's type is Mac-large, not Mac-compact: every size is scaled by `DeskFonts.boost` (1.14) on top of the user's
  text scale, panels pad 20, rows breathe (10 / `gap(8)`), the content column and Today's rail are wider. This is Desk-only: the shared
  token defaults in `Contracts/theme-tokens.json` do not change.
- **An empty screen is a finished state, not a blank one.** With nothing due, Today says "You're clear for today", names the next
  thing and where it is due, and offers one way on; the page subtitle never repeats it. Empty lists use the same larger treatment.
- **Connecting is one button.** In the extension, Settings › Nexus Desk shows one **Connect** card (with the optional grades
  choice) until connected, then one status line with Sync now and Disconnect. Permission, link, check, preview, link and first sync
  are steps the button takes; it stops only when connecting would remove marks made here, or the app cannot be reached.
- **Verification is rendered:** every theme is looked at on Today, Projects and Needs attention, wide and narrow, before a change ships.

## 15. Other platforms
Keep the sentence, the Day Line, course colours and the truth rules. Desk: native sidebar and type, the current class in
the menu bar, the Day Line turned upright for a week view. Phone and glances: the current block, minutes left, next item.
None of those are built yet.

## Desk refinement, V1.4.3 final (design scope frozen)
- A course's picture is the course's face: behind the Today lead, on the Day Line's class that is on, as tiles in the Courses panel, on its header, in the
  clear-day state. One picture per area, never repeated within a panel; small surfaces stay a still until pointed at.
- Fun is feedback, not decoration: completion bounces and taps the trackpad, covers lift and move on hover, the Day Line previews a course on hover.
- Today's content has a readable maximum width; extra window width is margin, not stretched rows.

## Desk, V1.4.3.1
- **Links go where the student said.** Settings › Browser & Links: the Mac's default browser, or one named Chrome profile. With a profile chosen
  and unavailable, nothing opens elsewhere without asking.
- **A skin with a strong page colour keeps lists on panels** (Retro and other window skins): the Day Line, capture line and feed sections each sit
  on a window.
- **Status colours are legibility-adjusted per theme** (at least 3:1 on the page and panels); the hue stays the theme's.
- A help mark is a button that says its words when pressed, never only on hover.

## Nexus Mobile (alpha)
- **Four tabs: Today, Tasks, Calendar, Courses.** Settings is a button on Today. Not a smaller Desk: one column, one job per tab, the thumb's reach first.
- **The Day Line stands up.** Today runs top to bottom in course colours, opened at now: the class you are in shows its picture and the one large number, minutes
  left. What is over folds into one line. A class with work due today says so beside its room. The day's name stands beside the buttons, not in a row below them. When travelling, times are the school's and the screen says so.
- **A row is the same everywhere:** tick, title, course, when. Touch opens it, holding it offers the rest, and every change that hides something offers Undo.
- **A heading that names the day is not repeated in its rows.** Gray means no course; a task never borrows a course's colour.
- **Pictures move only where one leads the screen**, and never with Reduce Motion or in Low Power Mode.
- **The largest text size changes the layout, not just the type:** times go above titles, columns become rows. Lists of due work shrink to one line when the phone is on its side.
- **A tried grade is never mistaken for a real one:** the figure says "What if", tried letters take the warning colour, and one touch goes back.
- **Enhanced Schoology** is the extension's design with a bar at the bottom. It adds no look of its own.
- **A course is a place, not a summary (0.7.0).** Picture, name and grade, then a bar that stays: Materials, Grades, what the student pinned, More. Materials keeps the school's folders, order and folder colours; what is due next stands above it, three rows at most.
  Grades has the figure, the categories with every score, the teacher's words under the score they belong to, what-if and history in one page. What Nexus does not draw opens as Schoology's page inside the app, never outside it.
- **The course's picture reaches up behind the buttons** and fades there; with Reduce Transparency iOS draws a solid bar, and the picture starts below it.
- **Search where one looks:** Courses finds files, links and folders, Tasks finds everything. Each says where it lies; the start of a word counts before its middle.
- **Say what is missing.** A row Nexus cannot read is counted and leads to the page; a text the list cut says so until the whole is there; a page from earlier says from when.
- **Problems are one line on Today**, with what is still true and the one thing to do. What was read before is always there.
