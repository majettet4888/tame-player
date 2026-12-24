import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'state.dart';
import 'tame_premium_look.dart';
import 'theme.dart';
import 'widgets.dart';

/// One movie or episode to play, and what comes after it.
class VodPlay {
  final String url, title, subtitle, resumeKey, capKey;
  final int startAt; // seconds
  final VodPlay? Function()? next;
  final void Function()? started;
  const VodPlay(this.url, this.title, this.subtitle, this.resumeKey, {this.startAt = 0, this.capKey = '', this.next, this.started});
}

/// Full-screen player for a movie or an episode, with a progress bar and resume.
class VodPlayer extends StatefulWidget {
  final AppState app;
  final VodPlay play;
  const VodPlayer({super.key, required this.app, required this.play});

  @override
  State<VodPlayer> createState() => _VodPlayerState();
}

String hms(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  final mm = m.toString().padLeft(h > 0 ? 2 : 1, '0'), ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

class _VodPlayerState extends State<VodPlayer> with WidgetsBindingObserver {
  late VodPlay it = widget.play;
  late Player player;
  late VideoController vc;
  bool _compat = false, _gone = false;
  final FocusNode _focus = FocusNode();
  final List<StreamSubscription> _subs = [];
  Duration pos = Duration.zero, total = Duration.zero;
  bool playing = true, buffering = true, osd = true, _seeked = false;
  String? error;
  Timer? _osdTimer, _saveTimer;
  DateTime _lastBack = DateTime(2000);

  /// Tunes the engine for quick starts, then opens the title (resuming right at the saved spot).
  Future<void> _start() async {
    try {
      final d = player.platform as dynamic;
      final props = <String, String>{
        'cache': 'yes',
        'cache-pause-initial': 'no',
        'cache-pause-wait': '1',
        'demuxer-readahead-secs': '20',
        'network-timeout': '20',
        // look at less of the file before the picture starts, and jump to the nearest full picture
        'demuxer-lavf-probesize': '1000000',
        'demuxer-lavf-analyzeduration': '1',
        'hr-seek': 'no',
        'sid': 'no',
        'user-agent': widget.app.opt('ua', 'tame') == 'vlc' ? 'VLC/3.0.20 LibVLC/3.0.20' : 'TamePlayer/0.1',
        'alang': widget.app.opt('alang', 'eng,en'),
        'start': it.startAt > 5 ? '${it.startAt}' : 'none',
      };
      for (final e in props.entries) {
        try {
          await d.setProperty(e.key, e.value);
        } catch (_) {}
      }
      if (it.startAt > 5) _seeked = true;
    } catch (_) {}
    _clock
      ..reset()
      ..start();
    _openedAt = 0;
    it.started?.call();
    if (!mounted) return;
    final p = player;
    try {
      await _picReady;
      if (mounted && identical(p, player)) await p.open(Media(it.url)).timeout(const Duration(seconds: 8));
    } on TimeoutException {
      // the video engine got stuck: start over once with a new one
      if (!mounted || !identical(p, player) || _stuck) return;
      _stuck = true;
      debugPrint('tame: started a new player (movie)');
      _fresh();
    } catch (_) {}
  }

  bool _stuck = false;
  Future<void> _picReady = Future.value();

  void _fresh() {
    final old = player;
    for (final x in _subs) {
      x.cancel();
    }
    _subs.clear();
    _seeked = false;
    setState(_make);
    old.stop();
    Future.delayed(const Duration(milliseconds: 1500), old.dispose);
    _start();
  }

  final Stopwatch _clock = Stopwatch();
  int _openedAt = 0; // when the provider had sent enough to know what it is

  // ---- captions: remembered for this movie, or for the whole show
  String _note = '';
  Timer? _noteTimer;
  late bool caps = _capsFor(it);
  bool _capsFor(VodPlay p) => widget.app.opt('cap_${p.capKey}', widget.app.opt('subs', 'no') == 'auto' ? 'on' : 'off') == 'on';
  List<SubtitleTrack> get _capTracks => [for (final t in player.state.tracks.subtitle) if (t.id != 'auto' && t.id != 'no') t];

  void _applyCaps() {
    final l = _capTracks;
    if (l.isEmpty) return;
    if (!caps) {
      player.setSubtitleTrack(SubtitleTrack.no());
      return;
    }
    final want = widget.app.opt('alang', 'eng,en').split(',');
    player.setSubtitleTrack(l.firstWhere((t) => want.contains((t.language ?? '').toLowerCase()), orElse: () => l.first));
  }

  void _toggleCaps() {
    _showOsd();
    if (_capTracks.isEmpty) return _say(it.subtitle == 'Movie' ? 'This movie has no captions' : 'This episode has no captions');
    setState(() => caps = !caps);
    widget.app.setOpt('cap_${it.capKey}', caps ? 'on' : 'off');
    _applyCaps();
  }

  void _say(String t) {
    _noteTimer?.cancel();
    setState(() => _note = t);
    _noteTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _note = '');
    });
  }

  // ---- the next episode: the button fills up slowly, then it plays
  VodPlay? _next;
  bool _nextSeen = false; // asked for, once per episode
  bool _nextOff = false; // you chose to keep watching this one
  double _fill = 0;
  int _nextIdx = 0;
  Timer? _fillTimer;

  void _nextSoon() {
    if (_nextSeen || it.next == null || total < const Duration(minutes: 3) || total - pos > const Duration(seconds: 25)) return;
    _nextSeen = true;
    _next = it.next!();
    if (_next == null) return;
    _fill = 0;
    _nextIdx = 0;
    _fillTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted || !playing) return;
      setState(() => _fill += .1 / 12);
      if (_fill >= 1) _goNext();
    });
    setState(() => osd = false);
  }

  void _endNext() {
    _fillTimer?.cancel();
    setState(() => _next = null);
  }

  void _goNext() {
    final n = _next ?? it.next?.call();
    _fillTimer?.cancel();
    if (n == null) return;
    widget.app.setVodPos(it.resumeKey, 0); // this one is finished
    setState(() {
      it = n;
      _next = null;
      _nextSeen = false;
      _nextOff = false;
      _target = null;
      pos = total = Duration.zero;
      buffering = true;
      error = null;
      _seeked = false;
      caps = _capsFor(n);
    });
    _start();
    _showOsd();
  }

  void _make() {
    player = Player(configuration: const PlayerConfiguration(bufferSize: 64 * 1024 * 1024));
    vc = VideoController(player, configuration: videoConfig(compat: _compat));
    final (w0, h0) = sizeFrom(widget.app.opt('vodsize', '1920x1080'));
    _picReady = readyPicture(player, vc, w: w0, h: h0);
    _subs.add(player.stream.position.listen((p) {
      if (!mounted) return;
      final to = _target;
      if (to != null) {
        // keep showing where you jumped to until the picture gets there
        if (_seekTimer != null || ((p - to).inSeconds.abs() > 12 && DateTime.now().difference(_sentAt).inSeconds < 6)) return;
        _target = null;
      }
      setState(() => pos = p);
      _nextSoon();
    }));
    _subs.add(player.stream.duration.listen((d) {
      if (!mounted) return;
      if (_openedAt == 0 && d > Duration.zero) _openedAt = _clock.elapsedMilliseconds;
      setState(() => total = d);
      if (!_seeked && d > Duration.zero && it.startAt > 5 && pos < const Duration(seconds: 3)) {
        _seeked = true;
        player.seek(Duration(seconds: it.startAt));
      }
    }));
    _subs.add(player.stream.tracks.listen((_) => _applyCaps()));
    _subs.add(player.stream.width.listen((w) {
      if ((w ?? 0) <= 0 || !_clock.isRunning) return;
      _clock.stop();
      Future.delayed(const Duration(seconds: 2), () {
        final s = '${player.state.width}x${player.state.height}';
        if (mounted && (player.state.height ?? 0) > 0) widget.app.setOpt('vodsize', s);
      });
      String s(int ms) => (ms / 1000).toStringAsFixed(1);
      widget.app.setOpt('vodtime', '${s(_clock.elapsedMilliseconds)} s, ${s(_openedAt)} s of it waiting on your provider');
    }));
    _subs.add(player.stream.playing.listen((p) {
      if (mounted) setState(() => playing = p);
    }));
    _subs.add(player.stream.buffering.listen((b) {
      if (mounted) setState(() => buffering = b);
    }));
    _subs.add(player.stream.error.listen((e) {
      _failed();
    }));
    _subs.add(player.stream.completed.listen((done) {
      if (done) {
        widget.app.setVodPos(it.resumeKey, 0);
        if (!mounted) return;
        if (!_nextOff && it.next?.call() != null) return _goNext();
        Navigator.of(context).maybePop();
      }
    }));
  }

  /// It wouldn't start: try once more the backup way before giving up.
  void _failed() {
    if (!mounted || _gone || pos > Duration.zero) return;
    if (_compat) {
      setState(() => error = 'This title won\'t play right now. Try again later.');
      return;
    }
    _compat = true;
    _fresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // another app came to the front: pause here and keep the spot
    if (s == AppLifecycleState.paused) {
      _save();
      player.pause();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _make();
    _start();
    _saveTimer = Timer.periodic(const Duration(seconds: 10), (_) => _save());
    _showOsd();
  }

  void _save() {
    final t = total.inSeconds, p = pos.inSeconds;
    if (t <= 0) return;
    // finished (last 3%) → start over next time
    widget.app.setVodPos(it.resumeKey, p > t * 0.97 ? 0 : p);
  }

  @override
  void dispose() {
    _gone = true;
    WidgetsBinding.instance.removeObserver(this);
    _save();
    for (final s in _subs) {
      s.cancel();
    }
    _osdTimer?.cancel();
    _noteTimer?.cancel();
    _fillTimer?.cancel();
    _seekTimer?.cancel();
    _saveTimer?.cancel();
    _focus.dispose();
    player.dispose();
    super.dispose();
  }

  void _showOsd() {
    setState(() => osd = true);
    _osdTimer?.cancel();
    _osdTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && playing) setState(() => osd = false);
    });
  }

  // ---- jumping: presses add up, and it loads once when you stop. Holding the button goes faster and faster.
  Duration? _target;
  Timer? _seekTimer;
  DateTime _sentAt = DateTime(2000), _holdFrom = DateTime(2000);

  void _seekBy(int seconds) {
    var t = (_target ?? pos) + Duration(seconds: seconds);
    if (t < Duration.zero) t = Duration.zero;
    if (total > Duration.zero && t > total) t = total - const Duration(seconds: 1);
    _target = t;
    setState(() => pos = t);
    _seekTimer?.cancel();
    _seekTimer = Timer(const Duration(milliseconds: 550), () {
      _seekTimer = null;
      _sentAt = DateTime.now();
      if (mounted && _target != null) player.seek(_target!);
    });
    _showOsd();
  }

  int _step(KeyEvent e) {
    if (e is KeyDownEvent) {
      _holdFrom = DateTime.now();
      return 10;
    }
    final ms = DateTime.now().difference(_holdFrom).inMilliseconds;
    return ms < 1500 ? 10 : ms < 4000 ? 20 : 40;
  }

  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final ok = k == LogicalKeyboardKey.select || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter || k == LogicalKeyboardKey.gameButtonA;
    if (_next != null && !osd) {
      // the Next Episode buttons are up
      if (k == LogicalKeyboardKey.arrowLeft || k == LogicalKeyboardKey.arrowRight) {
        setState(() => _nextIdx = k == LogicalKeyboardKey.arrowLeft ? 0 : 1);
        return KeyEventResult.handled;
      }
      if (ok && e is KeyDownEvent) {
        if (_nextIdx == 0) {
          _goNext();
        } else {
          _nextOff = true;
          _endNext();
        }
        return KeyEventResult.handled;
      }
    }
    if (k == LogicalKeyboardKey.arrowDown) {
      if (e is KeyDownEvent) _toggleCaps();
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _seekBy(-_step(e));
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _seekBy(_step(e));
    } else if (k == LogicalKeyboardKey.mediaRewind || k == LogicalKeyboardKey.comma) {
      _seekBy(-30);
    } else if (k == LogicalKeyboardKey.mediaFastForward || k == LogicalKeyboardKey.period) {
      _seekBy(30);
    } else if (e is KeyRepeatEvent) {
      return KeyEventResult.handled;
    } else if (ok ||
        k == LogicalKeyboardKey.space ||
        k == LogicalKeyboardKey.mediaPlayPause ||
        k == LogicalKeyboardKey.mediaPlay ||
        k == LogicalKeyboardKey.mediaPause ||
        k == LogicalKeyboardKey.keyP) {
      player.playOrPause();
      _showOsd();
    } else if (k == LogicalKeyboardKey.arrowUp) {
      _showOsd();
    } else if (k == LogicalKeyboardKey.escape ||
        k == LogicalKeyboardKey.goBack ||
        k == LogicalKeyboardKey.browserBack ||
        k == LogicalKeyboardKey.backspace) {
      _back();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _back() {
    final now = DateTime.now();
    if (now.difference(_lastBack).inMilliseconds < 300) return;
    _lastBack = now;
    _save(); // before the page behind shows, so Resume is there right away
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final frac = total.inMilliseconds > 0 ? pos.inMilliseconds / total.inMilliseconds : 0.0;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          onTap: () {
            player.playOrPause();
            _showOsd();
          },
          child: Stack(fit: StackFit.expand, children: [
            Video(
              key: ObjectKey(vc),
              controller: vc,
              controls: NoVideoControls,
              fill: Colors.black,
              subtitleViewConfiguration: captionLook(widget.app.opt('capsize', 'l'), lift: osd || !playing ? 175 : 0), // up out of the way of the time bar
            ),
            if (buffering && error == null)
              const Center(child: SizedBox(width: 48, height: 48, child: CircularProgressIndicator(color: TP.orange, strokeWidth: 3))),
            if (error != null)
              Center(child: Text(error!, textAlign: TextAlign.center, style: ts(22, w: FontWeight.w700))),
            if (!playing && error == null)
              Center(
                child: Container(
                  width: 110,
                  height: 110,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: Color(0xA6050C16), shape: BoxShape.circle),
                  child: const Icon(Icons.pause_rounded, size: 70, color: Colors.white),
                ),
              ),
            if (_next != null && !osd) _nextCard(),
            if (_note.isNotEmpty) Positioned(right: 30, top: 30, child: CornerNote(_note)),
            AnimatedOpacity(
              opacity: osd || !playing ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(48, 80, 48, 36),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Color(0xF50C0C0E), Color(0x000C0C0E)],
                    ),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (it.subtitle.isNotEmpty) Text(it.subtitle, style: ts(18, c: TP.dim2)),
                    Text(it.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(32, w: FontWeight.w800)),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, c) => GestureDetector(
                        onTapDown: (d) {
                          if (total > Duration.zero) {
                            player.seek(total * (d.localPosition.dx / c.maxWidth).clamp(0.0, 1.0).toDouble());
                          }
                        },
                        child: Container(color: Colors.transparent, padding: const EdgeInsets.symmetric(vertical: 6), child: progressBar(c.maxWidth, frac)),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text(hms(pos), style: ts(19, w: FontWeight.w600, c: Colors.white)),
                      Text(total > Duration.zero ? '-${hms(total - pos)}' : '', style: ts(19, w: FontWeight.w600, c: Colors.white)),
                    ]),
                    const SizedBox(height: 14),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Kbd('◀', 'Back 10 seconds'),
                        const SizedBox(width: 30),
                        const Kbd('▶', 'Ahead 10 seconds'),
                        const SizedBox(width: 30),
                        Kbd('OK', playing ? 'Pause' : 'Play'),
                        const SizedBox(width: 30),
                        Kbd('▼', _capTracks.isEmpty ? 'No captions' : (caps ? 'Captions off' : 'Captions on')),
                        const SizedBox(width: 30),
                        const Kbd('BACK', 'Stop and save your spot'),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  /// "Next Episode" fills up from the left, then plays by itself. The other button lets this one finish.
  Widget _nextCard() {
    Widget btn(int i, String label, {double fill = 0}) {
      final on = _nextIdx == i;
      return GestureDetector(
        onTap: () {
          if (i == 0) return _goNext();
          _nextOff = true;
          _endNext();
        },
        child: Container(
          height: 54,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: on ? Colors.white : const Color(0xFF3A3E45),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: on ? Colors.white : const Color(0x6BFFFFFF), width: 1.6),
          ),
          child: Stack(children: [
            if (fill > 0)
              Positioned.fill(
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: fill.clamp(0.0, 1.0).toDouble(),
                  child: ColoredBox(color: on ? const Color(0xFFF7A878) : const Color(0x99F4752A)),
                ),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 26),
              child: Center(
                widthFactor: 1,
                child: Text(label, style: ts(21, w: FontWeight.w700, c: on ? TameText.inkOnWhite : Colors.white)),
              ),
            ),
          ]),
        ),
      );
    }

    return Positioned(
      right: 48,
      bottom: 48,
      child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
        Text(_next!.title,
            style: ts(21, w: FontWeight.w600, c: Colors.white).copyWith(shadows: const [Shadow(color: Color(0xE6000000), blurRadius: 8)])),
        const SizedBox(height: 12),
        Row(children: [btn(0, 'Next Episode', fill: _fill), const SizedBox(width: 14), btn(1, 'Keep watching')]),
      ]),
    );
  }
}
