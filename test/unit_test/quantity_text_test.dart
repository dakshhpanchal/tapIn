import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/quantity_text.dart';

void main() {
  test('an empty quantity stays empty in both directions', () {
    for (final unit in ['g', 'ml', 'g/ml']) {
      expect(quantityTextToImperial('', unit), '');
      expect(quantityTextToMetric('', unit), '');
    }
  });

  test('a quantity is converted for grams and millilitres only', () {
    expect(quantityTextToImperial('100', 'g'), '3.53');
    expect(double.parse(quantityTextToMetric('3.53', 'g')), closeTo(100, 0.5));
    expect(quantityTextToImperial('100', 'g/ml'), '100');
    expect(double.parse(quantityTextToMetric('1', 'ml')), closeTo(29.57, 0.5));
  });
}
