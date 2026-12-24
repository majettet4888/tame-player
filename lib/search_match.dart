/// Finds names the way people say or type them: spaces, dots and dashes don't matter
/// ("W R A L", "W.R.A.L." and "WRAL" are the same), "and" is the same as "&", and "two" the same as "2".
class SearchKey {
  final String joined, digits; // without and with number words turned into numbers
  final List<int> starts, digitStarts; // where each word begins
  const SearchKey._(this.joined, this.starts, this.digits, this.digitStarts);

  static const _num = {
    'zero': '0', 'one': '1', 'two': '2', 'three': '3', 'four': '4', 'five': '5', 'six': '6', 'seven': '7', 'eight': '8', 'nine': '9', 'ten': '10', //
    'eleven': '11', 'twelve': '12', 'thirteen': '13', 'fourteen': '14', 'fifteen': '15', 'sixteen': '16', 'seventeen': '17', 'eighteen': '18', 'nineteen': '19', 'twenty': '20',
  };
  static final _apostrophe = RegExp("['’]");
  static final _split = RegExp(r'[^\p{L}\p{N}]+', unicode: true);
  static final Map<String, SearchKey> _kept = {};

  factory SearchKey(String s) {
    final had = _kept[s];
    if (had != null) return had;
    final words = s.toLowerCase().replaceAll('&', ' and ').replaceAll('+', ' plus ').replaceAll(_apostrophe, '').split(_split).where((w) => w.isNotEmpty);
    final a = StringBuffer(), b = StringBuffer();
    final sa = <int>[], sb = <int>[];
    for (final w in words) {
      sa.add(a.length);
      sb.add(b.length);
      a.write(w);
      b.write(_num[w] ?? w);
    }
    if (_kept.length > 60000) _kept.clear();
    return _kept[s] = SearchKey._(a.toString(), sa, b.toString(), sb);
  }

  bool get tooShort => joined.length < 2;

  /// How well [name] fits: 0 = the same, 1 = starts with it, 2 = a word in it starts with it, 3 = somewhere inside, -1 = no.
  int fits(String name) {
    final k = SearchKey(name);
    final x = _fit(joined, k.joined, k.starts), y = _fit(digits, k.digits, k.digitStarts);
    if (x < 0) return y;
    return y < 0 || x < y ? x : y;
  }

  static int _fit(String q, String n, List<int> starts) {
    if (q.isEmpty) return -1;
    final i = n.indexOf(q);
    if (i < 0) return -1;
    if (i == 0) return n.length == q.length ? 0 : 1;
    for (final s in starts) {
      if (n.startsWith(q, s)) return 2;
    }
    return q.length > 2 ? 3 : -1;
  }
}
