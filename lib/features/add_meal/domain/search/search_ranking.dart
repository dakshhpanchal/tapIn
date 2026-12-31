import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:opennutritracker/core/utils/hidden_recents.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/search/food_words.dart';
import 'package:opennutritracker/features/add_meal/util/meal_relevance_ranker.dart';

/// What is known about the user when ordering search results.
class SearchContext {
  /// How much a habit each logged food is (0..1), by [HiddenRecents.keyOf].
  final Map<String, double> habit;

  /// Products opened or scanned but never logged.
  final Set<String> opened;

  /// The food databases for the user's country.
  final Set<String> preferredSources;

  /// Other names the bundled databases know a food by ("kela; kadali"), by
  /// its code.
  final Map<String, String> otherNames;

  const SearchContext({
    this.habit = const {},
    this.opened = const {},
    this.preferredSources = const {},
    this.otherNames = const {},
  });

  SearchContext without(Set<String> keys) => keys.isEmpty
      ? this
      : SearchContext(
          habit: {
            for (final e in habit.entries)
              if (!keys.contains(e.key)) e.key: e.value,
          },
          opened: opened.difference(keys),
          preferredSources: preferredSources,
          otherNames: otherNames,
        );
}

/// How the typed words are found in a food's name and brand. The gap between
/// kinds outweighs everything but habit: "jam" is Kissan Jam, not Jamun shot.
enum WordMatch {
  none(0),

  /// Inside a word: "jam" in "pyjamas".
  inside(15),

  /// A letter off: "kisan" for "Kissan".
  typo(30),

  /// Every word starts one in the name: "jam" in "Jamun", "bre" in "Bread".
  prefix(50),

  /// Every word is one in the name or in what the product is filed under.
  label(80),

  /// Every word is one in the name.
  word(100);

  const WordMatch(this.points);
  final double points;
}

/// "jams" and "jam", "tomatoes" and "tomato" are the same word.
String _singular(String w) {
  if (w.length > 4 && w.endsWith('oes')) return w.substring(0, w.length - 2);
  if (w.length > 4 && w.endsWith('ies')) {
    return '${w.substring(0, w.length - 3)}y';
  }
  if (w.length > 3 && w.endsWith('s') && !w.endsWith('ss')) {
    return w.substring(0, w.length - 1);
  }
  return w;
}

/// One letter added, missing, changed or swapped with its neighbour.
bool _oneLetterOff(String a, String b) {
  if ((a.length - b.length).abs() > 1) return false;
  var i = 0;
  while (i < a.length && i < b.length && a[i] == b[i]) {
    i++;
  }
  if (a.length == b.length) {
    if (i >= a.length) return true;
    if (a.substring(i + 1) == b.substring(i + 1)) return true;
    return i + 1 < a.length &&
        a[i] == b[i + 1] &&
        a[i + 1] == b[i] &&
        a.substring(i + 2) == b.substring(i + 2);
  }
  final (long, short) = a.length > b.length ? (a, b) : (b, a);
  return long.substring(i + 1) == short.substring(i);
}

/// How [query] is found in [meal]: as good as its worst word.
WordMatch matchWords(MealEntity meal, String query) {
  final wanted = foodWords(query);
  final have = [...foodWords(meal.name), ...foodWords(meal.brands)];
  final labels = labelsOf(meal).map(_singular).toSet();
  if (wanted.isEmpty || have.isEmpty) return WordMatch.none;
  var worst = WordMatch.word;
  for (final w in wanted) {
    var best = WordMatch.none;
    for (final h in have) {
      final WordMatch m;
      if (w == h ||
          _singular(w) == _singular(h) ||
          (cookedWords.contains(w) && cookedWords.contains(h))) {
        m = WordMatch.word;
      } else if (cookedWords.contains(w)) {
        m = WordMatch.none; // "uncooked" is not cooked
      } else if (h.startsWith(w)) {
        m = WordMatch.prefix;
      } else if (w.length >= 4 && w[0] == h[0] && _oneLetterOff(w, h)) {
        m = WordMatch.typo;
      } else if (w.length >= 3 && h.contains(w)) {
        m = WordMatch.inside;
      } else {
        m = WordMatch.none;
      }
      if (m.points > best.points) best = m;
      if (best == WordMatch.word) break;
    }
    if (best.points < WordMatch.label.points && labels.contains(_singular(w))) {
      best = WordMatch.label;
    }
    if (best.points < worst.points) worst = best;
  }
  return worst;
}

/// Orders search results for a person: the words typed first, then what they
/// usually eat, then where the entry comes from, then how close the name is.
///
/// [mergeAndRankMeals] stays as it is for the meal resolver, which picks an
/// entry by itself and must not lean on habits.
List<MealEntity> rankForSearch(
  List<MealEntity> meals,
  String query, [
  SearchContext context = const SearchContext(),
]) {
  final ownKeys = {
    for (final m in meals)
      if (_isOwn(m)) HiddenRecents.keyOf(m),
  };
  final seen = <String>{};
  final scored = <({MealEntity meal, double score, bool used})>[];
  for (final meal in meals) {
    final key = HiddenRecents.keyOf(meal);
    // The user's own version of a product stands in for the product.
    if (!_isOwn(meal) && ownKeys.contains(key)) continue;
    if (!seen.add('${meal.source.name}:$key')) continue;
    scored.add((
      meal: meal,
      score: scoreForSearch(meal, query, context),
      used: context.habit.containsKey(key),
    ));
  }
  mergeSort(scored, compare: (a, b) => b.score.compareTo(a.score));

  // The same Open Food Facts product is often there under several barcodes.
  // The best-ranked one stays, so it is the one the user logs, if any; but
  // nothing they have logged is folded away.
  final names = <String>{};
  return [
    for (final s in scored)
      if (s.meal.source != MealSourceEntity.off ||
          foodWords(s.meal.name).isEmpty ||
          names.add(
                '${foodWords(s.meal.name).join(' ')}|'
                '${foodWords(s.meal.brands).join(' ')}',
              ) ||
          s.used)
        s.meal,
  ];
}

