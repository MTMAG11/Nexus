# Audit notes, 1.4.2.2

- Missing letters: `pair()` only derived a letter when the scale was confirmed (`scaleIsYours`). Real users had never confirmed one,
  so the dashboard showed percentages alone. The 1.4.2.1 tests seeded a confirmed scale and so did not see it. Now the standard
  preset stands in (marked `assumed`) and a link leads to Grades, Scales.
- Assignment placement: 1.4.2.1 had not moved the panel (it was inserted after Schoology's header). It is now the last child of the
  main content column. The container ids are Schoology's and could not be checked against the live site; the fallback is the end of
  the page body.
- Picker dragging: the card is `draggable`, and the inline picker lived inside it. The panel is now outside the card and swallows
  pointer and drag events; the card also refuses a drag that began on a control.
- Not verifiable here: native HTML5 card dragging cannot be driven by synthetic input in headless Chrome, so card reordering is
  covered by the existing drop tests and slider dragging by real pointer events.
