# Using ScrubField

## Editing contract

Provide a finite value in the displayed unit. A plain number uses that unit. A suffix is multiplied by its entry in `unitScales`. For example, `LengthUnit.pixels.scales(254)` maps one centimeter to 100 pixels. Supplying `suffix` alone only changes presentation, except that a percent suffix treats a standalone percent as percentage points.

A percentage within an expression is a ratio. With a fixed reference of 640, `25%` gives 160 and `640 * 25%` also gives 160. Keep the reference stable during a preview. Use `LengthUnit.fromPixels` and `toPixels` around a unit selector.

## Gestures and validation

Use `onChanged` for live previews and `onCommitted` for a single history entry. Enter and blur submit. Escape abandons typing. Up/Down and each pixel of horizontal label drag use `step`. Shift multiplies it by ten and Alt by one tenth.

The parser accepts at most 256 UTF-16 code units, 32 nesting levels and 128 operations. Invalid input returns null. A commit clamps out-of-range values. A custom parser replaces the arithmetic parser and must return a finite value or null. Use `onValidityChanged` to disable a parent form's submit action while text is incomplete.
