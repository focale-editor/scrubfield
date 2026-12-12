/// Maximum number of UTF-16 code units accepted from one numeric field.
const int maximumNumericExpressionLength = 256;

/// Maximum parenthesis and unary-operator nesting accepted by the parser.
const int maximumNumericExpressionDepth = 32;

/// Maximum arithmetic operations accepted in one expression.
const int maximumNumericExpressionOperations = 128;

/// Recognizes a percentage that occupies the complete input.
final RegExp _standalonePercentage = RegExp(
  r'^([+-]?(?:[0-9]+(?:[\.,][0-9]*)?|[\.,][0-9]+))\s*%$',
);

/// Bidirectional formatting marks inserted by some locales around numbers.
final RegExp _bidirectionalMarks = RegExp('[\u200E\u200F\u061C]');

/// Evaluates a short arithmetic expression, or returns `null` when invalid.
///
/// Unit suffixes are resolved through [unitScales]. A scale converts one unit
/// literal into the caller's display unit. Percent literals act as ratios in
/// arithmetic; a standalone percentage can instead use [percentageReference]
/// or remain in percentage points through [standalonePercentagePoints].
double? tryEvaluateNumericExpression(
  String source, {
  Map<String, double> unitScales = const {},
  double? percentageReference,
  bool standalonePercentagePoints = false,
}) {
  if (source.isEmpty || source.length > maximumNumericExpressionLength) {
    return null;
  }
  final String trimmed = _asciiNumerals(source).trim();
  final RegExpMatch? standalonePercentage = _standalonePercentage.firstMatch(
    trimmed,
  );
  if (standalonePercentage != null) {
    final double? points = _localizedDouble(standalonePercentage.group(1));
    if (points == null) {
      return null;
    }
    final double value = percentageReference != null
        ? percentageReference * points / 100
        : standalonePercentagePoints
        ? points
        : points / 100;
    return value.isFinite ? value : null;
  }

  try {
    final _NumericExpressionParser parser = _NumericExpressionParser(
      trimmed,
      unitScales: unitScales,
    );
    final double value = parser.parse();
    return value.isFinite ? value : null;
  } on _InvalidNumericExpression {
    return null;
  }
}

/// Evaluates an arithmetic expression only when its result is an integer.
///
/// Returns a double for numeric field parsers, rejecting fractional results
/// instead of rounding them. Range validation remains the caller's responsibility.
double? tryEvaluateIntegerExpression(String source) {
  final double? value = tryEvaluateNumericExpression(source);
  return value != null && value == value.roundToDouble() ? value : null;
}

/// Rewrites locale-specific numerals and signs as the ASCII grammar.
///
/// `NumberFormat` may display U+2212 as the minus sign, Arabic-Indic or
/// Persian digits, the Arabic decimal and percent signs, and invisible
/// direction marks. Normalizing them lets the field read its own output.
String _asciiNumerals(String source) {
  final StringBuffer result = StringBuffer();
  for (final int rune in source.replaceAll(_bidirectionalMarks, '').runes) {
    result.writeCharCode(switch (rune) {
      0x2212 => 0x2D,
      0x066B => 0x2E,
      0x066A => 0x25,
      >= 0x0660 && <= 0x0669 => 0x30 + rune - 0x0660,
      >= 0x06F0 && <= 0x06F9 => 0x30 + rune - 0x06F0,
      _ => rune,
    });
  }
  return result.toString();
}

/// Parses one localized finite decimal token.
double? _localizedDouble(String? source) {
  if (source == null) {
    return null;
  }
  final double? value = double.tryParse(source.replaceFirst(',', '.'));
  return value?.isFinite == true ? value : null;
}

/// Implements the bounded recursive-descent numeric grammar.
final class _NumericExpressionParser {
  /// Source expression being parsed.
  final String _source;

  /// Normalized unit suffixes and their display-unit scales.
  final Map<String, double> _unitScales;

  /// Current UTF-16 offset in [_source].
  int _offset = 0;

  /// Current recursive grammar depth.
  int _depth = 0;

  /// Arithmetic operations consumed so far.
  int _operations = 0;

  /// Creates a parser for [_source].
  _NumericExpressionParser(
    this._source, {
    required Map<String, double> unitScales,
  }) : _unitScales = {
         for (final MapEntry<String, double> entry in unitScales.entries)
           if (entry.value.isFinite) entry.key.toLowerCase(): entry.value,
       };

  /// Parses the complete expression and rejects trailing input.
  double parse() {
    if (_source.isEmpty) {
      throw const _InvalidNumericExpression();
    }
    final double value = _expression();
    _skipWhitespace();
    if (_offset != _source.length || !value.isFinite) {
      throw const _InvalidNumericExpression();
    }
    return value;
  }

  /// Parses addition and subtraction.
  double _expression() {
    double value = _term();
    while (true) {
      _skipWhitespace();
      if (_take('+')) {
        _countOperation();
        value += _term();
      } else if (_take('-')) {
        _countOperation();
        value -= _term();
      } else {
        return _finite(value);
      }
    }
  }

