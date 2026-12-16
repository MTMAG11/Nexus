# What counts as past due (1.3.3)

A passed deadline is not evidence of unfinished work. Each assignment has four separate facts: the deadline (future,
past or none), what Schoology says about the work, your own tick, and when each was last read.

## Schoology's word
| Status | Evidence |
|---|---|
| missing | The grade report marks it Missing (unless a submission was seen after the report was read) |
| exempt | The report marks it exempt or excused |
| pending | The report says it was submitted and not yet graded |
| graded | A real value: points (zero counts), a percentage, a letter or a rubric value. A dash or an empty box is not one |
| submitted, late | Its page shows the submission |
| not-submitted | Its page shows an empty drop box |
| unknown | Anything else |

## Where it appears
| Deadline and status | Shown as |
|---|---|
| Missing | Missing or overdue |
| Missing, and you ticked it | Check status (both are kept) |
| Exempt, pending, graded, submitted, late | Finished |
| Ticked by you | Done here |
| Future | Coming up |
| Past, on Schoology's Overdue list, or drop box seen empty after the deadline | Missing or overdue |
| Past, nothing either way | Check status ("older, unconfirmed"), never counted as overdue |
| No date | No due date |

Report entries are matched by Schoology's id and material type, and only within the matched course. Nothing is matched
by title. Work the report marks Missing is listed even when its course pages were never read. The same rows drive the
dashboard, To do, course cards, Assignments, calendar and search.

A deadline moved later clears an earlier "overdue" mark. When Schoology's Overdue list and the deadline still disagree,
Nexus says "check date" instead of choosing one.

## Limits
- Without a grade report (not read yet, or a course not matched to it), old work tends to show as "Check status".
- If a teacher removes a drop box, an earlier hand-in is kept and the row says the page no longer shows the box. An
  empty box seen earlier is forgotten. A part missing from a page is never taken as proof of withdrawal.
- A grade report entry is used for an assignment only when one report course lists it and nothing contradicts the
  course it was collected in (1.3.4). Listed by two report courses (ambiguous), or under another course (conflict), it
  changes nothing: not completion, Missing, exemption or grade, and the row says why.

## Review findings and what was done
| Finding | Result |
|---|---|
| Unknown past work shown as overdue | Fixed |
| Missing flag ignored | Fixed |
| Removed grade stayed | Fixed for grades; a removed drop box is marked (1.3.4) |
| Same number on different material types | Report matching separates them; the saved page cache is still keyed by id alone (possible risk, not observed) |
| Folder links into another course | Ignored; a redirect must land on the same page |
| Trimming for space left "indexed" | The removal is recorded and shown; nothing is re-read automatically |
| Conflicting account ids on a page | Treated as not confirmed |
| Incomplete report in what-if grades | Missing is no longer counted as zero unless you choose that; exempt is left out |
| One vague warning for every unread page | Named by kind, with a list under "What was missed" |
