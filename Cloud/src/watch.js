// The first look at what somebody sends in, before the owner's. What gives away a person is not taken at all, and the sender is told why. Everything else is only a hint for whoever
// looks at it: no program decides here that something is rude or copied, and nothing is published without a person having seen it.
import { Refuse, sha, hex } from './lib.js'; import { Themes, personal, scrub } from './shared-core.js';
export const fold = (s) => String(s).normalize('NFKD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
/** A name without what makes two look different that read the same: N3xus and "n e x u s" are one. */
export const plain = (s) => fold(s).replace(/[0134578@$!|]/g, (c) => ({ 0: 'o', 1: 'i', 3: 'e', 4: 'a', 5: 's', 7: 't', 8: 'b', '@': 'a', $: 's', '!': 'i', '|': 'i' })[c]).replace(/l/g, 'i').replace(/[^\p{L}\p{N}]/gu, '');
const LINK = /\b(?:https?:|www\.)\S*|\b[\w-]+\.(?:com|net|org|io|gg|me|tv|app|dev|xyz|co|link|ly)\b\S*/i, HANDLE = /(?:^|\s)@[\w.]{3,}|\b(?:discord|snap(?:chat)?|insta(?:gram)?|tik ?tok|whats ?app|telegram|kik)\b/i, TEACHER = /(?:^|[\s(])(?:[Mm]rs?|[Mm]s|[Mm]iss|[Mm]x|[Dd]r|[Pp]rof(?:essor)?|[Cc]oach|[Ss]eñora?|[Mm]adame|[Hh]err|[Ff]rau|MRS?|MS|DR)\.?\s+\p{Lu}/u;
// Turned by thirteen letters, so that nobody has to read them here. Whole words only.
const turn = (t) => t.replace(/[a-z]/g, (c) => String.fromCharCode((c.charCodeAt(0) - 84) % 26 + 97)), RUDE = new Set(turn('shpx shpxvat shpxre fuvg fuvggl ovgpu onfgneq phag qvpx pbpx chffl jnax juber fyhg snt snttbg avttre avttn xvxr fcvp puvax genaal ergneq ergneqrq encr encvfg anmv uvgyre cbea cbeab kkk frkl encvat xlf').split(' '));
const BRANDS = ['disney', 'marvel', 'pixar', 'pokemon', 'pikachu', 'nintendo', 'mario', 'zelda', 'minecraft', 'roblox', 'fortnite', 'star wars', 'harry potter', 'hogwarts', 'hello kitty', 'sanrio', 'ghibli', 'totoro', 'naruto', 'genshin', 'barbie', 'lego', 'nike', 'adidas', 'apple', 'google', 'spotify', 'netflix', 'taylor swift', 'nfl', 'nba', 'bettercampus', 'better campus', 'canvas', 'schoology', 'powerschool'];
/** Names that would pass for somebody who speaks for Nexus, the school or the program it reads. */
const OFFICIAL = ['nexus', 'schooiogy', 'powerschooi', 'admin', 'moderator', 'officiai', 'support', 'staff', 'teacher', 'principai', 'deveioper'];

/** Words others would read. Refuses what gives a person away; `what` says which field. */
export function clean(text, what) {
  const t = String(text || ''); if (personal(scrub(t)) !== t || LINK.test(t) || HANDLE.test(t)) throw new Refuse(400, 'personal', `Leave out links, usernames, email addresses and phone numbers. Everybody can read ${what}.`); return t;
}
export const rude = (t) => { const w = fold(t).split(/[^\p{L}\p{N}]+/u), p = fold(t).replace(/[0134578@$!]/g, (c) => ({ 0: 'o', 1: 'i', 3: 'e', 4: 'a', 5: 's', 7: 't', 8: 'b', '@': 'a', $: 's', '!': 'i' })[c]).split(/[^\p{L}]+/u); return [...w, ...p].some((x) => RUDE.has(x)); };
const brand = (t) => { const f = ` ${fold(t).replace(/[^\p{L}\p{N}]+/gu, ' ')} `; return BRANDS.find((b) => f.includes(` ${b} `)); };
export function creatorName(name) {
  clean(name, 'your name'); if (name.length < 2) throw new Refuse(400, 'name', 'Choose a name with at least two letters, or leave it empty.'); const p = plain(name);
  if (!p || OFFICIAL.some((x) => p.includes(x))) throw new Refuse(400, 'name', 'That name sounds like somebody official. Choose another one.'); return p;
}
const words = (...l) => { const out = [], t = l.filter(Boolean).join(' '); if (rude(t)) out.push('Language: read the words closely'); const b = brand(t); if (b) out.push(`Names “${b}”: somebody else’s work?`); return out; };
const real = (n) => /^\p{Lu}\p{Ll}+ \p{Lu}\p{Ll}+$/u.test(n || '');
export function theme(t, name) {
  clean(t.name, 'the name of the theme'); const hints = words(t.name, name); if (real(name)) hints.push('The creator’s name could be a real one');
  for (const w of Themes.warnings(t).slice(0, 3)) hints.push(w); return hints;
}
export function schedule(p) {
  const day = p.days.flatMap(([n, l]) => [n, ...l.map((b) => b[0])]), off = p.closed.map((c) => c[0]), named = [...day, ...off];
  // “Day 1234567” is a day with all its periods, and no telephone number.
  for (const t of named) { clean(t.replace(/12345678?9?|1234567/g, ''), 'the schedule'); if (day.includes(t) && TEACHER.test(t)) throw new Refuse(400, 'personal', `Leave out names of teachers (“${t}”). Call it Period 1, for example.`); }
  for (const t of [p.school.name, p.school.part, p.school.city, p.school.region, p.school.country]) clean(t, 'the name of the school');
  // A page behind a sign-in, or with a key in its address, is the student's own and no proof for anybody.
  if (p.school.source && (scrub(p.school.source) !== p.school.source || /[?&#].{20,}|schoology\.com|powerschool\.com|docs\.google|drive\.google/i.test(p.school.source))) throw new Refuse(400, 'source', 'That page is not one everybody can open. Use the school’s public page, or leave it empty.');
  const hints = words(p.school.name, ...named); if (!p.school.source) hints.push('No page to compare it with'); if (/home ?school|tutor|\bhouse\b|\bfamily\b/i.test(p.school.name)) hints.push('Maybe not a school with many students');
  if (p.closed.some((c) => /dentist|doctor|birthday|vacation|trip|appointment|wedding/i.test(c[0]))) hints.push('A day off that could be somebody’s own'); const n = p.days.flatMap(([, l]) => l).filter((b) => b[3] - b[2] > 180).length; if (n) hints.push(`${n} blocks are longer than three hours`); return hints;
}
/** What a theme looks like, whatever it is called. */
export async function print(t) { const { name, about, id, builtin, own, ...look } = t, sort = (v) => (Array.isArray(v) ? v.map(sort) : v && typeof v === 'object' ? Object.fromEntries(Object.keys(v).sort().map((k) => [k, sort(v[k])])) : v); return hex(await sha(JSON.stringify(sort(look)))).slice(0, 32); }
