import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'state.dart';
import 'tame_premium_look.dart';
import 'theme.dart';
import 'tv_bridge.dart';
import 'vod_player.dart';
import 'widgets.dart';
import 'xtream.dart';

int _cl(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

/// One choice in the drop-down.
class _Choice {
  final String id, label;
  final bool line; // a thin line above it
  final bool more; // opens another list (Networks)
  const _Choice(this.id, this.label, {this.line = false, this.more = false});
}

/// One row of posters.
class _Row {
  final String key, title;
  final String? group; // provider group to load for this row
  final List<VodItem>? items; // null = not loaded yet
  const _Row(this.key, this.title, {this.group, this.items});
}

/// Browse, search and play Movies or TV Shows from the provider.
class VodScreen extends StatefulWidget {
  final AppState app;
  final bool series;
  final TameLook look;
  const VodScreen({super.key, required this.app, required this.series, required this.look});

  @override
  State<VodScreen> createState() => _VodScreenState();
}

class _VodScreenState extends State<VodScreen> with WidgetsBindingObserver {
  AppState get app => widget.app;
  bool get series => widget.series;
  TameLook get look => widget.look;
  XtreamClient? get client => app.client;

  final FocusNode _focus = FocusNode();
  final ScrollController _menuScroll = ScrollController();
  final TextEditingController _searchCtl = TextEditingController();
  late final FocusNode _searchFocus = FocusNode(onKeyEvent: _onSearchKey);
  double sw = 1280, sh = 720;

  List<ChannelGroup> cats = [];
  bool loadingCats = true;
  String? error;
  final Set<String> _loading = {}, _failed = {};
  final List<String> _queue = [];

  String zone = 'rows'; // top | menu | rows | search | detail
  String _detailFrom = 'rows';
  int topIdx = 0; // 0 = drop-down, 1 = search
  String choice = 'all', choiceLabel = 'All';
  bool netMenu = false;
  int menuIdx = 0;

  int row = 0;
  final Map<String, int> _col = {}; // where you were in each row

  // search
  List<VodItem> found = [];
  int foundIdx = 0;
  bool searching = false, canListen = false, listening = false;
  bool _inResults = false;

  // details
  VodItem? sel;
  Map<String, dynamic> info = {};
  bool loadingInfo = false;
  final Map<int, Map> _movieInfo = {}; // for the big picture on top
  Timer? _infoTimer, _toastTimer;
  String? toast;
  int btnIdx = 0;
  List<int> seasons = [];
  Map<int, List<Episode>> episodes = {};
  int seasonIdx = 0, epIdx = 0, epTop = 0;
  String dzone = 'btn'; // btn | season | eps
  DateTime _lastBack = DateTime(2000), _backKeyAt = DateTime(2000);
  DateTime? _okDown;
  bool _held = false;

  static const int cols = 7;
  static const double side = 48, gap = 20;
  double get cardW => (sw - side * 2 - gap * (cols - 1)) / cols;
  double get cardH => cardW * 1.44;
  static const double heroH = 312;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCats();
    TvBridge.canListen().then((v) {
      if (mounted) setState(() => canListen = v);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focus.dispose();
    _menuScroll.dispose();
    _searchCtl.dispose();
    _searchFocus.dispose();
    _infoTimer?.cancel();
    _toastTimer?.cancel();
    super.dispose();
  }

  void _say(String t) {
    _toastTimer?.cancel();
    setState(() => toast = t);
    _toastTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => toast = null);
    });
  }

  // ---------------------------------------------------------------- loading

  Future<void> _loadCats() async {
    final c = client;
    if (c == null) return;
    setState(() {
      loadingCats = true;
      error = null;
    });
    try {
      final l = app.vodCats[series] ?? await c.vodCategories(series: series);
      app.vodCats[series] = l;
      if (!mounted) return;
      setState(() {
        cats = l;
        loadingCats = false;
      });
      _wantRows();
      _heroSoon();
      // the complete list: years, types and search come from it
      await app.loadVod(series);
      if (mounted) {
        setState(() {});
        _heroSoon();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loadingCats = false;
        error = friendlyError(e);
      });
    }
  }

  List<VodItem>? _group(String id) => app.vodLists['$series:$id'];

  /// Loads the rows on screen (and the next ones), two at a time.
  void _wantRows() {
    final l = _rows;
    for (var i = math.max(0, row - 1); i < l.length && i <= row + 3; i++) {
      final g = l[i].group;
      if (g != null && l[i].items == null) _want(g);
    }
  }

  void _want(String id) {
    if (_loading.contains(id) || _failed.contains(id) || _queue.contains(id) || _group(id) != null) return;
    _queue.add(id);
    _pump();
  }

  void _pump() {
    while (_loading.length < 2 && _queue.isNotEmpty) {
      final id = _queue.removeAt(0);
      if (_group(id) != null) continue;
      _loading.add(id);
      _fetch(id);
    }
  }

  Future<void> _fetch(String id) async {
    try {
      final l = await client!.vodList(id, series: series);
      app.vodLists['$series:$id'] = l;
    } catch (_) {
      _failed.add(id);
    }
    _loading.remove(id);
    if (!mounted) return;
    setState(() {});
    _pump();
    _wantRows();
    _heroSoon();
  }

  // ---------------------------------------------------------------- the drop-down

  static final _time = RegExp(r'(cinema|theat|trending|new release|new movie|latest|last year|recent|just added|popular|top \d|20\d\d)', caseSensitive: false);
  static const _words =
      'action|adventure|animation|animated|anime|biography|cartoons?|christmas|comedy|crime|documentary|documentaries|drama|family|faith|fantasy|foreign|holidays?|horror|kids|korean|k-?drama|music|musicals?|mystery|reality|romance|romantic|sci-?fi|science fiction|spanish|suspense|talk|thrillers?|war|westerns?';
  static final _genre = RegExp('^($_words)((\\s*(&|and|/|,|\\+)?\\s*)($_words|shows?|tv|series|movies?))*\$', caseSensitive: false);

  bool _isMain(ChannelGroup g) => _time.hasMatch(g.name) || _genre.hasMatch(tidyName(g.name));

  List<ChannelGroup> get _others => [for (final g in cats) if (!_isMain(g)) g];

  /// Movies with only a few extra groups list them all; otherwise the extras get their own list.
  bool get _splitOthers => series || _others.length > 8;
  String get _othersName => series ? 'Networks' : 'More groups';

  List<_Choice> get _choices {
    if (netMenu) {
      return [
        const _Choice('back', '‹  Back'),
        for (var i = 0; i < _others.length; i++) _Choice('cat:${_others[i].id}', tidyVod(_others[i].name), line: i == 0),
      ];
    }
    final all = app.vodAll[series] ?? const <VodItem>[];
    final have = {for (final g in cats) tidyName(g.name).toLowerCase()};
    final out = <_Choice>[
      const _Choice('all', 'All'),
      if (app.myList(series).isNotEmpty) const _Choice('mylist', 'My List'),
      for (final g in cats) if (_time.hasMatch(g.name)) _Choice('cat:${g.id}', tidyVod(g.name)),
    ];
    // filled in from the shows themselves when the provider has no group for it; empty ones never show
    bool has(String w) => have.any((n) => n.contains(w));
    if (all.isNotEmpty) {
      if (!has('new release') && _derived('x:new').isNotEmpty) out.add(const _Choice('x:new', 'New Releases'));
      if (!has('last year') && _derived('x:last').isNotEmpty) out.add(const _Choice('x:last', 'Last Year'));
      if (!has('recent') && _derived('x:added').isNotEmpty) out.add(const _Choice('x:added', 'Recently Added'));
    }
    final genres = <_Choice>[
      for (final g in cats) if (!_time.hasMatch(g.name) && _genre.hasMatch(tidyName(g.name))) _Choice('cat:${g.id}', tidyVod(g.name)),
    ];
    if (genres.length < 4) {
      final names = {for (final g in genres) g.label.toLowerCase()};
      genres.addAll([for (final g in _genres) if (!names.contains(g.toLowerCase())) _Choice('g:$g', g)]);
    }
    for (var i = 0; i < genres.length; i++) {
      out.add(i == 0 ? _Choice(genres[i].id, genres[i].label, line: true) : genres[i]);
    }
    if (_others.isNotEmpty) {
      if (_splitOthers) {
        out.add(_Choice('others', _othersName, line: true, more: true));
      } else {
        for (var i = 0; i < _others.length; i++) {
          out.add(_Choice('cat:${_others[i].id}', tidyVod(_others[i].name), line: i == 0));
        }
      }
    }
    return out;
  }

  List<String>? _genreCache;
  int _genreFor = 0;

  /// The most common types found in the shows, A to Z.
  List<String> get _genres {
    final all = app.vodAll[series];
    if (all == null) return const [];
    if (_genreCache != null && _genreFor == all.length) return _genreCache!;
    final n = <String, int>{};
    for (final v in all) {
      for (final g in _split(v.genre)) {
        n[g] = (n[g] ?? 0) + 1;
      }
    }
    final top = n.entries.where((e) => e.value >= 5).toList()..sort((a, b) => b.value.compareTo(a.value));
    _genreFor = all.length;
    return _genreCache = [for (final e in top.take(12)) e.key]..sort();
  }

  static Iterable<String> _split(String g) => g.split(RegExp(r'\s*[,/|]\s*|\s+&\s+')).map((x) => x.trim()).where((x) => x.length > 2);

  final Map<String, List<VodItem>> _derivedCache = {};
  List<VodItem> _derived(String id) {
    final all = app.vodAll[series];
    if (all == null) return const [];
    return _derivedCache['$id:${all.length}'] ??= () {
      final y = DateTime.now().year;
      switch (id) {
        case 'x:new':
          return [for (final v in all) if (v.yearNum >= y) v]..sort((a, b) => b.added.compareTo(a.added));
        case 'x:last':
          return [for (final v in all) if (v.yearNum == y - 1) v]..sort((a, b) => b.added.compareTo(a.added));
        case 'x:added':
          return ([for (final v in all) if (v.added > 0) v]..sort((a, b) => b.added.compareTo(a.added))).take(210).toList();
        default:
          final g = id.substring(2);
          return [for (final v in all) if (_split(v.genre).contains(g)) v];
      }
    }();
  }

  void _openMenu() {
    netMenu = choice.startsWith('cat:') && _splitOthers && _others.any((g) => 'cat:${g.id}' == choice);
    final i = _choices.indexWhere((c) => c.id == choice);
    setState(() {
      zone = 'menu';
      menuIdx = i < 0 ? 0 : i;
    });
    _scrollMenu();
  }

  void _pick(_Choice c) {
    if (c.id == 'back') {
      setState(() => netMenu = false);
      setState(() => menuIdx = math.max(0, _choices.indexWhere((x) => x.more)));
      return _scrollMenu();
    }
    if (c.more) {
      setState(() {
        netMenu = true;
        menuIdx = 1;
      });
      return _scrollMenu();
    }
    setState(() {
      choice = c.id;
      choiceLabel = c.label;
      row = 0;
      _col.clear();
      zone = 'rows';
    });
    _failed.clear();
    _wantRows();
    _heroSoon();
  }

  static const double _menuRow = 45;

  void _scrollMenu() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_menuScroll.hasClients) return;
      final p = _menuScroll.position;
      final t = (menuIdx * _menuRow + _menuRow / 2 - p.viewportDimension / 2).clamp(0.0, p.maxScrollExtent).toDouble();
      _menuScroll.animateTo(t, duration: const Duration(milliseconds: 120), curve: Curves.easeOut);
    });
  }

  // ---------------------------------------------------------------- rows

  List<_Row> get _rows {
    if (choice == 'all') {
      final w = app.watching(series), m = app.myList(series);
      return [
        if (w.isNotEmpty) _Row('watching', 'Continue Watching', items: w),
        if (m.isNotEmpty) _Row('mylist', 'My List', items: m),
        // the time and type groups first, then the rest
        for (final g in [...cats.where(_isMain), ..._others])
          if (_group(g.id)?.isEmpty != true) _Row('cat:${g.id}', tidyVod(g.name), group: g.id, items: _group(g.id)),
      ];
    }
    final List<VodItem>? l;
    String? group;
    if (choice == 'mylist') {
      l = app.myList(series);
    } else if (choice.startsWith('cat:')) {
      group = choice.substring(4);
      l = _group(group);
    } else {
      l = _derived(choice);
    }
    if (l == null) return [_Row(choice, choiceLabel, group: group)];
    return [
      for (var i = 0; i < l.length; i += cols)
        _Row('$choice#$i', i == 0 ? '$choiceLabel  ·  ${l.length}' : '', items: l.sublist(i, math.min(i + cols, l.length))),
    ];
  }

  bool get _grid => choice != 'all';

  VodItem? get _current {
    final l = _rows;
    if (l.isEmpty) return null;
    final r = l[_cl(row, 0, l.length - 1)];
    final it = r.items;
    if (it == null || it.isEmpty) return null;
    return it[_cl(_col[_grid ? 'grid' : r.key] ?? 0, 0, it.length - 1)];
  }

  /// Movies come without a description: get it once you've stopped on one for a moment.
  void _heroSoon() {
    _infoTimer?.cancel();
    final v = _current;
    if (v == null || series || _movieInfo.containsKey(v.id)) return;
    _infoTimer = Timer(const Duration(milliseconds: 450), () async {
      try {
        final j = await client!.vodInfo(v.id);
        _movieInfo[v.id] = j['info'] is Map ? j['info'] as Map : const {};
        if (mounted) setState(() {});
      } catch (_) {}
    });
  }

  // ---------------------------------------------------------------- details

  void _openDetail(VodItem v) => unawaited(_showDetail(v));

  Future<void> _showDetail(VodItem v) async {
    setState(() {
      _detailFrom = zone == 'search' ? 'search' : 'rows';
      sel = v;
      zone = 'detail';
      info = {};
      loadingInfo = true;
      btnIdx = 0;
      seasons = [];
      episodes = {};
      seasonIdx = 0;
      epIdx = 0;
      epTop = 0;
      dzone = 'btn';
    });
    _focus.requestFocus();
    try {
      final j = series ? await client!.seriesInfo(v.id) : await client!.vodInfo(v.id);
      if (!mounted || sel != v) return;
      final eps = <int, List<Episode>>{};
      if (series) {
        final raw = j['episodes'];
        void addList(dynamic l) {
          if (l is! List) return;
          for (final e in l) {
            if (e is! Map) continue;
            final inf = e['info'] is Map ? e['info'] as Map : const {};
            final season = int.tryParse('${e['season'] ?? 0}') ?? 0;
            (eps[season] ??= []).add(Episode(
              '${e['id']}',
              '${e['title'] ?? ''}'.trim(),
              '${e['container_extension'] ?? 'mp4'}',
              '${inf['plot'] ?? ''}'.trim(),
              season,
              int.tryParse('${e['episode_num'] ?? 0}') ?? 0,
              int.tryParse('${inf['duration_secs'] ?? 0}') ?? 0,
              (inf['movie_image'] is String && (inf['movie_image'] as String).isNotEmpty) ? inf['movie_image'] as String : null,
            ));
          }
        }

        if (raw is Map) {
          raw.forEach((k, l) => addList(l));
        } else if (raw is List) {
          for (final l in raw) {
            addList(l is Map ? [l] : l);
          }
        }
        for (final l in eps.values) {
          l.sort((a, b) => a.number.compareTo(b.number));
        }
      }
      setState(() {
        info = j;
        loadingInfo = false;
        episodes = eps;
        seasons = eps.keys.toList()..sort();
        if (seasons.isNotEmpty) dzone = 'eps';
      });
    } catch (_) {
      if (mounted) setState(() => loadingInfo = false);
    }
  }

  Map get _inf => info['info'] is Map ? info['info'] as Map : const {};

  String get _plot {
    final p = '${_inf['plot'] ?? _inf['description'] ?? ''}'.trim();
    return p.isNotEmpty && p != 'null' ? p : (sel?.plot ?? '');
  }

  String _metaOf(VodItem v, Map inf, {int seasonCount = 0}) {
    final parts = <String>[];
    final raw = '${inf['releasedate'] ?? inf['releaseDate'] ?? inf['release_date'] ?? ''}'.trim();
    final y = RegExp(r'(19|20)\d\d').firstMatch(raw)?.group(0) ?? (v.yearNum > 0 ? '${v.yearNum}' : '');
    if (y.isNotEmpty) parts.add(y);
    final genre = ['${inf['genre'] ?? ''}'.trim(), v.genre].firstWhere((g) => g.isNotEmpty && g != 'null', orElse: () => '');
    if (genre.isNotEmpty) parts.add(_split(genre).take(2).join(', '));
    final secs = int.tryParse('${inf['duration_secs'] ?? ''}');
    if (secs != null && secs > 0) parts.add('${secs ~/ 3600 > 0 ? '${secs ~/ 3600}h ' : ''}${(secs % 3600) ~/ 60}m');
    final n = double.tryParse('${inf['rating'] ?? v.rating}') ?? double.tryParse(v.rating) ?? 0;
    if (n > 0) parts.add('★ ${n.toStringAsFixed(1)}');
    if (seasonCount > 0) parts.add('$seasonCount season${seasonCount == 1 ? '' : 's'}');
    return parts.join('  ·  ');
  }

  void _play(VodPlay p) {
    app.addWatching(sel!);
    Navigator.of(context)
        .push(MaterialPageRoute(
          builder: (_) => VodPlayer(app: app, play: p),
        ))
        .then((_) {
      if (!mounted) return;
      setState(() {});
      _focus.requestFocus();
    });
  }

  void _playMovie({required bool resume}) {
    final v = sel;
    if (v == null) return;
    final md = info['movie_data'] is Map ? info['movie_data'] as Map : const {};
    final key = 'm${v.id}';
    _play(VodPlay(client!.movieUrl(v.id, '${md['container_extension'] ?? v.ext}'), v.title, 'Movie', key,
        startAt: resume ? app.vodPos(key) : 0, capKey: key));
  }

  String _epName(Episode e) {
    final t = tidyEpisode(e.title, sel?.title ?? '');
    return t.isEmpty ? 'Episode ${e.number}' : t;
  }

  void _playEpisode(Episode e) {
    final v = sel;
    if (v == null) return;
    _play(_playOf(v, e));
  }

  /// One episode, and how to get to the one after it (also into the next season).
  VodPlay _playOf(VodItem v, Episode e) => VodPlay(
        client!.episodeUrl(e.id, e.ext),
        _epName(e),
        '${v.title}  ·  S${e.season} E${e.number}',
        'e${e.id}',
        startAt: app.vodPos('e${e.id}'),
        capKey: 's${v.id}',
        next: () {
          final all = [for (final s in seasons) for (final x in episodes[s] ?? const <Episode>[]) x];
          final i = all.indexWhere((x) => x.id == e.id);
          return i < 0 || i + 1 >= all.length ? null : _playOf(v, all[i + 1]);
        },
        started: () {
          // the list behind follows along
          final s = seasons.indexOf(e.season);
          if (s < 0) return;
          seasonIdx = s;
          epIdx = math.max(0, _eps.indexWhere((x) => x.id == e.id));
          epTop = math.max(0, epIdx - 2);
        },
      );

  List<Episode> get _eps => seasons.isEmpty ? const [] : (episodes[seasons[_cl(seasonIdx, 0, seasons.length - 1)]] ?? const []);

  List<(IconData, String, VoidCallback)> get _btns {
    final v = sel!;
    final at = series ? 0 : app.vodPos('m${v.id}');
    final mine = app.inMyList(v);
    return [
      if (!series && at > 30) (Icons.play_arrow_rounded, 'Resume from ${hms(Duration(seconds: at))}', () => _playMovie(resume: true)),
      if (!series)
        (at > 30 ? Icons.replay_rounded : Icons.play_arrow_rounded, at > 30 ? 'Start over' : 'Play', () => _playMovie(resume: false)),
      (mine ? Icons.check_rounded : Icons.add_rounded, mine ? 'In My List' : 'My List', () => _toggleList(v)),
    ];
  }

  void _toggleList(VodItem v) {
    final had = app.inMyList(v);
    app.toggleMyList(v);
    _say(had ? 'Removed from My List' : 'Added to My List');
  }

  // ---------------------------------------------------------------- search

  void _openSearch() {
    setState(() {
      zone = 'search';
      _inResults = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _searchFocus.requestFocus());
    if (app.vodAll[series] == null) {
      setState(() => searching = true);
      app.loadVod(series).then((_) {
        if (!mounted) return;
        setState(() => searching = false);
        _find(_searchCtl.text);
      });
    }
  }

  void _closeSearch() {
    _searchFocus.unfocus();
    setState(() => zone = 'top');
    _focus.requestFocus();
  }

  static String _plain(String s) => s.toLowerCase().replaceAll(RegExp(r"['’.,:!?]"), '').replaceAll(RegExp(r'[\s\-–_]+'), ' ').trim();

  /// The best match first: the exact name, then names that start with it, then names with it inside,
  /// and last the ones an actor by that name is in.
  void _find(String q) {
    final t = _plain(q);
    final words = t.split(' ').where((w) => w.isNotEmpty).toList();
    final out = <(int, VodItem)>[];
    if (t.length >= 2) {
      final seen = <int>{};
      final all = app.vodAll[series] ?? [for (final e in app.vodLists.entries) if (e.key.startsWith('$series:')) ...e.value];
      for (final v in all) {
        final n = _plain(v.title);
        final s = n == t
            ? 0
            : n.startsWith('$t ')
                ? 1
                : n.startsWith(t)
                    ? 2
                    : ' $n'.contains(' $t')
                        ? 3
                        : n.contains(t)
                            ? 4
                            : words.every(n.contains)
                                ? 5
                                : v.cast.isNotEmpty && words.every(_plain(v.cast).contains)
                                    ? 6
                                    : -1;
        if (s >= 0 && seen.add(v.id)) out.add((s, v));
      }
      // equally good: the newest first
      out.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : b.$2.yearNum.compareTo(a.$2.yearNum));
    }
    setState(() {
      found = [for (final e in out.take(140)) e.$2];
      foundIdx = 0;
    });
  }

  // the TV keyboard takes the first Back for itself; with nothing typed, that one Back closes the search too
  bool _kbdUp = false;
  @override
  void didChangeMetrics() {
    if (!mounted || zone != 'search') return;
    final up = View.of(context).viewInsets.bottom > 0;
    final closed = _kbdUp && !up;
    _kbdUp = up;
    if (closed && _searchCtl.text.isEmpty && !listening && !_inResults) {
      _backKeyAt = _lastBack = DateTime.now();
      _closeSearch();
    }
  }

  Future<void> _speak() async {
    if (listening) return;
    if (!canListen) return _say('Voice search isn\'t available on this device. You can type instead.');
    setState(() => listening = true);
    final t = await TvBridge.listen(series ? 'Say the name of a show' : 'Say the name of a movie');
    if (!mounted) return;
    setState(() => listening = false);
    if (t == null || t.trim().isEmpty) {
      _say('I didn\'t catch that. Try again or type it.');
      return;
    }
    _searchCtl.text = t.trim();
    _find(t);
    if (found.isNotEmpty) _toResults();
  }

  void _toResults() {
    if (found.isEmpty) return;
    _searchFocus.unfocus();
    setState(() => _inResults = true);
    _focus.requestFocus();
  }

  KeyEventResult _onSearchKey(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.arrowDown) {
      _toResults();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowUp) {
      _speak();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.goBack || k == LogicalKeyboardKey.browserBack) {
      _backKeyAt = DateTime.now();
      _closeSearch();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---------------------------------------------------------------- remote

  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    if (_searchFocus.hasFocus) return KeyEventResult.ignored; // the text box handles its own keys
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.gameButtonA ||
        k == LogicalKeyboardKey.space) {
      // a press opens it; holding it adds it to My List
      if (e is KeyDownEvent) {
        _okDown = DateTime.now();
        _held = false;
      } else if (e is KeyRepeatEvent) {
        if (!_held && _okDown != null && DateTime.now().difference(_okDown!).inMilliseconds > 550) {
          _held = true;
          _act('hold');
        }
      } else if (e is KeyUpEvent) {
        if (!_held && _okDown != null) _act('ok');
        _okDown = null;
      }
      return KeyEventResult.handled;
    }
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    String? a;
    if (k == LogicalKeyboardKey.arrowUp) {
      a = 'up';
    } else if (k == LogicalKeyboardKey.arrowDown) {
      a = 'down';
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      a = 'left';
    } else if (k == LogicalKeyboardKey.arrowRight) {
      a = 'right';
    } else if (e is KeyRepeatEvent) {
      return KeyEventResult.handled;
    } else if (k == LogicalKeyboardKey.escape ||
        k == LogicalKeyboardKey.goBack ||
        k == LogicalKeyboardKey.browserBack ||
        k == LogicalKeyboardKey.backspace ||
        k == LogicalKeyboardKey.gameButtonB) {
      a = 'back';
      _backKeyAt = DateTime.now();
    } else if (k == LogicalKeyboardKey.keyS || k == LogicalKeyboardKey.slash || k == LogicalKeyboardKey.find) {
      a = 'search';
    } else if (k == LogicalKeyboardKey.pageUp || k == LogicalKeyboardKey.channelUp || k == LogicalKeyboardKey.mediaRewind) {
      a = 'pgup';
    } else if (k == LogicalKeyboardKey.pageDown || k == LogicalKeyboardKey.channelDown || k == LogicalKeyboardKey.mediaFastForward) {
      a = 'pgdn';
    }
    if (a == null) return KeyEventResult.ignored;
    _act(a);
    return KeyEventResult.handled;
  }

  void _act(String a) {
    if (a == 'back') {
      final now = DateTime.now();
      if (now.difference(_lastBack).inMilliseconds < 250) return;
      _lastBack = now;
    }
    if (a == 'search' && zone != 'detail') return _openSearch();
    switch (zone) {
      case 'top':
        switch (a) {
          case 'left':
            setState(() => topIdx = 0);
          case 'right':
            setState(() => topIdx = 1);
          case 'down':
            setState(() => zone = 'rows');
          case 'ok':
            topIdx == 0 ? _openMenu() : _openSearch();
          case 'back':
            Navigator.of(context).pop();
        }
      case 'menu':
        final l = _choices;
        switch (a) {
          case 'up':
          case 'down':
            setState(() => menuIdx = (menuIdx + (a == 'up' ? -1 : 1) + l.length) % l.length);
            _scrollMenu();
          case 'pgup':
          case 'pgdn':
            setState(() => menuIdx = _cl(menuIdx + (a == 'pgup' ? -8 : 8), 0, l.length - 1));
            _scrollMenu();
          case 'ok':
            _pick(l[_cl(menuIdx, 0, l.length - 1)]);
          case 'right':
            if (l[_cl(menuIdx, 0, l.length - 1)].more) _pick(l[menuIdx]);
          case 'left':
          case 'back':
            netMenu ? _pick(l.first) : setState(() => zone = 'top');
        }
      case 'rows':
        _rowsAct(a);
      case 'search':
        _foundAct(a);
      case 'detail':
        _detailAct(a);
    }
  }

  void _rowsAct(String a) {
    final l = _rows;
    if (error != null || l.isEmpty) {
      if (a == 'ok' && error != null) _loadCats();
      if (a == 'back' || a == 'up') setState(() => zone = 'top');
      return;
    }
    row = _cl(row, 0, l.length - 1);
    final r = l[row];
    final key = _grid ? 'grid' : r.key;
    final n = r.items?.length ?? 0;
    final c = _cl(_col[key] ?? 0, 0, math.max(0, n - 1));
    void go(int to) {
      setState(() => row = _cl(to, 0, l.length - 1));
      _wantRows();
    }

    switch (a) {
      case 'left':
        setState(() => _col[key] = math.max(0, c - 1));
      case 'right':
        setState(() => _col[key] = _cl(c + 1, 0, math.max(0, n - 1)));
      case 'up':
        row == 0 ? setState(() => zone = 'top') : go(row - 1);
      case 'down':
        go(row + 1);
      case 'pgup':
        go(row - 3);
      case 'pgdn':
        go(row + 3);
      case 'ok':
        if (n > 0) return _openDetail(r.items![c]);
        final g = r.group;
        if (g != null && _failed.remove(g)) {
          setState(() {});
          _want(g);
        }
      case 'hold':
        if (n > 0) _toggleList(r.items![c]);
      case 'back':
        setState(() {
          zone = 'top';
          topIdx = 0;
          row = 0;
        });
    }
    _heroSoon();
  }

  void _foundAct(String a) {
    final n = found.length;
    switch (a) {
      case 'left':
        setState(() => foundIdx = math.max(0, foundIdx - 1));
      case 'right':
        setState(() => foundIdx = _cl(foundIdx + 1, 0, math.max(0, n - 1)));
      case 'up':
        if (foundIdx < cols) {
          setState(() => _inResults = false);
          _searchFocus.requestFocus();
        } else {
          setState(() => foundIdx -= cols);
        }
      case 'down':
        setState(() => foundIdx = _cl(foundIdx + cols, 0, math.max(0, n - 1)));
      case 'ok':
        if (n > 0) _openDetail(found[_cl(foundIdx, 0, n - 1)]);
      case 'hold':
        if (n > 0) _toggleList(found[_cl(foundIdx, 0, n - 1)]);
      case 'back':
        _closeSearch();
    }
  }

  void _detailAct(String a) {
    if (a == 'back') {
      setState(() => zone = _detailFrom);
      return;
    }
    final eps = _eps;
    void season(int d) => setState(() {
          seasonIdx = _cl(seasonIdx + d, 0, seasons.length - 1);
          epIdx = 0;
          epTop = 0;
        });
    switch (dzone) {
      case 'btn':
        final b = _btns;
        switch (a) {
          case 'left':
            setState(() => btnIdx = math.max(0, btnIdx - 1));
          case 'right':
            setState(() => btnIdx = _cl(btnIdx + 1, 0, b.length - 1));
          case 'down':
            if (seasons.isNotEmpty) setState(() => dzone = 'season');
          case 'ok':
            b[_cl(btnIdx, 0, b.length - 1)].$3();
        }
      case 'season':
        switch (a) {
          case 'left':
            season(-1);
          case 'right':
            season(1);
          case 'up':
            setState(() => dzone = 'btn');
          case 'down':
          case 'ok':
            if (eps.isNotEmpty) setState(() => dzone = 'eps');
        }
      case 'eps':
        switch (a) {
          case 'up':
            if (epIdx == 0) {
              setState(() => dzone = 'season');
            } else {
              setState(() {
                epIdx--;
                if (epIdx < epTop) epTop = epIdx;
              });
            }
          case 'down':
            if (epIdx + 1 < eps.length) {
              setState(() {
                epIdx++;
                if (epIdx >= epTop + 5) epTop = epIdx - 4;
              });
            }
          case 'left':
            if (seasons.length > 1) season(-1);
          case 'right':
            if (seasons.length > 1) season(1);
          case 'ok':
            if (eps.isNotEmpty) _playEpisode(eps[_cl(epIdx, 0, eps.length - 1)]);
        }
    }
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, r) {
        // ignore the system back that follows a Back key we already handled
        if (didPop || DateTime.now().difference(_backKeyAt).inMilliseconds < 1500) return;
        if (_searchFocus.hasFocus) return _closeSearch();
        _act('back');
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          backgroundColor: look.background.colors.last,
          body: LayoutBuilder(builder: (context, c) {
            final w = c.maxWidth, h = c.maxHeight;
            if (w > 0 && h > 0) {
              final aspect = w / h;
              if (aspect >= 16 / 9) {
                sh = 720;
                sw = 720 * aspect;
              } else {
                sw = 1280;
                sh = 1280 / aspect;
              }
            }
            return SizedBox(
              width: w,
              height: h,
              child: FittedBox(
                fit: BoxFit.fill,
                child: SizedBox(width: sw, height: sh, child: DefaultTextStyle(style: ts(16), child: _stage())),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _backdrop() => Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: look.background),
          child: look.glow == null ? null : LookGlow(look.glow!),
        ),
      );

  Widget _stage() => Stack(clipBehavior: Clip.hardEdge, children: [
        _backdrop(),
        if (zone != 'search' && zone != 'detail' || (zone == 'detail' && _detailFrom == 'rows')) ...[
          _hero(),
          Positioned(left: 0, right: 0, top: heroH, bottom: 0, child: ClipRect(child: _rowsView())),
          _top(),
        ],
        if (zone == 'search' || (zone == 'detail' && _detailFrom == 'search')) _searchView(),
        if (zone == 'menu') _menu(),
        if (zone == 'detail' && sel != null) _detail(),
        if (toast != null) Positioned(right: 30, bottom: 34, child: CornerNote(toast!)),
      ]);

  Widget _pill(int i, List<Widget> children, VoidCallback onTap) {
    final on = (zone == 'top' && topIdx == i) || (zone == 'menu' && i == 0);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(color: on ? Colors.white : const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(22)),
        child: Row(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }

  Color _pillInk(int i) => (zone == 'top' && topIdx == i) || (zone == 'menu' && i == 0) ? TameText.inkOnWhite : Colors.white;

  Widget _top() => Positioned(
        left: side,
        right: side,
        top: 26,
        child: Row(children: [
          Text(series ? 'TV Shows' : 'Movies', style: ts(44, w: FontWeight.w800, h: 1.1)),
          const SizedBox(width: 28),
          _pill(0, [
            Text(choiceLabel, style: ts(18, w: FontWeight.w600, c: _pillInk(0))),
            const SizedBox(width: 6),
            Icon(Icons.keyboard_arrow_down_rounded, size: 24, color: _pillInk(0)),
          ], () {
            topIdx = 0;
            _openMenu();
          }),
          const SizedBox(width: 14),
          _pill(1, [
            Icon(Icons.search_rounded, size: 23, color: _pillInk(1)),
            const SizedBox(width: 8),
            Text('Search', style: ts(18, w: FontWeight.w600, c: _pillInk(1))),
          ], _openSearch),
          const Spacer(),
          Image.asset('assets/logo.png', width: 44, filterQuality: FilterQuality.medium),
        ]),
      );

  /// The show you're on: its picture, name, year and a short description.
  Widget _hero() {
    final v = _current;
    if (v == null) return const SizedBox.shrink();
    final inf = _movieInfo[v.id] ?? const {};
    final art = v.backdrop ?? firstImage(inf['backdrop_path']);
    var plot = '${inf['plot'] ?? inf['description'] ?? ''}'.trim();
    if (plot.isEmpty || plot == 'null') plot = v.plot;
    final pic = art ?? v.poster;
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      height: heroH + 40,
      child: Stack(children: [
        if (pic != null)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: sw * .6,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => const LinearGradient(
                colors: [Color(0x00000000), Color(0xCC000000), Color(0xFF000000)],
                stops: [0, .5, 1],
              ).createShader(r),
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (r) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
                  stops: [0, .55, 1],
                ).createShader(r),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 350),
                  child: Opacity(
                    key: ValueKey(pic),
                    opacity: art != null ? .9 : .45,
                    child: Image.network(
                      sharp(pic, wide: art != null),
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                      alignment: const Alignment(0, -.4),
                      cacheWidth: art != null ? 1280 : 500,
                      errorBuilder: (_, __, ___) => const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          left: side,
          top: 106,
          width: sw * .5,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(v.title.length > 40 ? 25 : 30, w: FontWeight.w700, h: 1.1)),
            const SizedBox(height: 7),
            Text(_metaOf(v, inf), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(17, w: FontWeight.w600, c: TameText.gold)),
            const SizedBox(height: 9),
            Text(plot, maxLines: 3, overflow: TextOverflow.ellipsis, style: ts(17, c: TameText.about, h: 1.38)),
          ]),
        ),
      ]),
    );
  }

  Widget _rowsView() {
    if (error != null) return _message('$error', 'Press OK to try again');
    if (loadingCats) return const Center(child: CircularProgressIndicator(color: TameText.progress));
    final l = _rows;
    if (l.isEmpty) return _message('Nothing here yet', series ? 'Your provider has no shows in this list' : 'Your provider has no movies in this list');
    final at = _cl(row, 0, l.length - 1);
    final tops = <double>[];
    var y = 0.0;
    for (final r in l) {
      tops.add(y);
      y += (r.title.isEmpty ? 0 : 38) + cardH + 22;
    }
    return Listener(
      onPointerSignal: (e) {
        if (e is PointerScrollEvent) {
          setState(() {
            zone = 'rows';
            row = _cl(at + (e.scrollDelta.dy > 0 ? 1 : -1), 0, l.length - 1);
          });
          _wantRows();
          _heroSoon();
        }
      },
      child: Stack(clipBehavior: Clip.none, children: [
        for (var i = math.max(0, at - 1); i < l.length && i <= at + 2; i++)
          AnimatedPositioned(
            key: ValueKey(l[i].key),
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            left: 0,
            right: 0,
            top: tops[i] - tops[at] + 6,
            height: (l[i].title.isEmpty ? 0 : 38) + cardH + 10,
            child: _rowView(l[i], i, i == at && (zone == 'rows' || zone == 'detail')),
          ),
      ]),
    );
  }

  Widget _message(String a, String b) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(a, textAlign: TextAlign.center, style: ts(22, w: FontWeight.w600)),
          const SizedBox(height: 8),
          Text(b, textAlign: TextAlign.center, style: ts(17, c: TameText.about)),
        ]),
      );

  Widget _rowView(_Row r, int i, bool here) {
    final it = r.items;
    final failed = r.group != null && _failed.contains(r.group);
    final n = it?.length ?? 0;
    final c = _cl(_col[_grid ? 'grid' : r.key] ?? 0, 0, math.max(0, n - 1));
    final step = cardW + gap;
    // keep the poster you're on in view, with a peek at the next one
    final first = _grid ? 0 : math.max(0, math.min(c - (cols - 2), n - cols + 1));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (r.title.isNotEmpty)
        SizedBox(
          height: 38,
          child: Padding(
            padding: const EdgeInsets.only(left: side),
            child: Text(r.title, style: ts(20, w: FontWeight.w700)),
          ),
        ),
      SizedBox(
        height: cardH,
        child: it == null
            ? Padding(
                padding: const EdgeInsets.only(left: side),
                child: failed
                    ? Align(
                        alignment: Alignment.centerLeft,
                        child: Text('This row didn\'t load. Press OK to try again.', style: ts(17, c: here ? Colors.white : TameText.about)),
                      )
                    : Row(children: [
                        // quiet empty cards while the posters come in
                        for (var k = 0; k < cols; k++)
                          Container(
                            width: cardW,
                            margin: EdgeInsets.only(right: k == cols - 1 ? 0 : gap),
                            decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(12)),
                          ),
                      ]),
              )
            : Stack(clipBehavior: Clip.none, children: [
                for (var k = math.max(0, first - 1); k < n && k < first + cols + 1; k++)
                  if (!(here && k == c)) _placed(it[k], i, k, first, step, false),
                if (here && n > 0) _placed(it[c], i, c, first, step, true),
              ]),
      ),
    ]);
  }

  Widget _placed(VodItem v, int i, int k, int first, double step, bool f) => AnimatedPositioned(
        key: ValueKey('${v.id}-$k'),
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        left: side + (k - first) * step,
        top: 0,
        width: cardW,
        height: cardH,
        child: GestureDetector(
          onTap: () {
            if (f) return _openDetail(v);
            setState(() {
              zone = 'rows';
              row = i;
              final l = _rows;
              _col[_grid ? 'grid' : l[_cl(i, 0, l.length - 1)].key] = k;
            });
            _wantRows();
            _heroSoon();
          },
          child: _card(v, f),
        ),
      );

  Widget _card(VodItem v, bool f) => Lift3D(
        focused: f,
        grow: app.fx == 'off' ? 1 : (app.fx == 'full' ? 1.12 : 1.07),
        child: _poster(v),
      );

  Widget _poster(VodItem v, {double fontSize = 17, int px = 400}) {
    final fallback = Container(
      color: Color.alphaBlend(const Color(0x1FFFFFFF), look.base),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(10),
      child: Text(v.title, textAlign: TextAlign.center, maxLines: 5, overflow: TextOverflow.ellipsis, style: ts(fontSize, w: FontWeight.w600)),
    );
    final p = v.poster;
    if (p == null) return fallback;
    // decode posters at the size they're shown (much faster than full-size artwork), fade in when ready
    return Image.network(
      sharp(p),
      fit: BoxFit.cover,
      cacheWidth: px,
      width: double.infinity,
      height: double.infinity,
      filterQuality: FilterQuality.medium,
      frameBuilder: (ctx, child, frame, sync) => sync || frame != null ? child : fallback,
      errorBuilder: (ctx, err, st) => fallback,
    );
  }

  /// How wide "Movies" or "TV Shows" is, so the drop-down opens right under its button.
  double get _titleW => (TextPainter(
        text: TextSpan(text: series ? 'TV Shows' : 'Movies', style: ts(44, w: FontWeight.w800, h: 1.1)),
        textDirection: TextDirection.ltr,
      )..layout())
          .width;

  Widget _menu() {
    final l = _choices;
    final h = math.min(l.length * _menuRow + 20, sh - 84 - 24);
    return Positioned(
      left: side + _titleW + 28,
      top: 84,
      width: 310,
      height: h,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF26272B),
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [BoxShadow(color: Color(0xCC000000), blurRadius: 40, offset: Offset(0, 16))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: ListView.builder(
            controller: _menuScroll,
            itemCount: l.length,
            itemExtent: _menuRow,
            itemBuilder: (context, i) {
              final f = i == menuIdx;
              final c = l[i];
              final ink = f ? TameText.inkOnWhite : (c.id == 'back' ? const Color(0xB3FFFFFF) : Colors.white);
              return GestureDetector(
                onTap: () => _pick(c),
                child: Container(
                  decoration: c.line && !f ? const BoxDecoration(border: Border(top: BorderSide(color: Color(0x2EFFFFFF)))) : null,
                  padding: const EdgeInsets.symmetric(vertical: 1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(color: f ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(10)),
                    child: Row(children: [
                      Expanded(
                          child: Text(c.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(18, w: FontWeight.w600, c: ink))),
                      if (c.more) Icon(Icons.chevron_right_rounded, size: 24, color: ink),
                      if (c.id == choice) Icon(Icons.check_rounded, size: 22, color: ink),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _searchView() {
    final q = _searchCtl.text.trim();
    final top = foundIdx ~/ cols;
    return Positioned.fill(
      child: Stack(children: [
        Positioned(
          left: side,
          right: side,
          top: 26,
          height: 48,
          child: Row(children: [
            Text(series ? 'TV Shows' : 'Movies', style: ts(44, w: FontWeight.w800, h: 1.1)),
            const SizedBox(width: 28),
            SizedBox(
              width: 380,
              child: TextField(
                controller: _searchCtl,
                focusNode: _searchFocus,
                textInputAction: TextInputAction.search,
                style: ts(19, w: FontWeight.w600, c: TameText.inkOnWhite),
                cursorColor: TameText.progress,
                onTap: () => setState(() => _inResults = false),
                onChanged: _find,
                onSubmitted: (_) => _toResults(),
                decoration: InputDecoration(
                  hintText: series ? 'Search TV Shows' : 'Search Movies',
                  hintStyle: ts(19, c: const Color(0x80000000)),
                  prefixIcon: const Icon(Icons.search_rounded, size: 24, color: Color(0xFF55585F)),
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding: const EdgeInsets.symmetric(vertical: 11),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
              ),
            ),
            const SizedBox(width: 14),
            GestureDetector(
              onTap: _speak,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(shape: BoxShape.circle, color: listening ? TameText.progress : const Color(0x33FFFFFF)),
                child: const Icon(Icons.mic_rounded, size: 25, color: Colors.white),
              ),
            ),
          ]),
        ),
        const Positioned(
          left: side,
          top: 92,
          child: Row(children: [
            Kbd('▲', 'Speak'),
            SizedBox(width: 26),
            Kbd('▼', 'Results'),
            SizedBox(width: 26),
            Kbd('BACK', 'Close'),
          ]),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: 136,
          bottom: 0,
          child: found.isEmpty
              ? _message(
                  searching ? 'Getting the full list ready…' : (q.length < 2 ? (series ? 'Find a show' : 'Find a movie') : 'Nothing found for "$q"'),
                  searching ? 'Results will show up in a moment' : (q.length < 2 ? 'Type or say part of the name' : 'Try fewer words'))
              : ClipRect(
                  child: Stack(children: [
                    for (var i = math.max(0, top - 1) * cols; i < found.length && i < (top + 3) * cols; i++)
                      Positioned(
                        left: side + (i % cols) * (cardW + gap),
                        top: 10 + (i ~/ cols - top) * (cardH + 22),
                        width: cardW,
                        height: cardH,
                        child: GestureDetector(
                          onTap: () {
                            if (_inResults && i == foundIdx) return _openDetail(found[i]);
                            foundIdx = i;
                            _toResults();
                          },
                          child: _card(found[i], _inResults && i == foundIdx),
                        ),
                      ),
                  ]),
                ),
        ),
      ]),
    );
  }

  Widget _detail() {
    final v = sel!;
    final eps = _eps;
    final b = _btns;
    final art = v.backdrop ?? firstImage(_inf['backdrop_path']) ?? v.poster;
    return Positioned.fill(
      child: Stack(children: [
        _backdrop(),
        // soft blurred picture behind everything
        if (art != null)
          Positioned.fill(
            child: Opacity(
              opacity: 0.28,
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                child: Image.network(art, fit: BoxFit.cover, cacheWidth: 320, errorBuilder: (ctx, err, st) => const SizedBox()),
              ),
            ),
          ),
        Positioned(
          left: 60,
          top: 60,
          width: 300,
          height: 450,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 34, offset: Offset(0, 16))],
            ),
            child: ClipRRect(borderRadius: BorderRadius.circular(16), child: _poster(v, fontSize: 24, px: 600)),
          ),
        ),
        Positioned(
          left: 400,
          top: 56,
          right: 60,
          bottom: 40,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(38, w: FontWeight.w700, h: 1.1)),
            const SizedBox(height: 8),
            Text(loadingInfo ? 'Loading…' : _metaOf(v, _inf, seasonCount: seasons.length), style: ts(18, c: TameText.gold, w: FontWeight.w600)),
            const SizedBox(height: 12),
            Text(_plot, maxLines: series ? 3 : 7, overflow: TextOverflow.ellipsis, style: ts(17, c: TameText.about, h: 1.42)),
            const SizedBox(height: 18),
            Row(children: [
              for (var i = 0; i < b.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        dzone = 'btn';
                        btnIdx = i;
                      });
                      b[i].$3();
                    },
                    child: Builder(builder: (context) {
                      final f = dzone == 'btn' && i == _cl(btnIdx, 0, b.length - 1);
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 22),
                        decoration: BoxDecoration(color: f ? Colors.white : const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(24)),
                        child: Row(children: [
                          Icon(b[i].$1, size: 24, color: f ? TameText.inkOnWhite : Colors.white),
                          const SizedBox(width: 8),
                          Text(b[i].$2, style: ts(18, w: FontWeight.w600, c: f ? TameText.inkOnWhite : Colors.white)),
                        ]),
                      );
                    }),
                  ),
                ),
            ]),
            if (series && !loadingInfo && seasons.isEmpty)
              Padding(padding: const EdgeInsets.only(top: 20), child: Text('No episodes available.', style: ts(17, c: TameText.about))),
            if (series && seasons.isNotEmpty) ...[
              const SizedBox(height: 16),
              SizedBox(
                height: 40,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  // from the season you're on, so it's always in view
                  for (var i = math.max(0, seasonIdx - 3); i < seasons.length; i++)
                    GestureDetector(
                      onTap: () => setState(() {
                        seasonIdx = i;
                        epIdx = 0;
                        epTop = 0;
                        dzone = 'season';
                      }),
                      child: Container(
                        margin: const EdgeInsets.only(right: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: i == seasonIdx ? (dzone == 'season' ? Colors.white : TameText.progress) : const Color(0x1FFFFFFF),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text('Season ${seasons[i]}',
                            style: ts(16, w: FontWeight.w600, c: i == seasonIdx && dzone == 'season' ? TameText.inkOnWhite : Colors.white)),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
              for (var i = epTop; i < eps.length && i < epTop + 5; i++)
                Builder(builder: (context) {
                  final f = dzone == 'eps' && i == epIdx;
                  final e = eps[i];
                  final at = app.vodPos('e${e.id}');
                  final soft = f ? const Color(0xFF55585F) : TameText.quiet;
                  return GestureDetector(
                    onTap: () => _playEpisode(e),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 5),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                      decoration: BoxDecoration(color: f ? Colors.white : const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(10)),
                      child: Row(children: [
                        SizedBox(width: 46, child: Text('${e.number}', style: ts(17, w: FontWeight.w700, c: f ? TameText.inkOnWhite : TameText.gold))),
                        Expanded(
                          child: Text(_epName(e),
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(17, w: FontWeight.w600, c: f ? TameText.inkOnWhite : Colors.white)),
                        ),
                        if (at > 30) Text('  Resume ${hms(Duration(seconds: at))}', style: ts(14, c: soft)),
                        if (e.seconds > 0) Text('  ${e.seconds ~/ 60}m', style: ts(14, c: soft)),
                      ]),
                    ),
                  );
                }),
              if (eps.length > 5) Text('${epIdx + 1} of ${eps.length}', style: ts(14, c: TameText.quiet)),
            ],
          ]),
        ),
        const Positioned(
          left: 60,
          bottom: 16,
          child: Row(children: [
            Kbd('OK', 'Choose'),
            SizedBox(width: 26),
            Kbd('BACK', 'Back to the list'),
          ]),
        ),
      ]),
    );
  }
}
