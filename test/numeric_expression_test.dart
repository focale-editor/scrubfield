import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:scrubfield/scrubfield.dart';

/// Exercises the arithmetic parser, units and localized numbers.
void main() {
  group('localized display text', () {
    for (final String locale in ['en', 'fr', 'de_CH', 'sv', 'nb', 'fi', 'ar', 'fa']) {
      test('reads the number formatted for $locale', () {
        final NumberFormat format = NumberFormat.decimalPattern(locale)
          ..turnOffGrouping()
          ..maximumFractionDigits = 2;
        check(tryEvaluateNumericExpression(format.format(-12.5))).equals(-12.5);
        check(tryEvaluateNumericExpression(format.format(1234.25))).equals(1234.25);
      });
    }
  });

  group('tryEvaluateIntegerExpression', () {
    for (final (String expression, double expected) in [('(2 + 4) * 3', 18.0), ('1,5 * 2', 3.0), ('8 / 4', 2.0), ('-2', -2.0), ('0', 0.0), ('1e3', 1000.0)]) {
      test('accepts the integral result of $expression', () {
        check(tryEvaluateIntegerExpression(expression)).equals(expected);
      });
    }

    for (final String expression in ['3 / 2', '2,5', '1 +', '2 / 0', '1e309', '']) {
      test('rejects fractional or invalid input "$expression"', () {
        check(tryEvaluateIntegerExpression(expression)).isNull;
      });
    }
  });

  group('tryEvaluateNumericExpression', () {
    test('respects arithmetic precedence and localized decimals', () {
      // Arrange.
      const String expression = '(10 + 2,5) * 4 - 6 / 3';

      // Act.
      final double? result = tryEvaluateNumericExpression(expression);

      // Assert.
      check(result).equals(48);
    });

    test('converts explicit units through caller scales', () {
      // Arrange.
      const Map<String, double> scales = {'cm': 100, 'px': 1};

      // Act.
      final double? result = tryEvaluateNumericExpression(
        '2 cm + 50 px',
        unitScales: scales,
      );

      // Assert.
      check(result).equals(250);
    });

    test('uses percentages as ratios inside arithmetic', () {
      // Act.
      final double? result = tryEvaluateNumericExpression('240 * 50%');

      // Assert.
      check(result).equals(120);
    });

    test('uses the current value for a standalone dimension percentage', () {
      // Act.
      final double? result = tryEvaluateNumericExpression(
        '25%',
        percentageReference: 640,
      );

      // Assert.
      check(result).equals(160);
    });

    test('keeps a standalone percentage in points for percentage fields', () {
      // Act.
      final double? result = tryEvaluateNumericExpression(
        '25%',
        standalonePercentagePoints: true,
      );

      // Assert.
      check(result).equals(25);
    });

    test('rejects malformed and unsafe expressions', () {
      // Act and assert.
      check(tryEvaluateNumericExpression('2 / 0')).isNull;
      check(tryEvaluateNumericExpression('2 unknown')).isNull;
      check(tryEvaluateNumericExpression('1 +')).isNull;
      check(
        tryEvaluateNumericExpression('(' * (maximumNumericExpressionDepth + 1)),
      ).isNull;
    });
  });
}
