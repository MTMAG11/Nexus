// Before words go to the people who make Nexus, what looks like a key, a code, a sign-in or a private address is taken out of them. The same rules run
// in the program, before anything leaves it, and again on the service; NexusCore has them too (Contracts/scrub-vectors.json holds all of them to one result).
(function (root) {
  'use strict';
  const B32 = '[A-HJ-NP-Z2-9]';
  /** In this order: the longer and surer ones first. */
  const RULES = [
    // Codes Nexus makes: for setting up, for one more device, and whatever else is named the same way, also when a mail program broke the line.
    [/NEXUS-[A-Z]{2,12}:[\w:+/=.-]*(?:\s+(?=[\w:+/=.-]{24,})[\w:+/=.-]+)*/gi, '[code removed]'],
    [/\bnx1\.[\w.-]*/gi, '[code removed]'],
    // A recovery or pairing code: letters in fours, with dashes, spaces, line breaks or nothing between them. Part of one counts too.
    [new RegExp(`(?<![A-Za-z0-9])(?:${B32}{4}[ \\t]*[-\\u2010-\\u2015][ \\t\\r\\n]*){3,}${B32}{1,4}(?![A-Za-z0-9])`, 'gi'), '[code removed]'],
    [new RegExp(`(?<![A-Za-z0-9])(?:${B32}{4}[\\s-]*){9,}${B32}{0,4}(?![A-Za-z0-9])`, 'gi'), '[code removed]'],
    // Addresses that are private by themselves: a calendar feed, one with a key or a name and password in it.
    [/\b(?:webcal|https?):\/\/[^\s/@]+:[^\s/@]+@\S*/gi, '[address removed]'],
    [/\b(?:webcal|https?):\/\/\S*(?:feed|token|ical|session|oauth|passw|secret|sig=|key=|code=|auth)\S*/gi, '[address removed]'],
    // Sign-ins: what stands behind their names, cookies, and signed tokens.
    [/\b(?:bearer|basic|receipt)\s+[\w+/=.-]{12,}/gi, '[code removed]'],
    [/\bS?SESS[a-z0-9]{8,}(?:\s*=\s*\S+)?/gi, '[code removed]'],
    [/\beyJ[\w-]{10,}[\w.-]*/g, '[code removed]'],
    [/\b((?:set-)?cookie|authorization)(\s*[:=]\s*)(?![\s[]).+/gi, '$1$2[removed]'],
    [/\b(password|passcode|passwort|passphrase|pwd|pin|secret|api[ _-]?key|token)(\s*[:=]\s*|\s+is\s+(?=\S*\d))(?![\s[])\S+/gi, '$1$2[removed]'],
    // Anything that long without a space was not typed by a person.
    [/(?<![\w-])(?=[\w+/-]*\d)[\w+/-]{32,}={0,2}(?![\w-])/g, '[code removed]'],
  ];
  const scrub = (t) => RULES.reduce((s, [r, to]) => s.replace(r, to), String(t ?? ''));
  /** And what says who somebody is: email addresses, school addresses, telephone and student numbers. Taken out of what is written, not out of the field for an email address. */
  const PERSONAL = [
    [/[\w.+-]+@[\w-]+(?:\.[\w-]+)+/g, '[email removed]'],
    [/(?:\b[a-z]+:\/\/)?\b(?:[\w-]+\.)+(?:schoology\.com|k12\.[a-z]{2}\.us|edu)(?![\w-])(?:[/?#]\S*)?/gi, '[school address removed]'],
    [/(?<![\w.])\+?(?:\d{1,2}[\s.-]?)?(?:\(\d{3}\)|\d{3})[\s.-]?\d{3}[\s.-]\d{4}(?![\w])/g, '[number removed]'],
    [/(?<![\w.])\d{7,}(?![\w])/g, '[number removed]'],
  ], personal = (t) => PERSONAL.reduce((s, [r, to]) => s.replace(r, to), String(t ?? ''));
  root.NexusScrub = { scrub, personal };
})(globalThis);
