// Small helpers shared by every part of Nexus Extension. No browser APIs, so they run anywhere.
(function (root) {
  'use strict';

  const isObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
  const clamp = (n, lo, hi) => Math.min(hi, Math.max(lo, n));
  const num = (v, fallback = null) => (typeof v === 'number' && Number.isFinite(v) ? v : fallback);

  /** A random id that needs no crypto support. */
  const uid = (prefix = 'n') => prefix + Date.now().toString(36) + Math.random().toString(36).slice(2, 8);

  /**
   * Parses JSON that came from outside (an imported theme, a message) and refuses anything that tries to
   * reach an object's prototype. Returns undefined when it is not usable.
   */
  function parseJSON(text, maxBytes = 2_000_000) {
    if (typeof text !== 'string' || text.length > maxBytes) return undefined;
    try {
      return JSON.parse(text, (key, value) => {
        if (key === '__proto__' || key === 'constructor' || key === 'prototype') throw new Error('unsafe key');
        return value;
      });
    } catch (_) { return undefined; }
  }

  /** Only web links (and relative ones, resolved against a base) are ever followed or shown as links. */
  function safeUrl(url, base) {
    try {
      const u = new URL(String(url), base || 'https://invalid.invalid/');
      return u.protocol === 'https:' || u.protocol === 'http:' ? u.href : '';
    } catch (_) { return ''; }
  }

  /** Is this a Schoology address the extension is allowed to open or read? */
  const isSchoologyUrl = (url) => {
    try { const u = new URL(url); return u.protocol === 'https:' && /(^|\.)schoology\.com$/i.test(u.hostname); } catch (_) { return false; }
  };

  /**
   * Builds elements without ever parsing HTML: text goes in as text, attributes are set one by one, and anything
   * that could run script (on* handlers, javascript: links) is refused. Schoology content is untrusted.
   */
  function h(doc, tag, attrs, ...children) {
    const el = doc.createElement(tag);
    for (const [key, value] of Object.entries(attrs || {})) {
      if (value === undefined || value === null || value === false) continue;
      if (key === 'class') el.className = value;
      else if (key === 'text') el.textContent = value;
      else if (key === 'on') for (const [name, fn] of Object.entries(value)) el.addEventListener(name, fn);
      else if (key === 'style' && isObject(value)) for (const [p, v] of Object.entries(value)) el.style.setProperty(p, String(v));
      else if (/^on/i.test(key) || key === 'srcdoc') continue;
      else if ((key === 'href' || key === 'src') && !(safeUrl(value, doc.baseURI) || String(value).startsWith('#') || String(value).startsWith('chrome-extension://'))) continue;
      else el.setAttribute(key, value === true ? '' : String(value));
    }
    for (const child of children.flat(Infinity)) {
      if (child === null || child === undefined || child === false) continue;
      el.append(child.nodeType ? child : doc.createTextNode(String(child)));
    }
    return el;
  }

  /** Text with the matching parts wrapped for highlighting, as nodes (never as HTML). */
  function highlight(doc, text, terms) {
    const source = String(text ?? '');
    const wanted = (terms || []).map((t) => t.toLowerCase()).filter(Boolean);
    if (!wanted.length) return [doc.createTextNode(source)];
    const lower = source.toLowerCase();
    const marks = [];
    for (const t of wanted) { let i = lower.indexOf(t); while (i >= 0) { marks.push([i, i + t.length]); i = lower.indexOf(t, i + t.length); } }
    marks.sort((a, b) => a[0] - b[0]);
    const merged = [];
    for (const m of marks) { const last = merged[merged.length - 1]; if (last && m[0] <= last[1]) last[1] = Math.max(last[1], m[1]); else merged.push([...m]); }
    const out = []; let at = 0;
    for (const [s, e] of merged) {
      if (s > at) out.push(doc.createTextNode(source.slice(at, s)));
      out.push(h(doc, 'mark', {}, source.slice(s, e)));
      at = e;
    }
    if (at < source.length) out.push(doc.createTextNode(source.slice(at)));
    return out;
  }

  const debounce = (fn, ms) => { let t; return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); }; };


  /** Children for a DOM call: nulls, undefined and false are dropped (replaceChildren(null) would write the word "null"). Arrays are flattened. */
  function kids(list) {
    return [list].flat(Infinity).filter((c) => c !== null && c !== undefined && c !== false && c !== true && !(typeof c === 'number' && Number.isNaN(c)));
  }
  /** Replaces an element's contents safely. Use this instead of replaceChildren. */
  function setChildren(el, ...children) {
    el.replaceChildren(...kids(children).map((c) => (c.nodeType ? c : el.ownerDocument.createTextNode(String(c)))));
    return el;
  }

  /** Cleanup ownership: everything a component starts (listeners, timers, observers) is registered here and undone together. */
  function life() {
    const undo = [];
    let done = false;
    return {
      add(fn) { if (done) { try { fn(); } catch (_) { /* already gone */ } } else undo.push(fn); return fn; },
      listen(target, type, fn, opts) { target.addEventListener(type, fn, opts); return this.add(() => target.removeEventListener(type, fn, opts)); },
      timeout(fn, ms) { const id = setTimeout(fn, ms); this.add(() => clearTimeout(id)); return id; },
      interval(fn, ms) { const id = setInterval(fn, ms); this.add(() => clearInterval(id)); return id; },
      get disposed() { return done; },
      dispose() { if (done) return; done = true; while (undo.length) { try { undo.pop()(); } catch (_) { /* keep tearing down */ } } },
    };
  }

  // ---------- identity
  // One record is known by one id within its account: Schoology's number for an assignment or assessment (as ever, and
  // what Nexus Desk matches on), and "d" plus the number for a discussion, which Schoology numbers apart from them. The id
  // follows from the item alone, so the order things are collected in never matters. See docs/identity.md.
  const space = (item) => (/\/discussion\/view\//.test((item && item.url) || '') || (item && item.kind) === 'discussion' ? 'd' : 'a');
  const bareId = (id) => String(id).replace(/^[ad]/, '');
  const idFor = (item) => (space(item) === 'd' ? 'd' : '') + bareId(item.schoologyId);

  /**
   * What has to move for records stored by earlier versions, as [from, to] pairs, in order. `items` are the collected
   * items by stored id. `stored` moves the collected records; `marks` moves what you made (ticks, notes, what-ifs).
   * A mark is only moved when the collected item says which of the two it belongs to; otherwise it is left as it is.
   */
  function identityMoves(items) {
    const stored = [], marks = [], all = items || {};
    for (const [id, item] of Object.entries(all)) if (/^\d+$/.test(id) && space(item) === 'd') stored.push([id, 'd' + id]);
    // 1.3.4 set a colliding assignment apart as "a123" while the discussion held the number.
    for (const [id, item] of Object.entries(all)) if (/^a\d+$/.test(id) && space(item) === 'a') stored.push([id, id.slice(1)]);
    marks.push(...stored);
    // Also when the collected record has already moved (an interrupted run, or another account's marks).
    for (const [id, item] of Object.entries(all)) if (/^d\d+$/.test(id) && space(item) === 'd' && !all[id.slice(1)]) marks.push([id.slice(1), id]);
    return { stored, marks };
  }

  /**
   * The answer to "may Nexus read your Schoology?": { v, at }. `v` is the version of the explanation that was agreed to, 0 for none. Someone who
   * finished the welcome of an earlier version (before 1.4.14), which explained the same, has agreed; their reading does not stop.
   */
  const agreement = (settings) => {
    const s = isObject(settings) ? settings : {}, a = s.agreement;
    if (isObject(a)) return { v: Number.isInteger(a.v) && a.v > 0 && a.v < 100 ? a.v : 0, at: Number.isFinite(a.at) && a.at > 0 ? Math.floor(a.at) : 0 };
    return { v: s.onboarded === true ? 1 : 0, at: 0 };
  };
  const TERMS = 1;
  /**
   * The Chrome Web Store's copy (written by scripts/package.sh --store). It speaks of nothing that cannot work there yet: Nexus Desk answers only the
   * beta's ID and is not public, and there is no test address for the online service. Bringing Desk to it changes where data can go: raise TERMS then.
   */
  const STORE = false;
  /** The extension's own number in the owner's Google Cloud project, for syncing through a student's Google Drive (docs/device-ring.md). Empty: not offered. */
  const GOOGLE = '';
  /** Whether that project may ask for calendars too, which is a permission of its own (docs/calendar.md). */
  const GOOGLE_CALENDAR = false;
  const agreed = (settings) => agreement(settings).v >= TERMS;

  /**
   * Changes come in bursts: runs `work` when it has been quiet for `quiet` ms, and never later than `most` after the first change. A page nobody is looking at
   * waits longer, so that ten open tabs do not all redraw while something is being read; the moment it is looked at, it catches up.
   */
  function gather(doc, work, quiet, most, away = 6000) {
    let timer = 0, first = 0, late = 0;
    const run = () => { clearTimeout(timer); clearTimeout(late); timer = late = 0; first = 0; work(); };
    const plan = () => { clearTimeout(timer); timer = setTimeout(run, Math.max(0, Math.min(quiet, first + most - Date.now()))); };
    const seen = () => { if (first && !doc.hidden) { clearTimeout(late); late = 0; plan(); } };
    doc.addEventListener('visibilitychange', seen);
    return {
      /** Whose work this is has changed: that never waits, or a tab in the background keeps showing the last account's. */
      now: run,
      soon() { if (!first) first = Date.now(); if (doc.hidden) { if (!late && !timer) late = setTimeout(run, away); } else plan(); },
      stop() { clearTimeout(timer); clearTimeout(late); first = 0; doc.removeEventListener('visibilitychange', seen); },
    };
  }

  /** Signed out, locked or another account. */
  const accountMoved = (changes) => ['nx:locked', 'nx:scope', 'nx:idHosts'].some((k) => changes && k in changes);

  root.NexusUtil = { gather, accountMoved, agreement, agreed, TERMS, STORE, GOOGLE, GOOGLE_CALENDAR, idFor, identityMoves, bareId, space, kids, setChildren, life, isObject, clamp, num, uid, parseJSON, safeUrl, isSchoologyUrl, h, highlight, debounce };
})(globalThis);