/// How far [query] names the food itself rather than something made with it,
/// 0..1. In English the last word is the thing: Brown Bread is bread, and a
/// Butter icing is not butter. After a comma come only details.
double _closeness(MealEntity meal, String query) {
  // How much is in the pack says nothing about what it is.
  String norm(String s) => foodWords(
    s,
  ).where((w) => !packSize.hasMatch(w)).map(_singular).join(' ');
  final wanted = norm(query);
  final name = meal.name ?? '';
  if (wanted.isEmpty || name.isEmpty) return 0;
  if (norm(name) == wanted) return 1;
  final words = norm(name).split(' ').toSet();
  if (words.length == wanted.split(' ').length &&
      words.containsAll(wanted.split(' '))) {
    return 1;
  }
  // "Amul Butter" by Amul is butter: the rest of the name is only the brand.
  final brand = norm(meal.brands ?? '').split(' ').toSet();
  final unbranded = norm(name).split(' ').where((w) => !brand.contains(w));
  if (unbranded.join(' ') == wanted) return 1;
  var best = 0.0;
  final parts = name.split(RegExp(r'[,(/]'));
  for (var i = 0; i < parts.length; i++) {
    final part = norm(parts[i]);
    // Only the first part is the title; a later one counts when it is another
    // name for it ("Chapati/Roti").
    final titles = i == 0 || name.contains('/');
    if (titles && part == wanted) best = math.max(best, 1);
    if (i > 0) {
      // Another name in brackets: "Boiled rice (Uble chawal)" is chawal.
      if (part.endsWith(' $wanted') && name.contains('(')) {
        best = math.max(best, 0.9);
      }
      continue;
    }
    final mixed = RegExp(r'\b(with|and|in|for)\b').hasMatch(part);
    if (part.endsWith(' $wanted')) best = math.max(best, mixed ? 0.3 : 0.9);
    if (part.startsWith('$wanted ')) {
      // One word at the front is often only an ingredient ("Butter icing");
      // with the brand it is the product ("Amul Gold Milky Milk").
      final branded = wanted.contains(' ') &&
          wanted.split(' ').any(brand.contains);
      best = math.max(best, branded ? 0.8 : 0.35);
    }
  }
  if (best > 0) return best;
  return 0.6 * scoreMealRelevance(meal, query);
}

/// Of the variants a database lists, the everyday one a little ahead: nobody
/// who types "egg" means a duck's.
double _everyday(MealEntity meal, String query) {
  if (meal.source != MealSourceEntity.fdc) return 0;
  final words = foodWords(meal.name).toSet().difference(foodWords(query).toSet());
  const unusual = {'duck', 'quail', 'quial', 'turkey', 'country', 'yolk'};
  return (words.contains('whole') ? 1 : 0) -
      (words.any(unusual.contains) ? 2 : 0);
}

bool _isOwn(MealEntity m) =>
    m.source == MealSourceEntity.custom || m.source == MealSourceEntity.recipe;

double scoreForSearch(MealEntity meal, String query, SearchContext context) {
  final key = HiddenRecents.keyOf(meal);
  final habit = context.habit[key];
  final regional = context.preferredSources.contains(meal.backendSource);
  var match = matchWords(meal, query);
  var closeness = _closeness(meal, query);
  // A database finds foods by other names too: "kela" is banana. The whole of
  // one is the food; the start of one ("jam" in "jamun") is a guess.
  final others = context.otherNames[key];
  if (match != WordMatch.word && others != null) {
    final wanted = foodWords(query).join(' ');
    for (final other in others.split(RegExp('[;,]'))) {
      final name = foodWords(other).join(' ');
      if (name == wanted) {
        match = WordMatch.word;
        closeness = 0.95;
        break;
      }
      if (match.points < WordMatch.inside.points && name.contains(wanted)) {
        match = WordMatch.inside;
      }
    }
  }
  // Some of the words: more of them is better, and all of them always wins.
  var points = match.points;
  if (match == WordMatch.none) {
    final words = foodWords(query);
    final found = words
        .where((w) => matchWords(meal, w).points >= WordMatch.prefix.points)
        .length;
    points = words.isEmpty ? 0 : 12 * found / words.length;
  }
  final double use;
  if (habit != null) {
    use = 40 + 30 * habit;
  } else if (_isOwn(meal)) {
    use = 30; // made by the user, not eaten yet
  } else if (context.opened.contains(key)) {
    use = 15;
  } else {
    use = 0;
  }
  // Habits cannot rescue a food that does not say what was typed.
  final trust = match.points >= WordMatch.prefix.points ? 1 : 0.4;
  // The country's own tables first, then what its shops sell. A dish that
  // only has the food in it does not come before the food in a packet.
  final source = regional
      ? (closeness >= 0.9 ? 24.0 : 12.0)
      : _isOwn(meal)
      ? 12.0
      : meal.source == MealSourceEntity.off
      ? (isSoldHere(meal) ? 22.0 : 10.0)
      : 0.0;
  return points +
      use * trust +
      source +
      20 * closeness +
      10 * cookedness(meal.name, query) +
      _everyday(meal, query) -
      // Its numbers are not known yet: after one just like it whose are.
      (meal.source == MealSourceEntity.off &&
              meal.nutriments.energyKcal100 == null
          ? 4
          : 0);
}
