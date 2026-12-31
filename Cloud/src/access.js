// A second door before the dashboard, if the owner puts one there: Cloudflare Access (docs/launch.md). Cloudflare lets only named people through and signs every request it lets
// through; this checks the signature, so that nobody gets here past it. The passkey is asked for all the same: this opens nothing by itself, and without it nothing changes.
import { Refuse, unb64 } from './lib.js';
const HOUR = 3600_000, MINUTE = 60_000, no = () => new Refuse(403, 'access', 'Cloudflare Access did not let this through. Open the dashboard\'s address again and sign in there.'), shut = (m) => new Refuse(503, 'access', m);
/** Cloudflare's public keys, the same for everybody who asks. */
let known = { team: '', at: 0, keys: new Map() };
async function keyOf(team, kid, go, now) {
  const have = known.team === team ? known.keys.get(kid) : null, age = known.team === team ? now - known.at : Infinity;
  if (have && age < HOUR) return have; if (!have && age < MINUTE) return null;      // a name nobody knows does not make us ask each time
  let list; try { const r = await go(`https://${team}.cloudflareaccess.com/cdn-cgi/access/certs`, { signal: AbortSignal.timeout(5000), redirect: 'error' }); if (!r.ok) throw new Error('no'); list = (await r.json()).keys; if (!Array.isArray(list)) throw new Error('no'); } catch { throw shut('Cloudflare Access could not be asked for its keys. Try again in a minute.'); }
  const keys = new Map(); for (const k of list) if (k && k.kty === 'RSA' && typeof k.kid === 'string') { try { keys.set(k.kid, await crypto.subtle.importKey('jwk', { kty: 'RSA', n: k.n, e: k.e }, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify'])); } catch { /* not a key */ } }
  known = { team, at: now, keys }; return keys.get(kid) || null;
}
const part = (t) => { const v = JSON.parse(new TextDecoder().decode(unb64(t))); if (!v || typeof v !== 'object') throw new Error('no'); return v; };
/** Refuses what did not come through Access. Neither value set: Access is not in use. Only one of them, or a wrong shape: closed, never open. */
export async function access(request, env, go = (...a) => fetch(...a), now = Date.now()) {
  const team = env.ACCESS_TEAM || '', aud = env.ACCESS_AUD || ''; if (!team && !aud) return false;
  if (!/^[a-z0-9-]{1,63}$/.test(team) || !/^[a-f0-9]{64}$/.test(aud)) throw shut('ACCESS_TEAM and ACCESS_AUD are not both set as docs/launch.md says.');
  const t = request.headers.get('cf-access-jwt-assertion') || '', [a, b, c, more] = t.split('.'); if (!c || more !== undefined || t.length > 8192) throw no();
  let head, v, sign; try { head = part(a); v = part(b); sign = unb64(c); } catch { throw no(); }
  if (head.alg !== 'RS256' || typeof head.kid !== 'string') throw no(); const key = await keyOf(team, head.kid, go, now);
  if (!key || !(await crypto.subtle.verify('RSASSA-PKCS1-v1_5', key, sign, new TextEncoder().encode(a + '.' + b)))) throw no();
  const s = now / 1000; if (v.iss !== `https://${team}.cloudflareaccess.com` || ![].concat(v.aud).includes(aud) || !(v.exp > s) || (v.nbf !== undefined && !(v.nbf <= s + 60))) throw no(); return true;
}
