import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'search_match.dart';
import 'shelf_card.dart';
import 'state.dart';
import 'tame_premium_look.dart';
import 'theme.dart';
import 'tv_bridge.dart';
import 'widgets.dart';
import 'xtream.dart';

/// One channel on the screen, with its own player.
class _Pane {
  final Channel ch;
  final Player player;
  final VideoController vc;
  final List<StreamSubscription> subs = [];
  bool paused = false, picture = false, stuck = false, set = false;
  late final Future<void> ready;
  int tries = 0, stops = 0;
  DateTime since = DateTime.now();
  String? problem;
  Timer? retry;
  bool gone = false;
  _Pane(this.ch, this.player) : vc = VideoController(player, configuration: videoConfig());
}

/// Up to four channels at once. The one with the orange edge is the one you hear.
class MultiScreen extends StatefulWidget {
  final AppState app;
  final List<Channel> first;
  final bool maxed; // locked groups are already open
  const MultiScreen({super.key, required this.app, required this.first, this.maxed = false});

  /// Done once every channel here has been let go.
  static Future<void> get letGo => _MultiScreenState._line.timeout(const Duration(seconds: 3), onTimeout: () {});

  @override
  State<MultiScreen> createState() => _MultiScreenState();
}

class _MultiScreenState extends State<MultiScreen> with WidgetsBindingObserver {
  AppState get app => widget.app;
  final FocusNode _focus = FocusNode();
  final List<_Pane> panes = [];
  int at = 0;
  int big = -1; // the one that's larger; -1 = all the same size
  String zone = 'watch'; // watch | menu | shelf | ask | full
  int menuIdx = 0, askIdx = 0;
  bool _changing = false; // the shelf swaps a channel instead of adding one
  bool name = true;
  String? note;
  Timer? _nameTimer, _noteTimer, _tick;
  DateTime _lastBack = DateTime(2000), _backKeyAt = DateTime(2000);
  bool _told = false;

  static const double sw = 1280, sh = 720;

  /// Four at most, or as many as your subscription allows.
  int get _max {
    final m = app.info?.maxConnections ?? 0;
    return m > 0 ? math.min(4, m) : 4;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    TvBridge.canListen().then((v) => _canListen = v);
    for (final c in widget.first.take(_max)) {
      panes.add(_make(c));
    }
    at = 0;
    _did('watching');
    _showName();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
    // with only one channel there's nothing to compare yet: go straight to picking the next one
    if (panes.length == 1) WidgetsBinding.instance.addPostFrameCallback((_) => _openShelf(false));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nameTimer?.cancel();
    _noteTimer?.cancel();
    _tick?.cancel();
    for (final p in panes) {
      _drop(p);
    }
    _focus.dispose();
    _scroll.dispose();
    _typed.dispose();
    _typing.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (!Platform.isAndroid) return;
    if (s == AppLifecycleState.paused) {
      for (final p in panes) {
        p.retry?.cancel();
        _next(() => p.player.stop().timeout(const Duration(seconds: 3)));
      }
    } else if (s == AppLifecycleState.resumed) {
      for (final p in panes) {
        if (!p.paused) _open(p);
      }
    }
  }

  // ---------------------------------------------------------------- playing

  _Pane _make(Channel c) {
    final p = _Pane(c, Player(configuration: const PlayerConfiguration(bufferSize: 24 * 1024 * 1024)));
    p.subs.add(p.player.stream.width.listen((w) {
      if (!mounted || (w ?? 0) <= 0) return;
      setState(() {
        p.picture = true;
        p.problem = null;
        p.tries = 0;
      });
    }));
    p.subs.add(p.player.stream.buffering.listen((b) {
      if (b && p.picture && !p.paused && DateTime.now().difference(p.since).inSeconds > 12) _stopped(p);
    }));
    p.subs.add(p.player.stream.error.listen((_) => _again(p)));
    p.subs.add(p.player.stream.completed.listen((d) {
      if (d) _again(p);
    }));
    final (w0, h0) = sizeFrom(app.opt('vsize', ''));
    p.ready = readyPicture(p.player, p.vc, w: w0, h: h0);
    _set(p).then((_) {
      if (!p.gone) _open(p);
    });
    return p;
  }

