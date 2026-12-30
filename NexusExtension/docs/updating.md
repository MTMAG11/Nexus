# Updating an unpacked install

The steps a tester follows are in [beta-install.txt](beta-install.txt), which is in every beta ZIP as `INSTALL.txt`. What stands behind them, tried in a real Chrome (`tests/e2e/restart.py`, `tests/e2e/update.py`):

- **Files replaced in the same folder, then Reload:** everything stays. The `key` in `manifest.json` keeps the extension's identity and must not change.
- **Load unpacked from another folder:** everything stays as well, for the same reason. The new folder is then the one Chrome needs.
- **A lower version number** makes no difference to either: Chrome compares numbers for extensions from the store, not for unpacked ones.
- **Developer mode must stay on.** With it off, Chrome switches unpacked extensions off, whatever their number. Nothing is erased; switching it on again brings Nexus back.
- **Remove** erases everything. Only a complete backup brings it back.
