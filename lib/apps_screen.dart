import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tame_premium_look.dart';
import 'theme.dart';
import 'tv_bridge.dart';
import 'widgets.dart';

class _Want {
  final String name, store; // store = where to get it if it isn't on this box
  final RegExp label;
  _Want(this.name, this.store, String l) : label = RegExp(l, caseSensitive: false);
}

/// Your streaming apps, two rows of four. OK opens one, like the TV's home screen does.
class AppsScreen extends StatefulWidget {
  final TameLook look;
  const AppsScreen({super.key, required this.look});
  @override
  State<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends State<AppsScreen> with WidgetsBindingObserver {
  static final _want = [
    _Want('Philo', 'com.philo.philo.google', r'^philo\b'),
    _Want('YouTube', 'com.google.android.youtube.tv', r'^youtube$'),
    _Want('Paramount+', 'com.cbs.ott', r'^paramount'),
    _Want('Hulu', 'com.hulu.livingroomplus', r'^hulu\b'),
    _Want('Netflix', 'com.netflix.ninja', r'^netflix\b'),
    _Want('Peacock', 'com.peacocktv.peacockandroid', r'^peacock\b'),
    _Want('Prime Video', 'com.amazon.amazonvideo.livingroom', r'prime video'),
    _Want('Tubi', 'com.tubitv', r'^tubi\b'),
  ];

  final FocusNode _focus = FocusNode();
  final Map<int, String> _pkg = {};
  final Map<int, Uint8List> _pic = {};
  bool ready = false;
  int at = 0;
  String? note;
  DateTime _backKeyAt = DateTime(2000);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _look();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _look(); // you may have just installed one
  }

  Future<void> _look() async {
    final all = await TvBridge.apps();
    if (!mounted) return;
    setState(() {
      ready = true;
      _pkg.clear();
      for (var i = 0; i < _want.length; i++) {
        for (final a in all) {
          if (a.pkg == _want[i].store || _want[i].label.hasMatch(a.label.trim())) {
            _pkg[i] = a.pkg;
            break;
          }
        }
      }
    });
    for (final e in _pkg.entries.toList()) {
      if (_pic.containsKey(e.key)) continue;
      final b = await TvBridge.picture(e.value);
      if (!mounted) return;
      if (b != null) setState(() => _pic[e.key] = b);
    }
  }

  Future<void> _open(int i) async {
    final p = _pkg[i];
    final ok = p != null ? await TvBridge.open(p) : await TvBridge.store(_want[i].store);
    if (!ok && mounted) {
      setState(() => note = p != null ? '${_want[i].name} didn\'t open. Try again.' : '${_want[i].name} isn\'t on this device yet.');
    }
  }

  void _act(String a) {
    setState(() {
      note = null;
      switch (a) {
        case 'left':
          if (at % 4 > 0) at--;
        case 'right':
          if (at % 4 < 3) at++;
        case 'up':
          if (at >= 4) at -= 4;
        case 'down':
          if (at < 4) at += 4;
      }
    });
    if (a == 'ok') _open(at);
    if (a == 'back') Navigator.of(context).pop();
  }

  KeyEventResult _onKey(FocusNode n, KeyEvent e) {
    if (e is KeyRepeatEvent) return KeyEventResult.handled;
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    String? a;
    if (k == LogicalKeyboardKey.arrowUp) a = 'up';
    if (k == LogicalKeyboardKey.arrowDown) a = 'down';
    if (k == LogicalKeyboardKey.arrowLeft) a = 'left';
    if (k == LogicalKeyboardKey.arrowRight) a = 'right';
    if (k == LogicalKeyboardKey.select ||
        k == LogicalKeyboardKey.enter ||
        k == LogicalKeyboardKey.numpadEnter ||
        k == LogicalKeyboardKey.gameButtonA) {
      a = 'ok';
    }
    if (k == LogicalKeyboardKey.escape ||
        k == LogicalKeyboardKey.goBack ||
        k == LogicalKeyboardKey.browserBack ||
        k == LogicalKeyboardKey.gameButtonB) {
      a = 'back';
      _backKeyAt = DateTime.now();
    }
    if (a == null) return KeyEventResult.ignored;
    _act(a);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final look = widget.look;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, r) {
        // ignore the system back that follows a Back key we already handled
        if (did || DateTime.now().difference(_backKeyAt).inMilliseconds < 1500) return;
        _act('back');
      },
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: Scaffold(
          backgroundColor: look.background.colors.last,
          body: SizedBox.expand(
            child: FittedBox(
              fit: BoxFit.fill,
              child: SizedBox(
                width: 1280,
                height: 720,
                child: DefaultTextStyle(
                  style: ts(16),
                  child: Stack(children: [
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(gradient: look.background),
                        child: look.glow == null ? null : LookGlow(look.glow!),
                      ),
                    ),
                    Positioned(left: 48, top: 34, child: Text('Apps', style: ts(42, w: FontWeight.w800))),
                    Positioned(
                      right: 48,
                      top: 34,
                      child: Image.asset('assets/logo.png', width: 46, filterQuality: FilterQuality.medium),
                    ),
                    for (var i = 0; i < _want.length; i++)
                      Positioned(
                        left: 48 + (i % 4) * 300,
                        top: 124 + (i ~/ 4) * 246,
                        width: 284,
                        child: _tile(i),
                      ),
                    if (note != null) Positioned(right: 30, bottom: 24, child: CornerNote(note!)),
                    const Positioned(
                      left: 48,
                      bottom: 24,
                      child: Row(children: [
                        Kbd('OK', 'Open'),
                        SizedBox(width: 28),
                        Kbd('BACK', 'Guide'),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Wide TV pictures fill the whole tile. A square icon sits on a soft blur of its own colors.
  Widget _picture(Uint8List p) {
    final d = ByteData.sublistView(p);
    final wide = p.length > 24 && d.getUint32(16) > d.getUint32(20) * 1.4;
    if (wide) return Image.memory(p, gaplessPlayback: true, fit: BoxFit.cover, filterQuality: FilterQuality.medium);
    return Stack(fit: StackFit.expand, children: [
      Transform.scale(
        scale: 1.5,
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 26, sigmaY: 26),
          child: Image.memory(p, gaplessPlayback: true, fit: BoxFit.cover, cacheWidth: 120),
        ),
      ),
      const ColoredBox(color: Color(0x33000000)),
      Padding(
        padding: const EdgeInsets.all(22),
        child: Image.memory(p, gaplessPlayback: true, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
      ),
    ]);
  }

  Widget _tile(int i) {
    final f = at == i;
    final here = _pkg.containsKey(i);
    final pic = _pic[i];
    return GestureDetector(
      onTap: () {
        setState(() => at = i);
        _open(i);
      },
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 284,
          height: 160,
          child: Lift3D(
            focused: f,
            radius: 18,
            child: DecoratedBox(
              decoration: const BoxDecoration(gradient: kCharcoal),
              // the app's own picture from this box; its name when there isn't one
              child: pic != null
                  ? _picture(pic)
                  : Center(
                      child: Text(_want[i].name,
                          style: ts(26, w: FontWeight.w700, c: here || !ready ? Colors.white : const Color(0x99FFFFFF))),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        // the name shows under the one you're on; an app you don't have always says so
        SizedBox(
          height: 34,
          child: f || (ready && !here)
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(here || !ready ? _want[i].name : 'Get ${_want[i].name}',
                      style: ts(f ? 26 : 19, w: f ? FontWeight.w800 : FontWeight.w600, c: f ? Colors.white : TameText.about)),
                )
              : null,
        ),
      ]),
    );
  }
}
