# mga-lightbar: ag swath guidance lightbar

Ag aircraft fly their spray runs on GPS guidance: a lightbar on the glareshield (Satloc, AgNav and others
make them). This is an independent, generic version for the sim; no code or artwork from those makers.

- **Opens by itself** in the AT-502B, AT-802, Ag-Cat, Dromader and An-2 at the top of the screen; in
  other aircraft use the Lightbar menu.
- **A/B** (the button on the bar, or the Lightbar menu): at the start of the first pass marks **A**, at
  its end marks **B**. A-B is swath 1. After B, A/B steps one swath by hand. It has no key: every Ctrl key
  is taken (Ctrl-Q and Ctrl-O are career mode's).
- **Back to back**: the first turnaround after B picks the side you turned to; each turnaround after that
  moves one swath width further that way. -SW / +SW step by hand.
- **The bar**: 25 lights, the middle three green. Lights come on toward the side to steer (fly to the
  lights); one light is 1.6 ft of cross-track, the outer red ones mean 20 ft or more. The text gives the
  swath number (L or R of A-B), the cross-track to steer (R 12 FT = steer right 12 ft) and SPRAY ON/OFF
  from `/controls/ag/spray`.
- **Swath width**: starting points AT-502B 65 ft, AT-802 80 ft, Ag-Cat 50 ft, Dromader 60 ft, An-2 70 ft,
  others 50 ft. These are estimates, not book figures: set the job's width with W- / W+ (5 ft steps).
- **CLR** clears the A-B line.

Values for tests and the logbook are in `/sim/mga-lightbar/` (`state`, `swath-offset`, `swath-number`,
`xtk-ft` (+ = steer right), `lit-led`, `swath-width-ft`).
Not done: field boundaries, sprayed-area coverage map, flow control, racetrack and squeeze patterns.
