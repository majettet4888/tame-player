import 'package:flutter/material.dart';

/// Tame Player colors (taken from the logo: navy, silver, orange).
class TP {
  static const bgTop = Color(0xFF16306E);
  static const bgMid = Color(0xFF0E1F4A);
  static const bgBot = Color(0xFF0A173A);
  static const panel = Color(0xFF123A9E);
  static const chCell = Color(0xFF0E1F4A);
  static const chCellCur = Color(0xFF0E1F4A);
  static const cell = Color(0xFF1A3478);
  static const cellNow = Color(0xFF1E3C88);
  static const line = Color(0xFF0A1838);
  static const hintBar = Color(0xFF0A1838);
  static const kbd = Color(0xFF17306F);
  static const orange = Color(0xFFE08A2C);
  static const orangeLight = Color(0xFFF3B064);
  static const red = Color(0xFFE04848);
  static const text = Color(0xFFE7EDF4);
  static const dim = Color(0xFFB3C3D4);
  static const dim2 = Color(0xFFBCCBDA);
  static const silverTop = Color(0xFFFFFFFF);
  static const silverBot = Color(0xFFDDE5EF);
  static const ink = Color(0xFF0A1422);

  // Tamé blues (from the original version)
  static const glow = Color(0xFF5C9DFF); // glowing blue: outlines, icons, dots
  static const softBlue = Color(0xFFBFD8FF); // date, NEXT, "Playing"
  static const selText = Color(0xFF1E5BE6); // text on the white selection
  static const selSub = Color(0xFF3E5D93); // second line on the white selection
  static const tileEdge = Color(0x616EA5FF); // thin outline around guide tiles
  static const timeText = Color(0xFFC8D6EE); // start–end times in tiles
  static const orangeDeep = Color(0xFFFFA53A); // date when looking at another day

  /// The royal blue across the top: darker on the left (behind the preview), lighter on the right.
  static const topBand = LinearGradient(
    begin: Alignment(-1, -0.2),
    end: Alignment(1, 0.2),
    colors: [Color(0xFF1340B8), Color(0xFF1C55DA), Color(0xFF2D6CEC)],
    stops: [0, 0.55, 1],
  );

  /// Side panels, settings, details: the darker end of the top blue.
  static const panelGrad = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF123A9E), Color(0xFF0F2E7E)],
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

TextStyle ts(double size, {FontWeight w = FontWeight.w400, Color c = TP.text, double? h}) =>
    TextStyle(fontSize: size, fontWeight: w, color: c, height: h, decoration: TextDecoration.none);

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
