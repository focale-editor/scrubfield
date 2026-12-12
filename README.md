<p align="center">
  <img src="screenshots/overview.png" alt="ScrubField package illustration" width="180">
</p>

# ScrubField

ScrubField brings precise number entry to Flutter editors. Type `3 cm + 12 px`, drag the label for a live preview, or adjust the value with the arrow keys.

![Width and opacity with a live preview and physical unit selector.](screenshots/example.png)

## Supported features

- Bounded arithmetic with parentheses, percentages, scientific notation and localized decimals.
- Caller-defined suffixes plus pixel, inch, centimeter, millimeter, point and pica conversions.
- Separate preview, validity and commit callbacks for undoable edits.
- Mixed values, min/max limits, error messages and a custom parser.

## Getting started

```sh
flutter pub add scrubfield material_ui
```

```dart
import 'package:scrubfield/scrubfield.dart';
import 'package:material_ui/material_ui.dart';
```

In a stateful widget, place the following members in the `State` class. The example uses a `MaterialApp` and a `Scaffold`.

```dart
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

See the [usage guide](docs/usage.md) for details and limits.

## Example

Run the [example](example/lib/main.dart) from a local checkout.

```sh
cd example
flutter pub get
flutter run -d linux
```

See the [contributing guidelines](CONTRIBUTING.md) for development setup and checks.

---

Built for **[Focale](https://focale-editor.app)**, an advanced local image editor. Discover what these packages make possible in a real creative workflow.
