final _notLookedUp = Expando<bool>();

/// Marks a search result whose nutrition could not be looked up. It can be
/// shown, since opening it fetches the product, but must not be logged or
/// kept as it is.
T markNotLookedUp<T extends Object>(T meal) {
  _notLookedUp[meal] = true;
  return meal;
}

bool isNotLookedUp(Object meal) => _notLookedUp[meal] ?? false;

/// The words of a name or a query, lower-case.
List<String> foodWords(String? text) => (text ?? '')
    .toLowerCase()
    .replaceAll(RegExp("['’]"), '')
    .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
    .where((w) => w.isNotEmpty)
    .toList();

final _soldHere = Expando<bool>();

/// Marks a product sold in the user's country.
void markSoldHere(Object meal) => _soldHere[meal] = true;

bool isSoldHere(Object meal) => _soldHere[meal] ?? false;

/// A pack size: "1ltr", "500ml", "200".
final packSize = RegExp(r'^\d+(ml|l|ltr|litre|liter|g|gm|kg)?$');

final _labels = Expando<Set<String>>();

/// Notes what Open Food Facts files [meal] under ("en:Full cream milk").
void setLabels(Object meal, Iterable<String>? tags) {
  if (tags == null || tags.isEmpty) return;
  _labels[meal] = {
    for (final tag in tags)
      ...foodWords(tag.replaceFirst(RegExp(r'^[a-z]{2}:'), '')),
  };
}

/// The words of what [meal] is filed under. Anyone can file a product and
/// some are filed wrong, so they back a name up and never outdo it.
Set<String> labelsOf(Object meal) => _labels[meal] ?? const {};

List<String> _searchable(String query) {
  final words = foodWords(query).toSet().toList();
  // Any more and the request gets long; any fewer and there is nothing to
  // combine.
  return words.length < 2 || words.length > 5 ? const [] : words;
}

/// Open Food Facts search for [query] among what is sold in the country with
/// [countryTag]. The plain search answers with the best of the whole world,
/// which for "bread" need not have one of them.
String? countryQuery(String query, String? countryTag) {
  final words = foodWords(query).toSet();
  if (countryTag == null || words.isEmpty || words.length > 8) return null;
  return '${words.map((w) => '"$w"').join(' AND ')} '
      'AND countries:"$countryTag"';
}

/// [word] as a word of the product or of what it is filed under. Labels are
/// matched as typed, so both ways of writing one are asked for.
String _wordOrLabel(String word) {
  final capital = word[0].toUpperCase() + word.substring(1);
  return '("$word" OR categories:*$word* OR categories:*$capital*)';
}

/// Open Food Facts search for products with every word of [query] in their
/// name, brand or labels; null when there is nothing to combine.
String? labelQuery(String query) {
  final words = _searchable(query);
  return words.isEmpty ? null : words.map(_wordOrLabel).join(' AND ');
}

/// [labelQuery] for products with every word but one.
String? relaxedQuery(String query) {
  final words = _searchable(query);
  if (words.isEmpty) return null;
  return [
    for (final left in words)
      '(${words.where((w) => w != left).map(_wordOrLabel).join(' AND ')})',
  ].join(' OR ');
}

/// Ways to say a food has been cooked in water. Someone who types one of them
/// means any: "cooked rice" is Boiled rice too.
const cookedWords = {'cooked', 'boiled', 'steamed'};

/// Foods weighed dry in a database but eaten cooked, at about a third of the
/// calories.
const _cookedToEat = {
  'rice',
  'chawal',
  'pasta',
  'spaghetti',
  'macaroni',
  'noodles',
  'quinoa',
  'barley',
  'bulgur',
  'couscous',
  'millet',
};

const _dryWords = {'raw', 'dry', 'uncooked', 'milled'};

/// For a food that is only eaten cooked: 1 when [name] is the plain cooked one,
/// -1 when it is dry, unless [query] asks for it dry; 0 for everything else.
int cookedness(String? name, String query) {
  final wanted = foodWords(query).toSet();
  if (!wanted.any(_cookedToEat.contains)) return 0;
  if (wanted.any(_dryWords.contains)) return 0;
  final words = foodWords(name).toSet();
  if (!words.any(_cookedToEat.contains)) return 0;
  if (words.any(_dryWords.contains)) return -1;
  return words.any(cookedWords.contains) ? 1 : 0;
}
