# Chrome Web Store listing (ready to paste; nothing has been submitted)

Checked against the store's live rules on 2026-12-31 (`release-checklist.md`). Read them again in the week of submission.

| Field | Value |
|---|---|
| Name (from the manifest) | **Nexus for School** |
| Brand, in pictures and inside | Nexus |
| Version | 1.5.0 |
| Summary (from the manifest, at most 132 characters) | See your classes, homework and grades on one page in Schoology, and change how it looks. What it reads stays in your browser. |
| Category | Education |
| Language | English |
| Price | Free, no purchases inside |
| Visibility | Public, all regions |
| Mature content | No |
| Homepage, support, privacy policy | at the end |

**Single purpose:** Show a student their own Schoology courses, assignments and grades more clearly, on the Schoology pages they already use.

## Description

Nexus makes Schoology nicer to use. You get your classes, what's due and your grades all on one page, and you can change pretty much everything about how it looks. It works on your school's normal Schoology site, with the sign-in you already have.

YOUR DAY
• Your classes, what's due and what's late on one page
• A calendar with school days, days off and your own events
• Search for your assignments, courses, files, notes and bookmarks
• A list of the Schoology pages you opened last, so you can get back to them (it doesn't see any other website)

YOUR GRADES
• Your grades the way your school reports them
• A graph of how your grades change, if you want it to keep one
• Put in a score to see what it would do to your grade or GPA (these are estimates)
• An eye button that hides all your grades when someone's next to you

HOW IT LOOKS
• Lots of themes, and moving pictures for your classes
• Use your own pictures, colors and fonts
• You can keep the normal Schoology layout and only change the colors, or go back to the original page whenever you want

YOUR INFO
• It shows you what it wants to read, and doesn't read anything until you agree
• What it reads stays in your browser, encrypted. There's no Nexus account, ads or analytics
• If you find a bug or have an idea you can write to me from inside Nexus. You see everything that gets sent, and it only sends when you press Send
• You can save everything to a backup file, with a password if you want

GOOD TO KNOW
• It works on addresses that end in schoology.com, in English. Schools set things up differently and I haven't been able to test all of them.
• The grade on Schoology is always the real one.
• It can't turn in your work or change anything on Schoology. Checking something off in Nexus is only for you.
• If you have another extension that changes how Schoology looks, turn that one off first.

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
Support address: `nexusdesk.dev@gmail.com`. Homepage: `https://nexus-for-school.pages.dev/`. Support page: `https://nexus-for-school.pages.dev/support`. Privacy policy: `https://nexus-for-school.pages.dev/privacy`. All three are live. Still the owner's: the developer account. See `release-checklist.md`.
