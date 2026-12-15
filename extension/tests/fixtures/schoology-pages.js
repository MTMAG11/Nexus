// Made-up course data in the shape of real Schoology pages. No real names, ids or addresses.
(() => {
  const row = (kind, id, title, { due, body, href } = {}) => `<tr class="dr type-${kind} odd" id="n-${id}"><td class="folder-contents-cell"><div class="s-material-folder-row-wrapper">
    <span class="item-icon"><span class="visually-hidden">${kind}</span></span><div class="item-info"><div class="item-title"><a href="${href || `/assignment/${id}`}">${title}</a></div>
    ${body ? `<div class="item-body"><p>${body}</p></div>` : ''}<div class="item-subtitle">${due ? `<span class="small gray">Due ${due}</span>` : ''}<span class="lesson-plan-wrapper">0 lesson plans</span></div></div></div></td></tr>`;
  const folder = (course, id, name) => `<tr class="material-row-folder dr even" id="f-${id}"><td class="folder-contents-cell"><div class="s-material-folder-row-wrapper"><div class="materials-folder item-info"><div class="folder-title"><a href="/course/${course}/materials?f=${id}">${name}</a></div></div></div></td></tr>`;
  const materials = (rows) => `<html><body><nav><div class="folder-title"><a href="/course/7999/materials?f=999">Breadcrumb</a></div></nav><div id="main-inner"><table id="folder-contents-table"><tbody>${rows}</tbody></table></div></body></html>`;
  const assignment = ({ title, due, description, category = 'Homework', side = '', grade = '' }) => `<html><body>
    <div id="center-top"><h1 class="page-title">${title}<span class="content-top-below-title"><button class="lesson-plan-label"><span class="lesson-plan-count">0</span> <span class="lesson-plan-text">lesson plans</span></button></span></h1></div>
    <div id="main-inner"><div class="assignment-details"><p class="due-date"></p><p class="due-date">Due: ${due}</p></div>
      <div class="info-container"><div class="info-text"><div class="info-body">${description}</div></div>
        <div class="grade-item-header-buttons"><div class="grading-category assignment-param"><span class="param-name">Category:</span> ${category}</div>
        <div class="grading-period assignment-param"><span class="param-name">Period:</span> S1 26-27</div><div class="grading-grade"><span class="grade-title">Grade:</span> ${grade}</div></div></div>
      <form><input type="hidden" name="form_token" value="secret-jwt-should-never-be-read"></form></div>
    <div id="right-column">${side}</div></body></html>`;
  const revision = (state, words) => `<div id="dropbox-revisions" class="dropbox-revisions"><ul><li><a class="dropbox-view-link" href="/assignment/1/dropbox/view/2?revision=1"><span class="submission-status ${state}">${words}</span></a></li></ul></div>`;
  const submit = '<div class="submit-assignment"><a class="link-btn add dropbox-submit" href="/assignment/1/dropbox/submit"><span>Submit Assignment</span></a></div>';
  const course = (id, parent, name, section) => `<li id="course-${parent}" class="course-item list-item"><p class="course-info"><span class="course-title">${name}</span><span class="course-code gray">X1</span></p>
    <div class="sections-list"><div id="section-${id}" class="section-item student-section"><a href="/course/${id}"><span class="course-icon"></span>${section}</a></div></div></li>`;
  const upcoming = (day, id, title, time, start) => `<div class="date-header hidden"><h4>${day}</h4></div><div class="upcoming-event course-event hidden" data-start="${start}" data-locked=""><div class="upcoming-item-content">
    <span class="infotip" aria-label="HIST1-S1-A"><a href="/assignment/${id}">${title}</a><span class="upcoming-time singleday">${time}</span></span></div></div>`;

  const pages = {
    '/courses': `<html><body><ul class="courses-listing mycourses">${course('7100', '7000', 'World History', 'HIST1-S1-A')}${course('7200', '7001', 'Biology', 'BIO1-S1-B')}</ul></body></html>`,
    '/course/7100/materials': materials(folder('7100', '501', 'Unit 1') + folder('7100', '502', 'Locked unit')
      + row('assignment', '8000001', 'Map quiz prep', { due: 'Wednesday, December 16, 2026 at 1:30 pm' })
      + row('document', '600', 'Syllabus', { href: '/course/7100/materials/link/view/600' })
      + row('discussion', '601', 'Introductions', { href: '/course/7100/materials/discussion/view/601' })),
    '/course/7100/materials?f=501': materials(folder('7100', '501', 'Back to Unit 1') + folder('7100', '503', 'Homework')
      + row('assignment', '8000002', 'Read the chapter', { due: 'Friday, December 18, 2026 at 12:00 pm', body: 'Read pages 1 to…' })
      + row('assessment', '8000003', 'Unit test', { href: '/assignment/8000003' })
      + row('discussion', '8000004', 'Debate thread<span class="discussion-unread-counter">2</span>', { due: 'Friday, December 4, 2026 at 8:10 am', href: '/course/7100/materials/discussion/view/8000004' })),
    '/course/7100/materials?f=503': materials(row('assignment', '8000005', 'Lab write-up', { due: 'Monday, December 7, 2026 at 11:59 pm' })),
    '/course/7200/materials': materials(''),
    '/course/7100/calendar_ajax': JSON.stringify('<div class="upcoming-events"><div class="upcoming-list">'
      + upcoming('Friday, December 18, 2026', '8000002', 'Read the chapter', '12:00 pm', 1797624000)
      + upcoming('Wednesday, December 16, 2026', '8000001', 'Map quiz prep', '1:30 pm', 1797456600)
      + upcoming('Thursday, December 17, 2026', '8000006', 'Off by an odd amount', '9:00 am', 1797529507).replace('8000006', '8000001').replace('Off by an odd amount', 'Map quiz prep')
      + upcoming('Thursday, December 17, 2026', '8000001', 'Map quiz prep', '9:00 am', 'soon') + '</div></div>'),
    '/course/7200/calendar_ajax': JSON.stringify(''),
    '/assignment/8000001': assignment({ title: 'Map quiz prep', due: 'Wednesday, December 16, 2026 at 1:30 pm', description: '<p>Study the map.</p>', side: submit }),
    '/assignment/8000002': assignment({ title: 'Read the chapter', due: 'Friday, December 18, 2026 at 12:00 pm', category: 'Major Assessment',
      description: '<p>Read pages 1 to 20.</p><p>Answer the questions.</p><img src=x onerror="window.pwned=1"><script>window.pwned=1<\/script><div class="attachments"><a href="/link?path=https%3A%2F%2Fdocs.google.com%2Fdocument%2Fd%2Fabc">Notes</a><a href="javascript:alert(1)">bad</a></div>',
      side: revision('ontime', 'On time') + submit, grade: '<span class="received-grade">18</span><span class="max-points">/20</span><span class="infotip"><span class="infotip-content">A private comment</span></span>' }),
    '/assignment/8000003': assignment({ title: 'Unit test', due: 'Friday, December 11, 2026 at 9:00 am', category: 'Tests', description: '<p>In class.</p>', grade: '<span class="no-grade">N/A</span>' }),
    '/assignment/8000005': assignment({ title: 'Lab write-up', due: 'Monday, December 7, 2026 at 11:59 pm', description: '<p>Write it up.</p>', side: revision('late', 'Late') + submit }),
  };
  window.SchoologyFixtures = { origin: 'https://school.schoology.com', pages, payload: null };
})();
