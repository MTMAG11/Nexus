/* Invented courses and work. Three situations, because a dashboard that only looks good on a busy day is not finished. */
(function () {
  const courses = [
    { id: 'chem', name: 'AP Chemistry', short: 'Chemistry', room: 'Lab 2', grade: ['94.2%', 'A'] },
    { id: 'lit', name: 'World Literature', short: 'Literature', room: '108', grade: ['91%', 'A−'] },
    { id: 'geo', name: 'Geometry', short: 'Geometry', room: '301', grade: ['88.5%', 'B+'] },
    { id: 'hist', name: 'U.S. History', short: 'U.S. History', room: '214', grade: ['95%', 'A'] },
    { id: 'fr', name: 'French III', short: 'French', room: '120', grade: ['90.4%', 'A−'] },
    { id: 'cs', name: 'Introduction to Computer Science', short: 'Computer Science', room: '305', grade: ['98%', 'A'] },
    { id: 'pe', name: 'Physical Education & Health', short: 'P.E.', room: 'Gym', grade: ['', 'P'] },
    { id: 'band', name: 'Concert Band', short: 'Band', room: 'Music hall', grade: ['100%', 'A'] }
  ];
  const day = [['hist', '8:10', '9:05'], ['chem', '9:10', '10:05'], ['lit', '10:15', '11:10'], [null, '11:10', '11:50', 'Lunch'], ['geo', '11:50', '12:45'], ['fr', '12:50', '1:45'], ['band', '1:50', '2:45']];
  const work = [
    { id: 'w1', c: 'lit', t: 'Essay draft: the unreliable narrator', d: 0, at: '11:59 PM' }, { id: 'w2', c: 'geo', t: 'Problem set 7', d: 0, at: '11:59 PM' },
    { id: 'w3', c: 'chem', t: 'Titration lab report', d: 2, at: '8:00 AM' }, { id: 'w4', c: 'hist', t: 'Chapter 12 reading notes', d: 2, at: '11:59 PM' }, { id: 'w5', c: 'fr', t: 'Vocabulary quiz, unit 5', d: 3, at: 'In class', test: true },
    { id: 'w6', c: 'cs', t: 'Recursion worksheet', d: 6, at: '11:59 PM' }
  ];
  window.Sample = {
    courses,
    states: {
      day: { label: 'School day', date: 'Tuesday, February 9', first: 9, wd: 2, day, now: 2, done: .38, left: '34 min left', work, latest: [] },
      off: { label: 'Winter break', date: 'Tuesday, December 29', first: 29, wd: 2, month: 31, work: [], off: { name: 'Winter break', days: 23, at: 10, from: 'Dec 19', to: 'Jan 11', back: 'Back Monday, January 11. History first, 8:10.' }, latest: [{ c: 'chem', t: 'Unit 4 test graded', s: '46 of 50', w: 'Dec 18' }, { c: 'lit', t: 'Reading list for January', s: 'Posted by your teacher', w: 'Dec 18' }, { c: 'cs', t: 'Final project graded', s: '100 of 100', w: 'Dec 17' }] },
      fresh: { label: 'First day', date: 'Wednesday, September 2', first: 2, wd: 3, day, now: 0, done: .2, left: '44 min left', work: [], latest: [], nogrades: true }
    }
  };
})();
