# Official gradebook: what is and is not extracted

## Status in V1.3.0: the grade report is read

The owner verified on one real account that `/grades/grades` returns the report in the page's own HTML (status 200), with
the same rows in the fetched page as in the rendered one. How many courses, periods and categories there are varies.

- Rows: `tr.report-row` with `course-row`, `period-row`, `category-row`, `item-row`; `data-id`, `data-parent-id`.
- Columns: `.title-column`, `.grade-column`, `.comment-column` (not read). Weights: `.percentage-contrib`.
- Grades: `.numeric-grade`, `.alpha-grade`, `.rounded-grade`, `.awarded-grade`, `.course-grade-text`, `.max-grade`,
  `.no-grade`, `.exception-grade-wrapper`, `.missing`, `.grade-pending-icon`, rubric classes.
- Period ids repeat across courses and `0` means "no grading period", so keys combine course, period and category.

**Not verified, and treated conservatively:** what the course row's `data-id` corresponds to on other schools (a course
is linked only when that id, or a course link around the row, matches a known course, never by name); rubric scores
(never turned into points); exception texts beyond exempt/excused; how the school rounds, drops scores or treats empty
categories. The test fixture `tests/fixtures/grade-report.js` is invented data in this shape.

## Status in V1.0.1 (historical)

Nexus Extension does **not** read Schoology's official gradebook. No gradebook page structure and no documented
gradebook endpoint has been verified, and the extension does not guess at undocumented pages. What it does:

- Per-assignment grades are read from the assignment and materials pages the extension already visits (the grade text
  Schoology prints there, for example `18/20`).
- The grade calculator works from those scores and from categories and weights **the student enters**. It is a
  calculation, labelled as one, and never presented as the official grade.
- The official course grade can be **typed in by the student** (Grades screen). The calculator then says how far its
  own result is from it and lists the usual reasons (different weights, dropped scores, missing work treated
  differently, grades not yet read).
- Nothing is invented: when there are no scores, no grade is shown.

## What would be needed to extract the official gradebook

A real, sanitized sample of the page (or of the response the page itself loads), from a signed-in student, covering:

1. The course grade as printed (letter and/or percent) and the grading period selector.
2. Category rows with weights, and per-assignment rows with score, maximum, and status text for missing, excused,
   exempt or ungraded work.
3. Whether the page loads its data with its own scripts (and from which address), or has it in the page HTML.

## How to capture a sample safely

1. Open the gradebook of one course in Chrome while signed in.
2. Choose *Save Page As > Webpage, HTML only* (or copy the element in DevTools: right-click the grades table > *Copy > Copy outerHTML*).
3. Before sharing, open the file in a text editor and **remove or replace**: your name and email, teacher names, the
   school's name and domain, every `href` that contains an id, any text in `<script>` tags, cookies, tokens, and any
   hidden form field. Replace real course and assignment titles with placeholders.
4. Do not share a HAR file or the network tab: they contain cookies and tokens.
5. A sample with invented numbers is fine; the structure is what matters.

With such a sample the parser can be extended and tested against a synthetic fixture built from it. Until then the
official grade stays a student-entered value and the calculator stays an estimate.

See `v1.2.0.md` for the evidence to send and how it should be sanitized (V1.2.0 still does not read the gradebook).
