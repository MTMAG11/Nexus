// How Nexus talks. Home opens with one sentence made from what Schoology has shown and what the student marked done: nothing is guessed,
// nobody is praised or scolded, and "Plain" shows the date instead.
(function (root) {
  'use strict';
  const WORDS = ['No', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten'];
  const things = (n) => `${WORDS[n] || String(n)} ${n === 1 ? 'thing' : 'things'}`;
  /** f: { known, late, today, tomorrow, week, doneToday } */
  function headline(f) {
    if (!f.known) return 'Your week will appear here.';
    if (f.today) return f.today === 1 ? 'One thing today, then you’re free.' : `${things(f.today)} due today.`;
    if (f.late) return `${things(f.late)} to catch up on.`;
    if (f.tomorrow) return `${f.doneToday ? 'Today is done.' : 'Today is clear.'} ${things(f.tomorrow)} for tomorrow.`;
    if (f.week) return `${f.doneToday ? 'Today is done.' : 'Nothing due today.'} ${things(f.week)} later this week.`;
    return f.doneToday ? 'Today is done, and so is the week.' : 'Nothing due. The week is yours.';
  }
  root.NexusVoice = { headline };
})(globalThis);
