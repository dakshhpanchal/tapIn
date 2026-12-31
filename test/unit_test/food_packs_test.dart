import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The shipped food tables hold nothing that no food can be. What was wrong in
/// the published ones is put right in tool/food_packs/corrections.py.
void main() {
  for (final id in ['usda', 'cnf', 'cofid', 'afcd', 'ifct', 'indb']) {
    group(id, () {
      final pack =
          jsonDecode(File('assets/food_packs/$id.json').readAsStringSync())
              as Map<String, dynamic>;
      final cols = (pack['cols'] as List).cast<String>();
      final foods = (pack['foods'] as List).cast<List<dynamic>>();
      double v(List<dynamic> f, String col) =>
          (f[cols.indexOf(col)] as num?)?.toDouble() ?? 0;
      String name(List<dynamic> f) => f[cols.indexOf('name')] as String;
      Iterable<(String, double)> portions(List<dynamic> f) => [
        for (final p in f[cols.indexOf('portions')] as List)
          (p[0] as String, (p[1] as num).toDouble()),
      ];

      test('energy, fat and weight per 100 g are possible', () {
        final wrong = [
          for (final f in foods)
            if (v(f, 'kcal') > 910 ||
                v(f, 'protein') + v(f, 'fat') + v(f, 'carbs') > 105 ||
                // Fat alone gives 8.8 kcal a gram, so pure oil is never 0.
                v(f, 'fat') > 1 && v(f, 'kcal') < v(f, 'fat') * 4)
              name(f),
        ];
        expect(wrong, isEmpty);
      });

      test('no volume serving is heavier than honey', () {
        const ml = {
          'ml': 1.0,
          'cup': 236.6,
          'tbsp': 14.8,
          'tsp': 4.93,
          'fl oz': 29.6,
        };
        final measure = RegExp(
          r'^\s*(\d+(?:\.\d+)?)(?:/(\d+))?\s*(ml|cup|tbsp|tsp|fl oz)\b',
          caseSensitive: false,
        );
        final wrong = <String>[];
        for (final f in foods) {
          for (final (label, grams) in portions(f)) {
            final m = measure.firstMatch(label);
            if (m == null || label.contains('yield')) continue;
            final volume =
                double.parse(m[1]!) /
                double.parse(m[2] ?? '1') *
                ml[m[3]!.toLowerCase()]!;
            if (volume > 0 && grams / volume > 1.5) {
              wrong.add('${name(f)}: $label = $grams g');
            }
          }
        }
        expect(wrong, isEmpty);
      });

      if (id != 'indb') return;

      test('no dish is mostly frying oil or a whole batch in one helping', () {
        const fattyByNature = [
          'ayonnaise', 'dressing', 'Tartare', 'baghar', 'pickle', //
        ];
        final wrong = <String>[];
        for (final f in foods) {
          final kcal = v(f, 'kcal');
          final own = 4 * v(f, 'protein') + 9 * v(f, 'fat') + 4 * v(f, 'carbs');
          if (v(f, 'fat') > 40 && !fattyByNature.any(name(f).contains)) {
            wrong.add('${name(f)}: ${v(f, 'fat')} g fat');
          }
          if ((own - kcal).abs() > 30 && (own - kcal).abs() > kcal / 4) {
            wrong.add('${name(f)}: $kcal kcal, macros give $own');
          }
          for (final (label, grams) in portions(f)) {
            final small = RegExp(r'^1 (biscuit|cookie|burfi)$').hasMatch(label);
            if (label != '1 chicken' && grams * kcal / 100 > 1200 ||
                small && grams > 80) {
              wrong.add('${name(f)}: $label = $grams g');
            }
          }
        }
        expect(wrong, isEmpty);
      });

      test('fried dishes and soups hold what is eaten', () {
        // kcal and fat per 100 g, the kcal of one serving: around what CoFID
        // has for puri 366, samosa 217 to 272, onion bhajia 270 to 315,
        // croquettes 214 and gulab jamun 273 to 306.
        const expected = {
          'ASC107': (380, 22, 103), // poori
          'ASC361': (213, 12, 126), // potato samosa
          'ASC352': (316, 20, 442), // onion pakora, a plate
          'BFP436': (348, 18, 87), // urad dal vada
          'ASC366': (218, 13, 173), // vegetable cutlet
          'ASC348': (294, 9, 144), // gulab jamun
          'ASC205': (123, 9, 293), // lauki kofta curry, a bowl
          'ASC087': (32, 1, 78), // chicken sweet corn soup, a bowl
        };
        expected.forEach((code, want) {
          final f = foods.firstWhere((f) => f[cols.indexOf('code')] == code);
          final (kcal, fat, serving) = want;
          expect(v(f, 'kcal'), closeTo(kcal, 2), reason: name(f));
          expect(v(f, 'fat'), closeTo(fat, 1), reason: name(f));
          final (_, grams) = portions(f).first;
          expect(grams * v(f, 'kcal') / 100, closeTo(serving, 5));
        });
      });

      test('the listed count is the real one', () {
        final packs =
            (jsonDecode(
                      File(
                        'assets/food_packs/manifest.json',
                      ).readAsStringSync(),
                    )
                    as Map<String, dynamic>)['packs']
                as List;
        for (final p in packs.cast<Map<String, dynamic>>()) {
          final json =
              jsonDecode(
                    File('assets/food_packs/${p['file']}').readAsStringSync(),
                  )
                  as Map<String, dynamic>;
          expect(p['count'], (json['foods'] as List).length, reason: p['id']);
        }
      });
    });
  }
}
