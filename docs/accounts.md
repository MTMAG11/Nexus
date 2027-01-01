# The optional Nexus account

Status 2026-12-30: works in the extension and in the Mac, iPhone, iPad, Windows and Android apps, tested on this computer. **The service is not public.** Until it has an address (`NexusService.BASE` in the extension, `NexusService.home` in the shared core) nothing of it is on any screen.

It is one of three equal ways: only this device, the student's own Google Drive ([device-ring.md](device-ring.md)), or this. The screens call it Nexus Cloud.

## What it is for
The same tasks, done marks, stars, events, school schedule, course looks and themes on every device, without a Mac at home that is on. Also: publishing a theme or a school's bell schedule, and withdrawing it later. Nexus is whole without one. There is no profile, no name, no email address and no password.

## What the service knows

| It has | It does not have |
|---|---|
| A random account number and a random number for each device | The student's name, school, email or Schoology account |
| Sealed files: their size and time | What is in them. The key never leaves the devices |
| The name given to a device ("Chrome on Mac", "iPhone"; never the name the system gives, which often holds a person's; the student can change it) | Grades, unless shared by the student, and then only sealed |
| The hash of each device’s token; the master key, sealed with a key that only the recovery code gives | The token, the recovery code or the master key |
| Requests, counted by a daily hash of the address, to stop abuse | A log of addresses |

Cloudflare, like any host, sees the internet address of whoever connects.

## Keys
- **Recovery code**: 32 random bytes, written in the letters of `PairingKey`. Shown once. From it, by HKDF-SHA256 (`nexus-account|find`, `proof`, `wrap`): the account's lookup name, the proof the service checks, and the key that wraps the master key.
- **Master key**: 32 random bytes, made on the first device. For each Schoology account that is shared it gives a place on the service (`space|<scope>`) and a key (`sync|<scope>`). The service cannot tell which places belong to which school.
- **Seals**: AES-256-GCM in the format the devices already use (`NXD1`), the purpose bound into it. Web Crypto in the extension, CryptoKit or swift-crypto elsewhere. No cryptography of our own.
- `Contracts/account-vectors.json` holds fixed examples both sides must reproduce.

## Joining, leaving, losing
- **Another device**: a code that works once, for ten minutes. It carries the service's address, a one-time secret and the key to what the first device left sealed for it. Whoever has it in that time can read what is shared: the screens say so.
- **What asks for the recovery code** (since 2026-12-31): letting a device in, taking one off, a new recovery code, new keys, deleting the account. Once given it holds for ten minutes on that device. A device that is only signed in cannot do any of it.
- **Tokens** are replaced every 30 days by themselves. A device not seen for 180 days is out; an account nobody used for 400 days is deleted.
- **A device taken off**: its token stops at once, also in the middle of an upload. It keeps what it already had, and the key stays the same.
- **A lost or stolen device: Change the keys.** Every other device is out, the service throws away what it held, and this device seals it anew with a key the lost one does not have. The recovery code stays. The other devices join again; nothing on them is lost.
- **Every device lost**: the recovery code. Without it nobody can open the account, us included.
- **A new recovery code** makes the old one useless.
- **Leaving or deleting** never removes anything from a device. Deleting removes the sealed files and everything published.

## How it fits what was there
To the shared core the account is one more WebDAV folder (`<base>/dav/<place>/`, `NexusAccount.place(for:)`) with a `PairingKey` of its own, so `DeviceExchange`, its merge and its tests are unchanged. The extension is now a device of its own (`core/devices.js`) with the same merge as before (`core/sync.js`). A quiet round is one request that answers "nothing new"; the extension looks every 15 minutes, 4 seconds after a change, and when somebody opens Nexus (once a minute at most), the apps once a minute while they are open, and down to every five minutes when nothing moves.

- A browser joins for each Schoology account separately (`scopes`): somebody else who signs in on the same computer is not mixed in.
- A browser with a look of its own keeps it when it joins, until the student says otherwise. One without takes the account's.
- Grades and their history go along only with their own switch, sealed like the rest. Switched off, the other devices erase what this one gave.
- Tasks of the student's own are shared since protocol 4 (`sync.md`), with the account and with Nexus Desk.

## Checked
`Cloud/test/*.test.mjs` (the service, and several whole extension workers against it: offline changes, conflicts, deletions, interruption, removal, recovery, account change), `NexusAccountTests` and `ExtensionTaskTests` in Shared, `Cloud/test/apps.mjs` (a browser and the shared core in one account), `NexusExtension/tests/e2e/service.py` (two real Chromes through every screen).

`Cloud/test/security.test.mjs` tries what somebody without the right to it would. The whole: `security.md`.

Not checked: a real network, real load, a review by somebody else. **A security review by a person who did not write it comes before the service is opened.**

## Before it is opened to the public
1. `NexusUtil.TERMS` goes up and the agreement's text says what leaves the device (`check.sh` refuses a built-in address without it). The store pages and the site's privacy page say the same.
2. The test address and `localhost` leave the extension's policy (`manifest.json`, `scripts/check.sh`).
3. `README.md` ("no account, server"), the site's front page and the store texts stop saying that there is no service, and say that it is optional.
4. The outside review, and the owner's yes.
