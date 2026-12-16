# How records are identified

Everything is filed under the account (`host|userId`). Within it:

| What | Id |
| --- | --- |
| Assignment or assessment | Schoology's number |
| Discussion | `d` + Schoology's number (Schoology numbers discussions apart) |
| Course | Schoology's course number |

Ticks, seen grades, what-ifs and category choices use that id; notes use `a:` + id. Titles, dates, order and grades
never identify anything. Nexus Desk is sent Schoology's number, as before.

Records from 1.3.4 and earlier are moved when the extension starts. A tick or note moves to a discussion only when the
collected item shows that the number is a discussion's; where that cannot be known it stays as it was. Moving is
repeatable and never writes over an existing record.

For the planned sync work: ids are stable across collections and devices for one account. There are no revision clocks
or deletion markers yet.
