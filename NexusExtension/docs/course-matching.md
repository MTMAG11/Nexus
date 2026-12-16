# Which course each grade report entry belongs to

## What was seen
On one real account Schoology's grade report numbered five of seven courses differently from the course list
(`/courses`). The course list's `course-<number>` element id was a third number. The report names each course only in a
heading that expands it (`href="#"`), as "Course name: Section"; there is no course link. What the numbers mean is not
established, so they are only compared for equality.

## Rules (`src/core/report.js`, used by every screen, GPA and history)
1. **Same number.** The report's number is a known course, unless another course is named by at least two of its
   assessments and by more of them than this one (1.3.4).
2. **Your choice**, while the course still exists, the heading is unchanged and the course list still says the same,
   and rule 1's exception does not apply. A contradicted choice is kept, but not used.
3. **Name and section.** The whole heading equals Schoology's own "name: section" (never your nickname) for exactly one
   course. Spacing, case and colon spacing are ignored; nothing else is, and a name alone never matches.
4. **Shared assignments.** At least two different assignment links in the report entry are listed by exactly one course
   (by several identically headed courses, by one of them) and none by another. One listed by two courses counts for none.
5. **An earlier match**, while the course exists, the heading is unchanged and no assessments point elsewhere.

Two or more different assessments in another course, at least as many as in the chosen one, make rules 1 and 3 a
conflict. Two report entries with equally strong claims on one course are both left unlinked.

## What is remembered
Per verified account, for matches made by rules 2 to 4: report number, course number, rule, normalised heading, count of
shared assignments and times. A heading or course change drops it. History is dated when the report was read; removing
your own link also removes the history it caused. Grade history and saved work stay under the course list's numbers.

## Limits
Courses without a matching heading need assignments from their materials to have been collected. Identically headed
sections with no shared assignments need you to choose. Discussions are compared only with discussions.
