import 'dart:math' as math;
import 'dart:async';
import 'dart:io' show Platform, exit;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'apps_screen.dart';
import 'login_screen.dart';
import 'main.dart' show introDone;
import 'multi_screen.dart';
import 'search_match.dart';
import 'shelf_card.dart';
import 'state.dart';
import 'tame_premium_look.dart';
import 'theme.dart';
import 'tv_bridge.dart';
import 'updater.dart';
import 'vod_screen.dart';
import 'widgets.dart';
import 'xtream.dart';

enum Area { guide, menu, full, settings, dialog, input, side }

const double kChW = 300;
const double _guideInset = 40;
const double _guideHeroHeight = 278;
const double _timelineHeight = 38;
const double _guideFooterHeight = 44;
const double _previewWidth = 440; // about 20% bigger
const double _previewHeight = _previewWidth * 9 / 16;
const double _infoLeft = _guideInset + 18;
const double _clockWidth = 172;
const double _setPanelW = 410; // settings, on the right
const double _previewRight = _guideInset + _clockWidth + 24;


int clampI(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);

class _SetItem {
  final String label, value;
  final void Function(int dir)? change;
  final VoidCallback? open; // OK opens a list to pick from instead of stepping to the next value
  final bool button, header, note, card;
  final bool? fav; // shield at the end of the row: filled = favorite
  final String help, ok; // one plain sentence about it, and what the OK button does here
  final int? number; // its place in your own order (0 = no place yet)
  final Channel? ch;
  _SetItem(this.label, this.value, this.change,
      {this.button = false, this.open, this.fav, this.help = '', this.ok = '', this.number, this.ch, this.card = false})
      : header = false,
        note = false;
  _SetItem._text(this.label, this.note)
      : value = '',
        change = null,
        open = null,
        fav = null,
        button = false,
        help = '',
        ok = '',
        number = null,
        ch = null,
        card = false,
        header = true;
  factory _SetItem.header(String label) => _SetItem._text(label, false);
  factory _SetItem.note(String label) => _SetItem._text(label, true);
}

class _Result {
  final Channel ch;
  final Program? p;
  final String title, sub;
  _Result(this.ch, this.p, this.title, this.sub);
}

class _MenuItem {
  final String kind, label;
  final int cat, count;
  final IconData? icon;
  _MenuItem(this.kind, this.label, {this.cat = -1, this.count = 0, this.icon});
}

class LiveScreen extends StatefulWidget {
  final AppState app;
  const LiveScreen({super.key, required this.app});

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  AppState get app => widget.app;

  late Player player;
  late VideoController vc;
  late final AnimationController stripes;
  final FocusNode _focus = FocusNode();
  final Follow _menuScroll = Follow();
  final List<StreamSubscription> _subs = [];
  Timer? _tick, _osdTimer, _toastTimer, _watchTimer;

  Area area = Area.guide;
  int catIdx = 0, menuIdx = 0, row = 0, top = 0, setIdx = 1, dlgIdx = 0;
  String _dlgTitle = '', _dlgSub = '', _dlgNo = 'Stay', _dlgYes = 'Exit';
  VoidCallback? _dlgYesAct;
  Area _dlgFrom = Area.guide;
  Program? _optProg;
  int? _prevId;
  // the channel shelf in full screen: rows of channels along the bottom
  List<(String, String, List<Channel>)> _shelf = const []; // group id, name, channels
  int shelfRow = 0, shelfIdx = 0;
  (String, int, int, int)? _spot; // where you were in the guide when Back took you to full screen
  String setPage = 'main';
  double sw = 1280, sh = 720; // stage size: always fills the window exactly
  bool get roomy => true;
  // roomy: taller rows and wider half hours (about 2 hours across instead of 2½)
  double get rowH => roomy
      ? (const {'xl': 90.0, 'large': 88.0, 'medium': 82.0}[app.opt('guidesize', _defSize)] ?? 72.0)
      : (const {'xl': 64.0, 'large': 59.0}[app.opt('guidesize', _defSize)] ?? 58.0);
  double get _guideWidth => sw - _guideInset; // the grid runs off the right edge of the screen
  double get pxPerMin => roomy ? (_guideWidth - kChW) / 120 : 980 / 150;
  static final String _defSize = Platform.isAndroid ? 'large' : 'small';
  double get _guideTop =>
      _guideHeroHeight + math.max(0.0, sh - _guideHeroHeight - _timelineHeight - _guideFooterHeight - rows * rowH - 4);
  int get rows => clampI(((sh - _guideHeroHeight - _timelineHeight - _guideFooterHeight) / rowH).floor(), 3, 30);
  int get winMin => ((_guideWidth - kChW) / pxPerMin + 0.001).floor();
  String _catId = '__all';
  Area _panelFrom = Area.guide;
  Channel? _optCh;
  // hold-OK action bar
  bool _barMore = false;
  int _barIdx = 0;
  int? _barSavedTop;
  bool get _barMode => area == Area.settings && setPage == 'channel' && _panelFrom == Area.guide && !_barMore;
  String _inputMode = 'search';
  final TextEditingController _inputCtl = TextEditingController();
  late final FocusNode _inputFocus = FocusNode(onKeyEvent: _onInputKey);
  List<_Result> _results = [];
  int resIdx = 0;
  bool _unlocked = false;
  VoidCallback? _afterPin;
  int _retries = 0;
  Timer? _retryTimer;
  DateTime? _okDown;
  bool _longFired = false;
  UpdateInfo? _upd;
  double? _updProg;
  final GlobalKey _setFocusKey = GlobalKey();
  List<Channel> list = [];
  DateTime cursor = DateTime.now();
  DateTime win = floor30(DateTime.now());
  bool _past = false; // looking back at earlier shows in the guide (catch-up channels only)
  Timer? _browseTimer; // side panel: waits a moment before switching the guide to the highlighted group
  int? playingId;
  bool osd = false, buffering = false, hasVideo = false, paused = false, _triedAlt = false;
  String? playError, toast;
  DateTime _backAt = DateTime(2000), _lastBack = DateTime(2000), _backKeyAt = DateTime(2000);
  List<Channel>? _seen;

  // ---------------------------------------------------------------- playback, set up by itself

  bool _otherName = false;
  bool _compat = false; // this channel needed the backup way to show video
  int _bufLevel = 0, _stalls = 0;

  void _startPlayer({bool compat = false}) {
    final old = _playerReady ? player : null;
    for (final x in _subs) {
      x.cancel();
    }
    _subs.clear();
    _compat = compat;
    player = Player(configuration: const PlayerConfiguration(bufferSize: 32 * 1024 * 1024));
    vc = VideoController(player, configuration: videoConfig(compat: compat));
    _playerReady = true;
    final (w0, h0) = sizeFrom(app.opt('vsize', ''));
    _picReady = readyPicture(player, vc, w: w0, h: h0);
    _subs.add(player.stream.buffering.listen((b) {
      if (!mounted) return;
      if (b) _onStall();
      setState(() => buffering = b);
    }));
    _subs.add(player.stream.width.listen((w) {
      if (!mounted) return;
      setState(() {
        hasVideo = (w ?? 0) > 0;
        if (hasVideo) _keepSize();
        if (hasVideo) {
          _retries = 0;
          playError = null;
          if (_otherName) {
            // that name worked: use it from now on
            _otherName = false;
            app.setOpt('ua', app.opt('ua', 'tame') == 'vlc' ? 'tame' : 'vlc');
          }
        }
      });
    }));
    _subs.add(player.stream.completed.listen((done) {
      if (done) _scheduleReconnect(); // a live channel should never "finish": the stream dropped
    }));
    _applyPlayerProps();
    _subs.add(player.stream.error.listen(_onPlayError));
    if (old != null) {
      // let go of the picture first; throwing it away while it's still on the screen can close the app
      old.stop();
      Future.delayed(const Duration(milliseconds: 1500), old.dispose);
    }
  }

  bool _playerReady = false;
  Future<void> _picReady = Future.value();

  /// A channel that keeps stopping gets more loaded ahead, without anyone touching a setting.
  void _onStall() {
    final t = _tuneAt;
    if (!hasVideo || paused || DateTime.now().difference(t).inSeconds < 8) return;
    _stalls++;
    if (_stalls >= 2 && _bufLevel < 2) {
      _stalls = 0;
      _bufLevel++;
      _applyPlayerProps();
    }
  }

  // ---------------------------------------------------------------- lifecycle

