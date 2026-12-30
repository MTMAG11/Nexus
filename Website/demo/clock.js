// The demo is always a school day at twenty to ten: a class is on, some are over, and the evening is still ahead. The clock runs on from there.
(() => {
  const R = Date, now = new R(), at = new R(now.getFullYear(), now.getMonth(), now.getDate(), 9, 40); if (at.getDay() === 0) at.setDate(at.getDate() + 2); if (at.getDay() === 6) at.setDate(at.getDate() + 3); if (at.getDay() === 1) at.setDate(at.getDate() + 1); const by = at.getTime() - R.now();
  class D extends R { constructor(...a) { a.length ? super(...a) : super(R.now() + by); } static now() { return R.now() + by; } }
  globalThis.Date = D;
})();