  /// The box's video chip takes one start or stop at a time: each waits for the one before it.
  static Future<void> _line = Future.value();
  Future<void> _next(Future<void> Function() job) => _line = _line.then((_) => job()).catchError((_) {});

  Future<void> _set(_Pane p) async {
    final d = p.player.platform as dynamic;
    for (final e in {
      'cache': 'yes',
      'cache-secs': '40',
      'demuxer-readahead-secs': '40',
      'demuxer-max-bytes': '${24 * 1024 * 1024}',
      'demuxer-max-back-bytes': '1048576',
      'demuxer-lavf-probesize': '200000',
      'demuxer-lavf-analyzeduration': '0.4',
      'cache-pause-wait': '2',
      'network-timeout': '20',
      'alang': app.opt('alang', 'eng,en'),
      'sid': 'no',
      'mute': 'yes', // until _sound says which one you hear
      'user-agent': app.opt('ua', 'tame') == 'vlc' ? 'VLC/3.0.20 LibVLC/3.0.20' : 'TamePlayer/0.1',
    }.entries) {
      try {
        await d.setProperty(e.key, e.value);
      } catch (_) {}
    }
    p.set = true;
    _sound();
  }

  bool _on(_Pane p) => panes.isEmpty || (at < panes.length && identical(panes[at], p));

  void _open(_Pane p) {
    final c = app.client;
    if (c == null || p.gone) return;
    final hls = (app.opt('fmt', 'auto') == 'hls') != p.tries.isOdd;
    final url = c.liveUrl(p.ch.id, ext: hls ? 'm3u8' : 'ts');
    _next(() async {
      await p.ready;
      if (p.gone || !mounted) return;
      p.since = DateTime.now();
      try {
        await p.player.open(Media(url)).timeout(const Duration(seconds: 7));
      } on TimeoutException {
        // the video engine got stuck: put a new one in the same spot
        final i = panes.indexOf(p);
        if (!mounted || i < 0 || p.stuck) return;
        debugPrint('tame: started a new player (multi)');
        final fresh = _make(p.ch)..stuck = true;
        setState(() => panes[i] = fresh);
        _drop(p);
      }
    });
  }

  void _again(_Pane p) {
    if (!mounted || p.paused || (p.retry?.isActive ?? false)) return;
    p.tries++;
    if (p.tries > 5) {
      setState(() => p.problem = 'This channel isn\'t playing right now');
      return;
    }
    p.retry = Timer(Duration(milliseconds: p.tries == 1 ? 300 : 2000), () {
      if (mounted && panes.contains(p)) _open(p);
    });
  }

  /// A channel that keeps stopping with this many up: say so once instead of letting it lag.
  void _stopped(_Pane p) {
    p.stops++;
    if (p.stops < 3 || _told || panes.length < 3) return;
    _told = true;
    _say('This box plays best with ${panes.length - 1} at a time');
  }

  /// Every channel keeps its sound running, and the ones you're not on are muted. Turning the sound itself
  /// off would throw it away: live TV can't go back for it, so it stayed quiet for up to 40 seconds.
  void _sound() {
    for (final p in panes) {
      if (!p.set || p.gone) continue;
      (p.player.platform as dynamic).setProperty('mute', _on(p) ? 'no' : 'yes').catchError((_) {});
    }
    if (const bool.fromEnvironment('APPS')) _hear();
  }

  /// For the tests: asks the video engine itself which channels can be heard.
  Future<void> _hear() async {
    await Future.delayed(const Duration(milliseconds: 1200));
    final out = <String>[];
    for (final p in [...panes]) {
      if (p.gone || !p.set) continue;
      final d = p.player.platform as dynamic;
      out.add('${p.ch.id}${_on(p) ? '*' : ''} mute=${await d.getProperty('mute')} sound=${await d.getProperty('audio-pts')}');
    }
    debugPrint('tame: hear ${out.join(' | ')}');
  }

  void _drop(_Pane p) {
    if (p.gone) return;
    p.gone = true;
    p.retry?.cancel();
    for (final s in p.subs) {
      s.cancel();
    }
    _next(() => p.player.stop().timeout(const Duration(seconds: 3)));
    // after the picture has left the screen
    Future.delayed(const Duration(milliseconds: 1500), () => _next(() => p.player.dispose().timeout(const Duration(seconds: 3))));
  }

