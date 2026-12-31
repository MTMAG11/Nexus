# Chrome Web Store listing (ready to paste; nothing has been submitted)

Checked against the store's live rules on 2026-12-31 (`release-checklist.md`). Read them again in the week of submission.

| Field | Value |
|---|---|
| Name (from the manifest) | **Nexus for School** |
| Brand, in pictures and inside | Nexus |
| Version | 1.5.0 |
| Summary (from the manifest, at most 132 characters) | Grades, assignments, notes and a customizable look for Schoology. What it reads stays in your browser. |
| Category | Education |
| Language | English |
| Price | Free, no purchases inside |
| Visibility | Public, all regions |
| Mature content | No |
| Homepage, support, privacy policy | the owner's: see the end |

**Single purpose:** Show a student their own Schoology courses, assignments and grades more clearly, on the Schoology pages they already use.

## Description

Nexus makes Schoology clearer and lets you make it yours. It works on your school's own pages, with the sign-in you already have.

SEE YOUR DAY
• Your classes, what is due and what is late, in one place
• A calendar for school days, days off and your own events
• Search over your assignments, courses, files, notes and bookmarks
• The courses and assignments you opened recently, one press away

KNOW WHERE YOU STAND
• Your course and grading-period grades as your school reports them; letter grades stay letters
• A history of your grades, kept from the day you start, if you want one
• GPA and what-if scores, always marked as estimates
• One press of the eye hides every grade while others can see your screen

MAKE IT YOURS
• Three looks: Classic (the page as it is), Enhanced (your theme), Redesigned (a new home page). The original page is always one press away.
• Themes, moving pictures for your courses, and your own pictures and colors

PRIVATE
• Nexus shows you what it would read, and reads nothing until you agree
• What it reads stays in your browser, encrypted. No Nexus account, no ads, no analytics
• Found a bug or have an idea? Write to us inside Nexus. You see everything that is sent, and only when you press Send
• It never hands in work and changes nothing at your school
• Save everything to a file whenever you like, locked with a password if you want

GOOD TO KNOW
• For addresses ending in schoology.com, in English. Schools set their pages up differently, and it has not been tried with every school.
• The grade your school shows is the official one.
• Turn off other extensions that restyle the same pages: two at once overlap.
• Marking work as done is your own note. It does not hand anything in.

Nexus for School is an independent project. It is not affiliated with, endorsed by or sponsored by Schoology or PowerSchool. Schoology and PowerSchool are trademarks of their owners, named here only to say what Nexus works with.

## Pictures
Made by `python3 -I -B tests/store_shots.py store/images` from the extension's own code and an invented school.

| File | Size | Shows |
|---|---|---|
| `1-home.png` | 1280 x 800 | the home page |
| `2-studio.png` | 1280 x 800 | choosing a theme with the page beside it |
| `3-grades.png` | 1280 x 800 | the history of a grade |
| `4-calendar.png` | 1280 x 800 | the school week |
| `5-courses.png` | 1280 x 800 | the courses, in a pixel theme |
| `tile-small.png` | 440 x 280 | search results and category pages |
| `tile-marquee.png` | 1400 x 560 | only used if the store features it |
| `icon128.png` | 128 x 128 | the icon, 96 wide with room around it as the store asks. `package.sh --store` puts it into the package |

## Test instructions for the reviewer
Nexus works on pages of a school's Schoology (`https://*.schoology.com`), which need an account that only a school gives out. We cannot hand out a student's sign-in. Without one you can see:
1. The toolbar button opens Nexus's own page. The first screen says what would be read, and nothing is read until "Agree and continue".
2. After agreeing, Settings, Studio (themes, covers, layout), the calendar, the GPA calculator and Data and privacy work without Schoology.
3. The demo on our website is the same code with an invented student.
4. Feedback in the side bar, or Settings › About and feedback, is the only thing that sends anything to us. It works without Schoology.
With a Schoology account: open its home page. Nexus shows the courses and reads them in the background. "Show original Schoology" in Settings, Appearance shows Schoology's own page again.

## Only the owner can fill in
Support address: `nexusdesk.dev@gmail.com`. Homepage: `https://nexus-for-school.pages.dev/`. Privacy policy: `https://nexus-for-school.pages.dev/privacy.html`. Both addresses work once the website is up. Still the owner's: the developer account. See `release-checklist.md`.
