# Approved tutorial visual guidance follow-up

Baseline: build 295, product commit fda197a4, registered through main patch 35. Publication remains blocked pending owner acceptance.

## Displayed stages 4 and 5

The owner explicitly selected surrounding dimming with a cutout and arrow at an actual filter selector. This supersedes the earlier no-dimming request for these two stages only. Stage 4 controls filter visibility; stage 5 controls tunneling versus DIRECT. Use existing real controls/handlers, arbitrary visible filter names, and actual hitboxes. Preserve the current interaction gates, scrolling/back access, and resolved-selection/pending-clear fixes. Do not introduce a tutorial-only copy of the control.

## Before displayed stage 8

After the scrolled ping lesson, reveal the actual Access/apps-list button before showing its highlight/arrow and instruction. Handle a target that is not laid out, absent, or already visible without unbounded scrolling or timers. Preserve the existing safe viewport and first-run-only automatic entry.

Opening Access must still show the non-dimming guidance on the real apps list. Neither a highlight nor an animation may bring the final tile page forward before that list closes.

## Final Android tile step

Add a compact generic Android schematic showing shade pull-down, the edit/pencil action, and adding the Portal tile. Use Flutter/vector primitives and existing assets, not a generated screenshot or a new dependency. Keep completion available immediately and do not require adding an actual tile.

The animation must stop outside resumed/visible lifecycle, honor reduced motion with a useful static sequence, dispose all controllers, and avoid network requests or periodic background timers. Keep text localized, meaningful to screen readers, and usable with narrow layouts and large text.

## Final tile drag (owner correction)

The third step must show the Portal tile marked with Cyrillic «П» being dragged upward from the available tiles into the active grid, never a plus-tap. The lower slot and the upper destination stay visible; the tile and the fingertip share one trajectory. The step label follows the gesture in every shipped locale (RU: «Перетащите П наверх»).

## Verification and integration

- Behavioral RED/GREEN for actual selector hitboxes and actions, scrolled target reveal, Access lesson ordering, animation progression, reduced motion, lifecycle suspension, disposal, and layout.
- Parent integrates the independent animation into the final card after reviewing both changes.
- Separate owning patches in pipeline/main; recompute product tree and prove replay/reverse before packaging.
- Verify on Motorola before claiming device acceptance; no public upload from this work.
