# Nexus Extension beta: how to install and test

Thanks for trying Nexus Extension. It changes how Schoology looks and adds a few tools (a course dashboard, search,
assignments, grade calculators, notes and bookmarks). **You do not need the Nexus Desk Mac app, an account or a login
of any kind.** Everything stays inside your own Chrome on your own computer.

## Install (about 2 minutes)

1. Download the ZIP file you were sent and **extract it** (double-click it on a Mac; right-click, Extract All on Windows).
   You should get a folder that has a file called `manifest.json` directly inside it.
2. Open Chrome and go to `chrome://extensions` (type it in the address bar).
3. Turn on **Developer mode** (top right). If you cannot find the switch, your school or computer does not allow it.
   Please do not try to get around that. Ask whoever manages the computer, or test on a personal computer.
4. Click **Load unpacked**.
5. Choose the extracted folder (the one that contains `manifest.json`) and click Select.
6. Open your Schoology home page. A short welcome tour appears. Go through it, or skip it.
7. Pin the extension if you like: the puzzle-piece icon in Chrome, then the pin next to Nexus Extension.

Chrome may remind you at startup that a "developer mode" extension is installed. That is normal for this kind of install.

Use Nexus Extension for a few days as you normally use Schoology.

## The three looks

- **Classic**: Schoology as your school made it, plus a small Nexus button.
- **Enhanced**: Schoology's own layout with your theme and rounded corners.
- **Redesigned**: a dashboard of course cards with a side rail (Dashboard, **Activity**, Courses, Calendar, Assignments,
  Grades, Search, Appearance, Settings, Original). Activity is Schoology's normal feed.

Change the look, theme and colours any time with the **Appearance** button, or from the toolbar icon.

## If something looks wrong

- Click **Original** in the side rail (or "Show original Schoology on this tab" in the toolbar popup). That puts Schoology
  back exactly as it was on that tab.
- To pause Nexus everywhere: toolbar icon, then tick **Turn Nexus off everywhere**.
- To remove it: `chrome://extensions`, then **Remove** on Nexus Extension. Removing it also deletes what it saved.
- Tests and assignment submission pages are never changed by Nexus.

## Reporting a bug (please keep it private)

Send the person who gave you the ZIP:

- What you did, what you expected, and what happened instead.
- Which look you were using (Classic, Enhanced, Redesigned) and which page (for example "a course page").
- Your Chrome version (`chrome://settings/help`) and whether it is Windows, Mac or a Chromebook.
- A screenshot only if you have **covered up names, grades and anything personal**.

**Never send** your password, anything copied from the address bar that contains a long code, grades, other students'
names, or your Schoology feed address.

## What Nexus does with your information

It reads pages you already have open or can open in Schoology, saves them in your browser, and shows them back to you.
It does not send anything to the people who made it or to anyone else. There are no accounts and no analytics. See
`docs/security-and-privacy.md` for the details.

## Updating to a newer build (keeps your settings)

Replacing a file in Google Drive does **not** update Chrome. To update:

1. Download and extract the new ZIP. Open `chrome://extensions` and note the folder Nexus is loaded from (under the
   extension, "Details" shows its location; or just remember where you extracted it).
2. Easiest: delete the contents of that **same folder** and put the new files in it (so `manifest.json` is directly inside),
   then click the circular **reload** arrow on the Nexus Extension card. Your themes, covers, notes and bookmarks stay,
   because the extension keeps the same identity.
3. Do **not** click Remove: that deletes everything Nexus saved.
4. If you load the new files from a different folder, Chrome treats it as a second copy: remove the old one only after
   you have copied anything you need (Settings › Data and privacy › Export).

After an update a small "What's new" note appears once on the dashboard. Dismiss it; it does not come back.

## Pictures from the internet (new in 1.0.3)

On a course card press the camera, then paste a link to a picture or GIF. Nexus asks before loading anything from the
internet, because the website that hosts the picture can see your internet address. Use the address of the picture itself
(right-click the GIF, "Copy Image Address"), not the address of the page it is on. The Giphy "share" page, for example,
will not work, and Nexus will tell you what to do. If a link will not load, choose the file instead.

Settings › About has **Copy diagnostic information** for bug reports (version, browser, which features are on; no names,
grades, notes or addresses; nothing is sent anywhere).

## What is new in 1.2.0

1. **Grades** (left rail) now holds Overview, Courses, GPA, History and Scales. GPA is a tab there.
2. Open a course in Grades. Type the grade you see in Schoology (a letter, a percentage or both) and press **Save official grade**.
   Nexus does not read it by itself yet, and says so.
3. A course that only shows letters is kept as letters. Nexus will not invent a percentage for it.
4. In **GPA**, weighted GPA is off. Turn it on under "Weighting, credits and periods" only if your school uses it.
5. **History** is off by default. Turn it on to keep a private graph of grades you save.
6. On the dashboard, the **⋯** menu is in the upper right of each card. Tick the box beside an upcoming assignment to mark it done here
   (it never submits anything). Settings › Appearance › Course cards changes cover height and shows or hides course codes.
7. After updating, replace the files in the same folder and press the reload arrow on `chrome://extensions`. Never press Remove.

## Faster first start (new in 1.1.0)

1. After updating (see "Updating to a newer build"), open your Schoology home page. Within a couple of seconds the Nexus button appears.
2. Open **Nexus › Dashboard**. Your **course cards should appear within about 10 to 30 seconds**, followed by upcoming work. You do not
   have to press Refresh the first time.
3. Keep using Schoology. The line at the top says what Nexus is doing, for example "Reading upcoming work · 2 of 7 courses". Later it
   may say "Older materials are being indexed in the background". That is slow and gentle on purpose; you can **Pause** it.
4. The **refresh button** only checks recent work. A **Full scan** (More) still exists but is slow.
5. It never says "Up to date". It says when Schoology was last checked, and "Showing saved information" if that was long ago.

If the cards take longer than a minute, press **Try again** on the progress line. If it still hangs, go to Settings › About › **Copy
diagnostic information** and send it to me. It contains counts and timings only (no names, grades or addresses). If your school signs
you out, Nexus says "Sign in to Schoology" and stops asking; it never asks for your password.

You can turn the automatic start off in Settings (“Look for courses and recent work when Schoology opens”).
