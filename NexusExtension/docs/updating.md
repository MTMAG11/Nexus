# Updating an unpacked install

If Schoology Plus or another extension that changes how Schoology looks is on, turn it off in `chrome://extensions`.
Nexus says so when it sees Schoology Plus; it never switches another extension off.

1. In Nexus, open Settings › Data and privacy and **Export complete backup**.
2. Extract the new ZIP.
3. Copy the new files over the files in the folder Chrome already loads (`chrome://extensions`, Details, shows where),
   so `manifest.json` stays directly inside it.
4. Press the reload arrow on the Nexus card in `chrome://extensions`.
5. Check that the version is the new one and your grade history is there.

Never press **Remove**: it erases everything Nexus saved. Loading the new files from another folder is a move, not an
update: export a backup first. The `key` in `manifest.json` keeps the extension's identity and must not change.
