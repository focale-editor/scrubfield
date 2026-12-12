<p align="center">
  <img src="screenshots/overview.png" alt="ScrubField package illustration" width="180">
</p>

# ScrubField

ScrubField is a number field for Flutter editors, modeled on the inputs of design applications. Users can type arithmetic with units, such as `3 cm + 12 px`, drag the label to scrub the value, or nudge it with the arrow keys.

The field separates live previews from committed values, so a whole drag or a typed expression becomes a single undo entry. Its expression parser is also available on its own through `tryEvaluateNumericExpression`.

![Width and opacity with a live preview and physical unit selector.](screenshots/example.png)

## Supported features

- Expressions with parentheses, percentages and scientific notation, using the decimal separators and digits of the user's locale.
- Unit suffixes converted into the displayed unit. Pixels, inches, centimeters, millimeters, points and picas are built in, and you can add your own.
- Separate callbacks for previews, incomplete text and committed values.
- Mixed values for multiple selections, minimum and maximum limits, error messages and a custom parser.

## Installation

Add ScrubField to a Flutter project, together with `material_ui`, which provides the widgets used below:

```sh
flutter pub add scrubfield material_ui
```

## Usage

Keep the value in a `State` object and update it when the field commits:

```dart
import 'package:material_ui/material_ui.dart';
import 'package:scrubfield/scrubfield.dart';

double width = 640;

@override
Widget build(BuildContext context) => ScrubField(
  label: 'Width',
  value: width,
  min: 1,
  max: 8192,
  suffix: 'px',
  unitScales: LengthUnit.pixels.scales(300),
  percentageReference: width,
  onCommitted: (value) => setState(() => width = value),
);
```

Here, `unitScales` converts each unit to pixels at 300 dpi, so typing `2 in` commits 600. `25%` resolves against the current width. Dragging the label or pressing Up and Down changes the value by `step`. Shift multiplies the step by ten and Alt divides it by ten. Add `onChanged` to preview the value while the user drags.

## More documentation

- [Usage guide](docs/usage.md): units and percentages, gestures, validation and parser limits.
- [API reference](https://pub.dev/documentation/scrubfield/latest/)

## Example and development

The [example](example/lib/main.dart) is an image size form with width and opacity fields and a unit selector. Run it from a local checkout:

```sh
cd example
flutter pub get
flutter run -d linux
```

See the [contributing guidelines](CONTRIBUTING.md) for development setup and checks.

---

Built for **[Focale](https://focale-editor.app)**, an advanced local image editor. Discover what these packages make possible in a real creative workflow.
