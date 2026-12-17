# Audit notes, 1.4.2.3

- Engine vs Schoology: the what-if base is built from the report's rows. Differences against a recorded grade can only come from what
  the report does not show or the engine cannot use: rubric, letter or text grades with no points, Missing work (left out), work with
  no maximum, extra credit, dropped scores, overrides, or a category whose own recorded grade already disagrees with its rows. The
  inspector measures each of these for the course on screen. Nothing is adjusted to match. The Biology case (recorded 93.9%,
  calculated 92.56%) could not be reproduced without that account's report; open What-if on that course to see which cause applies.
- Interaction audit: the course card is the only draggable element. It refuses a drag that begins on a control. The colour picker is
  a viewport-clamped popover above the cover editor (z-index) with sticky actions; verified with real pointer drags at 520, 640 and 900
  px heights. Native HTML5 card reordering cannot be driven by synthetic input in headless Chrome.
