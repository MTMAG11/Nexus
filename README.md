# Nexus

Nexus makes Schoology nicer to use. It's a Chrome extension that puts your classes, homework and grades on one page, and you can change pretty much everything about how it looks.

There's a website with a demo you can click around in without installing anything: **https://nexus-for-school.pages.dev**

It's free, and it's on the Chrome Web Store: **[Nexus for School](https://chromewebstore.google.com/detail/nexus-for-school/cphfmoobaampjomiiijookdnjihgghif)**

The extension is the only part that's out. The Mac, iPhone, iPad, Windows and Android apps are in here too, but I'm still working on them and you can't download them yet.

## What's in here

| | What it is | How far along |
|---|---|---|
| [**Extension**](NexusExtension/README.md) | The Chrome extension. This is the main thing | [On the Chrome Web Store](https://chromewebstore.google.com/detail/nexus-for-school/cphfmoobaampjomiiijookdnjihgghif). New stuff gets built here first |
| [**Nexus Desk**](NexusDesk/README.md) | A Mac app for your schedule, homework, tasks and notes. It can get your work from the extension | Not out yet. It works, but you have to build it yourself |
| [iPhone app](docs/mobile.md) | Today, tasks, calendar, courses and grades | Not out yet, still testing it |
| [Windows app](docs/windows.md) | Same idea as the Mac app | Not out yet. Early, mostly tested on GitHub's computers |
| [Android app](docs/android.md) | For phones and tablets | Not out yet. Early, only tested in an emulator |
| [Website](Website/) | The site linked above | Online |
| [Cloud](Cloud/README.md) | Gets the feedback people send, and the dashboard I read it on | Online, only for feedback |

## How it treats your stuff

- What it reads from Schoology stays on your device. You don't need an account.
- It uses the sign-in you already have. It never sees your password.
- It only reads Schoology. It can't turn anything in or change anything there.
- There's no ads and no tracking in the extension. The website counts visits, but not who's visiting.
- The only thing that gets sent to me is feedback, if you write some and press Send.

There's more about this in [docs/security.md](docs/security.md). If you find a security problem please [report it privately](SECURITY.md).

## Trying it out

For the normal version, [get it from the Chrome Web Store](https://chromewebstore.google.com/detail/nexus-for-school/cphfmoobaampjomiiijookdnjihgghif) and open Schoology. That one updates by itself.

If you want the code in this repo instead (it's newer and might be broken), you just need Chrome:

1. Download this repo.
2. Go to `chrome://extensions` and turn on **Developer mode**.
3. Press **Load unpacked** and pick the `NexusExtension` folder.
4. Open Schoology.

For the Mac app you need macOS 14 or newer and Xcode:

```bash
git clone https://github.com/MTMAG11/Nexus.git
cd Nexus
make desk-install    # builds Nexus Desk and puts it in /Applications (quit the app first)
```

`make test` runs all the tests and `make xcode` opens the project.

## Where everything is

```
NexusExtension/   the Chrome extension
NexusDesk/        the Mac app
NexusMobile/      the iPhone app
NexusWindows/     the Windows app (C# and Avalonia)
NexusAndroid/     the Android app (Kotlin and Compose)
Shared/           Swift code the apps share
Contracts/        test cases that the extension and the apps all have to get the same answer on
Cloud/            feedback and the dashboard
Website/          the website, build.py makes it from Website/pages
docs/             how things work
version.json      the version numbers
```

If you want to work on it, start with [docs/development.md](docs/development.md). [docs/HANDOFF.md](docs/HANDOFF.md) says what's going on right now, and [AGENTS.md](AGENTS.md) has the rules for coding agents, since a lot of this is built with AI tools.

Nexus isn't made by Schoology or PowerSchool and has nothing to do with them.
