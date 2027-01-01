// One round with your other devices: their sealed files are read, what is newer is taken, and this browser's own file is written when
// something in it changed. The same exchange the apps have (DeviceExchange.swift), through your Nexus account.
(function (root) {
  'use strict';
  const X = root.NexusSealed, S = root.NexusSync, SUFFIX = '.nexus-sync', MAX = 40_000_000, REPLICA = /^[a-z0-9-]{1,40}$/, enc = new TextEncoder();
  const accountOf = (scope) => { const [host, userId] = String(scope).split('|'); return { host, userId }; };
  /** Kinds of value this extension keeps. Projects, notes and widgets of the apps stay between the apps. */
  const isValid = (w, host, now) => !!w && S.isStamp(w.at) && w.at[0] <= now + S.MAX_FUTURE && (S.isValid(w, host, now) || root.NexusCalSync.isValid(w, host) || root.NexusLookSync.isValid(w, host) || root.NexusTaskSync.isValid(w) || root.NexusKeepSync.isValid(w));
  const attr = (t, name) => { const m = new RegExp('<D:' + name + '>([^<]*)</D:' + name + '>').exec(t); return m ? m[1].replace(/&quot;/g, '"') : ''; };
  const parse = (xml) => String(xml).split('<D:response>').slice(1).map((r) => ({ name: decodeURIComponent((/<D:href>[^<]*\/([^/<]*)<\/D:href>/.exec(r) || [])[1] || ''), tag: attr(r, 'getetag'), size: Number(attr(r, 'getcontentlength')) || 0 })).filter((f) => f.name.endsWith(SUFFIX));
  /** The shared place, over the folder protocol the apps use too. */
  function place(base, token, space) {
    const [, account, device, secret] = token.split('.'), basic = 'Basic ' + btoa(`${account}:${device}.${secret}`), at = `/dav/${space}/`, go = (name, o) => root.NexusService.call(base, at + encodeURIComponent(name), { raw: true, basic, ...o });
    return {
      async list(mark) { const r = await go('', { method: 'PROPFIND', headers: mark ? { 'if-none-match': mark } : {} }); return r.status === 304 ? null : { mark: r.headers.get('etag') || '', files: r.status === 404 ? [] : parse(await r.text()) }; },
      async read(name) { const r = await go(name, { wait: 60000 }); return r.ok ? new Uint8Array(await r.arrayBuffer()) : null; },
      async write(name, bytes) { const r = await go(name, { method: 'PUT', body: bytes, headers: { 'content-type': 'application/octet-stream' }, wait: 60000 }); if (!r.ok) throw new Error('refused'); return r.headers.get('etag') || ''; },
      async remove(name) { await go(name, { method: 'DELETE' }); },
    };
  }
  const sorted = (v) => JSON.stringify(v, (_, x) => (x && typeof x === 'object' && !Array.isArray(x) ? Object.fromEntries(Object.keys(x).sort().map((k) => [k, x[k]])) : x));
  /**
   * `memory`: { mark, seen: { file: tag }, said, tag } from the round before. `values()` and `extra()` say what is true here when it is written; `take(wires,
   * from)` files what came. Pictures: `wanted()` ids, `have(id)`, `keep(id, text)`. Returns the next memory and a report.
   */
  async function round({ at, scope, key, replica, name, memory = {}, take, values, extra = async () => ({}), wanted = async () => [], have, keep, still = async () => true, now = Date.now() }) {
    const account = accountOf(scope), mine = replica + SUFFIX, report = { devices: [], damaged: 0, foreign: 0, newer: 0, pictures: 0, full: false, wrote: false };
    let list = await at.list(memory.mark); const quiet = !list, seen = { ...memory.seen }, known = { ...memory.devices }; if (quiet) list = { mark: memory.mark, files: [...Object.entries(seen), ...(memory.pics || []).map((n) => [n, ''])].map(([n, tag]) => ({ name: n, tag })) }; let again = false;
    for (const f of quiet ? [] : list.files) {
      if (f.name.startsWith('p-') || f.name === mine || (seen[f.name] === f.tag && known[f.name])) continue; if (f.size > MAX) { report.damaged++; continue; }
      const raw = await at.read(f.name); if (!raw) { again = true; continue; } const o = await X.open(key, scope, 'device', raw); if (!o.plain) { report[o.why]++; continue; }
      let e; try { e = JSON.parse(new TextDecoder().decode(o.plain)); } catch (_) { e = null; } if (e && e.v !== 1) { report.newer++; continue; }
      if (!e || !e.account || e.account.host !== account.host || String(e.account.userId) !== account.userId || !REPLICA.test(e.replica) || !Array.isArray(e.values)) { report.damaged++; continue; } if (e.replica === replica) continue;
      if (!(await still())) return { stopped: true, report, memory }; await take(e.values.filter((w) => isValid(w, account.host, now)), e);
      known[f.name] = { replica: e.replica, name: String(e.name || '').slice(0, 60), at: now, resend: (Array.isArray(e.resend) ? e.resend : []).filter((x) => /^[a-f0-9]{24}$/.test(x)).slice(0, 60) }; seen[f.name] = f.tag;
    }
    for (const n of Object.keys(known)) if (!list.files.some((f) => f.name === n)) delete known[n];
    const names = new Set(list.files.map((f) => f.name)), asked = new Set(Object.values(known).flatMap((d) => d.resend)), resend = [], given = { ...memory.given };
    for (const id of await wanted()) {
      const file = await X.pictureName(key, scope, id), here = await have(id); if (here && (!names.has(file) || (asked.has(id) && !given[id]))) { try { await at.write(file, await X.seal(key, scope, file, enc.encode(here))); names.add(file); given[id] = 1; again = true; } catch (e) { if (e.code === 'full') { report.full = true; break; } throw e; } }
      else if (!here && names.has(file)) { const raw = await at.read(file), o = raw && await X.open(key, scope, file, raw), r = o && o.plain ? await keep(id, new TextDecoder().decode(o.plain)) : 'refused'; if (r === 'stored') report.pictures++; else if (r === 'full') report.full = true; else if (r === 'refused' && raw) resend.push(id); }
    }
    if (!(await still())) return { stopped: true, report, memory };
    const e = { v: 1, replica, name, account, values: await values(), ...(await extra()), ...(resend.length ? { resend } : {}) }, plain = enc.encode(sorted(e)), said = X.hex(await X.sha(plain)); let tag = memory.tag;
    const there = list.files.find((f) => f.name === mine); if (said !== memory.said || !there || there.tag !== tag) { tag = await at.write(mine, await X.seal(key, scope, 'device', plain)); seen[mine] = tag; report.wrote = true; again = true; }
    report.devices = Object.values(known); for (const n of Object.keys(seen)) if (!names.has(n) && n !== mine) delete seen[n]; if (!report.wrote && there) seen[mine] = there.tag;
    // What this browser wrote moved the mark: the next look reads the list once more, and then it is quiet again.
    return { report, memory: { mark: again || report.damaged ? '' : list.mark, seen, devices: known, said, tag, given, pics: [...names].filter((n) => n.startsWith('p-')) } };
  }
  root.NexusDevices = { SUFFIX, accountOf, isValid, parse, place, round };
})(globalThis);