  /// Parses multiplication and division.
  double _term() {
    double value = _unary();
    while (true) {
      _skipWhitespace();
      if (_take('*')) {
        _countOperation();
        value *= _unary();
      } else if (_take('/')) {
        _countOperation();
        final double divisor = _unary();
        if (divisor == 0) {
          throw const _InvalidNumericExpression();
        }
        value /= divisor;
      } else {
        return _finite(value);
      }
    }
  }

  /// Parses unary signs before a primary expression.
  double _unary() {
    _enter();
    try {
      _skipWhitespace();
      if (_take('+')) {
        _countOperation();
        return _unary();
      }
      if (_take('-')) {
        _countOperation();
        return -_unary();
      }
      return _primary();
    } finally {
      _leave();
    }
  }

  /// Parses a number with an optional unit or one parenthesized expression.
  double _primary() {
    _skipWhitespace();
    if (_take('(')) {
      _enter();
      try {
        final double value = _expression();
        _skipWhitespace();
        if (!_take(')')) {
          throw const _InvalidNumericExpression();
        }
        return value;
      } finally {
        _leave();
      }
    }

    final double number = _number();
    _skipWhitespace();
    if (_take('%')) {
      return _finite(number / 100);
    }
    final String unit = _unit();
    if (unit.isEmpty) {
      return number;
    }
    final double? scale = _unitScales[unit.toLowerCase()];
    if (scale == null) {
      throw const _InvalidNumericExpression();
    }
    return _finite(number * scale);
  }

  /// Parses one localized decimal, including optional scientific notation.
  double _number() {
    final int start = _offset;
    bool hasDigits = false;
    while (_isDigit(_currentCodeUnit)) {
      hasDigits = true;
      _offset++;
    }
    if (_currentCodeUnit == 0x2E || _currentCodeUnit == 0x2C) {
      _offset++;
      while (_isDigit(_currentCodeUnit)) {
        hasDigits = true;
        _offset++;
      }
    }
    if (!hasDigits) {
      throw const _InvalidNumericExpression();
    }
    if (_currentCodeUnit == 0x45 || _currentCodeUnit == 0x65) {
      final int exponentStart = _offset;
      _offset++;
      if (_currentCodeUnit == 0x2B || _currentCodeUnit == 0x2D) {
        _offset++;
      }
      final int digitStart = _offset;
      while (_isDigit(_currentCodeUnit)) {
        _offset++;
      }
      if (digitStart == _offset) {
        _offset = exponentStart;
      }
    }
    final double? value = _localizedDouble(_source.substring(start, _offset));
    if (value == null) {
      throw const _InvalidNumericExpression();
    }
    return value;
  }

  /// Parses an ASCII unit suffix following a number.
  String _unit() {
    final int start = _offset;
    while (_isAsciiLetter(_currentCodeUnit)) {
      _offset++;
    }
    return _source.substring(start, _offset);
  }

  /// Skips whitespace between grammar tokens.
  void _skipWhitespace() {
    while (_offset < _source.length && _isWhitespace(_source.codeUnitAt(_offset))) {
      _offset++;
    }
  }

  /// Consumes [character] when it is the current token.
  bool _take(String character) {
    if (_offset < _source.length && _source.codeUnitAt(_offset) == character.codeUnitAt(0)) {
      _offset++;
      return true;
    }
    return false;
  }

  /// Rejects expressions whose recursive structure is excessively deep.
  void _enter() {
    _depth++;
    if (_depth > maximumNumericExpressionDepth) {
      throw const _InvalidNumericExpression();
    }
  }

  /// Leaves one recursive grammar level.
  void _leave() => _depth--;

  /// Rejects expressions containing excessive arithmetic work.
  void _countOperation() {
    _operations++;
    if (_operations > maximumNumericExpressionOperations) {
      throw const _InvalidNumericExpression();
    }
  }

  /// Returns [value] only while it remains finite.
  double _finite(double value) {
    if (!value.isFinite) {
      throw const _InvalidNumericExpression();
    }
    return value;
  }

  /// Current source code unit, or `null` at end of input.
  int? get _currentCodeUnit => _offset < _source.length ? _source.codeUnitAt(_offset) : null;

  /// Whether [codeUnit] is an ASCII decimal digit.
  static bool _isDigit(int? codeUnit) => codeUnit != null && codeUnit >= 0x30 && codeUnit <= 0x39;

  /// Whether [codeUnit] is an ASCII letter accepted in a unit suffix.
  static bool _isAsciiLetter(int? codeUnit) => codeUnit != null && ((codeUnit >= 0x41 && codeUnit <= 0x5A) || (codeUnit >= 0x61 && codeUnit <= 0x7A));

  /// Whether [codeUnit] is whitespace accepted between tokens.
  static bool _isWhitespace(int codeUnit) => codeUnit == 0x20 || codeUnit == 0x09 || codeUnit == 0x0A || codeUnit == 0x0D;
}

/// Internal signal used to collapse every parse failure to `null`.
final class _InvalidNumericExpression implements Exception {
  /// Creates an invalid-expression signal without allocating failure details.
  const _InvalidNumericExpression();
}
