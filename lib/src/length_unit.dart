/// A physical unit used to display and enter document-space lengths.
enum LengthUnit {
  /// One pixel in the document raster.
  pixels,

  /// One physical inch.
  inches,

  /// One centimetre.
  centimeters,

  /// One millimetre.
  millimeters,

  /// One typographic point, equal to 1/72 inch.
  points,

  /// One pica, equal to 1/6 inch.
  picas;

  /// Converts [pixels] at [dpi] into this unit.
  double fromPixels(double pixels, double dpi) => switch (this) {
    .pixels => pixels,
    .inches => pixels / dpi,
    .centimeters => pixels / dpi * LengthUnits.centimetersPerInch,
    .millimeters => pixels / dpi * LengthUnits.millimetersPerInch,
    .points => pixels / dpi * LengthUnits.pointsPerInch,
    .picas => pixels / dpi * LengthUnits.picasPerInch,
  };

  /// Converts [value] expressed in this unit into document-space pixels.
  double toPixels(double value, double dpi) => switch (this) {
    .pixels => value,
    .inches => value * dpi,
    .centimeters => value / LengthUnits.centimetersPerInch * dpi,
    .millimeters => value / LengthUnits.millimetersPerInch * dpi,
    .points => value / LengthUnits.pointsPerInch * dpi,
    .picas => value / LengthUnits.picasPerInch * dpi,
  };
}

/// Constants and conversion helpers for physical document units.
abstract final class LengthUnits {
  /// Number of typographic points in one physical inch.
  static const double pointsPerInch = 72;

  /// Number of picas in one physical inch.
  static const double picasPerInch = 6;

  /// Number of millimetres in one physical inch.
  static const double millimetersPerInch = 25.4;

  /// Number of centimetres in one physical inch.
  static const double centimetersPerInch = 2.54;
}

/// Suffix and scaling information for arithmetic on physical lengths.
extension LengthUnitExpressions on LengthUnit {
  /// Conventional ASCII input suffix.
  String get suffix => switch (this) {
    .pixels => 'px',
    .inches => 'in',
    .centimeters => 'cm',
    .millimeters => 'mm',
    .points => 'pt',
    .picas => 'pc',
  };

  /// Converts mixed units into values expressed in this display unit.
  Map<String, double> scales(double dpi) {
    if (!dpi.isFinite || dpi <= 0) {
      throw ArgumentError.value(dpi, 'dpi');
    }
    return {for (final LengthUnit input in LengthUnit.values) input.suffix: fromPixels(input.toPixels(1, dpi), dpi)};
  }
}
