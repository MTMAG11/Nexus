# Can a student do without the official Schoology app?

What a student can do on Schoology, and how Nexus One (iPhone) does it. Written 2026-12-27 against 40 pages of one real school, looked at for their
structure only, and against the invented school in `NexusMobile/lab`. The test: **a student removes the official app and loses nothing of a normal school day.**

- **Native**: drawn by Nexus, readable without a signal once read.
- **In Nexus**: Schoology's own page, signed in, fitted to the phone and redesigned by the extension, inside the app.
- **Not here**: cannot be done in Nexus, and why.

| | How | Said honestly |
|---|---|---|
| **Courses** | Native: list, pictures, next class, grade | |
| A class that goes on under a new number in the second semester | The new section's materials and grades; the earlier one in the course's menu | Recognised when name and section label are the same; otherwise it is a course of its own |
| Materials: folders at every depth, in the school's order and colours | Native | A row Nexus does not know is counted ("1 more on Schoology") and leads to the page. Never dropped in silence |
| Files | Native: Quick Look, share, save | Only once opened are they on the phone |
| Links | Lead straight to their place; the school's Google documents open in Nexus, with the school's account | The Google apps often have one's own account and then refuse. The compass at the top still opens the browser or the app. Changing a document is better done there |
| Pages, albums, web packages | In Nexus | |
| External tools (LTI) and course apps | In Nexus | Whether a tool allows itself inside another app is the tool's choice; the button at the top opens it in the browser |
| **Assignments**: text, due date, files, score, what was handed in | Native | Schoology's lists cut long texts; the whole is taken from the assignment's page. If that is not possible it says so, with a button to read all |
| Handing in, again too: file, text, drive | In Nexus, one touch from the assignment | **Never tried with real work, on purpose.** At the invented school only opening the page was tried |
| **Tests and quizzes** | In Nexus | Nothing about a test is read, kept or changed. One that asks for a locked browser needs that browser; Nexus does not go round it |
| **Discussions** | In Nexus | Posting never tried at the real school |
| **Grades**: periods, categories with weights, every score, teacher's comment, excused, missing | Native, with recorded history and what-if | Comments stay on this phone: not shared, not in the extension |
| Rubrics | Native says there is one; its levels in Nexus | |
| Mastery | In Nexus, where the school has it | |
| **Updates** of a course, files in them, earlier ones | Native | Polls, comments and pictures in Nexus, one touch from the post; links inside the text are listed under it (0.7.3: both were left out without a word before) |
| Members, and writing to one | Native list; the message in Nexus | |
| Course information, attendance and anything else a school switches on | In Nexus: the course's own menu is read, so it is always the school's | The school looked at shows no attendance |
| **Messages**, **notifications**, **groups**, resources, profile, recent activity, Schoology's calendar | In Nexus, from the Schoology tab's menu | |
| Calendar and what is due | Native | |
| Account settings, joining a course by code | In Nexus: "Schoology's own menu" | |
| Search | Native: from Courses for files, links, pages and folders of every course, with where they lie; from Tasks for those and all work, notes and events. Schoology's own in its menu | Finds what was read; a folder nobody has read yet is not in it |
| **Push notifications** the moment a teacher acts | **Not here** | Only Schoology's servers can send them, and only to their app. Nexus reads when opened and now and then in the background, when iOS allows, and reminds of what is due. For messages: Schoology can send e-mail (Account settings › Notifications) |
| Parent accounts, teaching | Not here | Not what Nexus is for |

## What this means

Everything in a normal day is reachable. Two things still speak for keeping the official app a while: **immediate push**, which nobody else can offer, and that **handing in has
never been done with real work** through Nexus. The first piece of real work handed in should be one that is not urgent, and looked up afterwards ("Handed in" on the assignment).

## How the pages are read

`App/Readers/course.js` turns a page into data and does nothing else; `page.js` asks for one page in the student's own session; `CoursePages.swift` keeps each as last read, in the
account's own folder (never in a backup: it can be read again). A whole reading keeps every folder it passes, so nothing is asked for twice. A page is kept only when it names the account that asked (a part of a page that names
nobody is checked against the school's first page), when that account is still open, and, for grades, when the permission it was asked under still holds. Pages younger than five minutes are not
asked for again; pulling down does. Turning grades off removes the kept grade pages.
Sections pinned beside Materials and Grades are `Preferences.courseSections`: in backups, the same for every course.
