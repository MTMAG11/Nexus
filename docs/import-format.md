# Import format, version 1

Used by the extension's export file and the native messaging bridge.

```json
{
  "format": "nexusdesk-import",
  "formatVersion": 1,
  "parserVersion": "1.5.0",
  "complete": true,
  "warnings": [],
  "account": { "host": "example.schoology.com", "userId": "12345" },
  "courses": [{ "id": "100", "name": "World History", "section": "HIST1-A", "complete": true,
                "scannedAt": "2026-12-15T12:00:00Z", "warnings": [] }],
  "assignments": [
    {
      "schoologyId": "1234567",
      "title": "Required",
      "courseName": "Optional",
      "due": "2026-12-18T21:00:00Z",
      "dueLocal": "2026-12-18T13:00",
      "dueText": "Due Friday, December 18, 2026 at 1:00 pm",
      "overdue": false,
      "description": "Optional",
      "url": "https://example.schoology.com/assignment/1234567",
      "resources": [{ "title": "Rubric", "url": "https://example.com/r" }],
      "kind": "assignment",
      "courseId": "100",
      "host": "example.schoology.com",
      "folder": ["Unit 1"],
      "category": "Homework",
      "period": "S1",
      "grade": "18/20",
      "submission": "submitted",
      "missing": false,
      "descriptionComplete": true,
      "absent": ["resources"],
      "checkedAt": "2026-12-15T12:00:00Z"
    }
  ]
}
```

`due` is an absolute time (`Z` or `±hh:mm`), a school-local `yyyy-MM-ddTHH:mm`, or a date `yyyy-MM-dd`.
A local time is converted with the school time zone set in the app; without one only its day is used.
`dueLocal` (optional) is the written school time that goes with an absolute `due`; `dueText` is what was
displayed. `overdue` (optional) is true when Schoology lists it under Overdue. `url` must be on `schoology.com`; resource links may be any http(s) address.

`account` (optional) is sent over the direct connection only, never written to export files. Once Desk is linked to an account
(see [sync.md](sync.md)) it refuses a payload that names another.

Everything added in 1.2 is optional, so older export files still import. `kind` is `assignment`, `assessment`
or `discussion`; `submission` is `submitted`, `late` or `missing` and is left out when unknown.
`settled` is true when the grade report has the work graded, excused or waiting for a grade: the fact alone, never the score. It is not late then. Left out by
older extensions and when no report says anything.

`missing` is true when Schoology's grade report marks the work Missing and false once a later report no longer does; it is left out when no
report says anything. An `overdue` once given stands until a hand-in, a grade or a deadline on a later day: leaving it out later takes nothing
back. What each product then calls missing, overdue, handed in or not known is fixed by `Contracts/status-vectors.json`.
`descriptionComplete` marks a whole description, which a shorter preview never replaces. `courses` records
which courses were scanned and how completely. A missing value never erases one already stored.

Large sets are sent in several requests.

Limits: 5 MB, 2000 assignments, JSON nesting 8. Titles are cut at 500 characters, course names and `dueText`
at 200, descriptions at 20,000, resources at 50 per assignment. `schoologyId` must be 4–20 digits; the extension leaves it out for the rare item whose number
is also used by another kind of work, and the app then matches by address.

## Bridge protocol

Host `com.nexusdesk.bridge`, standard Native Messaging framing.

| Request | Reply |
|---|---|
| `{"type": "ping"}` | `ok`, `lastImport` |
| `{"type": "preview", "payload": …}` | `statuses`: `new`, `updated`, `synced`, `deleted` or `invalid` per item, and `conflicts` |
| `{"type": "import", "payload": …}` | `queued` (count) and `batch` (name). Not yet imported. |
| `{"type": "status", "batches": [...]}` | `receipts`: per batch `status` `queued`, `imported`, `failed` or `unknown`, plus `message` and `rejected` ids |

The app writes a receipt after it has saved (or failed to save) each batch and keeps the last 200.

## Missing, empty and removed

A field that is missing from an item means **not retrieved**: Nexus Desk keeps whatever it already has.
A field is only treated as removed when the item says so explicitly:

- `descriptionComplete: true` says the assignment's own page was read in full.
- `absent` then lists what that page showed to be empty: `"description"`, `"resources"`.

Nexus Desk honours `absent` only for the browser extension, only together with `descriptionComplete`, and
ignores it if the same item carries a value for that field. Text you wrote or edited yourself (a locked
field) is never removed. Each removal keeps its evidence (`absentAt`) on the source record. If an import
would remove descriptions or attachments from more than twelve assignments at once, and from over 30% of
the pages it read, none of the removals are applied and the import is reported as partial.

## Native messaging replies

`preview` answers with `statuses`, `conflicts` (an overall count) and `conflicted` (the Schoology ids that
have open conflicts). The extension adds the ids up across batches, so a large scan counts each once.
