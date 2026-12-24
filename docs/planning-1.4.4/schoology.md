# Reaching Schoology from Nexus Mobile

**Fact** = in current official documentation or shown tonight. **Unknown** = needs your phone or account. Nothing here was tried on a real account.

## Recommendation

A hybrid with one interface (`SchoologySource`) and three sources, in this order of preference where each is available:

1. **Calendar feed**, supported and already read by NexusCore. Titles and due dates only.
2. **Official API with your own key**, if your school gives students that permission. Best quality; probably unavailable; one minute to check.
3. **Your own signed-in session in a visible web view**, read by the extension's existing readers, read-only and on a fixed list of pages.

Submissions, discussions, messages and tests open Schoology's own page. If the in-app sign-in is refused, use the **Safari extension** route instead
of trying to get round it.

## Compared

| | Official API | Web view session | Safari extension + app | Calendar feed |
|---|---|---|---|---|
| Assignments, folders | Yes | Yes | Yes | Due dates only |
| Grades, scale, history | Current grades | Full grade report | Full grade report | No |
| Hand in, discuss, message | Documented | Schoology's page | Schoology's page | No |
| Sign-in | School must grant key or approve app | In the app; may be refused | Ordinary Safari | A private address |
| Works with app closed | When iOS allows a refresh | Little | No | When iOS allows a refresh |
| Reuse of our code | New client | Readers unchanged | Much of the extension, minus missing features | Exists |
| Main limit | Permission | Sign-in policy, terms, page changes | Two pieces to install and enable | Thin |

## Facts

**API.** Two-legged access acts only as the key's owner and needs the "Access Schoology API" permission
([authentication](https://developer.schoology.com/api-documentation/authentication/)). Since 25 June 2025 personal keys cannot read other users' data,
apps for other schools need Schoology's approval, and access tokens last at most 90 days
([update](https://developer.schoology.com/api-documentation/important-api-authentication-update/)). Endpoints cover sections, assignments, grades,
submissions, discussions, messages and updates ([REST v1](https://developer.schoology.com/api-documentation/rest-api-v1/)). The developer terms restrict
processing or storing end-user data outside the United States without written permission ([terms](https://developer.schoology.com/terms)).

**Google sign-in.** Google does not allow its OAuth requests in an embedded browser the developer controls, and names WKWebView
([policy](https://developers.google.com/identity/protocols/oauth2/policies),
[announcement](https://developers.googleblog.com/en/upcoming-security-changes-to-googles-oauth-20-authorization-endpoint-in-embedded-webviews/)).
Disguising the web view as Safari is ruled out.

**Apple's sign-in sheet** (`ASWebAuthenticationSession`) returns only a callback address
([docs](https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession)). It fits the approved API route, not an ordinary web session.

**Safari extension.** Works on iOS 15 and later ([docs](https://developer.apple.com/documentation/safariservices/safari-web-extensions)). Its background page can pass
data to the app's extension, not the other way round
([messaging](https://developer.apple.com/documentation/safariservices/messaging-between-the-app-and-javascript-in-a-safari-web-extension)).

**App Review.** A repackaged website is refused (4.2), and use of another service must be permitted by its terms (5.2.2)
([guidelines](https://developer.apple.com/app-store/review/guidelines/)). Personal installation on your own phone is not reviewed.

**Shown tonight, on an invented school:** the unmodified readers ran in a private script world the page could not see, also when the page's security policy forbids
connections; two accounts kept separate sign-ins and databases; both sign-ins survived a relaunch; an expired one was recognised and cleared nothing; forgetting one left the other.

## Unknown, in testing order

1. Does your school's sign-in complete inside a web view? (Google by SAML is not mentioned in the policy, so neither answer can be assumed.)
2. Does Schoology serve the phone web view the same pages the readers know?
3. How long does the session last on a phone, and does it survive a day without use?
4. Does your account have an API key page? Open `schoology.com/api` while signed in at your school.
5. Do attachments open with the session, including Google Drive links that ask for their own sign-in?
6. What do the general PowerSchool/Schoology terms allow? Their page refused automated reading, so it was not read.

## Security rules

- Passwords are typed only into the school's own page. The app never reads, fills or stores them; scripts do not run on sign-in pages.
- One persistent web store per account (`WKWebsiteDataStore(forIdentifier:)`), one database per account. Switching never shares either.
- Before saving, the page's user id must equal the account's. A mismatch saves nothing.
- Sign out removes the web store and, if chosen, the account's data. Session data never enters sync, backup, logs or crash reports.
- Only the scanner's existing list of `https` pages is read, with its present limits. External links open in Safari.

## What the extension route would need

`chrome.offscreen` does the reading in Chrome, and Safari has no such feature: that part moves to Safari's background page. Apple's packager accepted
the extension, warned only about `notifications`, and it built for iOS after one identifier correction. Building does not show that it works: it was not
enabled or run in Safari. Storage, `sendNativeMessage` to the Mac and alarms would need checking.
