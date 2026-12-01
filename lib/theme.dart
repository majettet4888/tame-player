import 'package:flutter/material.dart';

/// Tame Player colors (taken from the logo: navy, silver, orange).
class TP {
  static const bgTop = Color(0xFF1F3D61);
  static const bgMid = Color(0xFF152B45);
  static const bgBot = Color(0xFF0E1D31);
  static const panel = Color(0xFF1D3758);
  static const chCell = Color(0xFF0E1D31);
  static const chCellCur = Color(0xFF0E1D31);
  static const cell = Color(0xFF14273F);
  static const cellNow = Color(0xFF1A314F);
  static const line = Color(0xFF081221);
  static const hintBar = Color(0xFF0B1728);
  static const kbd = Color(0xFF2C4A70);
  static const orange = Color(0xFFE08A2C);
  static const orangeLight = Color(0xFFF3B064);
  static const red = Color(0xFFE04848);
  static const text = Color(0xFFE7EDF4);
  static const dim = Color(0xFFB3C3D4);
  static const dim2 = Color(0xFFBCCBDA);
  static const silverTop = Color(0xFFF1F4F8);
  static const silverBot = Color(0xFFC3CDD8);
  static const ink = Color(0xFF0A1422);

  // Tamé blues (from the original version)
  static const glow = Color(0xFF5C9DFF); // glowing blue: outlines, icons, dots
  static const softBlue = Color(0xFFBFD8FF); // date, NEXT, "Playing"
  static const selText = Color(0xFF050B14); // text on the white selection
  static const selSub = Color(0xFF1B2B3D); // second line on the white selection
  static const tileEdge = Color(0x616EA5FF); // thin outline around guide tiles
  static const timeText = Color(0xFFC8D6EE); // start–end times in tiles
  static const orangeDeep = Color(0xFFFFA53A);
  static const softGold = Color(0xFFF2C27A); // only for "Playing" and "New"
  static const greyText = Color(0xFFB9C6D6); // quiet details: channel line, times, descriptions // date when looking at another day

  /// The royal blue across the top: darker on the left (behind the preview), lighter on the right.
  static const topBand = LinearGradient(colors: [Color(0xFF1846C6), Color(0xFF1846C6)]); // one solid royal blue

  /// Side panels, settings, details: the darker end of the top blue.
  static const panelGrad = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF1D3758), Color(0xFF16304E)],
  );

  static const background = BoxDecoration(
    gradient: RadialGradient(
      center: Alignment(0, -0.6),
      radius: 1.3,
      colors: [bgTop, bgMid, bgBot],
      stops: [0, 0.45, 1],
    ),
  );

  static const silver = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [silverTop, silverBot],
  );

  static const sheen = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: [0, 0.38, 0.6],
    colors: [Color(0x8CFFFFFF), Color(0x1FFFFFFF), Color(0x00FFFFFF)],
  );
}

/// Size of the guide text (Settings → Guide text size).
double guideScale = 1;

/// Text style for the guide: follows the guide text size setting.
TextStyle gs(double size, {FontWeight w = FontWeight.w400, Color c = TP.text, double? h}) =>
    ts(size * guideScale, w: w, c: c, h: h);

/// All app text: one font, Roboto Condensed, in just three weights (regular, medium, semibold)
/// so nothing looks heavy or cartoonish. Condensed letters run narrow, so sizes get a small
/// boost to keep the same readable height on the TV.
TextStyle ts(double size, {FontWeight w = FontWeight.w400, Color c = TP.text, double? h}) {
  final fw = w.value >= 700
      ? FontWeight.w600
      : w.value >= 500
          ? FontWeight.w500
          : FontWeight.w400;
  return TextStyle(
    fontFamily: 'RobotoCondensed',
    fontSize: size * 1.08,
    fontWeight: fw,
    color: c,
    height: h,
    letterSpacing: 0.1,
    decoration: TextDecoration.none,
  );
}

/// Blue taken from the logo's shield, brightened so it reads on the dark background.
const tameBlue = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFF9AD2FF), Color(0xFF3D8FE0)],
);

const goldOrange = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFFFFD08A), Color(0xFFE08A2C)],
);

/// Paints its child (usually text) with a gradient.
class GradientText extends StatelessWidget {
  final Widget child;
  final Gradient gradient;
  const GradientText(this.child, this.gradient, {super.key});
  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => gradient.createShader(r),
        child: child,
      );
}

/// TAMÉ over PLAYER (Montserrat). Silver TAMÉ on blue backgrounds, royal blue on white.
class Wordmark extends StatelessWidget {
  final double size;
  final bool onWhite;
  final CrossAxisAlignment align;
  const Wordmark({super.key, this.size = 34, this.onWhite = false, this.align = CrossAxisAlignment.start});
  @override
  Widget build(BuildContext context) {
    final t1 = TextStyle(
        fontFamily: 'Montserrat', fontWeight: FontWeight.w800, fontSize: size, height: 1, letterSpacing: size * 0.03, color: Colors.white,
        decoration: TextDecoration.none);
    final t2 = TextStyle(
        fontFamily: 'Montserrat', fontWeight: FontWeight.w700, fontSize: size * 0.42, letterSpacing: size * 0.16,
        color: onWhite ? const Color(0xFFE59A1E) : const Color(0xFFF2B544), decoration: TextDecoration.none);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: align, children: [
      onWhite
          ? Text('TAMÉ', style: t1.copyWith(color: const Color(0xFF1F5BE0)))
          : GradientText(
              Text('TAMÉ', style: t1),
              const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFFFFFF), Color(0xFFC9D3DF), Color(0xFF9BA9BA)],
                stops: [0, 0.55, 1],
              ),
            ),
      SizedBox(height: size * 0.1),
      Text('PLAYER', style: t2),
    ]);
  }
}

/// "Tame" in logo blue + "Player" in orange.
class BrandName extends StatelessWidget {
  final double size;
  const BrandName({super.key, this.size = 42});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        GradientText(Text('Tame ', style: ts(size, w: FontWeight.w800, c: Colors.white)), tameBlue),
        Text('Player', style: ts(size, w: FontWeight.w800, c: TP.orange)),
      ]);
}
