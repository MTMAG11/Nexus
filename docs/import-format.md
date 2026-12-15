# Import format, version 1

Used by the extension's export file and the native messaging bridge.

```json
{
  "format": "nexusdesk-import",
  "formatVersion": 1,
  "parserVersion": "1.2",
  "complete": true,
  "warnings": [],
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
      "descriptionComplete": true,
      "checkedAt": "2026-12-15T12:00:00Z"
    }
  ]
}
```

`due` is an absolute time (`Z` or `±hh:mm`), a school-local `yyyy-MM-ddTHH:mm`, or a date `yyyy-MM-dd`.
A local time is converted with the school time zone set in the app; without one only its day is used.
`dueLocal` (optional) is the written school time that goes with an absolute `due`; `dueText` is what was
displayed. `overdue` (optional) is true when Schoology lists it under Overdue. `url` must be on `schoology.com`; resource links may be any http(s) address.

Everything added in 1.2 is optional, so older export files still import. `kind` is `assignment`, `assessment`
or `discussion`; `submission` is `submitted`, `late` or `missing` and is left out when unknown.
`descriptionComplete` marks a whole description, which a shorter preview never replaces. `courses` records
which courses were scanned and how completely. A missing value never erases one already stored.

Large sets are sent in several requests.

Limits: 5 MB, 2000 assignments, JSON nesting 8. Titles are cut at 500 characters, course names and `dueText`
at 200, descriptions at 20,000, resources at 50 per assignment. `schoologyId` must be 4–20 digits.

## Bridge protocol

Host `com.nexusdesk.bridge`, standard Native Messaging framing.

| Request | Reply |
|---|---|
| `{"type": "ping"}` | `ok`, `lastImport` |
| `{"type": "preview", "payload": …}` | `statuses`: `new`, `updated`, `synced`, `deleted` or `invalid` per item, and `conflicts` |
| `{"type": "import", "payload": …}` | `queued` (count) and `batch` (name). Not yet imported. |
| `{"type": "status", "batches": [...]}` | `receipts`: per batch `status` `queued`, `imported`, `failed` or `unknown`, plus `message` and `rejected` ids |

The app writes a receipt after it has saved (or failed to save) each batch and keeps the last 200.
