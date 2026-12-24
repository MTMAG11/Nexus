# Developing on a real iPhone

Found on this Mac: Xcode 27.3 with the iOS 27.3 simulator, `devicectl`, Device Hub, XcodeGen. **No signing identity and no profile**, so nothing can be installed on a phone yet.
No phone was touched tonight.

## Once, together (about 15 minutes of your time)

1. **Xcode › Settings › Accounts › add your Apple Account.** A "Personal Team" appears. You type the password; I must not.
2. **Connect the phone by cable, tap Trust.** With iOS 27 it can also pair by Wi-Fi with a PIN from Device Hub (Xcode › Open Developer Tool › Device Hub).
3. **On the phone: Settings › Privacy & Security › Developer Mode › on.** It restarts, then asks to confirm. The setting appears only after pairing begins.
4. **Choose the team once** in the project's Signing page. Xcode makes the certificate and profile.
5. First launch on a free account: if iOS refuses it, Settings › General › VPN & Device Management › trust your developer certificate.

## Free or paid

| | Free | Paid, 99 USD a year |
|---|---|---|
| Install on your phone | Yes, stops after **7 days** | Yes, about a year |
| Limits | 3 apps, 3 devices, 10 app ids | Practically none |
| App groups (widgets), background modes, keychain | Yes | Yes |
| iCloud, push, associated domains | **No** | Yes |
| TestFlight | No | 100 internal and 10,000 external testers |

Sources: [memberships](https://developer.apple.com/support/compare-memberships/), [enrolment and age](https://developer.apple.com/programs/enroll/), [TestFlight](https://developer.apple.com/testflight/).

Start free. Pay when iCloud sync or a second person's phone is next. Reinstalling over the app keeps its data; **deleting the app erases it.**

## The repeatable build

Two scripts, written with the first Mobile build:

```
mobile-sim.sh      build, test, collect screenshots on the chosen simulators
mobile-device.sh   build, install, launch on the paired phone, keep the log
```

The second uses `xcodebuild -allowProvisioningUpdates`, then `xcrun devicectl device install app` and `device process launch --console`.
The phone's identifier and team stay in an untracked local file: the repository is public.

## Who can do what

| | Simulator | Your iPhone |
|---|---|---|
| Build, install, launch, read logs | Me, fully | Me, once you have done the steps above |
| Automated taps (XCUITest) | Me; done tonight | Me; the phone must be unlocked |
| Screenshot by command | Me | `devicectl device capture screenshot` exists here; untested on a phone |
| Tap and look freely | Me, simulator tools | **Possibly**, through Device Hub's live screen ([Apple](https://developer.apple.com/documentation/xcode/managing-your-simulated-and-physical-devices-in-device-hub)). Reported to need iOS 27. Untested |
| Crash reports | `.ips` files, test results | Device Hub, or copied by `devicectl` |
| Passwords, Face ID, trust and permission prompts | n/a | **You** |

Use XCUITest first: it is repeatable. Looking through Device Hub is for judging how something feels. iPhone Mirroring shows your whole personal phone, so it will not be used.
While a phone is driven through the Mac, notifications and other apps can be visible. Turn on a Focus first, and stop it afterwards.

## Later: TestFlight

Paid membership, an app record, a privacy statement, an icon, an archive and upload. The first external build is reviewed, and reviewers need a way in: an invented-school demo mode, never your account.
