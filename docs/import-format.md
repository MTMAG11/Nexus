# Import format, version 1

Used by the extension's export file and the native messaging bridge.

```json
{
  "format": "nexusdesk-import",
  "formatVersion": 1,
  "parserVersion": "1.0",
  "complete": true,
  "warnings": [],
  "assignments": [
    {
      "schoologyId": "1234567",
      "title": "Required",
      "courseName": "Optional",
      "due": "2026-12-18T21:00:00Z",
      "description": "Optional",
      "url": "https://example.schoology.com/assignment/1234567",
      "resources": [{ "title": "Rubric", "url": "https://example.com/r" }]
    }
  ]
}
```

`due` is an absolute time (`Z` or `±hh:mm`), a local `yyyy-MM-ddTHH:mm`, or a date `yyyy-MM-dd`.
Only http(s) links are kept. Limits: 5 MB, 2000 assignments.

Bridge host `com.nexusdesk.bridge`: request `{"type": "ping" | "preview" | "import", "payload": …}`, reply
`{"ok", "error", "statuses", "queued", "lastImport"}`.
