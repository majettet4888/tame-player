import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_screen.dart';
import 'login_screen.dart';
import 'state.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  final app = AppState();
  runApp(TameApp(app: app));
  await app.load();
}

class TameApp extends StatelessWidget {
  final AppState app;
  const TameApp({super.key, required this.app});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Tame Player',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: const ColorScheme.dark(primary: TP.orange, surface: TP.panel),
        scaffoldBackgroundColor: TP.bgBot,
        fontFamily: 'Roboto',
      ),
      home: IntroGate(
        app: app,
        child: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          if (!app.ready) {
            return Container(
              decoration: TP.background,
              alignment: Alignment.center,
              child: Image.asset('assets/logo.png', width: 140),
            );
          }
          return app.acc == null ? LoginScreen(app: app) : LiveScreen(app: app);
        },
        ),
      ),
    );
  }
}

/// Becomes true when the intro has finished (the guide waits for it before playing a channel).
final introDone = ValueNotifier<bool>(false);

double _c01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

/// The opening: soft orange and blue lights drift behind the logo, the logo pops in,
/// the name fades in, it waits until the channels are ready, then the logo pulses once and fades before the guide shows.
class IntroGate extends StatefulWidget {
  final Widget child;
  final AppState app;
  const IntroGate({super.key, required this.child, required this.app});

  @override
  State<IntroGate> createState() => _IntroGateState();
}

class _IntroGateState extends State<IntroGate> with TickerProviderStateMixin {
  // 0 → 0.7 : lights, logo pop, name (about 3.5 s)   ·   0.7 → 1 : one pulse, then it fades
  late final AnimationController c;
  late final AnimationController lights;
  bool done = false;
  Player? _sound;

  @override
  void initState() {
    super.initState();
    c = AnimationController(vsync: this, duration: const Duration(milliseconds: 8000));
    lights = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
    _run();
    _playSound();
  }

  Future<void> _run() async {
    await c.animateTo(0.86);
    // wait on the logo only briefly for the channels; the guide shows its own loading after that
    final until = DateTime.now().add(const Duration(seconds: 2));
    while (mounted && (!widget.app.ready || widget.app.loading) && DateTime.now().isBefore(until)) {
      await Future.delayed(const Duration(milliseconds: 150));
    }
    if (!mounted) return;
    await c.animateTo(0.92); // the logo leaves
    await Future.delayed(const Duration(milliseconds: 160)); // an empty silver screen, even on a slow box
    if (!mounted) return;
    await c.animateTo(1); // and only then the guide shows
    introDone.value = true;
    if (mounted) setState(() => done = true);
    lights.stop();
  }

