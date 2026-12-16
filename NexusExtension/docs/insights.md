# Grade insights, changes and display (1.3.4)

Everything here is arithmetic on the grade report already read for the Grades screen. No extra requests, no cloud, no
advice and no mastery scores (`src/core/insights.js`).

## Insights
- **Effect of one score**: the grade as calculated now minus the grade calculated without that score, by the same engine
  as what-ifs. It therefore respects category weights.
- **Points lost by a category**: its share of the used weights times what it is short of 100%.
- **Check against Schoology**: if the calculation is within 0.5 points of the official percentage it is said so;
  otherwise, or with no official percentage, the effects are labelled approximate.
- **By course folder**: points earned over points possible by the teacher's top-level folder. Not a grade (weights are
  ignored) and only shown when the work really is in folders. Categories are never treated as topics, and titles are
  never used to guess a unit.

Not known from the report, so never applied: dropped scores, teacher overrides, extra-credit rules, rounding, how
grading periods combine, rubric scales. Letter-only and rubric-only scores have no number and are not counted.

## Changes between readings
With grade history on, each new reading is compared with the one before: newly graded, score changed, grade no longer
shown, Missing added or removed, exempt, category grade or weight. Each is dated when Nexus saw it. Work that is merely
absent from a reading is never reported as removed. Nothing exists from before 1.3.4 or before history was switched on.

## Keeping history
Grade history and changes are never thinned to make room. At 20,000 observations or 5,000 changes nothing further is
added and nothing is removed. They are deleted only by "Clear all grade history", by removing a course link you made
(after a confirmation that says how many), by erasing all Nexus data, or by removing the extension. They are not part of
the settings export.

## How grades are shown
"Show grades as" changes only the screen: as Schoology gives it (default), percentage, letter, or both. A letter worked
out from a percentage is marked "converted" and needs a grading scale you entered or confirmed. A letter is never given
a percentage; at most the range your scale gives it. GPA does not depend on this setting.