  /// A line about what you were doing, in case it closes by itself.
  void _did(String what) => app.did('Multiview with ${panes.length} channel${panes.length == 1 ? '' : 's'}: $what');

  // ---------------------------------------------------------------- little messages

  void _showName() {
    _nameTimer?.cancel();
    setState(() => name = true);
    _nameTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => name = false);
    });
  }

  void _say(String t) {
    _noteTimer?.cancel();
    setState(() => note = t);
    _noteTimer = Timer(const Duration(milliseconds: 3600), () {
      if (mounted) setState(() => note = null);
    });
  }

  // ---------------------------------------------------------------- the menu

  List<(String, VoidCallback)> get _menu {
    final p = panes[at];
    final isBig = _bigNow == at;
    return [
      ('Add a channel', () {
        if (panes.length >= _max) {
          _close();
          return _say(_max < 4 ? 'Your subscription allows $_max screens' : 'Four is the most you can watch at once');
        }
        _openShelf(false);
      }),
      ('Change channel', () => _openShelf(true)),
      if (panes.length > 1)
        (isBig ? 'All the same size' : 'Make it bigger', () {
          _did('changing the sizes');
          setState(() => big = isBig ? -2 : at);
          _close();
        }),
      ('Full screen', () {
        setState(() => zone = 'full');
        _showName();
      }),
      (p.paused ? 'Play' : 'Pause', () {
        p.player.playOrPause();
        setState(() => p.paused = !p.paused);
        _close();
      }),
      ('Remove', () {
        if (panes.length == 1) return _leave();
        _did('removing a channel');
        setState(() {
          _drop(panes.removeAt(at));
          big = big == at ? -1 : (big > at ? big - 1 : big);
          at = math.min(at, panes.length - 1);
        });
        _did('watching');
        _sound();
        _close();
        _showName();
      }),
    ];
  }

  void _close() => setState(() => zone = 'watch');

  void _leave() {
    final to = panes[at].ch;
    // let go of every channel first, so the one you keep starts with the whole box to itself
    for (final p in panes) {
      _drop(p);
    }
    Navigator.of(context).pop(to);
  }

  // ---------------------------------------------------------------- picking a channel: the same shelf as full screen

  List<(String, String, List<Channel>)> rows = const [];
  int rowIdx = 0, cardIdx = 0;
  Map<int, int> _favNo = const {}; // your own numbers for your favorites

  void _openShelf(bool change) {
    // only what isn't on the screen already
    bool free(Channel c) => !panes.any((p) => p.ch.id == c.id);
    final all = app.listFor(const ChannelGroup('__fav', ''));
    _favNo = {for (var i = 0; i < all.length; i++) all[i].id: i + 1};
    final fav = all.where(free).toList(), rec = app.listFor(const ChannelGroup('__recent', '')).where(free).toList();
    rows = [
      if (rec.isNotEmpty) ('__recent', 'Recent', rec.take(5).toList()),
      if (fav.isNotEmpty) ('__fav', 'Favorites', fav),
    ];
    if (rows.isEmpty) {
      _changing = change;
      return _openGroups();
    }
    setState(() {
      _changing = change;
      rowIdx = math.max(0, rows.indexWhere((r) => r.$1 == '__fav'));
      cardIdx = 0;
      zone = 'shelf';
    });
    _listings();
  }

  // ---- every channel: a list on the left, first the groups, then the channels in one

  final Follow _scroll = Follow();
  final TextEditingController _typed = TextEditingController();
  final FocusNode _typing = FocusNode();
  List<ChannelGroup> groups = const [];
  ChannelGroup? group; // null = still picking a group
  List<Channel> found = const [];
  String how = ''; // while searching: ask | type | list
  bool _canListen = false, _listening = false;
  String _heard = '';
  int gIdx = 0, cIdx = 0, askHow = 0;

  void _openGroups() {
    setState(() {
      zone = 'groups';
      groups = [for (final c in app.visibleCats) if (app.countFor(c) > 0) c];
      group = null;
      how = '';
      gIdx = groups.isEmpty ? 0 : 1; // Search is on top
    });
    _scroll.fresh(gIdx, 54);
  }

  void _toGroup(ChannelGroup g) {
    setState(() {
      group = g;
      found = app.listFor(g);
      cIdx = 0;
    });
    _scroll.fresh(0, 54);
    app.ensureEpg(found.take(12));
  }

  void _find(String q) {
    final key = SearchKey(q);
    final hits = <(int, Channel)>[];
    if (!key.tooShort) {
      for (final c in app.channels) {
        if (app.hiddenCh.contains(c.id) || app.hiddenGroups.contains(c.catId)) continue;
        final f = key.fits(app.nameOf(c));
        if (f >= 0) hits.add((f * 2 + (app.favs.contains(c.id) ? 0 : 1), c));
      }
      hits.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.num.compareTo(b.$2.num));
    }
    setState(() {
      found = [for (final h in hits.take(60)) h.$2];
      cIdx = 0;
      _heard = '';
    });
  }

  void _search() {
    _typed.clear();
    setState(() {
      found = const [];
      _heard = '';
      askHow = 0;
      how = _canListen ? 'ask' : 'type';
    });
    if (how == 'type') _type();
  }

  void _type() {
    setState(() => how = 'type');
    WidgetsBinding.instance.addPostFrameCallback((_) => _typing.requestFocus());
  }

  Future<void> _speak() async {
    if (_listening) return;
    setState(() => _listening = true);
    final t = await TvBridge.listen('Say a channel');
    if (!mounted) return;
    setState(() => _listening = false);
    if (zone != 'groups') return;
    if (t == null || t.trim().isEmpty) {
      return setState(() => _heard = 'I didn\'t catch that. Try again, or type it.');
    }
    _find(t);
    if (found.isEmpty) return setState(() => _heard = 'I heard "${t.trim()}", but no channel has that name.');
    _choose();
  }

  /// One match is picked right away; with more, you pick from the list.
  void _choose() {
    if (found.isEmpty) return;
    _typing.unfocus();
    _focus.requestFocus();
    if (found.length == 1) return _pick(found.first);
    setState(() => how = 'list');
    _scroll.fresh(cIdx, 54);
  }

  void _stopSearch() {
    _typing.unfocus();
    _focus.requestFocus();
    setState(() {
      how = '';
      gIdx = 0;
    });
    _scroll.fresh(0, 54);
  }

  void _groupsAct(String a) {
    if (how == 'ask') {
      if (_listening) return;
      if (a == 'up' || a == 'down') setState(() => askHow = 1 - askHow);
      if (a == 'ok') askHow == 0 ? _speak() : _type();
      if (a == 'back' || a == 'left') _stopSearch();
      return;
    }
    if (how == 'type') {
      if (a == 'back') _stopSearch();
      return;
    }
    final channels = how == 'list' || group != null;
    final n = channels ? found.length : groups.length + 1;
    switch (a) {
      case 'up':
      case 'down':
        if (n == 0) return;
        final to = ((channels ? cIdx : gIdx) + (a == 'up' ? -1 : 1) + n) % n;
        setState(() => channels ? cIdx = to : gIdx = to);
        _scroll.to(to, 54);
        if (channels) app.ensureEpg(found.skip(math.max(0, to - 6)).take(12));
      case 'ok':
      case 'right':
        if (channels) {
          if (a == 'ok' && found.isNotEmpty) _pick(found[cIdx]);
        } else if (gIdx == 0) {
          _search();
        } else {
          _toGroup(groups[gIdx - 1]);
        }
      case 'left':
      case 'back':
        if (how == 'list') return _stopSearch();
        if (group != null) {
          setState(() => group = null);
          _scroll.fresh(gIdx, 54);
        } else {
          a == 'back' ? _close() : _openShelf(_changing);
        }
    }
  }

  Widget _groupsPanel() {
    final channels = how == 'list' || how == 'type' || group != null;
    Widget row(bool on, List<Widget> kids, VoidCallback tap) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: tap,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: on ? Colors.white : null, borderRadius: BorderRadius.circular(8)),
            child: Row(children: kids),
          ),
        );
    Text t(String s, bool on, {double size = 20, FontWeight w = FontWeight.w500, Color? c}) =>
        Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(size, w: w, c: on ? TameText.inkOnWhite : c ?? Colors.white));
    Widget askRow(int i, IconData icon, String s) => SizedBox(
          height: 74,
          child: row(askHow == i, [
            Icon(icon, size: 32, color: askHow == i ? const Color(0xFFC8551B) : Colors.white),
            const SizedBox(width: 18),
            t(s, askHow == i, size: 24, w: FontWeight.w700),
          ], () {
            askHow = i;
            _act('ok');
          }),
        );
    return Positioned(
      left: 0,
      top: 0,
      bottom: 0,
      width: 430,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: Color(0xF716171A),
          border: Border(right: BorderSide(color: Color(0x40FFFFFF))),
          boxShadow: [BoxShadow(color: Color(0xCC000000), blurRadius: 50)],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(26, 26, 26, 14),
            child: Text(how.isNotEmpty ? 'Search' : group != null ? tidyGroup(group!.name) : _changing ? 'Change to' : 'All channels',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(28, w: FontWeight.w700, c: Colors.white)),
          ),
          if (how == 'ask') ...[askRow(0, Icons.mic_rounded, _listening ? 'Listening…' : 'Say it'), askRow(1, Icons.keyboard_rounded, 'Type it')],
          if (how == 'type')
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: TextField(
                controller: _typed,
                focusNode: _typing,
                textInputAction: TextInputAction.done,
                style: ts(20, c: Colors.white),
                cursorColor: TameText.progress,
                onChanged: _find,
                onSubmitted: (_) => _choose(),
                decoration: InputDecoration(
                  hintText: 'Channel name',
                  hintStyle: ts(18, c: TameText.about),
                  filled: true,
                  fillColor: const Color(0xFF2C2E33),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0x47FFFFFF), width: 2)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white, width: 2)),
                ),
              ),
            ),
          if (_heard.isNotEmpty && how.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(26, 12, 26, 0), child: Text(_heard, style: ts(18, c: Colors.white, h: 1.35))),
          Expanded(
            child: how == 'ask'
                ? const SizedBox.shrink()
                : ListView.builder(
                    key: ValueKey(channels),
                    controller: _scroll.list,
                    itemExtent: 54,
                    itemCount: channels ? found.length : groups.length + 1,
                    itemBuilder: (context, i) {
                      if (channels) {
                        final c = found[i];
                        final on = i == cIdx;
                        final up = panes.any((p) => p.ch.id == c.id);
                        return row(on, [
                          SizedBox(width: 56, child: t('${c.num}', on, size: 17, w: FontWeight.w600, c: TameText.gold)),
                          Expanded(child: t(app.nameOf(c), on)),
                          if (up) PlayMark(size: 22, color: on ? const Color(0xFFC8551B) : TameText.gold),
                        ], () => _pick(c));
                      }
                      final on = i == gIdx;
                      if (i == 0) {
                        return row(on, [
                          Icon(Icons.search_rounded, size: 25, color: on ? TameText.inkOnWhite : Colors.white),
                          const SizedBox(width: 14),
                          t('Search', on),
                        ], _search);
                      }
                      final g = groups[i - 1];
                      return row(on, [
                        Expanded(child: t(tidyGroup(g.name), on)),
                        t('${app.countFor(g)}', on, size: 16, c: TameText.quiet),
                      ], () => _toGroup(g));
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 10, 10, 16),
            child: Row(children: [
              Kbd('OK', !channels || how == 'ask' ? 'Open' : _changing ? 'Change to this' : 'Add this one'),
              const SizedBox(width: 24),
              const Kbd('BACK', 'Back'),
            ]),
          ),
        ]),
      ),
    );
  }

  void _listings() => app.ensureEpg(rows[rowIdx].$3.skip(math.max(0, cardIdx - 4)).take(9));

  void _pick(Channel c) {
    if (app.isLocked(c) && !widget.maxed) return _say('That group is locked');
    final i = panes.indexWhere((p) => p.ch.id == c.id);
    setState(() {
      zone = 'watch';
      how = '';
      group = null;
      if (i >= 0) {
        at = i;
      } else if (_changing) {
        // a fresh player in the same spot; the old one is let go first
        _did('changing a channel');
        final old = panes[at];
        _drop(old);
        panes[at] = _make(c);
      } else if (panes.length < _max) {
        _did('adding a channel');
        panes.add(_make(c));
        at = panes.length - 1; // the new one is the one you hear
      }
    });
    _sound();
    _showName();
  }

  // ---------------------------------------------------------------- remote

  void _move(String a) {
    final r = _places();
    final me = r[at].center;
    var best = -1;
    var score = double.infinity;
    for (var i = 0; i < r.length; i++) {
      if (i == at) continue;
      final d = r[i].center - me;
      final ahead = switch (a) { 'left' => -d.dx, 'right' => d.dx, 'up' => -d.dy, _ => d.dy };
      final side = a == 'left' || a == 'right' ? d.dy.abs() : d.dx.abs();
      if (ahead < 40) continue;
      final s = ahead + side * 1.4;
      if (s < score) {
        score = s;
        best = i;
      }
    }
    if (best >= 0) {
      setState(() => at = best);
      _sound();
    }
    _showName();
  }

  void _act(String a) {
    if (a == 'back') {
      final now = DateTime.now();
      if (now.difference(_lastBack).inMilliseconds < 250) return;
      _lastBack = now;
    }
    switch (zone) {
      case 'watch':
        if (a == 'ok' || a == 'menu') {
          setState(() {
            zone = 'menu';
            menuIdx = 0;
          });
        } else if (a == 'back') {
          setState(() {
            zone = 'ask';
            askIdx = 0;
          });
        } else {
          _move(a);
        }
      case 'full':
        if (a == 'back') {
          _close();
        } else if (a == 'ok') {
          _showName();
        }
      case 'menu':
        final m = _menu;
        if (a == 'left' || a == 'right') setState(() => menuIdx = (menuIdx + (a == 'left' ? -1 : 1) + m.length) % m.length);
        if (a == 'ok') m[math.min(menuIdx, m.length - 1)].$2();
        if (a == 'back' || a == 'menu') _close();
      case 'ask':
        if (a == 'left' || a == 'right') setState(() => askIdx = 1 - askIdx);
        if (a == 'back') _close();
        if (a == 'ok') askIdx == 1 ? _leave() : _close();
      case 'groups':
        _groupsAct(a);
      case 'shelf':
        final l = rows[rowIdx].$3;
        if (a == 'left' && cardIdx == 0) {
          _openGroups();
        } else if (a == 'left' || a == 'right') {
          setState(() => cardIdx = (cardIdx + (a == 'left' ? -1 : 1)).clamp(0, l.length - 1).toInt());
          _listings();
        } else if (a == 'up' || a == 'down') {
          final to = (rowIdx + (a == 'up' ? -1 : 1)).clamp(0, rows.length - 1).toInt();
          if (to == rowIdx) return;
          setState(() {
            rowIdx = to;
            cardIdx = 0;
          });
          _listings();
        } else if (a == 'ok') {
          _pick(l[cardIdx.clamp(0, l.length - 1).toInt()]);
        } else if (a == 'back') {
          _close();
        }
    }
  }

  DateTime _leftAt = DateTime(2000);
  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    final k = e.logicalKey;
    if (_typing.hasFocus) {
      // the text box keeps its keys, except Down (to the list) and Back
      if (k == LogicalKeyboardKey.arrowDown && e is KeyDownEvent) {
        if (found.length > 1) _choose();
        return KeyEventResult.handled;
      }
      if (k != LogicalKeyboardKey.goBack && k != LogicalKeyboardKey.escape && k != LogicalKeyboardKey.browserBack) return KeyEventResult.ignored;
    }
    final back = k == LogicalKeyboardKey.escape ||
        k == LogicalKeyboardKey.goBack ||
        k == LogicalKeyboardKey.browserBack ||
        k == LogicalKeyboardKey.backspace ||
        k == LogicalKeyboardKey.gameButtonB;
    if (back) _backKeyAt = DateTime.now();
    if (e is KeyUpEvent) return back ? KeyEventResult.handled : KeyEventResult.ignored;
    String? a;
    if (k == LogicalKeyboardKey.arrowUp) a = 'up';
    if (k == LogicalKeyboardKey.arrowDown) a = 'down';
    if (k == LogicalKeyboardKey.arrowLeft) a = 'left';
    if (k == LogicalKeyboardKey.arrowRight) a = 'right';
    if (e is KeyRepeatEvent) {
      // only the shelf and the lists scroll while you hold; holding Left stops at the first channel
      if (a != null && (zone == 'shelf' && !(a == 'left' && cardIdx == 0) || zone == 'groups' && (a == 'up' || a == 'down'))) {
        if (a == 'left') _leftAt = DateTime.now();
        _act(a);
      }
      return KeyEventResult.handled;
    }
    if (back) a = 'back';
    if (k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.gameButtonA) {
      a = 'ok';
    }
    if (k == LogicalKeyboardKey.contextMenu || k == LogicalKeyboardKey.keyM) a = 'menu';
    if (a == null) return KeyEventResult.ignored;
    if (a == 'left' && zone == 'shelf' && cardIdx == 0 && DateTime.now().difference(_leftAt).inMilliseconds < 300) return KeyEventResult.handled;
    _act(a);
    return KeyEventResult.handled;
  }

  // ---------------------------------------------------------------- drawing

  int get _bigNow => panes.length == 3 && big == -1 ? 0 : (big >= 0 && big < panes.length && panes.length > 1 ? big : -1);

  /// Where each channel goes: as large as the TV allows.
  List<Rect> _places() {
    const g = 6.0;
    final n = panes.length;
    if (n == 1) return [const Rect.fromLTWH(0, 0, sw, sh)];
    final b = _bigNow;
    if (b >= 0) {
      // one big on the left, the others stacked on the right
      final small = n == 4 ? 312.0 : 419.0;
      final bw = sw - small - g * 3, bh = bw * 9 / 16;
      final h = small * 9 / 16;
      final total = h * (n - 1) + g * (n - 2);
      var y = (sh - total) / 2;
      return [
        for (var i = 0; i < n; i++)
          if (i == b)
            Rect.fromLTWH(g, (sh - bh) / 2, bw, bh)
          else
            () {
              final r = Rect.fromLTWH(sw - small - g, y, small, h);
              y += h + g;
              return r;
            }(),
      ];
    }
    const w = (sw - g * 3) / 2;
    if (n == 2) return [for (var i = 0; i < 2; i++) Rect.fromLTWH(g + i * (w + g), (sh - w * 9 / 16) / 2, w, w * 9 / 16)];
    const h = (sh - g * 3) / 2;
    return [for (var i = 0; i < n; i++) Rect.fromLTWH(n == 3 && i == 2 ? (sw - w) / 2 : g + (i % 2) * (w + g), g + (i ~/ 2) * (h + g), w, h)];
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (did, r) {
          if (did || DateTime.now().difference(_backKeyAt).inMilliseconds < 1500) return;
          _act('back');
        },
        child: Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _onKey,
          child: ColoredBox(
            color: Colors.black,
            child: SizedBox.expand(
              child: FittedBox(
                child: SizedBox(
                  width: sw,
                  height: sh,
                  child: DefaultTextStyle(style: ts(16), child: _stage()),
                ),
              ),
            ),
          ),
        ),
      );

  Widget _stage() {
    final r = _places();
    final full = zone == 'full';
    return Stack(clipBehavior: Clip.hardEdge, children: [
      for (var i = 0; i < panes.length; i++) if (i != at) _pane(i, r[i], full),
      _pane(at, full ? const Rect.fromLTWH(0, 0, sw, sh) : r[at], false),
      if (zone == 'menu') _menuBar(),
      if (zone == 'shelf') _shelf(),
      if (zone == 'groups') _groupsPanel(),
      if (zone == 'ask')
        Positioned.fill(
          child: AskBox(
            title: 'Leave multiview?',
            sub: '${app.nameOf(panes[at].ch)} goes to full screen.${panes.length > 1 ? '\nThe others stop.' : ''}',
            no: 'Stay',
            yes: 'Leave',
            at: askIdx,
            onTap: (i) {
              askIdx = i;
              _act('ok');
            },
          ),
        ),
      if (note != null) Positioned(right: 30, bottom: 34, child: CornerNote(note!)),
    ]);
  }

  Widget _pane(int i, Rect r, bool hide) {
    final p = panes[i];
    final on = i == at;
    final full = zone == 'full' && on;
    return AnimatedPositioned(
      key: ObjectKey(p),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      left: r.left,
      top: r.top,
      width: r.width,
      height: r.height,
      child: Offstage(
        offstage: hide,
        child: GestureDetector(
          onTap: () {
            if (zone != 'watch') return;
            if (on) return _act('ok');
            setState(() => at = i);
            _sound();
            _showName();
          },
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(full ? 0 : 9),
              border: on && !full && panes.length > 1 ? Border.all(color: TameText.progress, width: 5) : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(full ? 0 : 9),
              child: Stack(fit: StackFit.expand, children: [
                Video(controller: p.vc, controls: NoVideoControls, fill: const Color(0xFF101114), subtitleViewConfiguration: const SubtitleViewConfiguration(visible: false)),
                if (!p.picture && p.problem == null)
                  const Center(child: SizedBox(width: 34, height: 34, child: CircularProgressIndicator(color: TameText.progress, strokeWidth: 3))),
                if (p.problem != null)
                  ColoredBox(
                    color: const Color(0xFF1D1E22),
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(p.problem!, textAlign: TextAlign.center, style: ts(20, w: FontWeight.w600, c: Colors.white)),
                      ),
                    ),
                  ),
                if (p.paused)
                  const Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: Color(0xA6050C16), shape: BoxShape.circle),
                      child: Padding(padding: EdgeInsets.all(12), child: Icon(Icons.pause_rounded, size: 46, color: Colors.white)),
                    ),
                  ),
                if ((on && name) || zone == 'menu' || !p.picture)
                  Positioned(
                    left: 14,
                    bottom: 13,
                    right: 14,
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: Container(
                        height: 36,
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        decoration: charcoalBox(),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text('${p.ch.num}', style: ts(18, w: FontWeight.w700, c: TameText.gold)),
                          const SizedBox(width: 9),
                          Flexible(child: Text(app.nameOf(p.ch), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(18, w: FontWeight.w600, c: Colors.white))),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _menuBar() {
    final m = _menu;
    return Positioned(
      left: 20,
      right: 20,
      bottom: 26,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 17),
          decoration: charcoalBox(radius: 21, line: const Color(0x40FFFFFF)).copyWith(
            boxShadow: const [BoxShadow(color: Color(0xCC000000), blurRadius: 40, offset: Offset(0, 14))],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < m.length; i++) ...[
              if (i > 0) const SizedBox(width: 11),
              GestureDetector(
                onTap: () => m[i].$2(),
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 21),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: i == menuIdx ? Colors.white : const Color(0x1AFFFFFF), borderRadius: BorderRadius.circular(24)),
                  child: Text(m[i].$1, style: ts(19.5, w: FontWeight.w600, c: i == menuIdx ? TameText.inkOnWhite : Colors.white)),
                ),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _shelf() {
    const w = 244.0, h = 162.0, gap = 16.0, side = 48.0, dark = Color(0xFF0C0C0E);
    final (id, title, l) = rows[rowIdx];
    final i0 = cardIdx.clamp(0, l.length - 1).toInt();
    final first = math.max(0, i0 - 3);
    final now = DateTime.now();
    Widget card(int i) => AnimatedPositioned(
          key: ValueKey('$rowIdx-${l[i].id}'),
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeOutCubic,
          left: side + (i - first) * (w + gap),
          top: 104,
          width: w,
          height: h,
          child: GestureDetector(
            onTap: () => _pick(l[i]),
            child: ShelfCard(
              app: app,
              ch: l[i],
              number: id == '__fav' ? _favNo[l[i].id] ?? l[i].num : l[i].num,
              playing: panes.any((p) => p.ch.id == l[i].id),
              focused: i == i0,
              now: now,
            ),
          ),
        );
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: 330,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .26, .6, 1],
            colors: [dark.withValues(alpha: 0), dark.withValues(alpha: .84), dark.withValues(alpha: .96), dark],
          ),
        ),
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned(left: side, top: 54, child: Text(title, style: ts(28, w: FontWeight.w700, c: Colors.white))),
          for (var i = math.max(0, first - 1); i < l.length && i < first + 6; i++) if (i != i0) card(i),
          card(i0),
          Positioned(
            left: side,
            bottom: 17,
            child: Row(children: [
              cardIdx == 0 ? const Kbd('◀', 'All channels') : const Kbd('◀▶', 'Channels'),
              if (rowIdx > 0) ...[const SizedBox(width: 34), Kbd('▲', rows[rowIdx - 1].$2)],
              if (rowIdx < rows.length - 1) ...[const SizedBox(width: 34), Kbd('▼', rows[rowIdx + 1].$2)],
              const SizedBox(width: 34),
              Kbd('OK', _changing ? 'Change to this' : 'Add this one'),
              const SizedBox(width: 34),
              const Kbd('BACK', 'Close'),
            ]),
          ),
        ]),
      ),
    );
  }
}