  @override
  void initState() {
    super.initState();
    _startPlayer();
    stripes = AnimationController(vsync: this, duration: const Duration(seconds: 7))..repeat();
    _tick = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      final now = DateTime.now();
      if (now.isAfter(app.rangeEnd.subtract(const Duration(hours: 6)))) app.resetRange();
      if (!_past && cursor.isBefore(now)) cursor = now;
      final minT = floor30(now);
      if (!_past && win.isBefore(minT)) win = minT;
      setState(() {});
      _checkReminders();
    });
    _watchTimer = Timer.periodic(const Duration(seconds: 1), (_) => _watch());
    app.addListener(_onApp);
    WidgetsBinding.instance.addObserver(this);
    TvBridge.canListen().then((v) => _canListen = v);
    TvBridge.maker().then((v) => _maker = v);
    _didBefore = app.didBefore;
    TvBridge.lastCrash().then((v) => _crash = v);
    TvBridge.backOn().then((v) => _backOn = v);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onApp());
    Future.delayed(const Duration(seconds: 5), () => _checkUpdate(manual: false));
  }

  @override
  void dispose() {
    app.removeListener(_onApp);
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _subs) {
      s.cancel();
    }
    _tick?.cancel();
    _watchTimer?.cancel();
    _osdTimer?.cancel();
    _toastTimer?.cancel();
    _retryTimer?.cancel();
    _flipTimer?.cancel();
    _rightWait?.cancel();
    _savedTimer?.cancel();
    _remTimer?.cancel();
    _browseTimer?.cancel();
    _inputCtl.dispose();
    _inputFocus.dispose();
    stripes.dispose();
    _menuScroll.dispose();
    _manyScroll.dispose();
    _focus.dispose();
    player.dispose();
    super.dispose();
  }

  bool _hadFullGuide = false;
  String? _seenSort;

  /// Channel order changes the guide right away, and you stay on the same channel.
  void _resort() {
    final id = cur?.id;
    final i = allCats.indexWhere((c) => c.id == _catId);
    if (i < 0) return;
    list = app.listFor(allCats[i]);
    final at = list.indexWhere((c) => c.id == id);
    row = at < 0 ? 0 : at;
    top = row - 1;
    _fixTop();
  }

  void _onApp() {
    if (!mounted) return;
    if (app.fullGuideLoaded != _hadFullGuide) {
      _hadFullGuide = app.fullGuideLoaded;
      if (area == Area.input && _inputMode == 'search') {
        WidgetsBinding.instance.addPostFrameCallback((_) => _onInputChanged(_inputCtl.text));
      }
    }
    final sort = app.opt('sort', 'provider');
    if (_seenSort != null && _seenSort != sort) _resort();
    _seenSort = sort;
    if (!identical(app.channels, _seen)) {
      _seen = app.channels;
      if (app.channels.isEmpty) {
        list = [];
        playingId = null;
        _stopPlay();
      } else {
        // opens on the group you were in last time
        final g = allCats.indexWhere((c) => c.id == _savedCat);
        _setCategory(g < 0 ? 0 : g);
        if (list.isEmpty) _setCategory(0);
        if (area == Area.menu) {
          // the side panel was opened before the channels were in
          _homeCat = _catId;
          _homeRow = _homeTop = 0;
        }
        Channel? last;
        for (final c in app.channels) {
          if (c.id == app.lastChannelId) last = c;
        }
        last ??= app.channels.first;
        if (app.opt('start', 'last') == 'last') {
          final ch = last;
          _first = ch;
          if (introDone.value) {
            _tune(ch);
          } else {
            // wait until the intro has finished before the channel (and its sound) starts
            void go() {
              introDone.removeListener(go);
              if (mounted && playingId == null) _tune(ch);
            }
            introDone.addListener(go);
          }
        }
        final i = list.indexOf(last);
        if (i >= 0) {
          row = i;
          top = i - 2;
          _fixTop();
        }
      }
    }
    setState(() {});
  }

  void _onPlayError(String e) {
    if (playingId == null || !mounted || (_flipTimer?.isActive ?? false)) return;
    if (!_triedAlt) {
      _triedAlt = true;
      _open(alt: true);
      return;
    }
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (!mounted || playingId == null || paused || (_flipTimer?.isActive ?? false)) return;
    if (_retries >= 5) {
      // last resort: play it the other way (not straight through the box's video chip)
      if (!_compat) {
        _retries = 0;
        _triedAlt = false;
        _startPlayer(compat: true);
        _open();
        return;
      }
      setState(() => playError = 'This channel isn\'t playing right now');
      return;
    }
    _retries++;
    setState(() => playError = 'Reconnecting… ($_retries of 5)');
    _retryTimer?.cancel();
    _retryTimer = Timer(Duration(seconds: 2 * _retries), () {
      if (!mounted || playingId == null) return;
      if (_retries < 2) return _open();
      _otherName = _retries.isEven;
      _applyPlayerProps().then((_) {
        if (mounted && playingId != null) _open();
      });
    });
  }

  /// Sends the playback settings to the video engine (mpv).
  Future<void> _applyPlayerProps() async {
    final pl = player.platform;
    if (pl == null) return;
    final d = pl as dynamic;
    // starts small so channels open fast; grows by itself if this channel keeps stopping
    final ahead = const ['30', '60', '120'][_bufLevel];
    final props = <String, String>{
      'cache': 'yes',
      'demuxer-lavf-probesize': '200000', // smaller probe = picture starts sooner
      'demuxer-lavf-analyzeduration': '0.4',
      'cache-pause-initial': 'no',
      'cache-pause-wait': const ['1', '3', '5'][_bufLevel],
      'demuxer-max-bytes': '${(32 << _bufLevel) * 1024 * 1024}',
      'cache-secs': ahead,
      'demuxer-readahead-secs': ahead,
      'network-timeout': '20',
      'deinterlace': 'auto', // only when a channel needs it
      'alang': app.opt('alang', 'eng,en'),
      'slang': app.opt('alang', 'eng,en'),
      'sid': app.opt('subs', 'no') == 'auto' ? 'auto' : 'no',
      // some providers only let in names they know: after two failed tries it goes by the other name
      'user-agent': (app.opt('ua', 'tame') == 'vlc') != _otherName ? 'VLC/3.0.20 LibVLC/3.0.20' : 'TamePlayer/0.1',
    };
    for (final e in props.entries) {
      try {
        await d.setProperty(e.key, e.value);
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------- helpers

  List<ChannelGroup> get allCats => [
        const ChannelGroup('__all', 'All Channels'),
        const ChannelGroup('__fav', 'Favorites'),
        const ChannelGroup('__recent', 'Recently watched'),
        ...app.visibleCats,
      ];

  bool get _isFull =>
      area == Area.full ||
      area == Area.side ||
      ((area == Area.settings || area == Area.input) && _panelFrom == Area.full) ||
      (area == Area.dialog && _dlgFrom == Area.full);

  Channel? get cur => (row >= 0 && row < list.length) ? list[row] : null;
  Channel? get playing => playingId == null ? null : app.byId[playingId];

  String fmt(DateTime t) {
    final m = t.minute.toString().padLeft(2, '0');
    if (app.use24) return '${t.hour.toString().padLeft(2, '0')}:$m';
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
  }

  String dur(Duration d) {
    final m = d.inMinutes, h = m ~/ 60;
    return h > 0 ? '${h}h ${m % 60}m' : '${m}m';
  }

  /// "9:30 – 10:00 AM": AM/PM is written once when both times share it.
  String fmtRange(DateTime a, DateTime b) {
    final s = fmt(a), e = fmt(b);
    final same = !app.use24 && (a.hour < 12) == (b.hour < 12);
    return '${same ? s.substring(0, s.length - 3) : s} – $e';
  }

  int minsLeft(Program p, DateTime now) {
    final s = p.end.difference(now).inSeconds;
    return s <= 0 ? 0 : (s / 60).ceil();
  }

  /// "26m left", "3h 59m left"
  String leftText(Program p, DateTime now) => '${dur(Duration(minutes: minsLeft(p, now)))} left';

  double progress(Program p, DateTime now) {
    final total = p.end.difference(p.start).inSeconds;
    if (total <= 0 || !p.isLiveAt(now)) return 0;
    return now.difference(p.start).inSeconds / total;
  }

  void _fixTop() {
    if (row < top) top = row;
    if (row >= top + rows) top = row - rows + 1;
    final maxTop = list.length - rows;
    top = clampI(top, 0, maxTop < 0 ? 0 : maxTop);
  }

  void _setCategory(int i) {
    final cats = allCats;
    catIdx = clampI(i, 0, cats.length - 1);
    _catId = cats[catIdx].id;
    list = app.listFor(cats[catIdx]);
    // every group opens at its first channel, like a regular TV guide
    row = 0;
    top = 0;
    _past = false;
    cursor = DateTime.now();
    win = floor30(cursor);
  }

  /// The app opens on this group next time.
  String get _savedCat => app.opt('lastcat_${app.acc?.key}', '__all');
  void _keepCat() => app.setOpt('lastcat_${app.acc?.key}', _catId);

  void _toNow() {
    _past = false;
    cursor = DateTime.now();
    win = floor30(cursor);
  }

  /// Earlier shows only make sense on channels with catch-up: landing on any other channel goes back to now.
  void _leavePastIfNoCatchup() {
    if (_past && !(cur?.catchup ?? false)) _toNow();
  }

  void _ensureVis() {
    final minT = floor30(DateTime.now());
    final we = win.add(Duration(minutes: winMin));
    if (!cursor.isBefore(we.subtract(const Duration(minutes: 30)))) {
      win = floor30(cursor).subtract(const Duration(minutes: 30));
    }
    if (cursor.isBefore(win)) win = floor30(cursor);
    if (!_past && win.isBefore(minT)) win = minT;
    final first = floor30(app.rangeStart);
    if (win.isBefore(first)) win = first;
  }

  void _toast(String m) {
    if (area == Area.full && RegExp(r'^(▶|●)').hasMatch(m)) return; // the info bar already says it
    setState(() => toast = m);
    _toastTimer?.cancel();
    _toastTimer = Timer(Duration(milliseconds: m.length > 30 ? 3600 : 2400), () {
      if (mounted) setState(() => toast = null);
    });
  }

  // ---------------------------------------------------------------- playback

  DateTime _tuneAt = DateTime(2000);
  Timer? _tuneCardTimer;

  Timer? _flipTimer;
  int? _flipFrom;
  DateTime? _flipLast;

  /// Up and Down in full screen: the name shows at once, but only the channel you land on is loaded.
  /// Starting every channel you pass on the way was too much for the box.
  void _flip(Channel ch) {
    if (!(_flipTimer?.isActive ?? false)) _flipFrom = playingId;
    _flipTimer?.cancel();
    _retryTimer?.cancel();
    setState(() {
      playingId = ch.id;
      playError = null;
      paused = false;
    });
    // when you keep going one by one, wait until you've really stopped
    final quick = DateTime.now().difference(_tuneAt).inMilliseconds < 2000 || (_flipLast != null && DateTime.now().difference(_flipLast!).inMilliseconds < 1200);
    _flipLast = DateTime.now();
    _flipTimer = Timer(Duration(milliseconds: quick ? 650 : 300), () {
      if (!mounted) return;
      final from = _flipFrom;
      _flipFrom = null;
      if (from == ch.id) {
        setState(() {}); // back where you started: it never stopped
        return;
      }
      playingId = from;
      _tune(ch);
      if (area == Area.full) _showOsd();
    });
  }

  void _endFlip() {
    if (!(_flipTimer?.isActive ?? false)) return;
    _flipTimer!.cancel();
    playingId = _flipFrom;
    _flipFrom = null;
  }

  /// One channel at a time: a new one waits until the one before it has finished opening or closing.
  String? _want;
  bool _opening = false;
  int _stuck = 0;
  /// The next start gets the picture ready at this size.
  void _keepSize() => Future.delayed(const Duration(seconds: 3), () {
        final s = '${player.state.width}x${player.state.height}';
        if (mounted && (player.state.height ?? 0) > 0 && app.opt('vsize', '') != s) app.setOpt('vsize', s);
      });

  Future<void> _load(String url) async {
    _want = url;
    if (_opening) return;
    _opening = true;
    while (_want != null && mounted) {
      final u = _want!;
      _want = null;
      try {
        await _picReady;
        await player.open(Media(u)).timeout(const Duration(seconds: 6));
      } on TimeoutException {
        // the video engine got stuck: leave it behind and carry on with a new one
        if (!mounted) break;
        debugPrint('tame: started a new player (live)');
        _startPlayer(compat: _compat);
        _want ??= playingId == null ? null : u;
        if (++_stuck > 3) break;
        continue;
      } catch (_) {}
      _stuck = 0;
    }
    _opening = false;
  }

  // a picture that stands still while it should be playing gets a fresh start
  Duration _sawAt = Duration.zero;
  int _still = 0;
  Channel? _first; // the channel to start with; tried again if something got in the way
  void _watch() {
    final f = _first;
    if (f != null && playingId == null && introDone.value && !_away && area != Area.input) _tune(f);
    if (playingId == null || paused || _away || buffering || !hasVideo || playError != null || _opening || (_flipTimer?.isActive ?? false)) {
      _still = 0;
      return;
    }
    final p = player.state.position;
    _still = p == _sawAt ? _still + 1 : 0;
    _sawAt = p;
    if (_still == 4) _open();
    if (_still >= 9) {
      _still = 0;
      _startPlayer(compat: _compat);
      _open();
    }
  }

  void _stopPlay() {
    _want = null;
    player.stop();
  }

  void _tune(Channel ch) {
    _first = null;
    _endFlip();
    if (app.isLocked(ch) && !_unlocked) {
      _askPin(() => _tune(ch));
      return;
    }
    _retries = 0;
    _retryTimer?.cancel();
    if (playingId != ch.id) {
      // every channel starts out the fast way
      _stalls = 0;
      if (_otherName) {
        _otherName = false;
        _applyPlayerProps();
      }
      if (_compat) {
        _bufLevel = 0;
        _startPlayer();
      } else if (_bufLevel > 0) {
        _bufLevel = 0;
        _applyPlayerProps();
      }
    }
    if (playingId != null && playingId != ch.id) _prevId = playingId;
    setState(() {
      playingId = ch.id;
      playError = null;
      hasVideo = false;
      buffering = true;
      paused = false;
      _triedAlt = false;
    });
    app.setLast(ch.id);
    if (list.any((c) => c.id == ch.id)) {
      _playingFrom();
    } else {
      _playCat = ch.catId;
    }
    app.did('Watching live TV');
    // the big "Tuning in" card only shows if the picture takes longer than a moment
    _tuneAt = DateTime.now();
    _tuneCardTimer?.cancel();
    _tuneCardTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) setState(() {});
    });
    _open();
  }

  void _open({bool alt = false}) {
    final ch = playing;
    final c = app.client;
    if (ch == null || c == null) return;
    final fmt = app.opt('fmt', 'auto');
    // the chosen format goes first; if it won't play, the other one gets a try
    final ext = (fmt == 'hls') != alt ? 'm3u8' : 'ts';
    _load(c.liveUrl(ch.id, ext: ext));
  }

  void _togglePause() {
    if (playingId == null) return;
    player.playOrPause();
    setState(() => paused = !paused);
    if (area == Area.full) _showOsd();
  }

  /// The channel you watched before this one, also after closing the app.
  Channel? get _prevCh {
    for (final id in [if (_prevId != null) _prevId!, ...app.recent]) {
      final c = app.byId[id];
      if (c != null && id != playingId && !app.hiddenCh.contains(id)) return c;
    }
    return null;
  }

  /// [keep]: Back from full screen returns to this same spot in the guide.
  void _goFull({bool keep = false}) {
    if (playingId == null) return;
    _spot = keep ? (_catId, row, top, playingId!) : null;
    setState(() {
      area = Area.full;
      toast = null;
    });
    _showOsd();
  }

  void _exitFull() {
    setState(() {
      area = Area.guide;
      osd = false;
      final sp = _spot;
      _spot = null;
      if (sp != null && sp.$1 == _catId && sp.$4 == playingId && sp.$2 < list.length) {
        row = sp.$2;
        top = sp.$3;
        _toNow();
        return;
      }
      final i = list.indexWhere((c) => c.id == playingId);
      if (i >= 0) {
        row = i;
        _past = false;
        cursor = DateTime.now();
        win = floor30(cursor);
        _fixTop();
      }
    });
  }

  void _showOsd() {
    setState(() => osd = true);
    _osdTimer?.cancel();
    _osdTimer = Timer(const Duration(seconds: 5), () {
      if (mounted && !paused) setState(() => osd = false);
    });
  }

  void _toggleFav(Channel? ch) {
    if (ch == null) return;
    final adding = !app.favs.contains(ch.id);
    app.toggleFav(ch.id);
    _toast(adding ? '♥ Added to Favorites' : '♡ Removed from Favorites');
    if (allCats[catIdx].id == '__fav') {
      final id = cur?.id;
      list = app.listFor(allCats[catIdx]);
      row = clampI(list.indexWhere((c) => c.id == id), 0, list.isEmpty ? 0 : list.length - 1);
      _fixTop();
    }
  }

  void _quit() {
    _stopPlay();
    if (Platform.isAndroid || Platform.isIOS) {
      SystemNavigator.pop();
    } else {
      exit(0);
    }
  }

  Future<void> _checkUpdate({required bool manual}) async {
    final u = await checkForUpdate();
    if (!mounted) return;
    setState(() {
      _upd = u;
      _checked = manual || _checked;
    });
    if (u != null) {
      _toast(area == Area.settings ? '★ A new version is ready. Press OK to update' : '★ A new version of Tamé is ready. Open Settings, then About');
    } else if (manual) {
      _toast(kBuild == 0 ? 'This copy can\'t check for updates' : '★ You\'re up to date');
    }
  }

  // one button: checks first; once an update is found, the same button installs it
  Future<void> _updateButton() async {
    if (_updProg != null) return;
    if (_upd == null || !canInstallUpdates) return _checkUpdate(manual: true);
    final fresh = await checkForUpdate(); // always install the newest build
    if (!mounted) return;
    if (fresh != null) setState(() => _upd = fresh);
    _startUpdate();
  }

  void _startUpdate() {
    final u = _upd;
    if (u == null || _updProg != null) return;
    setState(() => _updProg = 0);
    installUpdate(u, (p) {
      if (!mounted) return;
      setState(() => _updProg = p);
      if (p >= 1) _toast(Platform.isAndroid ? 'Say yes on the next screen to finish' : 'Installing. Tamé opens again in a few seconds');
    }).then((r) {
      if (!mounted || !Platform.isAndroid) return;
      setState(() => _updProg = null);
      if (r == 'permission') _toast('Turn on Tamé Player on this screen, come back, and press OK again');
    }).catchError((Object e) {
      if (!mounted) return;
      setState(() => _updProg = null);
      _toast('The update didn\'t finish. Try again later.');
    });
  }

  bool _away = false; // Movies, TV Shows or Apps is on top

  /// Up to four channels at once, starting with this one. Leaving puts the one you're on in full screen.
  void _openMulti(Channel ch) {
    if (app.isLocked(ch) && !_unlocked) return _askPin(() => _openMulti(ch));
    _endFlip();
    _retryTimer?.cancel();
    _stopPlay();
    final back = playing;
    final first = [ch, if (back != null && back.id != ch.id) back];
    _away = true;
    Navigator.of(context).push<Channel>(MaterialPageRoute(builder: (_) => MultiScreen(app: app, first: first, maxed: _unlocked))).then((c) async {
      await MultiScreen.letGo;
      _away = false;
      if (!mounted) return;
      _focus.requestFocus();
      final to = c ?? back;
      if (to == null) return;
      _tune(to);
      _guideTo(to);
      _goFull();
    });
  }

  void _openApps() {
    final wasPlaying = playingId != null && !paused;
    if (wasPlaying) _stopPlay();
    _away = true;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => AppsScreen(look: _guideLook))).then((_) {
      _away = false;
      if (!mounted) return;
      if (wasPlaying) _open();
      _focus.requestFocus();
    });
  }

  /// Another app came to the front: let go of the channel, or it would keep playing behind it and use
  /// one of your screens. It starts again when you're back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      TvBridge.backOn().then((v) {
        if (mounted) setState(() => _backOn = v);
      });
    }
    if (!Platform.isAndroid || _away || playingId == null || paused) return;
    if (s == AppLifecycleState.paused) {
      _retryTimer?.cancel();
      _stopPlay();
    } else if (s == AppLifecycleState.resumed) {
      _open();
    }
  }

  void _openVod(bool series) {
    app.did(series ? 'TV Shows' : 'Movies');
    _away = true;
    final wasPlaying = playingId != null && !paused;
    // stop (not just pause) so the movie gets the TV box's video decoder
    if (wasPlaying) _stopPlay();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => VodScreen(app: app, series: series, look: _guideLook))).then((_) {
      _away = false;
      if (!mounted) return;
      if (wasPlaying) _open();
      _focus.requestFocus();
    });
  }

  void _addAccount({String from = ''}) {
    final had = app.accounts.length;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => LoginScreen(app: app, addMode: true))).then((_) {
      if (!mounted) return;
      _focus.requestFocus();
      if (app.accounts.length == had) _backTo(from); // changed your mind: back to the menu you came from
    });
  }

  void _backTo(String from) {
    if (from == 'quick') {
      _openQuick();
    } else if (from == 'menu') {
      setState(() => area = Area.menu);
    }
  }

  // ---------------------------------------------------------------- menus

  static final bool _hasApps = Platform.isAndroid || const bool.fromEnvironment('APPS');

  List<_MenuItem> get _menuItems {
    final cats = allCats;
    return [
      _MenuItem('movies', 'Movies', icon: Icons.movie_outlined),
      _MenuItem('series', 'TV Shows', icon: Icons.live_tv_outlined),
      if (_hasApps) _MenuItem('apps', 'Apps', icon: Icons.apps_rounded),
      for (var i = 0; i < cats.length; i++) _MenuItem('cat', tidyGroup(cats[i].name), cat: i, count: app.countFor(cats[i])),
      _MenuItem('search', 'Search', icon: Icons.search_rounded),
      _MenuItem('settings', 'Settings', icon: Icons.settings_outlined),
      _MenuItem('add', 'Add a subscription', icon: Icons.add_circle_outline_rounded),
      _MenuItem('exit', 'Exit Tamé Player', icon: Icons.power_settings_new_rounded),
    ];
  }

  void _cycle(String key, String def, List<String> opts, int d) {
    final i = opts.indexOf(app.opt(key, def));
    final n = opts[((i < 0 ? 0 : i) + (d < 0 ? opts.length - 1 : 1)) % opts.length];
    app.setOpt(key, n);
  }

  _SetItem _choice(String label, String key, String def, Map<String, String> opts, {String help = '', bool engine = false, bool reopen = false}) {
    void apply() {
      if (engine) _applyPlayerProps();
      if (reopen && playingId != null) {
        // the channel starts again so the change works right away
        _retries = 0;
        _triedAlt = false;
        _applyPlayerProps().then((_) {
          if (mounted && playingId != null) _open();
        });
      }
    }

    final v = opts[app.opt(key, def)] ?? opts.values.first;
    return _SetItem(label, v, (d) {
      _cycle(key, def, opts.keys.toList(), d);
      apply();
    },
        help: help,
        ok: 'Change',
        // two choices just switch; more than two open a list
        open: opts.length < 3
            ? null
            : () => _openPick(label, opts, () => app.opt(key, def), (k) {
                  app.setOpt(key, k);
                  apply();
                }));
  }

  final List<(String, int)> _pages = []; // the pages behind this one, and the row you were on
  void _openPage(String page, {int idx = 1}) {
    setState(() {
      _pages.add((setPage, setIdx));
      setPage = page;
      setIdx = idx;
    });
    _scrollSettings();
  }

  // ---- many channels at once: pick a group, then check channels one by one or all together
  bool _manyHide = false; // false = favorites
  String _manyGroup = '';

  void _openMany(bool hide, {String? group}) {
    _manyHide = hide;
    if (group != null) _manyGroup = group;
    _openPage(group == null ? 'mgroups' : 'mch', idx: 0);
  }

  String get _manyTitle {
    if (setPage == 'mgroups') return _manyHide ? 'Hide channels' : 'Choose favorites';
    for (final c in app.cats) {
      if (c.id == _manyGroup) return tidyGroup(c.name);
    }
    return '';
  }

  // ---- your own order: OK gives a channel the next number, OK again takes it away
  List<Channel> _orderList = const [];

  void _openOrder() {
    _orderList = app.listFor(const ChannelGroup('__fav', 'Favorites'));
    _openPage('favorder', idx: 0);
  }

  List<_SetItem> _orderItems() => [
        _SetItem('Start over', app.favOrder.isEmpty ? '' : '${app.favOrder.length} numbered', (d) {
          if (app.favOrder.isEmpty) return;
          _showDialog('Start your order over?', 'Your favorites stay. Only the numbers are taken off.', 'Keep it', 'Start over', () {
            _setFavOrder([]);
          }, stay: true);
        }, button: true, ok: 'Start over', help: 'Press OK on your favorites in the order you want them: 1, 2, 3. The rest follow after.'),
        for (final c in _orderList)
          if (app.favs.contains(c.id))
            _SetItem(app.nameOf(c), '', (d) {
              final l = [...app.favOrder];
              l.remove(c.id) ? null : l.add(c.id);
              _setFavOrder(l);
            },
                button: true,
                ch: c,
                number: app.favOrder.indexOf(c.id) + 1,
                ok: app.favOrder.contains(c.id) ? 'Take its number off' : 'Make it number ${app.favOrder.length + 1}',
                help: 'Press OK on your favorites in the order you want them: 1, 2, 3. The rest follow after.'),
      ];

  _SetItem _clearFavsItem() => _SetItem('Clear favorites', '${app.favs.length} saved', (d) {
        final n = app.favs.length;
        if (n == 0) return _toast('No favorites to clear');
        _showDialog('Clear all your favorites?', n == 1 ? '1 channel comes out of Favorites.' : 'All $n channels come out of Favorites.', 'Keep them', 'Clear', () {
          app.clearFavs();
          _toast('Favorites cleared');
        }, stay: true);
      }, button: true, ok: 'Clear', help: 'Takes every channel out of Favorites. It asks first.');

  /// "(Xmas) Christmas Songs" → "Christmas Songs" when the whole group starts the same way.
  String _groupTag(List<Channel> chs) {
    final m = <String, int>{};
    for (final c in chs) {
      final t = RegExp(r'^\([^)]{1,16}\)\s*').stringMatch(app.nameOf(c));
      if (t != null) m[t] = (m[t] ?? 0) + 1;
    }
    for (final e in m.entries) {
      if (e.value > 1 && e.value >= chs.length * .6) return e.key;
    }
    return '';
  }

  List<_SetItem> _manyItems() {
    final on = _manyHide ? app.hiddenCh : app.favs;
    if (setPage == 'mgroups') {
      final total = <String, int>{}, picked = <String, int>{};
      for (final c in app.channels) {
        total[c.catId] = (total[c.catId] ?? 0) + 1;
        if (on.contains(c.id)) picked[c.catId] = (picked[c.catId] ?? 0) + 1;
      }
      return [
        if (_manyHide) _SetItem('Show hidden channels again', '${on.length}  ›', (d) => _openPage('hiddench'), button: true),
        for (final c in app.visibleCats)
          _SetItem(tidyGroup(c.name), '${picked[c.id] ?? 0} of ${total[c.id] ?? 0}  ›', (d) => _openMany(_manyHide, group: c.id), button: true),
        if (!_manyHide && app.favs.isNotEmpty) _clearFavsItem(),
      ];
    }
    final chs = [for (final c in app.channels) if (c.catId == _manyGroup) c];
    final tag = _groupTag(chs);
    String short(Channel c) {
      final n = app.nameOf(c);
      return tag.isNotEmpty && n.length > tag.length && n.startsWith(tag) ? n.substring(tag.length) : n;
    }

    return [
      _SetItem(_manyHide ? 'Hide all' : 'Select all', '${chs.length} channels', (d) => app.setMany(chs, true, hide: _manyHide), button: true, ok: _manyHide ? 'Hide' : 'Add'),
      _SetItem(_manyHide ? 'Show all' : 'Clear all', '', (d) {
        final n = chs.where((c) => on.contains(c.id)).length;
        if (n == 0) return;
        if (_manyHide) return app.setMany(chs, false, hide: true);
        _showDialog('Clear these favorites?', n == 1 ? '1 channel in this group comes out of Favorites.' : '$n channels in this group come out of Favorites.',
            'Keep them', 'Clear', () => app.setMany(chs, false, hide: false), stay: true);
      }, button: true, ok: _manyHide ? 'Show' : 'Clear'),
      for (final c in chs)
        _SetItem('${c.num}  ${short(c)}', _manyHide ? (on.contains(c.id) ? 'Hidden' : 'Shown') : '',
            (d) => _manyHide ? app.toggleHiddenCh(c.id) : app.toggleFav(c.id),
            button: true, fav: _manyHide ? null : on.contains(c.id), ok: _manyHide ? (on.contains(c.id) ? 'Show' : 'Hide') : (on.contains(c.id) ? 'Remove' : 'Add')),
    ];
  }

  // a list of choices for one setting: OK picks the one you're on and stays here; BACK returns to the settings
  String _pickTitle = '', _pickFrom = 'main';
  int _pickBackIdx = 1;
  Map<String, String> _pickOpts = const {};
  String Function() _pickCur = () => '';
  void Function(String) _pickSet = (_) {};

  /// While you pick a picture shape, the preview slides out from under the settings so you can see it change.
  bool get _picking => area == Area.settings && setPage == 'pick' && _pickTitle.endsWith(' picture') && !_isFull;
  bool get _pickingFull => _picking && _pickTitle.startsWith('Full');
  double get _pvShift => _picking ? _setPanelW * _panelK + 24 - _previewRight : 0;

  void _openPick(String title, Map<String, String> opts, String Function() cur, void Function(String) set) {
    setState(() {
      _pickTitle = title;
      _pickOpts = opts;
      _pickCur = cur;
      _pickSet = set;
      _pickFrom = setPage;
      _pickBackIdx = setIdx;
      setPage = 'pick';
      final i = opts.keys.toList().indexOf(cur());
      setIdx = i < 0 ? 0 : i;
    });
    _scrollSettings();
  }

  String _trackName(dynamic t, int n) {
    final title = (t.title as String?)?.trim();
    final lang = (t.language as String?)?.trim();
    if (title != null && title.isNotEmpty) return lang != null && lang.isNotEmpty ? '$title ($lang)' : title;
    const words = {'en': 'English', 'eng': 'English', 'es': 'Spanish', 'spa': 'Spanish', 'fr': 'French', 'fre': 'French', 'fra': 'French', 'pt': 'Portuguese', 'por': 'Portuguese', 'ko': 'Korean', 'kor': 'Korean'};
    if (lang != null && lang.isNotEmpty) return words[lang.toLowerCase()] ?? lang.toUpperCase();
    return 'Track $n';
  }

  List<_SetItem> _pageItems() {
    final ch = _optCh;
    switch (setPage) {
      case 'quick':
        return [
          _SetItem('Settings', '›', (d) => _openPage('main'), button: true),
          _SetItem('Search', '›', (d) {
            _closeSettings();
            _openInput('search', from: 'quick');
          }, button: true),
          _SetItem('Remote guide', '›', (d) => _openPage('remote', idx: 0), button: true),
          _SetItem('Add a subscription', '›', (d) {
            _closeSettings();
            _addAccount(from: 'quick');
          }, button: true),
        ];
      case 'crash':
      case 'remote':
        return [_SetItem('Close', '', null, button: true)];
      case 'mgroups':
      case 'mch':
        return _manyItems();
      case 'favorder':
        return _orderItems();
      case 'pick':
        return [
          for (final e in _pickOpts.entries)
            _SetItem(e.value, e.key == _pickCur() ? '✓' : '', (d) => _pickSet(e.key), button: true),
          if (_picking) _SetItem.note('Watch the preview change as you pick. If the channel already fills the box, some of these look the same.'),
        ];
      case 'show':
        {
          final p = _optProg;
          if (ch == null || p == null) return [_SetItem.header('Show')];
          final now = DateTime.now();
          final live = app.progAt(ch, now);
          final has = app.hasReminder(ch, p);
          return [
            _SetItem.header(p.start.isAfter(now) ? 'Coming up' : 'On now'),
            _SetItem.note('${p.title}\n${_dayName(p.start)} ${fmt(p.start)} – ${fmt(p.end)}  ·  ${ch.num} ${app.nameOf(ch)}'),
            if (p.desc.isNotEmpty) _SetItem.note(p.desc),
            _SetItem(has ? 'Cancel the reminder' : 'Remind me', has ? 'Set' : 'Starts in ${dur(p.start.difference(now))}',
                (d) {
              app.toggleReminder(ch, p);
              _closeSettings();
              _toast(has ? 'Reminder cancelled' : '★ I\'ll remind you at ${fmt(p.start)}');
            }, button: true),
            _SetItem('Watch now', live.placeholder ? '' : 'On now: ${live.title}', (d) {
              _closeSettings();
              _tune(ch);
            }, button: true),
            _SetItem('Channel options', '›', (d) => setState(() {
                  setPage = 'channel';
                  setIdx = 1;
                }), button: true),
          ];
        }
      case 'channel':
        if (ch == null) return [_SetItem.header('Channel')];
        final fav = app.favs.contains(ch.id);
        final pin = app.opt('pin', '').isNotEmpty;
        final locked = app.lockedGroups.contains(ch.catId);
        return [
          _SetItem.header('${ch.num} · ${app.nameOf(ch)}'),
          _SetItem('Watch now', '', (d) {
            _closeSettings();
            _tune(ch);
          }, button: true),
          ...() {
            final now = DateTime.now();
            final base = _optProg ?? app.progAt(ch, now);
            // a show that's already on → offer the next one
            var target = base.start.isAfter(now) ? base : app.progAt(ch, base.end);
            if (target.placeholder || !target.start.isAfter(now)) return <_SetItem>[];
            final has = app.hasReminder(ch, target);
            final t = target;
            return [
              _SetItem(has ? 'Cancel reminder' : 'Remind me', '${t.title} · ${_dayName(t.start)} ${fmt(t.start)}', (d) {
                app.toggleReminder(ch, t);
                _closeSettings();
                _toast(has ? 'Reminder cancelled' : '★ I\'ll remind you about ${t.title}');
              }, button: true),
            ];
          }(),
          if (_optProg != null && !_optProg!.placeholder) ...[
            _SetItem('Show details', '', (d) => _openShow(ch, _optProg!), button: true),
            _SetItem('Find other airings', 'more times & channels', (d) {
              final title = splitTag(_optProg!.title).$1;
              _closeSettings();
              _openInput('search', initial: title, resultsOnly: true);
              _onInputChanged(title);
            }, button: true),
          ],
          _SetItem(fav ? 'Remove from Favorites' : 'Add to Favorites', '', (d) => _toggleFav(ch), button: true),
          _SetItem('Favorite several channels', '›', (d) => _openMany(false, group: ch.catId), button: true),
          _SetItem('Hide several channels', '›', (d) => _openMany(true, group: ch.catId), button: true),
          _SetItem('Rename this channel', app.renames.containsKey(ch.id) ? 'renamed' : '', (d) {
            setState(() => area = Area.guide);
            _openInput('rename', initial: app.nameOf(ch));
          }, button: true),
          _SetItem('Hide this channel', 'undo in Settings', (d) {
            app.toggleHiddenCh(ch.id);
            _closeSettings();
            _toast('Channel hidden');
          }, button: true),
          _SetItem(locked ? 'Unlock this channel\'s group' : 'Lock this channel\'s group', pin ? '' : 'set a PIN first', (d) {
            if (!pin) {
              _closeSettings();
              _openInput('setpin');
              return;
            }
            void doIt() => app.toggleLock(ch.catId);
            if (_unlocked) {
              doIt();
            } else {
              _askPin(doIt);
            }
          }, button: true),
        ];
      case 'player':
        {
          final tracks = player.state.tracks;
          final audio = tracks.audio.where((t) => t.id != 'auto' && t.id != 'no').toList();
          final subs = tracks.subtitle.where((t) => t.id != 'auto' && t.id != 'no').toList();
          final curA = player.state.track.audio;
          final curS = player.state.track.subtitle;
          final ai = audio.indexWhere((t) => t.id == curA.id);
          final si = subs.indexWhere((t) => t.id == curS.id);
          return [
            _SetItem.header(ch == null ? 'Player' : 'Now playing · ${app.nameOf(ch)}'),
            _SetItem('Sound', audio.isEmpty ? 'Default' : (ai < 0 ? 'Automatic' : _trackName(audio[ai], ai + 1)), (d) {
              if (audio.isEmpty) return;
              final n = ((ai < 0 ? 0 : ai) + (d < 0 ? audio.length - 1 : 1)) % audio.length;
              player.setAudioTrack(audio[n]);
              setState(() {});
            }),
            _SetItem('Captions', si < 0 ? 'Off' : _trackName(subs[si], si + 1), (d) {
              if (subs.isEmpty) return _toast('No captions on this channel');
              final n = si + (d < 0 ? -1 : 1); // -1 = off
              if (n < 0 || n >= subs.length) {
                player.setSubtitleTrack(SubtitleTrack.no());
              } else {
                player.setSubtitleTrack(subs[n]);
              }
              setState(() {});
            }),
            _choice('Picture', 'fsfit', 'fit', const {'fit': 'Fit', 'fill': 'Fill', 'movie': 'Zoom', 'stretch': 'Stretch'}),
            if (ch != null)
              _SetItem('Multiview', '›', (d) {
                _closeSettings();
                _openMulti(ch);
              }, button: true, ok: 'Open', help: 'Watch up to four channels at the same time.'),
            if (ch != null)
              _SetItem(app.favs.contains(ch.id) ? 'Remove from Favorites' : 'Add to Favorites', '', (d) => _toggleFav(ch), button: true),
            if (ch != null)
              _SetItem('Channel options', '›', (d) => setState(() {
                    setPage = 'channel';
                    setIdx = 1;
                  }), button: true),
            _SetItem('Reconnect this channel', '', (d) {
              _closeSettings();
              _retries = 0;
              _open();
            }, button: true),
          ];
        }
      case 'reminders':
        return [
          _SetItem.header(app.reminders.isEmpty ? 'No reminders set' : 'OK to cancel a reminder'),
          for (var i = 0; i < app.reminders.length; i++)
            _SetItem(
              '${app.reminders[i]['title']}',
              () {
                final t = DateTime.fromMillisecondsSinceEpoch(app.reminders[i]['start'] as int);
                final c = app.byId[app.reminders[i]['ch']];
                return '${_dayName(t)} ${fmt(t)}${c == null ? '' : ' · ${app.nameOf(c)}'}';
              }(),
              (d) {
                app.removeReminderAt(i);
                _toast('Reminder cancelled');
              },
              button: true,
            ),
        ];
      case 'hiddench':
        {
          final hidden = [for (final id in app.hiddenCh) if (app.byId[id] != null) app.byId[id]!];
          return [
            _SetItem.header(hidden.isEmpty ? 'No hidden channels' : 'OK to show a channel again'),
            for (final c in hidden) _SetItem('${c.num} · ${app.nameOf(c)}', 'Hidden', (d) => app.toggleHiddenCh(c.id), button: true),
          ];
        }
      case 'locks':
        return [
          _SetItem.header('Locked groups need the PIN to watch'),
          for (final c in app.cats)
            _SetItem(tidyGroup(c.name), app.lockedGroups.contains(c.id) ? 'Locked' : 'Open', (d) => app.toggleLock(c.id), button: true),
        ];
    }
    return [];
  }

  List<_SetItem> get _settings {
    if (setPage != 'main' && setPage != 'groups' && setPage != 'advanced') return _pageItems();
    if (setPage == 'groups') {
      const h = 'Hidden groups leave the side panel and All Channels. Your favorites always stay.';
      return [
        _SetItem('Show all', '', (d) => app.setAllGroups(true), button: true, ok: 'Show', help: h),
        _SetItem('Hide all', '', (d) => app.setAllGroups(false), button: true, ok: 'Hide', help: h),
        for (final c in app.cats)
          _SetItem(tidyGroup(c.name), app.hiddenGroups.contains(c.id) ? 'Hidden' : 'Shown', (d) => app.toggleHidden(c.id),
              ok: app.hiddenGroups.contains(c.id) ? 'Show' : 'Hide', help: h),
      ];
    }
    if (setPage == 'advanced') {
      const fxs = ['subtle', 'full', 'off'];
      const fxNames = {'subtle': 'A little', 'full': 'A lot', 'off': 'No'};
      final sh = app.shiftHours;
      return [
        _SetItem.header('Picture'),
        _choice('Small picture', 'pvfit', 'fill', const {'fill': 'Fill', 'zoom': 'Zoom', 'fit': 'Fit'},
            help: 'How the small picture on the guide fills its box.'),
        _choice('Full-screen picture', 'fsfit', 'fit', const {'fit': 'Fit', 'fill': 'Fill', 'movie': 'Zoom', 'stretch': 'Stretch'},
            help: 'Fit shows everything. Fill and Zoom take away black bars. Stretch pulls the picture to the edges.'),
        _choice('Darker, richer colors', 'tvcolor', _tvColorDef, const {'on': 'On', 'off': 'Off'},
            help: 'Makes Tamé\'s colors look right on a TV. Leave it on unless they look too dark. It doesn\'t change your shows.'),
        _SetItem.header('Sound and captions'),
        _choice('Sound language', 'alang', 'eng,en',
            const {'eng,en': 'English', 'spa,es': 'Spanish', 'fre,fra,fr': 'French', 'por,pt': 'Portuguese', 'kor,ko': 'Korean', 'chi,zho,zh': 'Chinese', '': 'Any'},
            engine: true, help: 'The language you hear when a channel or movie has more than one.'),
        _choice('Captions', 'subs', 'no', const {'no': 'Off', 'auto': 'On'},
            engine: true, help: 'Shows the words on the screen when a channel or movie has them.'),
        _choice('Caption size', 'capsize', 'l', const {'m': 'Medium', 'l': 'Large', 'xl': 'Extra large'},
            engine: true, help: 'How big the words are.'),
        _SetItem.header('Guide'),
        _choice('Channel order', 'sort', 'provider', const {'provider': 'By number', 'az': 'A to Z'},
            help: 'How channels are lined up. Your own order in Favorites stays.'),
        _choice('Days in the guide', 'days', '2', const {'1': '1 day', '2': '2 days', '3': '3 days', '5': '5 days', '7': '7 days'},
            help: 'How far ahead the guide goes. More days take longer to load.'),
        _SetItem('Guide times', sh == 0 ? 'Normal' : '${sh > 0 ? '+' : '−'}${sh.abs()} hr', (d) {
          final n = clampI(sh + (d < 0 ? -1 : 1), -12, 12);
          app.setOpt('shift', '$n');
        }, ok: '1 hour later', help: 'Only if shows are listed at the wrong time. Left is an hour earlier, Right is an hour later.'),
        _SetItem.header('If a channel won\'t play'),
        _choice('Way to play', 'fmt', 'auto', const {'auto': 'Automatic', 'ts': 'Way 1', 'hls': 'Way 2'},
            reopen: true, help: 'Try Way 1 or Way 2 if channels won\'t start. Automatic is best for most people.'),
        _SetItem.header('Small choices'),
        _choice('Channel numbers', 'nums', 'on', const {'on': 'Shown', 'off': 'Hidden'}, help: 'The numbers beside the channel names.'),
        _choice('Channel logos', 'logos', 'on', const {'on': 'Shown', 'off': 'Hidden'}, help: 'The pictures beside the channel names.'),
        _choice('Times in the boxes', 'celltimes', 'on', const {'on': 'Shown', 'off': 'Hidden'}, help: 'The start and end time under each show.'),
        _SetItem('Clock', app.use24 ? '24-hour' : '12-hour', (d) => app.setUse24(!app.use24), ok: 'Change', help: '12-hour says 8:00 PM. 24-hour says 20:00.'),
        _SetItem('Movie posters grow', fxNames[app.fx] ?? 'A little', (d) => app.setFx(fxs[(fxs.indexOf(app.fx) + (d < 0 ? 2 : 1)) % 3]),
            ok: 'Change', help: 'How much a poster rises when you land on it.', open: () => _openPick('Movie posters grow', fxNames, () => app.fx, app.setFx)),
        _SetItem('Opening sound', const {'streaming': 'Streaming', 'off': 'Off'}[app.opt('introsound', 'cinematic')] ?? 'Cinematic', (d) {
          _cycle('introsound', 'cinematic', const ['cinematic', 'streaming', 'off'], d);
          _introSample(app.opt('introsound', 'cinematic'));
        },
            ok: 'Change',
            help: 'The sound you hear when Tamé opens.',
            open: () => _openPick('Opening sound', const {'cinematic': 'Cinematic', 'streaming': 'Streaming', 'off': 'Off'},
                    () => app.opt('introsound', 'cinematic'), (k) {
                  app.setOpt('introsound', k);
                  _introSample(k);
                })),
        _SetItem.header('Clear'),
        _SetItem('Clear recent channels', app.recent.length == 1 ? '1 channel' : '${app.recent.length} channels', (d) {
          app.clearRecent();
          _toast('Recent channels cleared');
        }, button: true, ok: 'Clear', help: 'Empties the Recent row and the Recently watched group.'),
        _clearFavsItem(),
      ];
    }
    final info = app.info;
    final exp = info?.expires;
    final hasPin = app.opt('pin', '').isNotEmpty;
    return [
      _SetItem.header('Look'),
      _choice('Text size', 'guidesize', _defSize, const {'small': 'Small', 'medium': 'Medium', 'large': 'Large', 'xl': 'Extra large'},
          help: 'How big the words are on the guide and in the menus.'),
      _choice('Color theme', 'guideLook', 'cocoa', {
        for (final entry in TameLook.byId.entries) entry.key: entry.value.name,
      }, help: 'The colors of the guide and the menus.'),
      _SetItem.header('Channels'),
      _SetItem('Choose favorites', '${app.favs.length} saved  ›', (d) => _openMany(false), button: true, help: 'Pick the channels you watch the most.'),
      if (app.favs.isNotEmpty)
        _SetItem('Order my favorites', '›', (d) => _openOrder(), button: true, help: 'Put your favorites in the order you want: 1, 2, 3.'),
      _SetItem('Show or hide groups', '${app.hiddenGroups.length} hidden  ›', (d) => _openPage('groups', idx: 0),
          button: true, help: 'Take groups you never watch out of the side panel.'),
      _SetItem('Hide channels', '${app.hiddenCh.length} hidden  ›', (d) => _openMany(true), button: true, help: 'Take channels you never watch out of the guide.'),
      _SetItem.note(Platform.isAndroid
          ? 'Tip: Hold OK on a channel for options like Favorite, Rename, Hide and Lock.'
          : 'Tip: Hold OK or right-click a channel for options like Favorite, Rename, Hide and Lock.'),
      _SetItem.header('Help'),
      _SetItem('Remote guide', '›', (d) => _openPage('remote', idx: 0), button: true, help: 'See what every button on your remote does.'),
      _SetItem.header('Starting up'),
      _choice('When Tamé opens', 'start', 'last', const {'last': 'Last channel', 'guide': 'Just the guide'},
          help: 'Start on the channel you watched last, or quietly on the guide.'),
      if (Platform.isAndroid)
        _SetItem('Hold BACK to return here', _backOn ? 'On' : 'Off', (d) async {
          if (!await TvBridge.backSettings()) _toast('This device doesn\'t have that setting');
        },
            ok: 'Open the TV\'s settings',
            help: 'In Netflix or any other app, hold BACK to come right back to Tamé. Your TV asks you to allow it. Pick "Hold BACK to return to Tamé" on its list.'),
      _SetItem.header('Reminders'),
      _choice('Remind me', 'remindlead', '1', const {'1': 'At start', '2': '2 min early', '5': '5 min early', '10': '10 min early'},
          help: 'When the reminder comes up before a show.'),
      _SetItem('My reminders', '${app.reminders.length}  ›', (d) => _openPage('reminders'), button: true, help: 'See your reminders or cancel one.'),
      _SetItem.header('Parental lock'),
      _SetItem(hasPin ? 'Change the PIN' : 'Set a 4-digit PIN', '', (d) {
        void go() {
          setState(() => area = Area.guide);
          _openInput('setpin');
        }

        if (!hasPin || _unlocked) {
          go();
        } else {
          _askPin(go);
        }
      }, button: true, ok: hasPin ? 'Change' : 'Set', help: 'Locked groups ask for this number before they play.'),
      if (hasPin)
        _SetItem('Locked groups', '${app.lockedGroups.length} locked  ›', (d) {
          void go() => setState(() {
                area = Area.settings;
                _pages.add(('main', setIdx));
                setPage = 'locks';
                setIdx = 1;
              });
          if (_unlocked) {
            go();
          } else {
            _askPin(go);
          }
        }, button: true, help: 'Choose which groups need the PIN.'),
      if (hasPin)
        _SetItem('Remove the PIN', '', (d) {
          void go() {
            app.setOpt('pin', '');
            _toast('PIN removed');
          }

          if (_unlocked) {
            go();
          } else {
            _askPin(go);
          }
        }, button: true, ok: 'Remove', help: 'Nothing is locked after this.'),
      _SetItem.header('My TV service'),
      for (var i = 0; i < app.accounts.length; i++)
        _SetItem(
          app.accounts[i].name,
          i == app.active
              ? (info != null && info.maxConnections > 0 ? '${info.maxConnections} screens' : 'In use')
              : 'Switch to this',
          i == app.active
              ? null
              : (d) {
                  _closeSettings();
                  app.openAccount(i);
                },
          button: true,
          ok: 'Switch',
          help: i == app.active
              ? 'The one you\'re using now.${info != null && info.maxConnections > 0 ? ' Up to ${info.maxConnections} screens can watch at once.' : ''}'
              : 'Use this subscription instead.',
        ),
      if (app.acc != null)
        _SetItem('Change my login or web address', '›', (d) {
          _closeSettings();
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => LoginScreen(app: app, editIndex: app.active)))
              .then((_) => _focus.requestFocus());
        }, button: true, ok: 'Change', help: 'Use this if your provider sends you a new address or password. Your favorites and settings stay.'),
      _SetItem('Get the latest channels', '', (d) {
        _closeSettings();
        app.openAccount(app.active);
      }, button: true, ok: 'Update', help: 'Use this if a channel is missing or your provider added new ones.'),
      _SetItem('Update the TV guide', '', (d) {
        app.refreshGuide();
        _toast('Updating the TV guide');
      }, button: true, ok: 'Update', help: 'Use this if the shows listed are wrong or missing.'),
      _SetItem('Fix connection problems', '', (d) => _fixConnection(),
          button: true, ok: 'Refresh connection', help: 'Starts a fresh connection to your provider. Use this if channels stop playing or won\'t load.'),
      _SetItem('Add a subscription', '', (d) {
        _closeSettings();
        _addAccount();
      }, button: true, ok: 'Add', help: 'Add another TV service.'),
      _SetItem('Sign out of ${app.acc?.name ?? ''}', '', (d) {
        _showDialog('Sign out of ${app.acc?.name ?? ''}?', 'You\'ll need your login to come back.', 'Stay', 'Sign out', () {
          _closeSettings();
          _stopPlay();
          app.removeActive();
        }, stay: true);
      }, button: true, ok: 'Sign out', help: 'Takes this subscription off this device. It asks first.'),
      _SetItem.header('Backup'),
      _SetItem('Save a backup', app.opt('backupat', ''), (d) => _saveBackup(),
          button: true, ok: 'Save', help: 'Saves your favorites and their order, hidden and renamed channels, reminders, My List and settings. Never your login.'),
      _SetItem('Restore a backup', '', (d) => _restoreBackup(), button: true, ok: 'Restore', help: 'Puts everything back the way it was in your last backup. It asks first.'),
      _SetItem.header('About'),
      _SetItem(
        _updProg != null
            ? (_updProg! >= 1 ? 'Installing' : 'Downloading')
            : _upd == null
                ? 'Check for updates'
                : 'Update Tamé now',
        _updProg != null ? (_updProg! >= 1 ? '' : '${(100 * _updProg!).round()}%') : (_upd == null ? (_checked ? 'You\'re up to date' : '') : 'Build ${_upd!.build}'),
        (d) => _updateButton(),
        button: true,
        ok: _upd == null ? 'Check' : 'Update',
        help: _upd == null ? 'Looks for a newer version of Tamé.' : 'Gets the new version and installs it. Your settings stay.',
      ),
      _SetItem('Version', 'Build $kBuild', null, button: true),
      if (app.opt('vodtime', '').isNotEmpty) _SetItem('Last movie started in', app.opt('vodtime', '').split(',').first, null, button: true, help: '${app.opt('vodtime', '')}.'),
      if (exp != null) _SetItem('Subscription ends', '${exp.month}/${exp.day}/${exp.year}', null, button: true),
      if (_crash.isNotEmpty) _SetItem('Last closed by itself', '${_crash.first['when']}'.split(',').first, (d) => _openPage('crash', idx: 0), button: true, ok: 'Open', help: 'When it happened and what went wrong.'),
      _SetItem('Advanced settings', '', (d) => _openPage('advanced'), button: true, card: true, help: 'Picture, sound, captions and the smaller choices.'),
    ];
  }

  List<Map<String, dynamic>> _crash = const []; // the newest first
  String _didBefore = '';
  bool _backOn = false;
  bool _checked = false;

  void _introSample(String w) {
    if (w == 'off') return;
    final p = Player();
    p.open(Media('asset:///assets/intro_$w.wav'));
    Future.delayed(const Duration(seconds: 4), p.dispose);
  }

  Future<void> _fixConnection() async {
    final ch = playing;
    _closeSettings();
    _stopPlay();
    _retryTimer?.cancel();
    _toast('Starting a fresh connection');
    final err = await app.reconnect();
    if (!mounted) return;
    if (err != null) return _toast(err);
    _toast('★ You\'re connected');
    if (ch != null && playingId == ch.id) {
      _retries = 0;
      _startPlayer();
      _open();
    }
  }

  Future<void> _saveBackup() async {
    final where = await TvBridge.saveBackup(app.exportBackup());
    if (!mounted) return;
    if (where == null) return _toast('The backup couldn\'t be saved');
    final n = DateTime.now();
    app.setOpt('backupat', '${n.month}/${n.day}/${n.year}');
    _toast('★ Backup saved');
  }

  Future<void> _restoreBackup() async {
    final text = await TvBridge.readBackup();
    if (!mounted) return;
    if (text == null) return _toast('No backup found on this device');
    final when = app.backupDate(text);
    if (when == null) return _toast('That file isn\'t a Tamé backup');
    _showDialog('Restore your backup?', 'From $when. What you have now is replaced. Your login stays.', 'Cancel', 'Restore', () {
      final n = app.importBackup(text);
      _toast(n == 0 ? '★ Backup restored' : '★ Restored. $n channels aren\'t in your list anymore');
    }, stay: true);
  }

  // the group you were on when the side panel opened, and where you were in it
  String _homeCat = '__all';
  int _homeRow = 0, _homeTop = 0;

  /// The group the channel that's playing was started from. Only that one gets the play mark.
  String _playCat = '';
  void _playingFrom() {
    _playCat = _catId;
    if (_savedCat != _catId) _keepCat();
  }

  void _openMenu() => setState(() {
        area = Area.menu;
        // while the channels are still loading, home is the group you were in last time
        _homeCat = app.channels.isEmpty ? _savedCat : _catId;
        _homeRow = row;
        _homeTop = top;
        menuIdx = catIdx + (_hasApps ? 3 : 2); // Movies, TV Shows and Apps sit above the groups
        _scrollMenu();
      });

  void _closeMenu() {
    _browseTimer?.cancel();
    setState(() => area = Area.guide);
  }

  /// Shows a group in the guide while you're still in the side panel. The short wait keeps
  /// fast scrolling smooth: only the group you stop on is loaded.
  void _browseTo(_MenuItem m) {
    _browseTimer?.cancel();
    // Search, Settings and the rest aren't groups: the guide goes back to the group you came from
    final id = m.kind == 'cat' ? allCats[m.cat].id : _homeCat;
    _browseTimer = Timer(const Duration(milliseconds: 220), () {
      if (!mounted || area != Area.menu || id == _catId) return;
      if (id == _homeCat) {
        setState(_goHomeCat);
        return;
      }
      final i = allCats.indexWhere((c) => c.id == id);
      if (i >= 0) setState(() => _setCategory(i));
    });
  }

  /// Back to the group you were on before opening the side panel, at the same channel.
  void _goHomeCat() {
    _browseTimer?.cancel();
    if (_catId == _homeCat) return;
    final i = allCats.indexWhere((c) => c.id == _homeCat);
    if (i < 0) return;
    _setCategory(i);
    if (_homeRow < list.length) {
      row = _homeRow;
      top = _homeTop;
      _fixTop();
    }
  }

  void _scrollMenu() => _menuScroll.to(menuIdx, 54);

  void _openSettings() => setState(() {
        _setFrom = '';
        _panelFrom = Area.guide;
        area = Area.settings;
        setPage = 'main';
        setIdx = 1;
        _pages.clear();
      });

  void _openPanel(String page, {Channel? ch, Program? prog}) => setState(() {
        _pages.clear();
        if (page == 'channel') _optProg = prog;
        _barMore = false;
        _barIdx = 0;
        if (page == 'channel' && area == Area.guide) {
          final fit = ((sh - _barH * _panelK - 336) / rowH).floor();
          _barSavedTop = top;
          top = clampI(row - (fit < 1 ? 0 : fit - 1), 0, row);
        }
        _panelFrom = area == Area.full ? Area.full : Area.guide;
        _optCh = ch;
        area = Area.settings;
        setPage = page;
        final items = _settings;
        final first = items.indexWhere((x) => !x.header);
        setIdx = first < 0 ? 0 : first;
      });

  // ---------------------------------------------------------------- search / rename / PIN

  bool _noKbd = false; // results list only (Other airings): no on-screen keyboard

  String _inFrom = '', _setFrom = ''; // the menu Search or Settings was opened from: Back returns there

  void _openInput(String mode, {String initial = '', bool resultsOnly = false, String from = ''}) {
    _inFrom = from;
    _kbdUp = false;
    if (mode == 'search') app.loadFullGuide();
    _asking = mode == 'search' && !resultsOnly && initial.isEmpty && _canListen;
    _askAt = 0;
    _heard = '';
    _noKbd = resultsOnly || _asking;
    setState(() {
      if (area != Area.input) _panelFrom = area == Area.full ? Area.full : Area.guide;
      area = Area.input;
      _inputMode = mode;
      _inputCtl.text = initial;
      _results = [];
      resIdx = 0;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _noKbd ? _focus.requestFocus() : _inputFocus.requestFocus());
  }

  void _closeInput({bool back = false}) {
    _noKbd = _asking = false;
    _inputFocus.unfocus();
    setState(() => area = _panelFrom == Area.full && playingId != null ? Area.full : Area.guide);
    _panelFrom = Area.guide;
    _focus.requestFocus();
    final from = back ? _inFrom : '';
    _inFrom = '';
    _backTo(from);
  }

  /// The TV keyboard takes the first Back for itself. With nothing typed, that one Back closes the search too.
  bool _kbdUp = false;
  @override
  void didChangeMetrics() {
    if (area != Area.input || !mounted) return;
    final up = View.of(context).viewInsets.bottom > 0;
    final closed = _kbdUp && !up;
    _kbdUp = up;
    if (closed && _inputMode == 'search' && _inputCtl.text.isEmpty) {
      _backKeyAt = _lastBack = DateTime.now();
      _closeInput(back: true);
    }
  }

  void _askPin(VoidCallback then) {
    _afterPin = then;
    _openInput('pin');
  }

  bool _canListen = false;
  String _maker = ''; // who made this box, for the Remote guide

  bool _listening = false;
  Future<void> _speak() async {
    if (_listening) return;
    setState(() {
      _listening = true;
      _heard = '';
    });
    final t = await TvBridge.listen('Say a channel or show');
    if (!mounted) return;
    setState(() => _listening = false);
    if (area != Area.input) return;
    if (t == null || t.trim().isEmpty) {
      setState(() => _heard = 'I didn\'t catch that. Try again, or type it.');
      return;
    }
    _inputCtl.text = t.trim();
    _onInputChanged(t);
    if (_results.isEmpty) {
      setState(() => _heard = 'I heard "${t.trim()}", but nothing has that name.');
      return;
    }
    _choose();
  }

  /// Search starts with two buttons, so the keyboard never covers "Say it".
  bool _asking = false;
  int _askAt = 0; // 0 = say it, 1 = type it
  String _heard = '';
  DateTime _choseAt = DateTime(2000);

  void _askSearch() {
    _inputFocus.unfocus();
    setState(() {
      _asking = _noKbd = true;
      _askAt = 0;
    });
    _focus.requestFocus();
  }

  void _typeIt() {
    setState(() {
      _asking = _noKbd = false;
      _kbdUp = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _inputFocus.requestFocus());
  }

  /// One match goes straight there; with more, the list stays up to pick from.
  void _choose() {
    if (_results.isEmpty) return;
    _choseAt = DateTime.now();
    if (_results.length == 1 || resIdx > 0) return _openResult(_results[clampI(resIdx, 0, _results.length - 1)]);
    _inputFocus.unfocus();
    setState(() {
      _asking = false;
      _noKbd = true;
    });
    _focus.requestFocus();
  }

  KeyEventResult _onInputKey(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    // Up at the top: back to choosing between saying it and typing it
    if (k == LogicalKeyboardKey.arrowUp && _canListen && _inputMode == 'search' && (_results.isEmpty || resIdx == 0)) {
      if (e is KeyDownEvent) _askSearch();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowUp) {
      if (_results.isNotEmpty) {
        setState(() => resIdx = (resIdx + (k == LogicalKeyboardKey.arrowUp ? -1 : 1) + _results.length) % _results.length);
        _scrollSettings();
      }
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.goBack || k == LogicalKeyboardKey.browserBack) {
      _backKeyAt = _lastBack = DateTime.now();
      _closeInput(back: true);
      return KeyEventResult.handled;
    }
    if (_isOkKey(k)) {
      _submitInput();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _onInputChanged(String q) {
    if (_inputMode != 'search') return;
    final key = SearchKey(q);
    final out = <_Result>[];
    if (!key.tooShort) {
      final hits = <(int, Channel)>[];
      for (final c in app.channels) {
        if (app.hiddenCh.contains(c.id) || app.hiddenGroups.contains(c.catId)) continue;
        final f = key.fits(app.nameOf(c));
        if (f >= 0) hits.add((f * 2 + (app.favs.contains(c.id) ? 0 : 1), c));
      }
      // the closest name first, and your favorites before the rest
      hits.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.num.compareTo(b.$2.num));
      for (final (_, c) in hits.take(40)) {
        out.add(_Result(c, null, app.nameOf(c), 'Channel ${c.num}'));
      }
      final now = DateTime.now();
      final shows = <_Result>[];
      app.searchableGuide.forEach((id, progs) {
        final c = app.byId[id];
        if (c == null || app.hiddenCh.contains(id)) return;
        for (final p in progs) {
          if (p.placeholder || !p.end.isAfter(now)) continue;
          if (key.fits(p.title) >= 0) {
            final when = p.isLiveAt(now) ? 'On now' : '${_dayName(p.start)} ${fmt(p.start)}';
            shows.add(_Result(c, p, p.title, '$when · ${app.nameOf(c)}'));
          }
        }
      });
      shows.sort((a, b) => a.p!.start.compareTo(b.p!.start));
      out.addAll(shows.take(60));
    }
    setState(() {
      _results = out;
      resIdx = 0;
    });
  }

  String _dayName(DateTime t) {
    final n = DateTime.now();
    if (t.year == n.year && t.month == n.month && t.day == n.day) return 'Today';
    final tm = n.add(const Duration(days: 1));
    if (t.year == tm.year && t.month == tm.month && t.day == tm.day) return 'Tomorrow';
    const d = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return d[t.weekday - 1];
  }

  void _submitInput() {
    final text = _inputCtl.text.trim();
    switch (_inputMode) {
      case 'search':
        // the TV keyboard's Enter can arrive twice
        if (DateTime.now().difference(_choseAt).inMilliseconds < 400) return;
        if (!_noKbd) return _choose();
        if (_results.isNotEmpty) _openResult(_results[clampI(resIdx, 0, _results.length - 1)]);
      case 'rename':
        {
          final ch = _optCh;
          if (ch != null) app.rename(ch.id, text);
          _closeInput();
          _toast(text.isEmpty ? 'Original name restored' : 'Renamed');
        }
      case 'pin':
        if (text == app.opt('pin', '')) {
          _unlocked = true;
          final then = _afterPin;
          _afterPin = null;
          _closeInput();
          then?.call();
        } else {
          _inputCtl.clear();
          _toast('Wrong PIN');
        }
      case 'setpin':
        if (RegExp(r'^\d{4}$').hasMatch(text)) {
          app.setOpt('pin', text);
          _unlocked = true;
          _closeInput();
          _toast('★ PIN saved');
        } else {
          _toast('The PIN needs 4 numbers');
        }
    }
  }

  void _openResult(_Result r) {
    final now = DateTime.now();
    final p = r.p;
    _closeInput();
    if (p == null || !p.start.isAfter(now)) {
      // it's on now: straight to full screen, with the guide waiting on that channel behind it
      _tune(r.ch);
      if (area == Area.input) return; // a locked group asks for the PIN first
      setState(() {
        _guideTo(r.ch, r.ch.catId);
        _toNow();
        top = row - 2;
        _fixTop();
      });
      return _goFull();
    }
    // later on: its spot on the guide
    setState(() {
      area = Area.guide;
      _guideTo(r.ch, r.ch.catId);
      top = row - 2;
      _fixTop();
      cursor = p.start;
      _ensureVis();
    });
  }

  void _closeSettings() => setState(() {
        _pages.clear();
        if (_barSavedTop != null) {
          top = _barSavedTop!;
          _barSavedTop = null;
          _fixTop();
        }
        _barMore = false;
        if (_panelFrom == Area.full && playingId != null) {
          area = Area.full;
          setPage = 'main';
          _panelFrom = Area.guide;
          return;
        }
        area = Area.guide;
        setPage = 'main';
        // groups may have been hidden: stay on the same group if it still exists
        final keepRow = row;
        final i = allCats.indexWhere((c) => c.id == _catId);
        _setCategory(i < 0 ? 0 : i);
        if (i >= 0 && keepRow < list.length) {
          row = keepRow;
          _fixTop();
        }
      });

  final Follow _manyScroll = Follow();
  DateTime _setMoved = DateTime(2000);
  int _setMovedTo = 0;
  static const double _manyRow = 58;

  void _scrollSettings() {
    if (area == Area.settings && (setPage == 'mch' || setPage == 'mgroups' || setPage == 'favorder')) return _manyScroll.to(setIdx, _manyRow);
    final i = area == Area.input ? resIdx : setIdx;
    final now = DateTime.now();
    final quick = now.difference(_setMoved).inMilliseconds < 260 || (i - _setMovedTo).abs() > 3;
    _setMoved = now;
    _setMovedTo = i;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _setFocusKey.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, alignment: 0.5, duration: quick ? Duration.zero : const Duration(milliseconds: 150));
    });
  }

  // ---------------------------------------------------------------- input

  bool _isOkKey(LogicalKeyboardKey k) =>
      k == LogicalKeyboardKey.select ||
      k == LogicalKeyboardKey.enter ||
      k == LogicalKeyboardKey.numpadEnter ||
      k == LogicalKeyboardKey.gameButtonA;

  final HoldSense _rightHold = HoldSense(), _backHold = HoldSense(least: 1000), _anyHold = HoldSense(), _okHold = HoldSense();
  bool _rightIn = false, _backIn = false; // the press started in the guide
  int _rightTaps = 0;
  (DateTime, DateTime, bool, int, int) _rightFrom = (DateTime(2000), DateTime(2000), false, 0, 0);
  bool _rightDown = false; // still held
  LogicalKeyboardKey? _slipKey; // the wheel is one ring: a thumb holding Right can touch its neighbor
  DateTime _quietTo = DateTime(2000); // after the panel opens, nothing counts until the wheel is let go

  void _rightHeld() {
    _rightWait?.cancel();
    _rightTaps = 0;
    _quietTo = DateTime.now().add(const Duration(milliseconds: 350));
    if (area != Area.guide) return;
    // on a slow box a turn or two may have slipped through: put the guide back where it was
    final (c, w, p, r, t) = _rightFrom;
    cursor = c;
    win = w;
    _past = p;
    if (r < list.length) {
      row = r;
      top = t;
    }
    _openQuick();
  }

  /// Up, Down, Left or OK arriving in the middle of a long press on Right. True = it was only a slip.
  bool _slipped(LogicalKeyboardKey k, KeyEvent e) {
    final wheel = k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.arrowLeft || _isOkKey(k);
    if (!wheel) return false;
    if (_rightHold.fired && _rightIn && (_rightDown || DateTime.now().isBefore(_quietTo))) {
      _quietTo = DateTime.now().add(const Duration(milliseconds: 250));
      return true;
    }
    if (_slipKey == k) {
      if (_rightIn && _rightHold.slip(e)) _rightHeld();
      if (e is KeyUpEvent) {
        _slipKey = null;
        if (_rightIn && !_rightHold.fired && !_rightDown) _rightWait = Timer(const Duration(milliseconds: 130), _rightGo);
      }
      return true;
    }
    if (!_rightIn || area != Area.guide || e is! KeyDownEvent) return false;
    final rolled = _rightHold.sinceUp(e) >= 0 && _rightHold.sinceUp(e) < 70 && _rightHold.lasted > 200;
    if (!_rightDown && !rolled) return false;
    _slipKey = k;
    _rightWait?.cancel();
    return true;
  }
  Timer? _rightWait;

  void _rightGo() {
    _rightWait?.cancel();
    for (; _rightTaps > 0; _rightTaps--) {
      if (mounted && area == Area.guide) _act('right');
    }
  }

  // ---- moving a favorite up or down in your list
  int? _moving;

  void _moveAct(String a) {
    final i = list.indexWhere((c) => c.id == _moving);
    if (i < 0 || a == 'ok' || a == 'back') {
      setState(() => _moving = null);
      _toast('★ Your order is saved');
      return;
    }
    final to = clampI(a == 'up' ? i - 1 : a == 'down' ? i + 1 : a == 'pgup' ? i - rows : a == 'pgdn' ? i + rows : i, 0, list.length - 1);
    if (to == i) return;
    final ids = [for (final c in list) c.id];
    ids.insert(to, ids.removeAt(i));
    _setFavOrder(ids);
    setState(() {
      row = to;
      _fixTop();
    });
  }

  void _setFavOrder(List<int> ids) {
    app.setFavOrder(ids);
    if (_catId == '__fav') list = app.listFor(allCats[catIdx]);
  }

  String _remBtn = ''; // the button lit up in the Remote guide
  bool _remHeld = false;
  String _remLog = ''; // what the last press sent, for a photo when a button acts up
  int _remAt = 0;

  void _remNote(String b, KeyEvent e) {
    final t = Platform.isAndroid ? e.timeStamp.inMicroseconds : e.timeStamp.inMilliseconds;
    if (_remLog.isEmpty || t - _remAt > 1200 || t < _remAt || _remLog.length > 150) {
      _remAt = t;
      _remLog = '';
    }
    final mark = e is KeyUpEvent ? '-' : e is KeyRepeatEvent ? '=' : '+';
    if (mark == '=' && _remLog.endsWith('=')) return;
    _remLog += '  $b$mark${t - _remAt}';
    if (mark == '=') _remLog += ' =';
  }

  bool _isBackKey(LogicalKeyboardKey k) =>
      k == LogicalKeyboardKey.goBack ||
      k == LogicalKeyboardKey.escape ||
      k == LogicalKeyboardKey.browserBack ||
      k == LogicalKeyboardKey.backspace ||
      k == LogicalKeyboardKey.gameButtonB;

  void _openQuick() => setState(() {
        _setFrom = '';
        _panelFrom = Area.guide;
        area = Area.settings;
        _pages.clear();
        setPage = 'quick';
        setIdx = 0;
      });

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (area == Area.input && !_noKbd) return KeyEventResult.ignored; // the text box handles its own keys
    final k = e.logicalKey;
    if (_isBackKey(k)) {
      _backKeyAt = DateTime.now(); // also while it's held, and when it's let go
      if (e is KeyUpEvent) {
        if (_backHold.up(e) && _backIn && area == Area.guide) _goFull(keep: true);
        // in the guide a short press acts when it's let go, so holding it never shows the exit message
        if (_backIn && !_backHold.fired) {
          _backIn = false;
          if (area == Area.guide) _act('back');
          return KeyEventResult.handled;
        }
      } else {
        final held = _backHold.down(e);
        if (_backHold.isNew) {
          _backIn = area == Area.guide && _remCh == null && _moving == null;
          if (_backIn) return KeyEventResult.handled;
        } else {
          // held in the guide: full screen, also from later shows
          if (held && _backIn && area == Area.guide) _goFull(keep: true);
          return KeyEventResult.handled;
        }
      }
    }
    if (_slipped(k, e)) return KeyEventResult.handled;
    // the Remote guide lights up the button you press instead of doing its job
    if (area == Area.settings && setPage == 'remote' && !_isBackKey(k)) {
      final b = _isOkKey(k)
          ? 'ok'
          : const {'Arrow Left': 'left', 'Arrow Right': 'right', 'Arrow Up': 'up', 'Arrow Down': 'down'}[k.keyLabel];
      if (b == null) return KeyEventResult.ignored;
      _remNote(b, e);
      if (e is KeyUpEvent) {
        setState(() => _remHeld = _anyHold.up(e) || _remHeld);
      } else {
        final held = _anyHold.down(e);
        if (_anyHold.isNew || held) {
          setState(() {
            _remBtn = b;
            _remHeld = held;
          });
        }
      }
      _okDown = null;
      return KeyEventResult.handled;
    }
    // OK: a short press acts on release; holding it opens the options (like TiviMate)
    if (_isOkKey(k)) {
      if (e is KeyDownEvent) {
        _okHold.down(e);
        _okDown = DateTime.now();
        _longFired = false;
      } else if (e is KeyRepeatEvent) {
        if (!_longFired && _okDown != null && DateTime.now().difference(_okDown!).inMilliseconds > 550) {
          _longFired = true;
          _act('long');
        }
      } else if (e is KeyUpEvent) {
        // a busy box can skip the "still held" part; the times on the button still tell
        if (_okHold.up(e) && !_longFired && _okDown != null && _okHold.lasted > 550) {
          _longFired = true;
          _act('long');
        }
        if (!_longFired && _okDown != null) _act('ok');
        _okDown = null;
      }
      return KeyEventResult.handled;
    }
    // Right in the guide: one press is the next show, holding it opens the panel on the right.
    // Nothing moves until the button is let go, so a long press never slides the guide first.
    if (k == LogicalKeyboardKey.arrowRight) {
      if (e is KeyUpEvent) {
        _rightDown = false;
        final late = _rightHold.up(e);
        if (_rightHold.fired) _quietTo = DateTime.now().add(const Duration(milliseconds: 250));
        if (late && _rightIn && _slipKey == null) {
          _rightHeld();
        } else if (_rightIn && !_rightHold.fired) {
          _rightTaps++;
          _rightWait?.cancel();
          if (_rightHold.repeats && !_rightHold.blink) {
            _rightGo();
          } else {
            // could still be a wheel turning one long press into many short ones
            _rightWait = Timer(Duration(milliseconds: _rightHold.blink ? 260 : 130), _rightGo);
          }
        }
        return KeyEventResult.handled;
      }
      final held = _rightHold.down(e);
      _rightDown = true;
      if (_rightHold.isNew) {
        _slipKey = null;
        _rightGo();
        _rightIn = area == Area.guide && _remCh == null && _moving == null;
        _rightFrom = (cursor, win, _past, row, top);
      } else if (_rightIn) {
        _rightWait?.cancel();
        if (held) _rightHeld();
      }
      if (_rightIn) return KeyEventResult.handled;
      if (!_rightHold.isNew && area == Area.full) return KeyEventResult.handled; // holding it doesn't keep flipping channels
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
      return KeyEventResult.handled; // only arrows repeat
    } else if (k == LogicalKeyboardKey.space) {
      a = 'ok';
    } else if (k == LogicalKeyboardKey.keyS || k == LogicalKeyboardKey.slash || k == LogicalKeyboardKey.find) {
      a = 'search';
    } else if (k == LogicalKeyboardKey.keyO) {
      a = 'long';
    } else if (k == LogicalKeyboardKey.escape ||
        k == LogicalKeyboardKey.goBack ||
        k == LogicalKeyboardKey.browserBack ||
        k == LogicalKeyboardKey.backspace ||
        k == LogicalKeyboardKey.gameButtonB) {
      a = 'back';
      _backKeyAt = DateTime.now(); // the system "back" that Android sends afterwards is the same press
    } else if (k == LogicalKeyboardKey.contextMenu || k == LogicalKeyboardKey.keyM || k == LogicalKeyboardKey.info) {
      a = 'menu';
    } else if (k == LogicalKeyboardKey.keyF) {
      a = 'fav';
    } else if (k == LogicalKeyboardKey.mediaRewind || k == LogicalKeyboardKey.comma) {
      a = 'rw';
    } else if (k == LogicalKeyboardKey.mediaFastForward || k == LogicalKeyboardKey.period) {
      a = 'ff';
    } else if (k == LogicalKeyboardKey.pageUp || k == LogicalKeyboardKey.channelUp) {
      a = 'pgup';
    } else if (k == LogicalKeyboardKey.pageDown || k == LogicalKeyboardKey.channelDown) {
      a = 'pgdn';
    } else if (k == LogicalKeyboardKey.mediaPlayPause ||
        k == LogicalKeyboardKey.mediaPlay ||
        k == LogicalKeyboardKey.mediaPause ||
        k == LogicalKeyboardKey.keyP) {
      a = 'pp';
    }
    if (a == null) return KeyEventResult.ignored;
    _act(a);
    return KeyEventResult.handled;
  }

  void _act(String a) {
    if (_remCh != null && (a == 'left' || a == 'right')) {
      setState(() => _remIdx = 1 - _remIdx);
      return;
    }
    if (_remCh != null && a == 'ok' && _remIdx == 1) return _remindSnooze();
    if (_remCh != null && (a == 'ok' || a == 'back')) {
      if (a == 'ok') {
        _remindGo();
      } else {
        _remindCancel();
      }
      return;
    }
    if (a == 'back') {
      final now = DateTime.now();
      if (now.difference(_lastBack).inMilliseconds < 250) return; // same press reported twice
      _lastBack = now;
    }

    // Not loaded yet / couldn't load
    if (list.isEmpty && area == Area.guide && (app.loading || app.error != null)) {
      if (a == 'ok' && app.error != null) app.openAccount(app.active);
      if (a == 'menu' || a == 'left') _openSettings();
      if (a == 'back') _backOrExit();
      return;
    }

    switch (area) {
      case Area.guide:
        _guideAct(a);
      case Area.menu:
        _menuAct(a);
      case Area.full:
        _fullAct(a);
      case Area.settings:
        _settingsAct(a);
      case Area.dialog:
        _dialogAct(a);
      case Area.input:
        if (a == 'back') return _closeInput(back: true);
        if (!_noKbd) return;
        if (_asking) {
          if (_listening) return;
          if (a == 'left' || a == 'right' || a == 'up' || a == 'down') setState(() => _askAt = 1 - _askAt);
          if (a == 'ok') _askAt == 0 ? _speak() : _typeIt();
          return;
        }
        // Other airings: pick from the list with the remote; press up at the top to type instead
        if ((a == 'up' || a == 'down') && _results.isNotEmpty) {
          if (a == 'up' && resIdx == 0) {
            if (_canListen && _inputMode == 'search') return _askSearch();
            setState(() => _noKbd = false);
            _inputFocus.requestFocus();
            return;
          }
          setState(() => resIdx = (resIdx + (a == 'up' ? -1 : 1) + _results.length) % _results.length);
          _scrollSettings();
        } else if (a == 'ok') {
          _submitInput();
        }
      case Area.side:
        _shelfAct(a);
    }
  }

  /// You scrolled away from the channel that's playing.
  bool get _lost => playingId != null && _moving == null && app.byId[playingId] != null && cur?.id != playingId && (list.any((c) => c.id == playingId) || _catId != _playCat);

  /// Straight to the channel that's playing: in this group if it's here, otherwise in the group it was started from.
  void _toPlaying() {
    final ch = app.byId[playingId];
    if (ch == null) return;
    _guideTo(ch, _playCat);
    _toNow();
    top = row - rows ~/ 2;
    _fixTop();
  }

  void _backOrExit() {
    final now = DateTime.now();
    if (_past || win.isAfter(floor30(now)) || cursor.isAfter(now.add(const Duration(minutes: 1)))) {
      _past = false;
      // looking ahead in the guide: Back first brings you to what's on now
      setState(() {
        cursor = now;
        win = floor30(now);
      });
      return;
    }
    if (_lost) return setState(_toPlaying);
    // nothing left to back out of: a second press within 2 seconds asks, with Stay highlighted
    if (now.difference(_backAt) < const Duration(seconds: 2)) {
      _backAt = DateTime(2000);
      return _askExit();
    }
    _backAt = now;
    _toast(_exitNote);
  }

  /// Every way out asks first.
  void _askExit() => _showDialog('Exit Tamé Player?', playingId == null ? '' : 'Your channel will stop playing.', 'Stay', 'Exit', _quit);

  void _guideAct(String a) {
    if (_moving != null) return _moveAct(a);
    final ch = cur;
    final now = DateTime.now();
    if (!_past && cursor.isBefore(now)) cursor = now;
    switch (a) {
      case 'up':
      case 'down':
        if (list.isEmpty) return;
        row = (row + (a == 'up' ? -1 : 1) + list.length) % list.length;
        _fixTop();
        _leavePastIfNoCatchup();
      case 'pgup':
      case 'pgdn':
        if (list.isEmpty) return;
        row = clampI(row + (a == 'pgup' ? -rows : rows), 0, list.length - 1);
        _fixTop();
        _leavePastIfNoCatchup();
      case 'right':
        {
          if (ch == null) return;
          final p = app.progAt(ch, cursor);
          if (!p.end.isBefore(app.rangeEnd)) return;
          cursor = p.end;
          if (!cursor.isAfter(now) && app.progAt(ch, cursor).end.isAfter(now)) cursor = now; // back on what's on now
          if (!cursor.isBefore(now)) _past = false;
          _ensureVis();
        }
      case 'rw':
      case 'ff':
        if (list.isEmpty) return;
        row = clampI(row + (a == 'rw' ? -rows : rows), 0, list.length - 1);
        _fixTop();
        _leavePastIfNoCatchup();
      case 'left':
        {
          if (ch == null) return _openMenu();
          // one show back at a time; earlier shows only on catch-up channels. Otherwise the menu opens
          final p = app.progAt(ch, cursor);
          final pr = app.progAt(ch, p.start.subtract(const Duration(seconds: 1)));
          if (identical(pr, p) || !pr.end.isAfter(app.rangeStart.add(const Duration(minutes: 1)))) return _openMenu();
          if (!ch.catchup && !pr.end.isAfter(now)) return _openMenu();
          if (pr.isLiveAt(now)) {
            cursor = now;
            _past = false;
          } else {
            cursor = pr.start.isBefore(app.rangeStart) ? app.rangeStart : pr.start;
            if (!pr.end.isAfter(now)) _past = true;
          }
          _ensureVis();
        }
      case 'ok':
        if (ch == null) return;
        {
          final p = app.progAt(ch, cursor);
          if (!p.placeholder && p.start.isAfter(now)) return _openShow(ch, p);
          if (!p.placeholder && !p.end.isAfter(now)) _toast('That show has ended. Playing what\'s on now');
        }
        if (ch.id == playingId) return _goFull();
        _keepCat();
        _tune(ch); // the preview shows the channel name, so no pop-up needed
        return;
      case 'menu':
        return _openMenu();
      case 'long':
        if (ch != null) _openPanel('channel', ch: ch, prog: app.progAt(ch, cursor));
        return;
      case 'search':
        return _openInput('search');
      case 'fav':
        _toggleFav(ch);
      case 'pp':
        _togglePause();
      case 'back':
        return _backOrExit();
    }
    setState(() {});
  }

  void _menuAct(String a) {
    final items = _menuItems;
    switch (a) {
      case 'up':
      case 'down':
        {
          menuIdx = (menuIdx + (a == 'up' ? -1 : 1) + items.length) % items.length;
          // the guide behind the panel follows the highlighted group
          _browseTo(items[menuIdx]);
          _scrollMenu();
          setState(() {});
        }
      case 'ok':
        {
          final m = items[clampI(menuIdx, 0, items.length - 1)];
          if (m.kind != 'cat') _goHomeCat(); // passing over groups on the way down doesn't change yours
          if (m.kind == 'cat') {
            if (allCats[m.cat].id != _catId) _setCategory(m.cat);
            _keepCat();
            _closeMenu();
          } else if (m.kind == 'settings') {
            _openSettings();
            _setFrom = 'menu';
          } else if (m.kind == 'search') {
            _closeMenu();
            _openInput('search', from: 'menu');
          } else if (m.kind == 'exit') {
            _closeMenu();
            _askExit();
          } else if (m.kind == 'apps') {
            _closeMenu();
            _openApps();
          } else if (m.kind == 'movies' || m.kind == 'series') {
            _closeMenu();
            _openVod(m.kind == 'series');
          } else {
            _closeMenu();
            _addAccount(from: 'menu');
          }
        }
      case 'long':
        {
          final m = items[clampI(menuIdx, 0, items.length - 1)];
          if (m.kind == 'cat' && allCats[m.cat].id == '__fav' && app.favs.isNotEmpty) {
            _setCategory(m.cat);
            _closeMenu();
            _openSettings();
            _setFrom = 'menu';
            _pages.clear();
            _openOrder();
            _pages.clear(); // Back goes to the side panel
          }
        }
      case 'right':
        _closeMenu(); // stay in the group you're on
      case 'back':
      case 'menu':
        // changed your mind: back to the group and the channel you came from
        setState(_goHomeCat);
        _closeMenu();
    }
  }

  void _fullAct(String a) {
    switch (a) {
      case 'up':
      case 'down':
      case 'pgup':
      case 'pgdn':
        {
          if (list.isEmpty) return;
          var i = list.indexWhere((c) => c.id == playingId);
          final d = (a == 'up' || a == 'pgup') ? -1 : 1;
          i = (i + d + list.length) % list.length;
          row = i;
          _flip(list[i]);
          _showOsd();
        }
      case 'ok':
        // the bar says OK Options, so with the bar up that's what it does
        if (osd) {
          _openPanel('player', ch: playing);
        } else {
          _showOsd();
        }
      case 'back':
        _exitFull();
      case 'fav':
        _toggleFav(playing);
        _showOsd();
      case 'pp':
        _togglePause();
      case 'menu':
      case 'long':
        _openPanel('player', ch: playing);
      case 'right':
        {
          final prev = _prevCh;
          if (prev == null) {
            _toast('No previous channel yet');
            return;
          }
          _tune(prev);
          _guideTo(prev);
          _showOsd();
        }
      case 'left':
        {
          _openShelf();
        }
      default:
        _showOsd();
    }
  }

  // ---------------------------------------------------------------- the channel shelf (Left in full screen)

  void _openShelf() {
    final recent = app.listFor(const ChannelGroup('__recent', ''));
    final favs = app.listFor(const ChannelGroup('__fav', ''));
    final rows = <(String, String, List<Channel>)>[
      if (recent.isNotEmpty) ('__recent', 'Recent', recent.take(5).toList()),
      if (favs.isNotEmpty) ('__fav', 'Favorites', favs),
    ];
    if (rows.isEmpty) return;
    setState(() {
      _shelf = rows;
      shelfRow = 0;
      _shelfStart();
      area = Area.side;
      osd = false;
    });
  }

  /// Recent opens on the channel before this one, the other rows on the channel you're watching.
  void _shelfStart() {
    final (id, _, l) = _shelf[shelfRow];
    final want = id == '__recent' ? _prevCh?.id : playingId;
    final i = l.indexWhere((c) => c.id == want);
    shelfIdx = i < 0 ? 0 : i;
    _shelfListings();
  }

  void _shelfListings() {
    final l = _shelf[shelfRow].$3;
    app.ensureEpg(l.skip(math.max(0, shelfIdx - 4)).take(9));
  }

  /// Points the guide at a channel you picked in full screen, in a group that has it.
  void _guideTo(Channel ch, [String? group]) {
    var i = list.indexWhere((c) => c.id == ch.id);
    if (i < 0) {
      for (final id in [if (group != null) group, '__all']) {
        final g = allCats.indexWhere((c) => c.id == id);
        if (g < 0 || !app.listFor(allCats[g]).any((c) => c.id == ch.id)) continue;
        _setCategory(g);
        i = list.indexWhere((c) => c.id == ch.id);
        break;
      }
    }
    if (i >= 0) row = i;
    if (i >= 0 && ch.id == playingId) _playingFrom();
  }

  void _shelfAct(String a) {
    if (_shelf.isEmpty) {
      setState(() => area = Area.full);
      return;
    }
    final (id, _, l) = _shelf[shelfRow];
    final ch = l[clampI(shelfIdx, 0, l.length - 1)];
    switch (a) {
      case 'left':
      case 'right':
        setState(() => shelfIdx = clampI(shelfIdx + (a == 'left' ? -1 : 1), 0, l.length - 1));
        _shelfListings();
      case 'pgup':
      case 'pgdn':
      case 'rw':
      case 'ff':
        setState(() => shelfIdx = clampI(shelfIdx + ((a == 'pgup' || a == 'rw') ? -5 : 5), 0, l.length - 1));
        _shelfListings();
      case 'up':
      case 'down':
        if (_shelf.length < 2) return;
        setState(() {
          final to = clampI(shelfRow + (a == 'up' ? -1 : 1), 0, _shelf.length - 1);
          if (to == shelfRow) return;
          shelfRow = to;
          _shelfStart();
        });
      case 'ok':
        setState(() => area = Area.full);
        if (ch.id != playingId) {
          _tune(ch);
          _guideTo(ch, id == '__recent' ? null : id);
        }
        if (area == Area.full) _showOsd();
      case 'fav':
        _toggleFav(ch);
      case 'back':
        setState(() => area = Area.full);
      case 'long':
      case 'menu':
        area = Area.full; // so closing the options lands back on your channel
        _openPanel('channel', ch: ch);
    }
  }

  Widget _shelfPanel() {
    final now = DateTime.now();
    const w = 244.0, h = 162.0, gap = 16.0, side = 48.0;
    final (_, _, l) = _shelf[shelfRow];
    final at = clampI(shelfIdx, 0, l.length - 1);
    final first = math.max(0, at - 3); // the next card always peeks in
    const c0 = Color(0xFF0C0C0E); // a plain dark fade: over a show nothing follows the color theme
    final here = _shelf[shelfRow];
    final down = _shelf.length > 1 && shelfRow < _shelf.length - 1 ? _shelf[shelfRow + 1].$2 : null;
    final up = shelfRow > 0 ? _shelf[shelfRow - 1].$2 : null;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: 330,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 1, end: 0),
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        builder: (context, v, child) => Transform.translate(offset: Offset(0, 330 * v), child: child),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, .26, .6, 1],
              colors: [c0.withValues(alpha: 0), c0.withValues(alpha: .84), c0.withValues(alpha: .96), c0],
            ),
          ),
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned(
              left: side,
              top: 54,
              child: Text(here.$2, style: ts(28, w: FontWeight.w700, c: Colors.white)),
            ),
            for (var i = math.max(0, first - 1); i < l.length && i < first + 6; i++)
              if (i != at) _shelfCard(l[i], i, side + (i - first) * (w + gap), w, h, false, now),
            _shelfCard(l[at], at, side + (at - first) * (w + gap), w, h, true, now),
            Positioned(
              left: side,
              bottom: 17,
              child: Row(children: [
                const Kbd('◀▶', 'Channels'),
                if (up != null) ...[const SizedBox(width: 34), Kbd('▲', up)],
                if (down != null) ...[const SizedBox(width: 34), Kbd('▼', down)],
                const SizedBox(width: 34),
                const Kbd('OK', 'Watch'),
                const SizedBox(width: 34),
                const Kbd('BACK', 'Close'),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _shelfCard(Channel ch, int i, double x, double w, double h, bool f, DateTime now) {
    return AnimatedPositioned(
      key: ValueKey('$shelfRow-${ch.id}'),
      duration: const Duration(milliseconds: 170),
      curve: Curves.easeOutCubic,
      left: x,
      top: 104,
      width: w,
      height: h,
      child: GestureDetector(
        onTap: () {
          setState(() => shelfIdx = i);
          if (f) _shelfAct('ok');
        },
        child: ShelfCard(
          app: app,
          ch: ch,
          number: _shelf[shelfRow].$1 == '__fav' ? i + 1 : ch.num,
          playing: ch.id == playingId,
          focused: f,
          now: now,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- why it closed by itself

  Widget _crashPage() {
    final c = _crash.first;
    const plain = {
      'video': ('The part that plays video stopped working', 'It took the rest of Tamé down with it.'),
      'app': ('Tamé ran into a problem of its own', ''),
      'froze': ('Tamé froze', 'It stopped answering the remote, so the box closed it.'),
      'memory': ('The box ran out of memory', 'It closed Tamé to make room.'),
      'power': ('The box said Tamé was working too hard', ''),
    };
    final (what, more) = plain[c['why']] ?? ('Tamé closed by itself', '');
    Widget line(String a, String b) => Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 250, child: Text(a, style: ts(21, w: FontWeight.w600, c: _guideLook.tag))),
            Expanded(child: Text(b, style: ts(23, w: FontWeight.w600, c: Colors.white, h: 1.25))),
          ]),
        );
    final before = [for (final x in _crash.skip(1)) '${x['when']}'].join('   ·   ');
    return Positioned.fill(
      child: DecoratedBox(
        decoration: BoxDecoration(gradient: _panelGrad),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(64, 40, 64, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Why Tamé closed by itself', style: ts(38, w: FontWeight.w800)),
            const SizedBox(height: 28),
            line('When', '${c['when']}'),
            line('What went wrong', more.isEmpty ? '$what.' : '$what. $more'),
            if (_didBefore.isNotEmpty) line('What you were doing', _didBefore),
            if (before.isNotEmpty) line('Also closed', before),
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                clipBehavior: Clip.hardEdge,
                decoration: charcoalBox(radius: 14, line: const Color(0x40FFFFFF)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('For fixing it', style: ts(16, w: FontWeight.w700, c: Colors.white)),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Text('Build $kBuild  ·  $_maker  ·  ${c['code']}\n${c['trace'] ?? ''}'.trim(),
                        overflow: TextOverflow.fade, style: ts(14.5, c: TameText.about, h: 1.32)),
                  ),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            Row(children: [
              const Kbd('BACK', 'Back to Settings'),
              const SizedBox(width: 40),
              Text('Take a picture of this page and send it.', style: ts(18, c: TameText.secondary)),
            ]),
          ]),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- Remote guide

  Widget _remoteGuide() {
    const rows = [
      ('ok', 'OK', 'Watch, again for full screen', 'Show what\'s on', 'Pause or play'),
      ('ok+', 'Hold OK', 'Channel options', 'Player options', 'Add a poster to My List'),
      ('left', '◀', 'Groups', 'Channels', 'Back 10 seconds'),
      ('right', '▶', 'Later shows', 'Last channel', 'Ahead 10 seconds'),
      ('right+', 'Hold ▶', 'Settings and Search', '', ''),
      ('updown', '▲▼', 'Move through channels', 'Next channel', 'Down: captions on or off'),
      ('back', 'BACK', 'Press twice to exit', 'Back to the guide', 'Stop and save your spot'),
      ('back+', 'Hold BACK', 'Full screen', '', ''),
    ];
    final b = _remBtn == 'up' || _remBtn == 'down' ? 'updown' : _remBtn;
    final lit = _remHeld && (b == 'ok' || b == 'right') ? '$b+' : b;
    const names = {'ok': 'OK', 'left': 'Left', 'right': 'Right', 'up': 'Up', 'down': 'Down'};
    Widget cell(String t, int flex, {TextStyle? style, bool on = false}) =>
        Expanded(flex: flex, child: Padding(padding: const EdgeInsets.only(right: 12), child: Text(t, maxLines: 2, style: style ?? ts(19, w: on ? FontWeight.w600 : FontWeight.w400, c: on ? TameText.inkOnWhite : Colors.white, h: 1.12))));
    final head = ts(16, w: FontWeight.w700, c: _guideLook.tag);
    return Positioned.fill(
      child: GestureDetector(
        onTap: () => _act('back'),
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: _panelGrad),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(56, 34, 48, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Remote guide', style: ts(38, w: FontWeight.w800)),
              const SizedBox(height: 14),
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(
                    width: 210,
                    child: Column(children: [
                      _remoteDrawing(),
                      const SizedBox(height: 14),
                      Text(
                        _remBtn.isEmpty ? 'Press a button to\nlight it up' : '${names[_remBtn]}: ${_remHeld ? 'held' : 'one press'}',
                        textAlign: TextAlign.center,
                        style: ts(17, w: FontWeight.w600, c: Colors.white, h: 1.25),
                      ),
                      const SizedBox(height: 8),
                      Text(_remLog.trim(), maxLines: 4, textAlign: TextAlign.center, style: ts(12, c: TameText.quiet, h: 1.3)),
                    ]),
                  ),
                  const SizedBox(width: 46),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 0, 8),
                        child: Row(children: [
                          const SizedBox(width: 150),
                          cell('On the guide', 11, style: head),
                          cell('In full screen', 8, style: head),
                          cell('Movies and shows', 9, style: head),
                        ]),
                      ),
                      for (final r in rows)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          height: 58,
                          margin: const EdgeInsets.only(bottom: 5),
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: r.$1 == lit ? Colors.white : const Color(0x12FFFFFF),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(children: [
                            Container(width: 9, color: r.$1 == lit ? const Color(0xFFC8551B) : null),
                            const SizedBox(width: 9),
                            SizedBox(width: 148, child: Align(alignment: Alignment.centerLeft, child: KeyCap(r.$2))),
                            cell(r.$3, 11, on: r.$1 == lit),
                            cell(r.$4, 8, on: r.$1 == lit),
                            cell(r.$5, 9, on: r.$1 == lit),
                          ]),
                        ),
                    ]),
                  ),
                ]),
              ),
              const Kbd('BACK', 'Done'),
            ]),
          ),
        ),
      ),
    );
  }

  /// Tamé's own drawing of a remote. The buttons sit where they do on the remote that came with your box.
  /// The one you press turns orange.
  Widget _remoteDrawing() {
    const ink = Color(0xFFDDE2E8);
    final shield = _maker.contains('nvidia');
    Color on(String id) => _remBtn == id ? TameText.progress : ink;
    Widget arrow(String id, IconData i, Alignment at) => Align(alignment: at, child: Icon(i, size: 44, color: on(id)));
    Widget dot(IconData i, [double d = 38]) => Container(
          width: d,
          height: d,
          decoration: const BoxDecoration(color: Color(0xFF3A3E45), shape: BoxShape.circle),
          child: Icon(i, size: d * .54, color: ink),
        );
    Widget pair(Widget a, Widget b) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [a, b]),
        );
    final ring = Container(
      width: 140,
      height: 140,
      decoration: const BoxDecoration(color: Color(0xFF3A3E45), shape: BoxShape.circle),
      child: Stack(children: [
        arrow('up', Icons.arrow_drop_up_rounded, Alignment.topCenter),
        arrow('down', Icons.arrow_drop_down_rounded, Alignment.bottomCenter),
        arrow('left', Icons.arrow_left_rounded, Alignment.centerLeft),
        arrow('right', Icons.arrow_right_rounded, Alignment.centerRight),
        Center(
          child: Container(
            width: 60,
            height: 60,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: _remBtn == 'ok' ? TameText.progress : const Color(0xFF1D2025), shape: BoxShape.circle),
            child: Text('OK', style: ts(18, w: FontWeight.w700, c: Colors.white)),
          ),
        ),
      ]),
    );
    Widget bar() => Container(height: 17, decoration: BoxDecoration(color: const Color(0xFF3A3E45), borderRadius: BorderRadius.circular(9)));
    return Container(
      width: 176,
      height: 426,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(shield ? 30 : 46),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF33373E), Color(0xFF17191D)]),
        border: Border.all(color: const Color(0x40FFFFFF)),
        boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 30, offset: Offset(0, 16))],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: shield
            ? [
                pair(dot(Icons.power_settings_new_rounded, 32), dot(Icons.menu_rounded, 32)),
                ring,
                pair(dot(Icons.arrow_back_rounded), dot(Icons.home_outlined)),
                pair(dot(Icons.fast_rewind_rounded), dot(Icons.fast_forward_rounded)),
                pair(dot(Icons.play_arrow_rounded), dot(Icons.mic_none_rounded)),
              ]
            : [
                pair(dot(Icons.power_settings_new_rounded, 32), dot(Icons.mic_none_rounded, 32)),
                ring,
                pair(dot(Icons.arrow_back_rounded), dot(Icons.home_outlined)),
                pair(dot(Icons.volume_down_rounded, 34), dot(Icons.volume_up_rounded, 34)),
                Column(children: [
                  Row(children: [Expanded(child: bar()), const SizedBox(width: 8), Expanded(child: bar())]),
                  const SizedBox(height: 8),
                  Row(children: [Expanded(child: bar()), const SizedBox(width: 8), Expanded(child: bar())]),
                ]),
              ],
      ),
    );
  }

  void _settingsAct(String a) {
    if (_barMode) return _barAct(a);
    final items = _settings;
    if (items.isEmpty) return;
    switch (a) {
      case 'up':
      case 'down':
        {
          final d = a == 'up' ? -1 : 1;
          var i = clampI(setIdx, 0, items.length - 1);
          for (var n = 0; n < items.length; n++) {
            i = (i + d + items.length) % items.length;
            if (!items[i].header) break;
          }
          setState(() => setIdx = i);
          _scrollSettings();
        }
      case 'left':
      case 'right':
      case 'ok':
        {
          final s = items[clampI(setIdx, 0, items.length - 1)];
          if (s.header || s.change == null) return;
          if (s.button && a != 'ok') return;
          if (a == 'ok' && s.open != null) return s.open!();
          s.change!(a == 'left' ? -1 : 1);
          if (_savesPages.contains(setPage)) {
            _savedTimer?.cancel();
            _saved = true;
            _savedTimer = Timer(const Duration(milliseconds: 1400), () {
              if (mounted) setState(() => _saved = false);
            });
          }
          setState(() {});
        }
      case 'back':
      case 'menu':
        if (setPage == 'pick') {
          setState(() {
            setPage = _pickFrom;
            setIdx = _pickBackIdx;
          });
          _scrollSettings();
        } else if (_pages.isNotEmpty) {
          setState(() {
            final (p, i) = _pages.removeLast();
            setPage = p;
            setIdx = i;
          });
          _scrollSettings();
        } else {
          final from = _setFrom;
          _setFrom = '';
          _closeSettings();
          _backTo(from);
        }
    }
  }

  bool _dlgStay = false; // go back to the settings page afterwards

  void _showDialog(String title, String sub, String no, String yes, VoidCallback yesAct, {int start = 0, bool stay = false}) {
    setState(() {
      _dlgFrom = area == Area.full ? Area.full : Area.guide;
      _dlgStay = stay;
      _dlgTitle = title;
      _dlgSub = sub;
      _dlgNo = no;
      _dlgYes = yes;
      _dlgYesAct = yesAct;
      area = Area.dialog;
      toast = null; // the small message makes room for the box right away
      dlgIdx = start;
    });
  }

  void _dialogAct(String a) {
    void close() {
      setState(() => area = _dlgStay ? Area.settings : _dlgFrom == Area.full && playingId != null ? Area.full : Area.guide);
      if (_dlgStay) _scrollSettings();
    }

    switch (a) {
      case 'left':
      case 'right':
        setState(() => dlgIdx = 1 - dlgIdx);
      case 'ok':
        close();
        if (dlgIdx == 1) _dlgYesAct?.call();
      case 'back':
        close();
    }
  }

  // reminder card (top-right, counts down, then switches unless cancelled)
  Channel? _remCh;
  String _remTitle = '';
  int _remTotal = 0, _remLeft = 0;
  Timer? _remTimer;
  int _remIdx = 0; // 0 = Watch now, 1 = Snooze

  void _checkReminders() {
    if (_remCh != null) return;
    final due = app.dueReminders(leadMinutes: int.tryParse(app.opt('remindlead', '1')) ?? 1);
    if (due.isEmpty) return;
    final r = due.first;
    final ch = app.byId[r['ch']];
    if (ch == null) return;
    final secsToStart = ((r['start'] as int) - DateTime.now().millisecondsSinceEpoch) ~/ 1000;
    setState(() {
      _remCh = ch;
      _remIdx = 0;
      _remTitle = '${r['title']}';
      _remTotal = secsToStart < 20 ? 20 : secsToStart;
      _remLeft = _remTotal;
    });
    _remTimer?.cancel();
    _remTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _remLeft--);
      if (_remLeft <= 0) {
        _remindGo(); // nobody answered: that's what the reminder was for
      }
    });
  }

  void _remindGo() {
    final ch = _remCh;
    _remindCancel();
    if (ch == null) return;
    _tune(ch);
    final i = list.indexWhere((c) => c.id == ch.id);
    if (i >= 0) {
      row = i;
      _fixTop();
    }
    if (area == Area.guide || area == Area.full) _goFull();
  }

  void _remindSnooze() {
    final ch = _remCh;
    final t = _remTitle;
    _remindCancel();
    if (ch == null) return;
    app.snoozeReminder(ch.id, t, 5);
    _toast("★ I'll ask again in 5 minutes");
  }

  void _remindCancel() {
    _remTimer?.cancel();
    if (mounted) setState(() => _remCh = null);
  }

  Widget _reminderCard() {
    final ch = _remCh!;
    final secs = _remLeft < 0 ? 0 : _remLeft;
    final when = secs >= 60 ? '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}' : '${secs}s';
    Widget choice(int i, String label, VoidCallback onTap) {
      final on = _remIdx == i;
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(color: on ? Colors.white : const Color(0x24FFFFFF), borderRadius: BorderRadius.circular(16)),
          child: Text(label, style: ts(14.5, w: FontWeight.w600, c: on ? TameText.inkOnWhite : Colors.white)),
        ),
      );
    }

    // a small charcoal card in the bottom right corner: the same on every color theme, away from subtitles
    return Positioned(
      bottom: 56,
      right: 26,
      width: 470,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 1, end: 0),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
        builder: (context, v, child) =>
            Transform.translate(offset: Offset(0, 30 * v), child: Opacity(opacity: 1 - v.clamp(0.0, 1.0), child: child)),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: kCharcoal,
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [BoxShadow(color: Color(0xA6000000), blurRadius: 28, offset: Offset(0, 12))],
          ),
          child: Row(children: [
            SizedBox(
              width: 50,
              height: 50,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox(
                  width: 50,
                  height: 50,
                  child: CircularProgressIndicator(
                    value: _remTotal <= 0 ? 0 : (secs / _remTotal).clamp(0.0, 1.0).toDouble(),
                    strokeWidth: 4,
                    color: TameText.progress,
                    backgroundColor: const Color(0x33FFFFFF),
                  ),
                ),
                Text(when, style: ts(13, w: FontWeight.w700, c: Colors.white)),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(_remTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(18, w: FontWeight.w700, c: Colors.white)),
                Text('${secs > 0 ? 'Coming up' : 'Starting now'}  ·  ${ch.num} ${app.nameOf(ch)}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, c: const Color(0xB3FFFFFF))),
                const SizedBox(height: 9),
                Row(children: [
                  choice(0, 'Watch now', _remindGo),
                  const SizedBox(width: 8),
                  choice(1, 'Snooze 5 min', _remindSnooze),
                  const Spacer(),
                  Text('BACK cancels', style: ts(12, c: const Color(0x99FFFFFF))),
                ]),
              ]),
            ),
            if ((ch.icon ?? '').trim().isNotEmpty) ...[
              const SizedBox(width: 12),
              Align(alignment: Alignment.topRight, child: ChannelBadge(ch: ch, w: 54, h: 36, fontSize: 14)),
            ],
          ]),
        ),
      ),
    );
  }

  void _openShow(Channel ch, Program p) {
    _optProg = p;
    _openPanel('show', ch: ch);
  }

  void _tapCell(int r, Program p) {
    if (area == Area.menu) return _closeMenu();
    if (area != Area.guide || r >= list.length) return;
    final focused = r == row ? app.progAt(list[r], cursor) : null;
    if (identical(focused, p)) return _act('ok');
    final now = DateTime.now();
    setState(() {
      row = r;
      cursor = p.start.isAfter(now) ? p.start : now;
    });
    // one click on a show that's on now starts that channel in the preview
    final ch = list[r];
    if (!p.start.isAfter(now) && ch.id != playingId) _tune(ch);
  }

  void _tapChannel(int i) {
    if (area == Area.menu) return _closeMenu();
    if (area != Area.guide || i >= list.length) return;
    final ch = list[i];
    setState(() {
      row = i;
      cursor = DateTime.now();
    });
    if (ch.id == playingId) {
      _goFull();
    } else {
      _tune(ch);
    }
  }

  // ---------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        // ignore the system back that follows a Back key we already handled
        if (didPop || DateTime.now().difference(_backKeyAt).inMilliseconds < 1500) return;
        _act('back');
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Container(
          decoration: TP.background,
          child: LayoutBuilder(builder: (context, c) {
            guideScale = const {'medium': 1.25, 'large': 1.42, 'xl': 1.6}[app.opt('guidesize', _defSize)] ?? 1.1;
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
              child: FittedBox(fit: BoxFit.fill, child: SizedBox(width: sw, height: sh, child: _stage())),
            );
          }),
        ),
      ),
    );
  }

  Widget _stage() {
    return DefaultTextStyle(
      style: ts(16),
      child: Container(
        decoration: TP.background,
        child: Stack(clipBehavior: Clip.hardEdge, children: [
          if (!_isFull) _guideBackdrop(),
          _info(),
          _brand(),
          _guide(),
          _hints(),
          _video(),
          if (area == Area.menu)
            Positioned.fill(
              // dims with the theme's own darkest color, so cocoa doesn't turn purple behind the menu
              child: IgnorePointer(child: ColoredBox(color: _guideLook.background.colors.last.withValues(alpha: .55))),
            ),
          _big(_menu()),
          if (area == Area.settings) setPage == 'remote' ? _remoteGuide() : setPage == 'crash' ? _crashPage() : _big(_settingsPanel()),
          if (area == Area.dialog) _big(_dialog()),
          if (area == Area.input) _big(_inputPanel()),
          if (area == Area.side) _shelfPanel(),
          if (list.isEmpty && (app.loading || app.error != null)) _loadingPanel(),
          if (_remCh != null) _reminderCard(),
          _toastWidget(),
        ]),
      ),
    );
  }

  // side panels use the chosen color theme instead of the old bright blue
  LinearGradient get _panelGrad {
    final g = _guideLook.background as LinearGradient;
    return LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: g.colors, stops: g.stops);
  }

  /// A solid color from the chosen theme, lightened a little (0 = the theme's own base color).
  Color _shade(double white) => Color.alphaBlend(Colors.white.withValues(alpha: white), _guideLook.base);

  TameLook get _guideLook =>
      (TameLook.byId[app.opt('guideLook', 'cocoa')] ?? TameLook.cocoa).tvCorrected(app.opt('tvcolor', _tvColorDef) == 'on' ? 1 : 0);

  // on for TV boxes; on a laptop cocoa shows its true colors (the other colors stay as before)
  String get _tvColorDef => Platform.isAndroid || app.opt('guideLook', 'cocoa') != 'cocoa' ? 'on' : 'off';

  TextStyle _guideText(double size, {
    FontWeight weight = FontWeight.w400,
    Color color = TameText.primary,
  }) => TextStyle(fontFamily: 'Inter', fontSize: size, fontWeight: weight, color: color);

  Widget _guideBackdrop() {
    return Positioned.fill(
      child: IgnorePointer(
        // painted exactly like the side panels, so the guide and the panels are the same color on the TV
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: _panelGrad),
          child: _guideLook.glow == null ? null : LookGlow(_guideLook.glow!),
        ),
      ),
    );
  }

  Widget _guideProgress(double fraction, {double width = 360}) => SizedBox(
    width: width,
    height: 10,
    child: LayoutBuilder(builder: (context, constraints) {
      const dot = 10.0;
      final value = fraction.clamp(0.0, 1.0).toDouble();
      return Stack(alignment: Alignment.centerLeft, children: [
        Positioned.fill(
          top: 3,
          bottom: 3,
          child: DecoratedBox(
            decoration: BoxDecoration(color: const Color(0xB3FFFFFF), borderRadius: BorderRadius.circular(2)),
          ),
        ),
        SizedBox(width: constraints.maxWidth * value, height: 5, child: const DecoratedBox(decoration: BoxDecoration(color: TameText.progress, borderRadius: BorderRadius.all(Radius.circular(2))))),
        Positioned(
          left: (constraints.maxWidth - dot) * value,
          child: SizedBox.square(
            dimension: dot,
            child: const DecoratedBox(decoration: BoxDecoration(color: TameText.progress, shape: BoxShape.circle)),
          ),
        ),
      ]);
    }),
  );

  Widget _info() {
    final ch = cur ?? playing;
    if (ch == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final p = app.progAt(ch, cur != null ? cursor : now);
    final onNow = p.isLiveAt(now);
    final nx = app.progAt(ch, p.end);
    // a channel without listings: its name goes in big letters, and nothing is repeated
    final noInfo = p.placeholder && p.title.startsWith('No guide');
    final live = onNow && !p.placeholder && !nothingOn(p.title);
    final meta = onNow
        ? leftText(p, now)
        : (p.start.isAfter(now) ? 'Starts in ${dur(p.start.difference(now))}' : 'Ended');
    final showNext = !identical(nx, p) && !nx.placeholder && splitTag(nx.title).$1 != splitTag(p.title).$1;
    final desc = tidyDates(p.desc);
    return Positioned(
      left: _infoLeft,
      top: 23,
      right: _previewRight + _previewWidth + 32 + _pvShift,
      height: _guideHeroHeight - 34,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          // channel line: big gold number, the channel's logo, its name, and a white tag on the one you're watching
          Text('${_numOf(ch, cur == null ? -1 : row)}', maxLines: 1, style: _guideText(32, weight: FontWeight.w700, color: TameText.gold)),
          const SizedBox(width: 13),
          if (app.opt('logos', 'on') == 'on' && (ch.icon ?? '').trim().isNotEmpty) ...[
            ChannelBadge(key: ValueKey(ch.id), ch: ch),
            const SizedBox(width: 13),
          ],
          if (!noInfo)
            Flexible(
                child: Text(app.nameOf(ch),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: _guideText(21, weight: FontWeight.w600))),
          if (ch.catchup) ...[
            const SizedBox(width: 12),
            const Icon(Icons.history_rounded, size: 22, color: TameText.secondary),
          ],
          if (ch.id == playingId) ...[SizedBox(width: noInfo ? 0 : 14), _whiteTag('Watching')],
        ]),
        const SizedBox(height: 6),
        Builder(builder: (context) {
          final (t0, _) = splitTag(p.title);
          final title = noInfo ? app.nameOf(ch) : t0;
          return Row(children: [
            Flexible(
              child: LayoutBuilder(builder: (context, box) {
                // one line when it fits; a long title gets a little smaller and wraps to two lines
                final big = _guideText(34, weight: FontWeight.w700).copyWith(height: 1.08);
                final painter = TextPainter(
                  text: TextSpan(text: title, style: big),
                  maxLines: 1,
                  textDirection: TextDirection.ltr,
                  textScaler: MediaQuery.textScalerOf(context),
                )..layout(maxWidth: box.maxWidth);
                final long = painter.didExceedMaxLines;
                painter.dispose();
                return Text(title,
                    maxLines: long ? 2 : 1, overflow: TextOverflow.ellipsis, style: long ? big.copyWith(fontSize: 27) : big);
              }),
            ),
          ]);
        }),
        const SizedBox(height: 6),
        if (noInfo)
          Text('No guide info', style: _guideText(20, color: TameText.about))
        else
          Row(children: [
            if (live) _liveBadge(),
            if (live) const SizedBox(width: 10),
            if (splitTag(p.title).$2 case final t? when !(live && t == 'LIVE')) ...[NewLabel(t), const SizedBox(width: 11)],
            Flexible(
              child: Text.rich(
                TextSpan(
                  text: fmtRange(p.start, p.end),
                  children: [TextSpan(text: '  ·  $meta', style: const TextStyle(color: TameText.secondary))],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _guideText(20, color: TP.text),
              ),
            ),
          ]),
        if (live) Padding(padding: const EdgeInsets.only(top: 11), child: _guideProgress(progress(p, now))),
        if (showNext && !noInfo)
          Padding(
            padding: const EdgeInsets.only(top: 11),
            child: Row(children: [
              _whiteTag('NEXT', like: true),
              const SizedBox(width: 10),
              Flexible(
                child: Text('${fmt(nx.start)}  ${splitTag(nx.title).$1}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: _guideText(20, color: TP.text)),
              ),
            ]),
          ),
        if (desc.isNotEmpty) ...[
          const SizedBox(height: 11),
          Flexible(
            // two lines when there's room, never half a line
            child: LayoutBuilder(builder: (context, box) {
              final lines = (box.maxHeight / (18 * 1.3)).floor().clamp(0, 2).toInt();
              if (lines == 0) return const SizedBox.shrink();
              return Text(desc,
                  maxLines: lines, overflow: TextOverflow.ellipsis, style: _guideText(18, color: TameText.about).copyWith(height: 1.3));
            }),
          ),
        ],
      ]),
    );
  }

  /// Dark letters on white: can't blend into any color theme. [like] = same size as the LIVE tag.
  Widget _whiteTag(String t, {bool like = false}) => Container(
        padding: EdgeInsets.symmetric(horizontal: like ? 7 : 10, vertical: 3),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
        child: Text(t, style: _guideText(like ? 14 : 15, weight: FontWeight.w600, color: TameText.inkOnWhite)),
      );

  Widget _liveBadge() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: TameText.live,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text('LIVE', style: _guideText(14, weight: FontWeight.w600, color: Colors.white)),
      );

  Widget _brand() {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final n = DateTime.now();
    return Positioned(
      right: _guideInset,
      top: 24,
      width: _clockWidth,
      child: Column(children: [
        // no logo here: it's in the side panel, on the intro and on the app icon
        FittedBox(fit: BoxFit.scaleDown, child: Text(fmt(n), maxLines: 1, style: _guideText(38, weight: FontWeight.w600, color: Colors.white))),
        const SizedBox(height: 2),
        Builder(builder: (context) {
          final v = cursor.isAfter(n) ? cursor : n;
          final other = v.year != n.year || v.month != n.month || v.day != n.day;
          final label = '${days[v.weekday - 1]}, ${months[v.month - 1]} ${v.day}';
          return Text(label, maxLines: 1, style: _guideText(19, color: other ? TameText.primary : TameText.about));
        }),
      ]),
    );
  }

  Widget _guide() {
    final now = DateTime.now();
    final we = win.add(Duration(minutes: winMin));
    final cats = allCats;
    final catName = tidyGroup(cats[clampI(catIdx, 0, cats.length - 1)].name);

    final rowW = <Widget>[];
    final nRows = rows;
    Widget? focusedRow;
    for (var i = top; i < list.length && i < top + nRows; i++) {
      final w = Positioned(key: ValueKey(list[i].id), left: 0, top: (i - top) * rowH, width: _guideWidth, height: rowH, child: _row(i, now, we));
      if (i == row) {
        focusedRow = w;
      } else {
        rowW.add(w);
      }
    }
    if (focusedRow != null) rowW.add(focusedRow);
    if (list.isNotEmpty) app.ensureEpg(list.skip(top).take(nRows * 2));

    final showNow = !now.isBefore(win) && now.isBefore(we);
    final nowX = kChW + now.difference(win).inSeconds / 60 * pxPerMin - 1;

    return Positioned(
      left: _guideInset,
      top: _guideTop,
      width: _guideWidth,
      height: sh - _guideTop - _guideFooterHeight,
      child: BackdropGroup(
        child: Stack(clipBehavior: Clip.none, children: [
          // header
          Positioned(
            left: 0,
            top: 0,
            width: _guideWidth,
            height: _timelineHeight,
            child: Stack(children: [
                Positioned(
                  left: 0,
                  top: 0,
                  width: kChW,
                  height: _timelineHeight,
                  child: GestureDetector(
                    onTap: () {
                      if (area == Area.guide) _openMenu();
                    },
                    child: Container(
                      color: Colors.transparent,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(children: [
                        Icon(Icons.menu_rounded, size: 22 * guideScale, color: TameText.primary),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(catName,
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: _guideText(15 * guideScale, weight: FontWeight.w600)),
                        ),
                      ]),
                    ),
                  ),
                ),
                // ruler ticks: a mark at the exact spot of each time, taller on the hour
                for (var i = 0; i < winMin ~/ 30; i++)
                  Positioned(
                    left: kChW + i * 30 * pxPerMin - 1,
                    bottom: 1,
                    width: 2,
                    height: win.add(Duration(minutes: 30 * i)).minute == 0 ? 11 : 6,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(color: Color(0x8CFFFFFF), borderRadius: BorderRadius.all(Radius.circular(1))),
                    ),
                  ),
                for (var i = 0; i < winMin ~/ 30; i++)
                  Positioned(
                    left: kChW + i * 30 * pxPerMin,
                    top: 0,
                    width: 30 * pxPerMin,
                    height: _timelineHeight,
                    child: Container(
                      padding: const EdgeInsets.only(left: 10),
                      alignment: Alignment.centerLeft,
                      child: Builder(builder: (context) {
                        final t = win.add(Duration(minutes: 30 * i));
                        final n = DateTime.now();
                        final otherDay = t.day != n.day || t.month != n.month;
                        const wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
                        final showDay = otherDay && (i == 0 || (t.hour == 0 && t.minute == 0));
                        // the current half hour is bright and bold; the rest a touch softer
                        final isNow = !n.isBefore(t) && n.isBefore(t.add(const Duration(minutes: 30)));
                        return Text(showDay ? '${wd[t.weekday - 1]} ${fmt(t)}' : fmt(t),
                            style: _guideText(15 * guideScale,
                                weight: showDay || isNow ? FontWeight.w600 : FontWeight.w400,
                                color: showDay || isNow ? TameText.primary : TameText.secondary));
                      }),
                    ),
                  ),
            ]),
          ),
          // rows
          // the now-line runs behind the show boxes, so it glows through without crossing the words
          if (showNow && list.isNotEmpty) ..._nowLineSegments(nowX, nRows),
          Positioned(
            left: 0,
            top: _timelineHeight,
            width: _guideWidth,
            height: rowH * nRows,
            child: Listener(
              onPointerSignal: (e) {
                if (e is PointerScrollEvent && area == Area.guide) _act(e.scrollDelta.dy > 0 ? 'down' : 'up');
              },
              child: GestureDetector(
                onVerticalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v.abs() < 150 || list.isEmpty || area != Area.guide) return;
                  final steps = clampI((v.abs() / 500).ceil(), 1, nRows);
                  setState(() {
                    row = clampI(row + (v < 0 ? steps : -steps), 0, list.length - 1);
                    _fixTop();
                  });
                },
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v.abs() < 150 || area != Area.guide) return;
                  final minT = floor30(DateTime.now());
                  setState(() {
                    win = win.add(Duration(minutes: v < 0 ? 60 : -60));
                    if (win.isBefore(minT)) win = minT;
                    cursor = win == minT ? DateTime.now() : win;
                  });
                },
                child: Stack(clipBehavior: Clip.none, children: rowW),
              ),
            ),
          ),
          // over the white box the line is see-through: you can follow it down and still read the name
          if (showNow && area == Area.guide && cur != null && row >= top && row < top + nRows && app.progAt(cur!, cursor).isLiveAt(now))
            Positioned(
              left: nowX - .5,
              top: _timelineHeight + (row - top) * rowH + 4,
              width: 3,
              height: rowH - 8,
              child: IgnorePointer(child: ColoredBox(color: TameText.progress.withValues(alpha: .5))),
            ),
          if (list.isEmpty && !app.loading && app.error == null)
            Positioned(
              left: kChW,
              right: 0,
              top: 140,
              child: Text(
                allCats[clampI(catIdx, 0, allCats.length - 1)].id == '__fav'
                    ? 'No favorites yet. Hold OK on a channel (or press F) to add one'
                        : allCats[clampI(catIdx, 0, allCats.length - 1)].id == '__recent'
                            ? 'Nothing here yet. Channels you watch will show up here'
                            : 'No channels in this group.',
                textAlign: TextAlign.center,
                style:gs(18, c: TP.dim2),
              ),
            ),
        ]),
      ),
    );
  }

  List<Widget> _nowLineSegments(double nowX, int nRows) {
    const c = TameText.progress;
    final n = math.min(nRows, math.max(0, list.length - top)); // stop at the last channel
    Widget seg(double y0, double y1, double alpha) => Positioned(
          left: nowX - .5,
          top: _timelineHeight + y0,
          width: 3,
          height: y1 - y0,
          child: IgnorePointer(child: ColoredBox(color: c.withValues(alpha: alpha))),
        );
    return [
      seg(-3, n * rowH, .2),
      seg(-3, 4, 1),
      for (var i = 1; i < n; i++) seg(i * rowH - 4, i * rowH + 4, 1),
      seg(n * rowH - 4, n * rowH, 1),
      // the marker on top, by the times
      Positioned(
        left: nowX - 5,
        top: _timelineHeight - 6,
        child: const IgnorePointer(
          child: SizedBox.square(dimension: 12, child: DecoratedBox(decoration: BoxDecoration(color: c, shape: BoxShape.circle))),
        ),
      ),
    ];
  }

  Widget _row(int i, DateTime now, DateTime we) {
    final ch = list[i];
    final isCur = i == row;
    final fp = isCur ? app.progAt(ch, cursor) : null;
    final cells = <Widget>[];
    Widget? fcell;
    for (final p in app.epgFor(ch)) {
      if (!p.end.isAfter(win) || !p.start.isBefore(we)) continue;
      final f = identical(fp, p);
      // a show cut down to a sliver at the edge of the time window is not drawn (it showed as a thin empty pill)
      final va = p.start.isBefore(win) ? win : p.start, vb = p.end.isAfter(we) ? we : p.end;
      final seen = vb.difference(va).inSeconds / 60 * pxPerMin;
      // the same goes for a tiny gap in the guide data, which would have nothing to say
      if (!f && seen < (p.placeholder ? 62 : 24) * guideScale) continue;
      final w = _cell(p, i, f, p.isLiveAt(now), we);
      if (f) {
        fcell = w;
      } else {
        cells.add(w);
      }
    }
    if (fcell != null) cells.add(fcell);
    return Stack(clipBehavior: Clip.none, children: [
      Positioned(left: 0, top: 0, width: kChW, height: rowH, child: _chCell(ch, i, isCur)),
      Positioned(left: kChW, top: 0, width: _guideWidth - kChW, height: rowH, child: Stack(clipBehavior: Clip.none, children: cells)),

    ]);
  }

  /// In Favorites your channels count 1, 2, 3; everywhere else they keep their own number.
  int _numOf(Channel ch, int i) => _catId == '__fav' && i >= 0 ? i + 1 : ch.num;

  Widget _chCell(Channel ch, int i, bool isCur) {
    final num = _numOf(ch, i);
    final fav = app.favs.contains(ch.id);
    final here = ch.id == playingId;
    return GestureDetector(
      onTap: () => _tapChannel(i),
      onSecondaryTap: () => _openPanel('channel', ch: ch),
      onLongPress: () => _openPanel('channel', ch: ch),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 4, 8, 4),
        child: GlassChannelCell(
          current: isCur || _moving == ch.id,
          child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
          Row(children: [
          if (app.opt('nums', 'on') == 'on') ...[
            SizedBox(
              width: 8.6 * guideScale * math.max(3, '$num'.length),
              // the number turns gold on the row you're on; the name stays white
              child: Text('$num',
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.right,
                  style: _guideText(13 * guideScale, weight: FontWeight.w600, color: isCur ? TameText.gold : TameText.quiet)),
            ),
            const SizedBox(width: 10),
          ] else
            const SizedBox(width: 10),
          // channels without a real logo get no letter box; the name uses the room instead
          if (app.opt('logos', 'on') == 'on' && (ch.icon ?? '').trim().isNotEmpty) ...[
            ChannelBadge(ch: ch, w: 44, h: 32),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(app.nameOf(ch),
                maxLines: 2, overflow: TextOverflow.ellipsis, style: _guideText(13.6 * guideScale, weight: FontWeight.w500).copyWith(height: 1.12)),
          ),
          // the shield, the clock and the play mark each have their own spot, clear of the name
          if (fav || ch.catchup || here)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (fav) FavMark(size: 16.5 * guideScale),
                if (fav && (ch.catchup || here)) SizedBox(height: 4 * guideScale),
                if (ch.catchup || here)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    if (ch.catchup) Icon(Icons.history_rounded, size: 17 * guideScale, color: TameText.primary),
                    if (ch.catchup && here) SizedBox(width: 3 * guideScale),
                    if (here) Semantics(label: 'Current playback channel', child: PlayMark(size: 19 * guideScale)),
                  ]),
              ]),
            ),
          ]),
          ]),
        ),
      ),
    );
  }

  Widget _cell(Program p, int r, bool f, bool isNow, DateTime we) {
    final a = p.start.isBefore(win) ? win : p.start;
    // a show that goes past the window runs off the edge of the screen instead of ending in a squeezed tile
    final cut = p.end.isAfter(we);
    final edge = we.add(const Duration(minutes: 8));
    final b = p.end.isAfter(edge) ? edge : p.end;
    final x = a.difference(win).inSeconds / 60 * pxPerMin;
    final w = b.difference(a).inSeconds / 60 * pxPerMin;
    final focus = f && area == Area.guide;
    final gap = (w * 0.15).clamp(0.0, 8.0).toDouble();
    final compact = !cut && w - gap < 62 * guideScale;
    final showTime = app.opt('celltimes', 'on') == 'on' && w > 25 * pxPerMin && !compact && !p.placeholder;
    final duration = p.end.difference(p.start);
    final (title, _) = splitTag(p.title);
    final label = compact
        ? (p.placeholder ? '' : (w - gap < 40 * guideScale && duration.inMinutes > 0 ? dur(duration) : title))
        : '${p.start.isBefore(win) ? '‹ ' : ''}$title';
    return Positioned(
      key: ValueKey(p),
      left: x,
      top: 0,
      width: w,
      height: rowH,
      child: GestureDetector(
        onTap: () => _tapCell(r, p),
        onSecondaryTap: () {
          if (r < list.length) _openPanel('channel', ch: list[r]);
        },
        onLongPress: () {
          if (r < list.length) _openPanel('channel', ch: list[r]);
        },
        child: Padding(
          padding: EdgeInsets.fromLTRB(0, 4, gap, 4),
          child: GlassTile(
            look: _guideLook,
            focused: focus,
            outlined: f && !focus,
            title: label,
            times: showTime ? fmtRange(p.start, p.end) : null,
            lift: 1 + math.min(0.045, 10 / w), // same small lift on short and long shows
            onNow: isNow,
            compact: compact,
            textScale: guideScale,
            leading: !compact && app.hasReminder(list[r], p)
                ? Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(Icons.alarm_rounded, size: 18 * guideScale,
                        color: focus ? TameText.onSelected : TameText.secondary),
                  )
                : null,
          ),
        ),
      ),
    );
  }

  /// The show a reminder from the action bar is for: the held show if it's later, otherwise the next one.
  Program? _remindTarget(Channel ch) {
    final now = DateTime.now();
    final base = _optProg ?? app.progAt(ch, now);
    final t = base.start.isAfter(now) ? base : app.progAt(ch, base.end);
    if (t.placeholder || !t.start.isAfter(now)) return null;
    return t;
  }

  List<(IconData, String, Color?, VoidCallback)> get _barActions {
    final ch = _optCh;
    if (ch == null) return [];
    final p = _optProg;
    final rt = _remindTarget(ch);
    final hasRem = rt != null && app.hasReminder(ch, rt);
    final fav = app.favs.contains(ch.id);
    return [
      (Icons.play_arrow_rounded, 'Watch', null, () {
        _closeSettings();
        if (ch.id != playingId) _tune(ch);
        _goFull();
      }),
      (fav ? Icons.shield_rounded : Icons.shield_outlined, fav ? 'Favorited' : 'Favorite', null, () {
        _toggleFav(ch);
        setState(() {});
      }),
      if (rt != null)
        (hasRem ? Icons.alarm_on_rounded : Icons.alarm_rounded, hasRem ? 'Reminder on' : 'Remind me', hasRem ? _guideLook.tag : null, () {
          app.toggleReminder(ch, rt);
          _closeSettings();
          _toast(hasRem ? 'Reminder cancelled' : "★ I'll remind you about ${splitTag(rt.title).$1} at ${fmt(rt.start)}");
        }),
      if (p != null && !p.placeholder) ...[
        (Icons.info_outline_rounded, 'Details', null, () {
          _barMore = true;
          _openShow(ch, p);
        }),
        (Icons.search_rounded, 'Other airings', null, () {
          final title = splitTag(p.title).$1;
          _closeSettings();
          _openInput('search', initial: title, resultsOnly: true);
          _onInputChanged(title);
        }),
      ],
      (Icons.grid_view_rounded, 'Multiview', null, () {
        _closeSettings();
        _openMulti(ch);
      }),
      if (fav && _catId == '__fav' && list.length > 1) ...[
        (Icons.swap_vert_rounded, 'Move', null, () {
          _closeSettings();
          final i = list.indexWhere((c) => c.id == ch.id);
          setState(() {
            _moving = ch.id;
            if (i >= 0) row = i;
          });
        }),
        (Icons.vertical_align_top_rounded, 'Move to top', null, () {
          _closeSettings();
          _setFavOrder([ch.id, for (final c in list) if (c.id != ch.id) c.id]);
          setState(() {
            row = 0;
            top = 0;
          });
          _toast('★ ${app.nameOf(ch)} is now number 1');
        }),
      ],
      (Icons.more_horiz_rounded, 'More', null, () {
        setState(() {
          _barMore = true;
          final items = _settings;
          final first = items.indexWhere((x) => !x.header);
          setIdx = first < 0 ? 0 : first;
        });
      }),
    ];
  }

  void _barAct(String a) {
    final acts = _barActions;
    if (acts.isEmpty) return _closeSettings();
    switch (a) {
      case 'left':
      case 'right':
        setState(() => _barIdx = (_barIdx + (a == 'left' ? -1 : 1) + acts.length) % acts.length);
      case 'ok':
        acts[clampI(_barIdx, 0, acts.length - 1)].$4();
      case 'back':
      case 'menu':
      case 'up':
        _closeSettings();
    }
  }

  /// Hold OK: a bar of big buttons slides up from the bottom; the guide moves up so the show stays in view.
  Widget _actionBar() {
    final ch = _optCh;
    final p = _optProg;
    final acts = _barActions;
    final idx = clampI(_barIdx, 0, acts.isEmpty ? 0 : acts.length - 1);
    final (title, tag) = p == null || p.placeholder ? (ch == null ? '' : app.nameOf(ch), null) : splitTag(p.title);
    return Positioned.fill(
      child: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: _closeSettings,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x730A1626), Color(0x1A0A1626), Color(0x000A1626)],
                  stops: [0, 0.6, 1],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: _barH,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 1, end: 0),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            builder: (context, v, child) => Transform.translate(offset: Offset(0, _barH * v), child: child),
            // a floating charcoal card: looks the same on every color theme
            child: Container(
              margin: const EdgeInsets.fromLTRB(22, 0, 22, 16),
              padding: const EdgeInsets.fromLTRB(26, 18, 26, 18),
              decoration: BoxDecoration(
                gradient: kCharcoal,
                borderRadius: BorderRadius.circular(22),
                boxShadow: const [BoxShadow(color: Color(0xB3000000), blurRadius: 34, offset: Offset(0, 10))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Row(children: [
                  if (ch != null && (ch.icon ?? '').trim().isNotEmpty) ...[
                    ChannelBadge(ch: ch, w: 72, h: 48, fontSize: 18),
                    const SizedBox(width: 16),
                  ],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Row(children: [
                        Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(24, w: FontWeight.w700))),
                        if (tag != null) ...[const SizedBox(width: 10), NewLabel(tag, size: 13)],
                      ]),
                      const SizedBox(height: 3),
                      if (ch != null)
                        Text(
                          p == null || p.placeholder ? 'Channel ${ch.num}' : '${ch.num}  ·  ${app.nameOf(ch)}  ·  ${fmtRange(p.start, p.end)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(15, c: const Color(0xB3FFFFFF)),
                        ),
                    ]),
                  ),
                ]),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < acts.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () {
                          setState(() => _barIdx = i);
                          acts[i].$4();
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          height: 46,
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          decoration: BoxDecoration(
                            color: i == idx ? Colors.white : const Color(0x1AFFFFFF),
                            borderRadius: BorderRadius.circular(23),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            // Favorite uses the real Tamé shield: full color when it's a favorite, faded when it isn't
                            if (acts[i].$2 == 'Favorite' || acts[i].$2 == 'Favorited')
                              FavMark(size: 24, filled: acts[i].$2 == 'Favorited')
                            else
                              Icon(acts[i].$1, size: 23, color: acts[i].$3 ?? (i == idx ? TameText.inkOnWhite : Colors.white)),
                            const SizedBox(width: 9),
                            Text(acts[i].$2, style: ts(16, w: FontWeight.w600, c: i == idx ? TameText.inkOnWhite : Colors.white)),
                          ]),
                        ),
                      ),
                    ],
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  static const double _barH = 178;

  double get _panelK => const {'medium': 1.12, 'large': 1.25, 'xl': 1.4}[app.opt('guidesize', _defSize)] ?? 1.0;

  /// Draws a panel larger, to match the Guide text size setting.
  Widget _big(Widget panel) {
    final k = _panelK;
    if (k == 1.0) return panel;
    return Positioned.fill(
      child: FittedBox(
        fit: BoxFit.fill,
        child: SizedBox(width: sw / k, height: sh / k, child: Stack(children: [panel])),
      ),
    );
  }

  Widget _hints() {
    final ch = cur;
    final full = ch != null && ch.id == playingId && app.progAt(ch, cursor).isLiveAt(DateTime.now());
    final later = cursor.isAfter(DateTime.now().add(const Duration(minutes: 1)));
    const gap = SizedBox(width: 30);
    return Positioned(
      left: 0,
      right: 0,
      bottom: 3,
      height: _guideFooterHeight,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: _guideInset),
        alignment: Alignment.centerLeft,
        child: SizedBox(
          height: 34,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(mainAxisSize: MainAxisSize.min, children: _moving != null
                ? const [Kbd('▲▼', 'Move this channel'), gap, Kbd('OK', 'Drop it here')]
                : [
                    const Kbd('◀', 'Groups'),
                    gap,
                    const Kbd('▶', 'Later shows'),
                    gap,
                    Kbd('OK', later ? 'Details' : full ? 'Full screen' : 'Watch'),
                    gap,
                    const Kbd('Hold OK', 'Options'),
                    gap,
                    const Kbd('Hold ▶', 'Settings'),
                    gap,
                    Kbd('BACK', later ? 'Back to now' : _lost ? 'My channel' : 'Exit'),
                  ]),
          ),
        ),
      ),
    );
  }

  Widget _video() {
    final full = _isFull;
    final ch = playing;
    // no "Tuning in" screen: while a channel connects the screen just stays dark; the card only shows a problem
    final showStripes = ch != null && playError != null;
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      left: full ? 0 : sw - _previewRight - _previewWidth - _pvShift,
      top: full ? 0 : 18,
      width: full ? sw : _previewWidth,
      height: full ? sh : _previewHeight,
      child: GestureDetector(
        onTap: () {
          if (area == Area.guide) {
            _goFull();
          } else if (area == Area.full) {
            _act('ok');
          } else if (area == Area.menu) {
            _closeMenu();
          }
        },
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(full ? 0 : 18),
            border: full ? null : Border.all(color: const Color(0x32FFFFFF)),
            boxShadow: full
                ? null
                : const [BoxShadow(color: Color(0x65000000), blurRadius: 27, offset: Offset(0, 12))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(full ? 0 : 17),
            child: Stack(fit: StackFit.expand, children: [
              Transform.scale(
                // "Zoom" hides black bars that are built into widescreen movies
                scale: (full || _pickingFull ? app.opt('fsfit', 'fit') == 'movie' : app.opt('pvfit', 'fill') == 'zoom') ? 1.34 : 1,
                child: Video(
                  key: ObjectKey(vc),
                  controller: vc,
                  controls: NoVideoControls,
                  fill: Colors.black,
                  subtitleViewConfiguration: captionLook(app.opt('capsize', 'l')),
                  fit: full || _pickingFull
                      ? const {'fill': BoxFit.cover, 'movie': BoxFit.cover, 'stretch': BoxFit.fill}[app.opt('fsfit', 'fit')] ?? BoxFit.contain
                      : (app.opt('pvfit', 'fill') == 'fit' ? BoxFit.contain : BoxFit.cover),
                ),
              ),
              if (ch == null)
                Center(
                  child: Text('Press OK on a show to start watching',
                      textAlign: TextAlign.center, style: ts(18, c: const Color(0xFF8DA0B5))),
                ),
              if (showStripes)
                AnimatedBuilder(
                  animation: stripes,
                  builder: (context, _) => CustomPaint(
                    painter: StripesPainter(
                      stripes.value,
                      _guideLook.background.colors.first,
                      _guideLook.background.colors.last,
                      app.nameOf(ch!),
                      playError ?? (paused ? 'Paused' : 'Tuning in…'),
                    ),
                  ),
                ),
              if (paused)
                Center(
                  child: Container(
                    width: full ? 120 : 70,
                    height: full ? 120 : 70,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: Color(0xA6050C16), shape: BoxShape.circle),
                    child: Icon(Icons.pause_rounded, size: full ? 76 : 44, color: Colors.white),
                  ),
                ),
              if (!full && ch != null && playError == null) _previewLabel(ch),
              if (full && osd) _osd(),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _previewLabel(Channel ch) {
    final p = app.progAt(ch, DateTime.now());
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 44, 14, 11),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [Color(0xD9050C16), Color(0x80050C16), Color(0x00050C16)],
              stops: [0, 0.5, 1],
            ),
          ),
          // "Now playing" in soft gold over a dark fade, channel and show in white under it (no boxes)
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              // still speaker: a line through it when the app's sound is off
              StreamBuilder<double>(
                stream: player.stream.volume,
                initialData: player.state.volume,
                builder: (context, v) => Icon((v.data ?? 100) <= 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    size: 18, color: _guideLook.accent),
              ),
              const SizedBox(width: 6),
              Text('Now playing', style: ts(14, w: FontWeight.w500, c: _guideLook.accent)),
            ]),
            const SizedBox(height: 4),
            Text(
              p.placeholder ? '${ch.num}  ·  ${app.nameOf(ch)}' : '${ch.num}  ·  ${app.nameOf(ch)}  ·  ${splitTag(p.title).$1}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ts(15, w: FontWeight.w500, c: Colors.white),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _osd() {
    final ch = playing;
    if (ch == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final p = app.progAt(ch, now);
    final nx = app.progAt(ch, p.end);
    final noInfo = p.placeholder;
    final live = p.isLiveAt(now) && !p.placeholder && !nothingOn(p.title);
    final desc = noInfo ? '' : tidyDates(p.desc);
    final prev = _prevCh;
    final tag = splitTag(p.title).$2;
    const inside = 48.0;
    return Positioned.fill(
      child: Stack(children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 150,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x99000000), Color(0x00000000)]),
            ),
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 28, inside, 0),
                child: Text(fmt(now), style: ts(27, w: FontWeight.w500, c: Colors.white)),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(inside, 96, inside, 0),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0, .32, .62, 1],
                colors: [Color(0x000C0C0E), Color(0xD90C0C0E), Color(0xF20C0C0E), Color(0xFF0C0C0E)],
              ),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 5), child: ChannelBadge(ch: ch, w: 126, h: 82, fontSize: 32)),
                const SizedBox(width: 27),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      Text('${ch.num}', style: ts(21, w: FontWeight.w700, c: TameText.gold)),
                      const SizedBox(width: 10),
                      if (!noInfo) Flexible(child: Text(app.nameOf(ch), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(21, c: TameText.about))),
                      if (app.favs.contains(ch.id)) const Padding(padding: EdgeInsets.only(left: 9), child: FavMark(size: 21)),
                    ]),
                    Text(noInfo ? app.nameOf(ch) : splitTag(p.title).$1,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(38, w: FontWeight.w700, c: Colors.white, h: 1.25)),
                    const SizedBox(height: 7),
                    if (noInfo)
                      Text('No guide info', style: ts(21, c: TameText.about))
                    else
                      Row(children: [
                        if (live) ...[_liveBadge(), const SizedBox(width: 9)],
                        if (tag != null && !(live && tag == 'LIVE')) ...[NewLabel(tag), const SizedBox(width: 13)],
                        Text('${fmtRange(p.start, p.end)}  ·  ${leftText(p, now)}', style: ts(21, c: Colors.white)),
                      ]),
                    if (desc.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10, right: 90),
                        child: Text(desc, maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(19.5, c: TameText.about, h: 1.32)),
                      ),
                    if (!noInfo)
                      Padding(padding: const EdgeInsets.only(top: 12), child: _guideProgress(progress(p, now), width: double.infinity)),
                    if (!noInfo && !identical(nx, p) && !nx.placeholder && nx.title != p.title)
                      Padding(
                        padding: const EdgeInsets.only(top: 11),
                        child: Row(children: [
                          _whiteTag('NEXT', like: true),
                          const SizedBox(width: 11),
                          Flexible(
                            child: Text('${fmt(nx.start)}  ${splitTag(nx.title).$1}',
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(21, c: Colors.white)),
                          ),
                        ]),
                      ),
                    if (paused)
                      Padding(
                        padding: const EdgeInsets.only(top: 9),
                        child: Text('Paused. Press Play to keep watching.', style: ts(19, w: FontWeight.w700, c: TameText.progress)),
                      ),
                  ]),
                ),
              ]),
              const SizedBox(height: 18),
              const SizedBox(width: double.infinity, height: 1.4, child: ColoredBox(color: Color(0x38FFFFFF))),
              SizedBox(
                height: 74,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Kbd('◀', 'Channels'),
                    const SizedBox(width: 38),
                    if (prev != null) ...[
                      const Kbd('▶', 'Last channel'),
                      const SizedBox(width: 11),
                      ChannelBadge(ch: prev, w: 46, h: 30, fontSize: 12),
                      const SizedBox(width: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Text(app.nameOf(prev), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(20.5, w: FontWeight.w500, c: Colors.white)),
                      ),
                      const SizedBox(width: 38),
                    ],
                    const Kbd('OK', 'Options'),
                    const SizedBox(width: 38),
                    const Kbd('BACK', 'Guide'),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _menu() {
    final items = _menuItems;
    final open = area == Area.menu;
    final cats = allCats;
    final dotId = playingId == null ? '' : _playCat;
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      left: open ? 0 : -440,
      top: 0,
      bottom: 0,
      width: 410,
      child: Container(
        decoration: BoxDecoration(
          gradient: _panelGrad,
          border: Border(right: BorderSide(color: Color(0x29C9D2DC))),
        ),
        padding: const EdgeInsets.only(top: 22, bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SilverPlate(
                padding: EdgeInsets.fromLTRB(11, 7, 16, 7),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Image(image: AssetImage('assets/logo.png'), width: 29, filterQuality: FilterQuality.medium),
                  SizedBox(width: 9),
                  Wordmark(size: 17, onWhite: true),
                ]),
              ),
              const SizedBox(height: 20),
              Text(app.acc?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(16, w: FontWeight.w600, c: const Color(0xA6FFFFFF))),
            ]),
          ),
          Expanded(
            child: SoftEdges(child: ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 14),
              controller: _menuScroll.list,
              itemCount: items.length,
              itemExtent: 54,
              itemBuilder: (context, k) {
                final m = items[k];
                final focused = open && k == menuIdx;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setState(() => menuIdx = k);
                    _act('ok');
                  },
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: focused ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(children: [
                      if (m.icon != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: Icon(m.icon, size: 24, color: focused ? TP.ink : const Color(0xFFAAB3BE)), // soft silver, so the words lead
                        ),
                      if (m.kind == 'cat')
                        SizedBox(
                          width: 36, // the same room as the pictures above, so every name lines up
                          // the same play mark as the guide; darker on the white bar so it still shows
                          child: cats[m.cat].id == dotId
                              ? Align(alignment: Alignment.centerLeft, child: PlayMark(size: 23, color: focused ? const Color(0xFFC8551B) : TameText.gold))
                              : null,
                        ),
                      Expanded(
                        child: Text(
                          m.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: ts(20, w: FontWeight.w500, c: focused ? TP.selText : TP.text),
                        ),
                      ),
                      if (m.kind == 'cat' && cats[m.cat].id == '__fav')
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Image.asset('assets/logo.png', width: 24, height: 24, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
                        ),
                      if (m.kind == 'cat') const SizedBox(width: 8),
                      if (m.kind == 'cat')
                        Text('${m.count}', style: ts(15.5, w: FontWeight.w400, c: focused ? TP.selSub : TameText.quiet)),
                    ]),
                  ),
                );
              },
            )),
          ),
        ]),
      ),
    );
  }

  /// Advanced settings: its own charcoal card, set apart from the list.
  Widget _setCard(_SetItem it, int i, bool on, {Key? key}) => GestureDetector(
        key: key,
        onTap: () {
          setState(() => setIdx = i);
          _act('ok');
        },
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 16, 16, 10),
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: on
              ? BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 22, offset: Offset(0, 10))])
              : charcoalBox(radius: 12, line: const Color(0x47FFFFFF)),
          child: Row(children: [
            Icon(Icons.settings_rounded, size: 25, color: on ? TameText.inkOnWhite : Colors.white),
            const SizedBox(width: 14),
            Expanded(child: Text(it.label, style: ts(19, w: FontWeight.w600, c: on ? TameText.inkOnWhite : Colors.white))),
            Icon(Icons.chevron_right_rounded, size: 28, color: on ? TameText.inkOnWhite : Colors.white),
          ]),
        ),
      );

  Widget _setRow(List<_SetItem> items, int i, int idx, {Key? key, bool tall = false}) => items[i].card
      ? _setCard(items[i], i, i == idx, key: key)
      : LiftItem(
                            key: key,
                            focused: i == idx,
                            fx: app.fx,
                            padding: EdgeInsets.symmetric(horizontal: 22, vertical: tall ? 7 : 13),
                            onTap: () {
                              setState(() => setIdx = i);
                              _act('ok');
                            },
                            child: Row(children: [
                              if (items[i].ch case final c?) ...[
                                ChannelBadge(ch: c, w: 48, h: 32, fontSize: 12),
                                const SizedBox(width: 13),
                              ],
                              Expanded(
                                flex: 2,
                                child: Text(items[i].label,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: ts(17, c: i == idx ? TP.selText : TP.text, h: tall ? 1.15 : null)),
                              ),
                              const SizedBox(width: 10),
                              if (items[i].number case final n?)
                                Container(
                                  width: 38,
                                  height: 30,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: n > 0 ? TameText.gold : null,
                                    borderRadius: BorderRadius.circular(8),
                                    border: n > 0 ? null : Border.all(color: i == idx ? const Color(0x59000000) : const Color(0x4DFFFFFF)),
                                  ),
                                  child: n > 0 ? Text('$n', style: ts(17, w: FontWeight.w700, c: TameText.inkOnWhite)) : null,
                                )
                              else if (items[i].fav != null)
                                items[i].fav!
                                    ? Image.asset('assets/logo.png', width: 24, height: 24, fit: BoxFit.contain, filterQuality: FilterQuality.medium)
                                    : Icon(Icons.shield_outlined, size: 23, color: i == idx ? const Color(0x66000000) : const Color(0x59FFFFFF))
                              else if (items[i].value.isNotEmpty && !items[i].button)
                                // a choice: every box the same size, charcoal on every color theme
                                Container(
                                  width: 124,
                                  height: 29,
                                  padding: const EdgeInsets.symmetric(horizontal: 9),
                                  alignment: Alignment.center,
                                  decoration: charcoalBox(radius: 15, edge: 1, line: const Color(0x40FFFFFF)),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(items[i].value, maxLines: 1, style: ts(15, w: FontWeight.w500, c: Colors.white)),
                                  ),
                                )
                              else if (items[i].value.isNotEmpty)
                                Expanded(
                                  flex: items[i].value.length > 14 ? 2 : 1,
                                  child: Text(
                                    items[i].value,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.right,
                                    style: ts(15, w: i == idx ? FontWeight.w600 : FontWeight.w400, c: i == idx ? TP.selSub : TameText.about),
                                  ),
                                ),
                            ]),
                          );

  static const _savesPages = {'mch', 'groups', 'hiddench', 'locks', 'favorder'};
  bool _saved = false;
  Timer? _savedTimer;

  static const _pageNames = {
    'quick': 'menu', 'main': 'Settings', 'advanced': 'Advanced settings', 'mgroups': 'groups', 'channel': 'options', 'player': 'options',
  };

  /// The bottom of every settings page: a plain sentence about the line you're on, then what OK and BACK do.
  Widget _setFoot(_SetItem? it) {
    final saves = _savesPages.contains(setPage);
    final ok = it == null || it.header || it.change == null
        ? ''
        : it.ok.isNotEmpty
            ? it.ok
            : setPage == 'pick'
                ? 'Choose'
                : setPage == 'reminders'
                    ? 'Cancel it'
                    : setPage == 'hiddench'
                        ? 'Show again'
                        : setPage == 'locks'
                            ? (it.value == 'Locked' ? 'Open' : 'Lock')
                            : setPage == 'player' && !it.button
                                ? 'Change'
                                : setPage == 'channel' || setPage == 'show' || setPage == 'player'
                                    ? 'Choose'
                                    : 'Open';
    final to = setPage == 'pick' ? _pickFrom : (_pages.isEmpty ? '' : _pages.last.$1);
    final back = to.isNotEmpty ? 'Back to ${_pageNames[to] ?? 'the list'}' : (_setFrom == 'menu' ? 'Back to menu' : 'Close');
    final help = it?.help ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      if (help.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(26, 10, 24, 12),
          child: Text(help, maxLines: 4, style: ts(14.5, c: TameText.about, h: 1.3)),
        ),
      Container(
        padding: const EdgeInsets.fromLTRB(26, 11, 20, 13),
        decoration: const BoxDecoration(color: Color(0x59000000), border: Border(top: BorderSide(color: Color(0x33FFFFFF), width: 1.2))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (saves)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(children: [
                Icon(Icons.check_circle_rounded, size: 19, color: _saved ? TameText.gold : TameText.about),
                const SizedBox(width: 8),
                Text(_saved ? 'Saved' : 'Every change is saved', style: ts(16, w: _saved ? FontWeight.w700 : FontWeight.w500, c: _saved ? TameText.gold : TameText.about)),
              ]),
            ),
          SizedBox(
            height: 30,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(children: [
                if (ok.isNotEmpty) ...[Kbd('OK', ok), const SizedBox(width: 26)],
                Kbd('BACK', back),
              ]),
            ),
          ),
        ]),
      ),
    ]);
  }

  Widget _settingsPanel() {
    final items = _settings;
    final idx = clampI(setIdx, 0, items.isEmpty ? 0 : items.length - 1);
    if (_barMode) return _actionBar();
    return Positioned.fill(
      child: Stack(children: [
        // tap the uncovered part of the screen to close
        Positioned.fill(
          child: GestureDetector(onTap: _closeSettings, child: Container(color: _picking ? const Color(0x33000000) : const Color(0x8C000000))),
        ),
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: _setPanelW,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 1, end: 0),
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            builder: (context, v, child) => Transform.translate(offset: Offset(_setPanelW * v, 0), child: child),
            child: Container(
              padding: const EdgeInsets.only(top: 26),
              decoration: BoxDecoration(
                gradient: _panelGrad,
                border: Border(left: BorderSide(color: Color(0x29C9D2DC))),
                boxShadow: [BoxShadow(color: Color(0xB3000000), blurRadius: 50, offset: Offset(-14, 0))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(30, 0, 30, 10),
                  child: Text(
                    {
                          'pick': _pickTitle,
                          'quick': 'Menu',
                          'advanced': 'Advanced settings',
                          'groups': 'Show or hide groups',
                          'favorder': 'Order my favorites',
                          'hiddench': 'Hidden channels',
                          'mgroups': _manyTitle,
                          'mch': _manyTitle,
                          'locks': 'Locked groups',
                          'channel': 'Channel options',
                          'player': 'Player options',
                          'show': 'Show details',
                          'reminders': 'My reminders',
                        }[setPage] ??
                        'Settings',
                    style: ts(26, w: FontWeight.w800),
                  ),
                ),
                Expanded(
                  child: setPage == 'mch' || setPage == 'mgroups' || setPage == 'favorder'
                      ? ListView.builder(
                          controller: _manyScroll.list,
                          itemCount: items.length,
                          itemExtent: _manyRow,
                          itemBuilder: (context, i) => Center(child: _setRow(items, i, idx, tall: true)),
                        )
                      : SingleChildScrollView(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (var i = 0; i < items.length; i++)
                        if (items[i].note && items[i].label.startsWith('Tip: '))
                          Padding(
                            padding: const EdgeInsets.fromLTRB(22, 6, 30, 8),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              const Icon(Icons.lightbulb_outline_rounded, size: 18, color: Color(0xB3F2C14E)),
                              const SizedBox(width: 8),
                              Expanded(child: Text(items[i].label.substring(5), style: ts(14, c: const Color(0x99FFFFFF), h: 1.35))),
                            ]),
                          )
                        else if (items[i].note)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(30, 4, 30, 8),
                            child: Text(items[i].label, maxLines: 6, overflow: TextOverflow.ellipsis, style: ts(16, c: TP.dim2, h: 1.4)),
                          )
                        else if (items[i].header)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(30, 16, 30, 6),
                            child: Text(items[i].label.toUpperCase(),
                                style: ts(13, w: FontWeight.w800, c: _guideLook.tag).copyWith(letterSpacing: 1.2)),
                          )
                        else
                          _setRow(items, i, idx, key: i == idx ? _setFocusKey : null),
                    ]),
                  ),
                ),
                _setFoot(items.isEmpty ? null : items[idx]),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _inputPanel() {
    const titles = {
      'search': 'Search',
      'rename': 'Rename channel',
      'pin': 'Enter your PIN',
      'setpin': 'Choose a 4-digit PIN',
    };
    final isPin = _inputMode == 'pin' || _inputMode == 'setpin';
    final hint = const {
          'search': 'Channel or show name',
          'rename': 'New name (leave empty to restore)',
        }[_inputMode] ??
        '••••';
    return Positioned.fill(
      child: Stack(children: [
        Positioned.fill(child: GestureDetector(onTap: _closeInput, child: Container(color: const Color(0x330A1626)))),
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          width: 480,
          child: Container(
            padding: const EdgeInsets.fromLTRB(0, 26, 0, 14),
            decoration: BoxDecoration(
              gradient: _panelGrad,
              border: Border(left: BorderSide(color: Color(0x736EA5FF))),
              boxShadow: [BoxShadow(color: Color(0xB3000000), blurRadius: 50, offset: Offset(-14, 0))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(30, 0, 30, 14),
                child: Text(titles[_inputMode] ?? '', style: ts(26, w: FontWeight.w800)),
              ),
              if (!_asking) Padding(
                padding: const EdgeInsets.symmetric(horizontal: 30),
                child: TextField(
                  controller: _inputCtl,
                  focusNode: _inputFocus,
                  autofocus: !_noKbd,
                  readOnly: _noKbd,
                  onTap: () {
                    if (_noKbd) setState(() => _noKbd = false);
                    _inputFocus.requestFocus();
                  },
                  obscureText: isPin,
                  maxLength: isPin ? 4 : null,
                  keyboardType: isPin ? TextInputType.number : TextInputType.text,
                  textInputAction: TextInputAction.done,
                  style: ts(20),
                  cursorColor: TP.orange,
                  onChanged: _onInputChanged,
                  onSubmitted: (_) => _submitInput(),
                  decoration: InputDecoration(
                    hintText: hint,
                    hintStyle: ts(18, c: _guideLook.about),
                    counterText: '',
                    prefixIcon: _inputMode == 'search' ? const Icon(Icons.search, color: TP.dim) : null,
                    suffixIcon: _inputMode == 'search' && _canListen
                        ? IconButton(icon: const Icon(Icons.mic_rounded, color: Colors.white), onPressed: _speak)
                        : null,
                    filled: true,
                    fillColor: _shade(.12),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: _shade(.28), width: 2),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: _guideLook.tag, width: 2),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: _asking
                    ? _askPanel()
                    : _inputMode != 'search'
                    ? const SizedBox.shrink()
                    : (_results.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.fromLTRB(30, 10, 30, 0),
                            child: Text(
                              _inputCtl.text.trim().length < 2
                                  ? 'Type at least 2 letters. Searches channel names and shows on every channel.'
                                  : (app.fullGuideLoading ? 'Still loading the full TV guide… results will appear in a moment.' : 'Nothing found.'),
                              style: ts(16, c: TP.dim2, h: 1.4),
                            ),
                          )
                        : SingleChildScrollView(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                              for (var i = 0; i < _results.length; i++)
                                LiftItem(
                                  key: i == resIdx ? _setFocusKey : null,
                                  focused: i == resIdx,
                                  fx: app.fx,
                                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                                  onTap: () => _openResult(_results[i]),
                                  child: Row(children: [
                                    ChannelBadge(ch: _results[i].ch, w: 48, h: 32, fontSize: 12),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(_results[i].title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: ts(20, w: FontWeight.w700, c: i == resIdx ? TP.selText : TP.text)),
                                        Text(_results[i].sub,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: ts(16, c: i == resIdx ? TP.selSub : _guideLook.time)),
                                      ]),
                                    ),
                                  ]),
                                ),
                            ]),
                          )),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0x14FFFFFF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0x33FFFFFF)),
                ),
                child: Wrap(spacing: 18, runSpacing: 8, children: _inputMode == 'search'
                    ? [
                        if (!_asking) const Kbd('▲▼', 'Pick'),
                        Kbd('OK', _asking ? 'Choose' : 'Watch'),
                        const Kbd('BACK', 'Close'),
                      ]
                    : const [Kbd('OK', 'Save'), Kbd('BACK', 'Cancel')]),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _askPanel() {
    Widget b(int i, IconData icon, String t, String sub) {
      final on = i == _askAt;
      final ink = on ? TameText.inkOnWhite : Colors.white;
      return GestureDetector(
        onTap: () {
          _askAt = i;
          _act('ok');
        },
        child: Container(
          height: 104,
          margin: const EdgeInsets.fromLTRB(30, 0, 30, 16),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          decoration: on
              ? BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x73000000), blurRadius: 22, offset: Offset(0, 10))])
              : charcoalBox(radius: 16, line: const Color(0x47FFFFFF)),
          child: Row(children: [
            Icon(icon, size: 42, color: on ? const Color(0xFFC8551B) : Colors.white),
            const SizedBox(width: 22),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: ts(25, w: FontWeight.w700, c: ink)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(16, c: on ? const Color(0xFF33373E) : TameText.about)),
              ]),
            ),
          ]),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 14),
      b(0, Icons.mic_rounded, _listening ? 'Listening…' : 'Say it', 'Say a channel or a show'),
      b(1, Icons.keyboard_rounded, 'Type it', 'Use the keyboard on the screen'),
      if (_heard.isNotEmpty)
        Padding(padding: const EdgeInsets.fromLTRB(32, 8, 32, 0), child: Text(_heard, style: ts(19, w: FontWeight.w500, c: Colors.white, h: 1.35))),
    ]);
  }

  Widget _dialog() => Positioned.fill(
        child: AskBox(
          title: _dlgTitle,
          sub: _dlgSub,
          no: _dlgNo,
          yes: _dlgYes,
          at: dlgIdx,
          onTap: (i) {
            setState(() => dlgIdx = i);
            _act('ok');
          },
        ),
      );

  Widget _loadingPanel() {
    final err = app.error;
    return Positioned.fill(
      child: Container(
        decoration: TP.background,
        alignment: Alignment.center,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/logo.png', width: 120),
          const SizedBox(height: 24),
          if (err == null) ...[
            const SizedBox(width: 36, height: 36, child: CircularProgressIndicator(color: TP.orange, strokeWidth: 3)),
            const SizedBox(height: 18),
            Text('Loading your channels…', style: ts(22, w: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(app.acc?.name ?? '', style: ts(16, c: TP.dim2)),
          ] else ...[
            Text('Couldn\'t load ${app.acc?.name ?? 'your channels'}', style: ts(24, w: FontWeight.w800)),
            const SizedBox(height: 10),
            SizedBox(width: 640, child: Text(err, textAlign: TextAlign.center, style: ts(17, c: TP.dim2, h: 1.4))),
            const SizedBox(height: 22),
            Row(mainAxisSize: MainAxisSize.min, children: [
              GestureDetector(
                onTap: () => app.openAccount(app.active),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                  decoration: BoxDecoration(color: TP.orange, borderRadius: BorderRadius.circular(10)),
                  child: Text('OK  Try again', style: ts(17, w: FontWeight.w700, c: const Color(0xFF111111))),
                ),
              ),
              const SizedBox(width: 14),
              GestureDetector(
                onTap: _openSettings,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                  decoration: BoxDecoration(color: TP.kbd, borderRadius: BorderRadius.circular(10)),
                  child: Text('☰  Settings', style: ts(17, w: FontWeight.w700)),
                ),
              ),
            ]),
          ],
        ]),
      ),
    );
  }

  static const _exitNote = 'Press Back again to exit';

  Widget _toastWidget() {
    final m = toast;
    final full = _isFull;
    Widget card = const SizedBox.shrink();
    if (m != null) {
      final match = RegExp(r'^(●|▶|★|❚❚|♥|♡)\s*').firstMatch(m);
      final icon = match?.group(1) ?? 'ℹ';
      final text = match == null ? m : m.substring(match.end);
      // charcoal with soft square corners, down in the corner: the same on every color theme
      card = Container(
        constraints: const BoxConstraints(maxWidth: 520),
        padding: const EdgeInsets.fromLTRB(20, 17, 26, 17),
        decoration: charcoalBox(radius: 14, line: const Color(0x40FFFFFF)).copyWith(
          boxShadow: const [BoxShadow(color: Color(0xA6000000), blurRadius: 30, offset: Offset(0, 12))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          FavMark(key: ValueKey(m), size: 38, filled: icon != '♡'),
          const SizedBox(width: 16),
          Flexible(child: Text(text, maxLines: 3, style: ts(22, w: FontWeight.w600, c: Colors.white, h: 1.25))),
        ]),
      );
    }
    if (m == _exitNote) return Positioned.fill(child: IgnorePointer(child: Center(child: card))); // right where the exit box comes up
    return Positioned(
      right: 30,
      // clear of the buttons along the bottom, wherever you are
      bottom: (_remCh != null ? 210 : 0) + (area == Area.settings ? 150 : full ? 100 : 60),
      child: IgnorePointer(
        child: SizedBox(
          child: AnimatedOpacity(
            opacity: m == null ? 0 : 1,
            duration: const Duration(milliseconds: 220),
            child: card,
          ),
        ),
      ),
    );
  }
}
