# Before any store submission (owner decisions; nothing has been submitted)

1. **Identity.** The development ID comes from the public `key` in `manifest.json` and is listed in the Nexus Desk native-messaging allowlist (`BridgeHost.extensionID`, the host manifest's single `allowed_origins`). The Chrome Web Store assigns its own ID, so a store-installed copy will have a *different* ID and Nexus Desk will refuse it until its allowlist includes that ID. Do not weaken the allowlist to a wildcard. Plan: upload a draft to get the item ID (Package tab shows the public key), then ship a Desk update that allows both IDs deliberately, and decide whether the dev ID stays allowed. Per Chrome's docs the dashboard's public key can be put in `key` to make local loads match the store ID.
2. **Package.** `./scripts/package.sh --store` builds a zip without `key`. Inspect its file list.
3. **Version.** Store `version` must increase on every upload (currently 1.8.4, shown to users as 1.3.4).
4. **Permissions.** Re-check `nativeMessaging` (see docs/security-and-privacy.md) and the justifications.
5. **Policy review.** Re-read the live Chrome Web Store program policies (single purpose, limited use, privacy policy, user-data disclosure) the week of submission; text changes.
6. **Real-world checks** listed in docs/testing.md ("Not covered by automation").
7. **Assets** and support/privacy URLs in store/listing.md.
