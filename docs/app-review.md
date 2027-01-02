# A way for App Store reviewers to see the app

Nothing has been submitted. Apple's rules read on 2026-12-28 (guidelines 2.1 and 5.2.2): an app with a sign-in needs a working demo account, **or**, when there are legal or security reasons against one, a built-in demo mode that shows everything, **approved by Apple beforehand**.

## What there is
"See a sample" on the first screen opens an invented student without any sign-in: today, tasks, calendar, courses with pages, grades, feedback, themes, focus timer, widgets, reminders, backups. It works offline and is in the released app, not only in test builds.
What it cannot show is the **Schoology tab**, which then says that the sample student has no school to open, and the reading of a real school.

## Ways to show the rest
| | What | Cost | Weak point |
|---|---|---|---|
| A | **A real Schoology account of an invented student**, in a course made for it | an account and a course, which the owner has to set up, or a teacher at the school | must stay valid through review; whether individuals can still open one was not tried. Never the owner's own or a classmate's account |
| B | **An invented school inside the app** for the Schoology tab: the pages of `NexusMobile/lab`, served by the app itself | two or three days, and it must be kept working | Apple has to approve a demo mode first. It is new product code, so not started |
| C | A film of the app with a real school | an hour | an addition, never enough by itself; private data has to be kept out |

**Recommendation:** A with the sample student and C beside it. B only if A turns out impossible, after asking Apple.

## Text for the reviewer (draft)
> Nexus shows students their own Schoology courses, work and grades. To look around without an account: on the first screen choose "See a sample".
> To see it with Schoology: Connect Schoology, search for [demo school], sign in with the account given above, answer Yes to the question about grades. The Schoology tab then shows the school's own pages with Nexus's look.
> The pages are changed only on this device by code that is part of the app; nothing is downloaded and run. Nexus has no account of its own, no purchases, no ads and no analytics. Its only server receives the feedback somebody writes and sends. It is not affiliated with PowerSchool.

## Also to be answered in App Store Connect
- **Privacy:** customer support and email address, for the app to work, linked, no tracking. That is the feedback form, and only what somebody sends with it. Nothing else reaches us; what goes to the student's own Google Drive is sealed and not ours. Community adds "other user content" when it opens. `Config/PrivacyInfo.xcprivacy` says the same and is checked against the code by `scripts/check-privacy.py`.
- **Apple Calendar** (since build 68): read only after the student switches it on, shown and never kept, sent or shared; an event is changed only in Apple's own editor. The question's text is in `project.yml`. It is no "collected data".
- **Camera and microphone:** codes to scan, and a picture or video handed in on the school's own page. Without the microphone text iOS would close the app when a video is begun (added in build 68, reasoned, not seen: a simulator has no camera).
- **Encryption:** standard algorithms only (`ITSAppUsesNonExemptEncryption` is false); confirm this against the live wording.
- **Age:** it shows what classmates and teachers wrote in Schoology; read the questions about user content with that in mind. Not for the Kids category.
- **Size:** about 150 MB on a phone, 92 of them the 40 app icons (Xcode stores each in three looks at full size). Fewer icons is the only real way to make it smaller: ten would save about 70 MB. Tried on 2026-12-29 with five icons: flat pictures in place of layered ones save a fifth and lose the glass; plain colors instead of gradients 1 to 6 %; asking for iOS 27 only, nothing. So all 40 stay unless the owner prefers a smaller app.
