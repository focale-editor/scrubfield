import 'package:material_ui/material_ui.dart';
import 'package:scrubfield/scrubfield.dart';

/// Starts the standalone ScrubField playground.
void main() => runApp(const DemoApp());

/// Demonstrates a host application with an independent layout and theme.
class DemoApp extends StatelessWidget {
  /// Creates the sample application.
  const DemoApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'ScrubField',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff315995)),
      scaffoldBackgroundColor: const Color(0xffebeff6),
    ),
    home: const Scaffold(body: SafeArea(child: _Demo())),
  );
}

/// Holds the editable example data.
class _Demo extends StatefulWidget {
  /// Creates the interactive example.
  const _Demo();

  @override
  State<_Demo> createState() => _DemoState();
}

/// Rebuilds the example on each user edit.
class _DemoState extends State<_Demo> {
  /// Length stored in pixels, independent of the selected unit.
  double _width = 1440;

  /// Current unit of display.
  LengthUnit _unit = LengthUnit.pixels;

  /// Current output opacity.
  double _opacity = 82;

  /// Pixel density used for physical inputs.
  static const double _dpi = 144;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 500 ? 14 : 28),
            child: Column(
              mainAxisSize: .min,
              crossAxisAlignment: .stretch,
              children: [
                const Text(
                  'ScrubField',
                  style: TextStyle(color: Color(0xff335ca1), fontWeight: .w700, letterSpacing: 1.2),
                ),
                const SizedBox(height: 8),
                Text('Image dimensions', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: .w700)),
                const SizedBox(height: 6),
                const Text('Drag a label or type an expression such as 3 cm + 12 px. Hold Shift for larger steps or Alt for finer control.', style: TextStyle(color: Color(0xff475675), height: 1.5)),
                const SizedBox(height: 22),
                Column(
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: DropdownButton<LengthUnit>(
                        value: _unit,
                        items: [for (final LengthUnit unit in LengthUnit.values) DropdownMenuItem(value: unit, child: Text(unit.suffix))],
                        onChanged: (unit) {
                          if (unit != null) {
                            setState(() => _unit = unit);
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    ScrubField(
                      key: ValueKey(_unit),
                      label: 'Width',
                      value: _unit.fromPixels(_width, _dpi),
                      suffix: _unit.suffix,
                      unitScales: _unit.scales(_dpi),
                      percentageReference: _unit.fromPixels(_width, _dpi),
                      step: _unit == LengthUnit.pixels ? 1 : 0.1,
                      min: 0,
                      max: _unit.fromPixels(8000, _dpi),
                      onCommitted: (value) => setState(() => _width = _unit.toPixels(value, _dpi)),
                    ),
                    const SizedBox(height: 18),
                    ScrubField(
                      label: 'Opacity',
                      value: _opacity,
                      min: 0,
                      max: 100,
                      suffix: '%',
                      onChanged: (opacity) => setState(() => _opacity = opacity),
                      onCommitted: (opacity) => setState(() => _opacity = opacity),
                    ),
                    const SizedBox(height: 24),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: (_width / 2400).clamp(0.015, 1),
                        child: Container(
                          height: 64,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            color: const Color(0xff146bbc).withValues(alpha: _opacity / 100),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text('${_width.toStringAsFixed(1)} px   ·   ${_opacity.toStringAsFixed(1)}%   ·   ${_dpi.round()} dpi'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