  Future<void> _playSound() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var which = prefs.getString('opt_introsound') ?? 'cinematic';
      if (which == 'off') return;
      if (which != 'streaming') which = 'cinematic';
      final p = Player();
      _sound = p;
      await p.setVolume(80);
      await p.open(Media('asset:///assets/intro_$which.wav'));
      Future.delayed(const Duration(seconds: 6), () {
        p.dispose();
        if (identical(_sound, p)) _sound = null;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    c.dispose();
    lights.dispose();
    super.dispose();
  }

  Widget _glow(Color color, double size, Offset at, double strength) => Positioned(
        left: at.dx - size / 2,
        top: at.dy - size / 2,
        width: size,
        height: size,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [
              color.withAlpha((strength * 200).round().clamp(0, 255)),
              color.withAlpha((strength * 70).round().clamp(0, 255)),
              color.withAlpha(0),
            ], stops: const [0, 0.4, 1]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      widget.child,
      if (!done)
        Positioned.fill(
          child: AnimatedBuilder(
            animation: Listenable.merge([c, lights]),
            builder: (context, _) {
              final t = c.value;
              final l = lights.value * 2 * math.pi;
              // brushed silver stage, the logo rises out of a blur, a line opens, light sweeps across,
              // one soft pulse, the logo fades away completely, and only then the guide fades in
              final inT = Curves.easeOut.transform(_c01(t / 0.1));
              final pop = Curves.easeOutCubic.transform(_c01((t - 0.05) / 0.12));
              final blur = 18 * (1 - pop);
              final lineIn = Curves.easeOutCubic.transform(_c01((t - 0.15) / 0.1));
              final nameIn = Curves.easeOut.transform(_c01((t - 0.18) / 0.08));
              final sweep = _c01((t - 0.28) / 0.16); // light passes across the logo and name
              final sweep2 = _c01((t - 0.5) / 0.16);
              final beat = math.sin(math.pi * Curves.easeInOut.transform(_c01((t - 0.7) / 0.14)));
              final gone = Curves.easeInOut.transform(_c01((t - 0.86) / 0.06));
              final out = Curves.easeInOut.transform(_c01((t - 0.925) / 0.075));
              final scale = 0.82 + 0.18 * pop + 0.07 * beat;
              final s = sweep2 > 0 ? sweep2 : sweep;
              Widget sheen(Widget child) => ShaderMask(
                    blendMode: BlendMode.srcATop,
                    shaderCallback: (r) => LinearGradient(
                      begin: Alignment(-1 + 4 * s - 1.5, -0.4),
                      end: Alignment(-1 + 4 * s - 0.5, 0.4),
                      colors: const [Color(0x00FFFFFF), Color(0xB3FFFFFF), Color(0x00FFFFFF)],
                      stops: const [0, 0.5, 1],
                    ).createShader(r),
                    child: child,
                  );
              return IgnorePointer(
                child: Opacity(
                  opacity: 1 - out,
                  child: LayoutBuilder(builder: (context, box) {
                    final cx = box.maxWidth / 2, cy = box.maxHeight / 2 - 40;
                    final r = math.min(box.maxWidth, box.maxHeight);
                    final strength = inT * (0.85 + 0.15 * math.sin(l * 2));
                    return Container(
                      decoration: const BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0, -0.15),
                          radius: 1.15,
                          colors: [Color(0xFFDDE2E6), Color(0xFFB3BCC5), Color(0xFF737E8A)],
                          stops: [0, 0.5, 1],
                        ),
                      ),
                      child: Stack(children: [
                        // slow rays turning behind the logo
                        Positioned.fill(
                          child: Opacity(
                            opacity: 0.22 * inT,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: SweepGradient(
                                  center: Alignment(0, (cy / box.maxHeight) * 2 - 1),
                                  transform: GradientRotation(l / 3),
                                  colors: const [
                                    Color(0x00FFFFFF), Color(0xCCFFFFFF), Color(0x00FFFFFF), Color(0x99FFFFFF),
                                    Color(0x00FFFFFF), Color(0xCCFFFFFF), Color(0x00FFFFFF), Color(0x99FFFFFF), Color(0x00FFFFFF),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        // soft white light behind the logo
                        if (gone < 1) _glow(Colors.white, r * 1.1, Offset(cx + r * 0.05 * math.cos(l), cy - 20), strength * 0.9 * pop),
                        if (gone < 1) Center(
                          // the logo and name fill most of the screen, whatever its size
                          child: SizedBox(
                            height: box.maxHeight * .82,
                            child: FittedBox(child: Column(mainAxisSize: MainAxisSize.min, children: [
                              Opacity(
                                opacity: pop * (1 - gone),
                                child: Transform.scale(
                                  scale: scale,
                                  child: ImageFiltered(
                                    imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                                    child: Container(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(48),
                                        boxShadow: [
                                          const BoxShadow(color: Color(0x4D1B2430), blurRadius: 44, offset: Offset(0, 22)),
                                        ],
                                      ),
                                      child: sheen(Image.asset('assets/logo.png', width: 210)),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 26),
                              Opacity(
                                opacity: nameIn * (1 - gone),
                                child: Transform.translate(
                                  offset: Offset(0, 16 * (1 - nameIn)),
                                  child: sheen(const Wordmark(size: 96, onWhite: true, align: CrossAxisAlignment.center)),
                                ),
                              ),
                              const SizedBox(height: 22),
                              // gold line opens from the center
                              Opacity(
                                opacity: lineIn * (1 - gone),
                                child: Container(
                                  width: 360 * lineIn,
                                  height: 3,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(2),
                                    gradient: const LinearGradient(colors: [Color(0x00DD6B1C), Color(0xFFDD6B1C), Color(0xFFDD6B1C), Color(0x00DD6B1C)]),
                                  ),
                                ),
                              ),
                            ])),
                          ),
                        ),
                      ]),
                    );
                  }),
                ),
              );
            },
          ),
        ),
    ]);
  }
}
