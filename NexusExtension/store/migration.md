# From a beta to the store's copy, without losing anything

Chrome keeps an extension's data under the extension's ID. A beta loaded from a folder and the copy from the Chrome Web Store have different IDs, so the store's copy starts empty and cannot see what the beta has. A complete backup carries everything over. **Until the last step the beta still has it all, so nothing can be lost on the way.**

Every step is done by `tests/e2e/migrate.py` with invented data in a real Chrome: 300 grade readings, notes, marks, courses, GPA setup, what-ifs, an event, pictures, theme and preferences, each compared value for value.

## Steps
1. **Update the beta** to the newest package first (replace the files in its folder, press the round arrow) and open Schoology once, so that it is up to date. In `chrome://extensions` it is called **Nexus for School (beta)**; older ones are called Nexus Extension.
2. **Save the backup.** In the beta: Settings › Data and privacy › Export complete backup. If more than one person or school used this browser, tick the choice for every account. A password is optional; without the password a locked file cannot be opened, by anybody.
3. **Keep a second copy** of that file somewhere else than Downloads.
4. **Add Nexus for School from the Chrome Web Store.** Do not press Remove on the beta.
5. **Switch the beta off** with the switch on its card in `chrome://extensions`. Off keeps its data; Remove deletes it. (With both on, one of them dresses the page and the other keeps away: harmless, but confusing.)
6. **Open the new one** from the toolbar, read what it says and agree. Then Settings › Data and privacy › Restore backup, choose the file, look at the summary, press Restore this backup. It says "Restored and checked".
7. **Open Schoology** and compare: the grade history of two or three courses with its first and last date, notes, a course with your own picture, your events, the theme, the GPA setup.
8. **Use it for a week.** The beta stays, switched off.
9. **Only then** remove the beta, and keep the backup file.

## What does not come along, and why
| | |
|---|---|
| Courses and assignments that were read | Schoology gives them again within a minute or so |
| The agreement to read, grade notifications, pictures from the internet | this copy asks for itself, so an old file can switch nothing on |
| The link to Nexus Desk | the store's copy has none. Desk keeps answering the beta. Somebody who uses Desk stays on the beta until there is a public Desk (below) |

## If something is missing
Switch the store's copy off and the beta on again: everything is where it was. Restoring twice is safe: a restore adds what is missing and deletes nothing.

## Nexus Desk later
1. The store shows the item's ID once a draft is uploaded. 2. Set `BridgeHost.storeExtensionID` to it, exactly, and run Desk's tests. 3. When Desk is public: take `optional_permissions` out of `store/manifest.json`, let `STORE` speak of Desk again, change policy, listing and permissions, and raise `TERMS`, because data can then go to another place. All in one version.
