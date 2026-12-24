// Tamé Player — "premium look" kit (Apple TV style)
// --------------------------------------------------
// Drop-in, self-contained. Nothing here replaces existing code: add this file,
// then use these widgets/colors where the guide screen draws its background,
// tiles and selection. Requires only Flutter (no extra packages).
//
// Three looks are included (switchable): Sapphire & gold, Sapphire to violet, Twilight.

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

/// One look: page background, base color the backdrop fades into, and the single accent color.
class TameLook {
  final String name;
  final Color
  base; // the color the backdrop fades into (bottom and left of the screen)
  final Gradient background; // page background behind everything
  final Color accent; // the ONE accent color: "Playing", now-line, progress dot
  final Color? glow; // soft light behind the top of the guide (none on most looks)
  final Color edge; // left edge of the selected show
  final Color dot; // marks the channel playing in the preview
  final Color tag; // "New", marks in the side panels
  final Color watching; // the "Watching" label
  final Color bar; // how far along the show is
  final Color time; // start and end times, quieter than the title
  final Color about; // the show's description
  final Color selected; // title on the white selected show
  final Color selectedSub; // times on the white selected show
  const TameLook(
    this.name,
    this.base,
    this.background,
    this.accent, {
    this.glow,
    this.edge = const Color(0xFFE08A2C),
    this.dot = const Color(0xFFFF8A2B),
    this.tag = const Color(0xFFE08A2C),
    this.watching = const Color(0xFFF0A04B),
    this.bar = const Color(0xFFE08A2C),
    this.time = TameText.time,
    this.about = const Color(0xFF9FB4D3),
    this.selected = TameText.onSelected,
    this.selectedSub = TameText.onSelectedSub,
  });

  /// Cocoa with a warm glow and burnt orange.
  static const cocoa = TameLook(
    'Cocoa & burnt orange',
    Color(0xFF33201A),
    LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF5A3826), Color(0xFF33201A), Color(0xFF160C09)], stops: [0, 0.46, 1]),
    Color(0xFFF2C14E),
    glow: Color(0xFFA8683A),
    edge: Color(0xFFC8551B),
    dot: Color(0xFFD2601F),
    tag: Color(0xFFE07A3C),
    watching: Color(0xFFE07A3C),
    bar: Color(0xFFF2C14E),
    time: Color(0xFFDCC6B4),
    about: Color(0xFFCDB6A4),
    selected: Color(0xFF160C09),
    selectedSub: Color(0xFF5D4A42),
  );

  // The six picks from the color demo (exact demo colors). On TVs, tvCorrected() is applied so the
  // screen shows these colors instead of brightening them into electric blue.
  static const sapphire = TameLook(
    'Sapphire',
    Color(0xFF0A1D3A),
    LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF1A447A), Color(0xFF12315A), Color(0xFF0A1D3A), Color(0xFF07152B)], stops: [0, 0.3, 0.68, 1]),
    Color(0xFFF2C14E),
  );

  static const slateNavy = TameLook(
    'Slate navy',
    Color(0xFF111D30),
    LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF1A2A42), Color(0xFF111D30), Color(0xFF0B1422)], stops: [0, 0.55, 1]),
    Color(0xFFE08A2C),
  );

  static const duskBlue = TameLook(
    'Dusk blue',
    Color(0xFF26385A),
    LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF33476A), Color(0xFF26385A), Color(0xFF1A2944)], stops: [0, 0.55, 1]),
    Color(0xFFE08A2C),
  );

  static const stormIndigo = TameLook(
    'Storm indigo',
    Color(0xFF2A2F52),
    LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF363C62), Color(0xFF2A2F52), Color(0xFF1E2240)], stops: [0, 0.55, 1]),
    Color(0xFFE08A2C),
  );

  static const bronze = TameLook(
    'Bronze',
    Color(0xFF3A291C),
    LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF4A3524), Color(0xFF3A291C), Color(0xFF2A1D14)], stops: [0, 0.55, 1]),
    Color(0xFFE08A2C),
  );

  // From the Apple TV demo (exact demo colors)
  static const sapphireGold = TameLook(
    'Sapphire & gold',
    Color(0xFF061547),
    LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0B2470), Color(0xFF061547), Color(0xFF040E33)], stops: [0, 0.6, 1]),
    Color(0xFFE8B84A),
  );

  static const sapphireViolet = TameLook(
    'Sapphire to violet',
    Color(0xFF1B1660),
    LinearGradient(begin: Alignment(-0.35, -1), end: Alignment(0.35, 1), colors: [Color(0xFF0A2A7A), Color(0xFF1B1660), Color(0xFF3A1260)], stops: [0, 0.5, 1]),
    Color(0xFFFF9F6B),
  );

  static const twilight = TameLook(
    'Twilight',
    Color(0xFF1E1F55),
    LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0B1A4F), Color(0xFF1E1F55), Color(0xFF4A2A55), Color(0xFF6A3550)], stops: [0, 0.45, 0.8, 1]),
    Color(0xFFFFB07A),
  );

  static const royalNight = TameLook(
    'Royal night',
    Color(0xFF0A1440),
    LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0E1B52), Color(0xFF0A1440), Color(0xFF070E2E)], stops: [0, 0.6, 1]),
    Color(0xFFFFB25C),
  );

  static const byId = {
    'cocoa': cocoa,
    'sapphire': sapphire,
    'slate': slateNavy,
    'dusk': duskBlue,
    'storm': stormIndigo,
    'bronze': bronze,
    'sapgold': sapphireGold,
    'sapviolet': sapphireViolet,
    'twilight': twilight,
    'royalnight': royalNight,
  };

  /// Pre-darken and calm the colors for TVs that boost brightness and saturation (Samsung "vivid"),
  /// so what shows on the TV matches the demo. strength 0 = no change.
  TameLook tvCorrected(double strength) {
    if (strength <= 0) return this;
    Color fix(Color c) {
      final h = HSLColor.fromColor(c);
      // The TV lifts dark colors and washes them toward gray: darken, and keep (slightly boost) the color.
      final blue = (h.hue > 200 && h.hue < 290) ? 1.0 : 0.9;
      final k = strength * blue;
      // Browns lose the most: the TV turns them into gray taupe with a pink edge. Cocoa gets extra color,
      // leaning a little toward orange, so it still reads as brown.
      final warm = glow != null;
      return h
          .withHue((h.hue + (warm ? 4 * strength : 0)) % 360)
          .withLightness((h.lightness * (1 - 0.35 * k)).clamp(0.0, 1.0))
          .withSaturation((h.saturation * (1 + (warm ? 0.4 : 0.12) * strength)).clamp(0.0, 1.0))
          .toColor();
    }
    final g = background as LinearGradient;
    return TameLook(
      name,
      fix(base),
      LinearGradient(begin: g.begin, end: g.end, colors: [for (final c in g.colors) fix(c)], stops: g.stops),
      accent,
      glow: glow == null ? null : fix(glow!),
      edge: edge,
      dot: dot,
      tag: tag,
      watching: watching,
      bar: bar,
      time: time,
      about: about,
      selected: selected,
      selectedSub: selectedSub,
    );
  }
}

/// The soft light behind the top of the guide: a wide, flat oval that fades to nothing.
class LookGlow extends StatelessWidget {
  final Color color;
  const LookGlow(this.color, {super.key});
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: const Alignment(0.32, -0.88),
        radius: 1.157,
        colors: [color.withValues(alpha: 0.69), color.withValues(alpha: 0.22), color.withValues(alpha: 0)],
        stops: const [0, 0.48, 0.75],
        transform: const _Flatten(0.51, -0.88),
      ),
    ),
  );
}

/// Squashes a round gradient into a wide oval around its own center.
class _Flatten extends GradientTransform {
  final double amount;
  final double centerY; // the gradient's Alignment.y
  const _Flatten(this.amount, this.centerY);
  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final cy = bounds.center.dy + centerY * bounds.height / 2;
    return Matrix4.identity()
      ..setEntry(1, 1, amount)
      ..setEntry(1, 3, cy * (1 - amount));
  }
}

/// Text colors used on top of the looks (white, never gray boxes).
class TameText {
  static const primary = Colors.white;
  static const secondary = Color(0xB3FFFFFF); // 70% white: times, descriptions
  static const tertiary = Color(
    0x99FFFFFF,
  ); // 60% white: channel numbers, hints
  static const gold = Color(0xFFF2C14E); // channel number: header and the row you're on
  static const time = Color(0xFFA9BDD6); // start and end times, quieter than the title
  static const soft = Color(0xE0FFFFFF); // a touch dimmer than white: NEXT
  static const hint = Color(0xB3FFFFFF); // button hints at the bottom
  static const live = Color(0xFFE0222A); // the LIVE badge
  static const about = Color(0xE6FFFFFF); // the description: soft white, easy to read on every theme
  static const quiet = Color(0xB8FFFFFF); // channel numbers you're not on, counts in the side panel
  static const progress = Color(0xFFF4752A); // bright burnt orange
  static const inkOnWhite = Color(0xFF1A1C20); // letters on white tags and bubbles
  static const onSelected = Color(
    0xFF0B1020,
  ); // text on the white selected tile
  static const onSelectedSub = Color(0xFF4A5468);
}

/// Full-screen background: the look's gradient, plus the CURRENT show's artwork
/// blown up and heavily blurred, so the screen takes on the show's colors.
/// Cross-fades when [artworkUrl] changes (as the user moves through the guide).
class ContentBackdrop extends StatelessWidget {
  final TameLook look;
  final String? artworkUrl;
  final String? fallbackUrl;
  const ContentBackdrop({
    super.key,
    required this.look,
    this.artworkUrl,
    this.fallbackUrl,
  });

  Widget _image(String url, Duration duration, {String? fallback}) {
    return Image.network(
      url,
      fit: BoxFit.cover,
      cacheWidth: 320,
      frameBuilder: (context, child, frame, synchronous) => synchronous
          ? child
          : AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: duration,
              child: child,
            ),
      errorBuilder: (_, __, ___) => fallback != null && fallback != url
          ? _image(fallback, duration)
          : const SizedBox.expand(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = artworkUrl ?? fallbackUrl;
    final duration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 800);
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(decoration: BoxDecoration(gradient: look.background)),
        AnimatedSwitcher(
          duration: duration,
          switchInCurve: Curves.easeInOut,
          switchOutCurve: Curves.easeInOut,
          layoutBuilder: (current, outgoing) => Stack(
            fit: StackFit.expand,
            children: [
              if (outgoing.isNotEmpty) outgoing.last,
              if (current != null) current,
            ],
          ),
          child: url == null
              ? const SizedBox.expand(key: ValueKey('none'))
              : Opacity(
                  key: ValueKey((url, fallbackUrl)),
                  opacity: 0.55,
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(
                      sigmaX: 60,
                      sigmaY: 60,
                      tileMode: TileMode.decal,
                    ),
                    child: Transform.scale(
                      scale: 1.3,
                      child: _image(url, duration, fallback: fallbackUrl),
                    ),
                  ),
                ),
        ),
        // fade into the base color toward the bottom (guide area) and the left (show title)
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                look.base.withValues(alpha: 0),
                look.base.withValues(alpha: 0.9),
              ],
              stops: const [0, 0.6],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                look.base.withValues(alpha: 0.92),
                look.base.withValues(alpha: 0),
              ],
              stops: const [0, 0.55],
            ),
          ),
        ),
      ],
    );
  }
}

/// A guide tile: frosted glass normally; when focused it turns white, grows a little
/// and casts a soft shadow (the Apple TV "lift").
class GlassTile extends StatelessWidget {
  final bool focused;
  final bool onNow;
  final bool outlined;
  final String title;
  final String? times;
  final Widget? leading;
  final double textScale;
  final bool compact;
  final double lift;
  final TameLook look;

  const GlassTile({
    super.key,
    required this.focused,
    required this.title,
    this.times,
    this.onNow = false,
    this.outlined = false,
    this.leading,
    this.textScale = 1,
    this.compact = false,
    this.lift = 1.045,
    this.look = TameLook.cocoa,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    // the highlight arrives quickly and leaves instantly, so fast scrolling never leaves white cells behind
    final duration = MediaQuery.of(context).disableAnimations || !focused
        ? Duration.zero
        : const Duration(milliseconds: 120);
    return AnimatedScale(
      scale: focused ? lift : 1.0,
      duration: duration,
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: focused
              ? const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 10,
                    offset: Offset(0, 2),
                  ),
                ]
              : const [],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter.grouped(
            enabled: false,
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: AnimatedContainer(
              duration: duration,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: focused
                      ? const [Colors.white, Colors.white]
                      : onNow
                          ? const [Color(0x26FFFFFF), Color(0x18FFFFFF)] // on now: a touch brighter
                          : const [Color(0x1FFFFFFF), Color(0x12FFFFFF)],
                ),
                borderRadius: radius,
                border: outlined ? Border.all(color: TameText.tertiary) : null,
              ),
              padding: EdgeInsets.symmetric(horizontal: compact ? 3 : 16),
              alignment: compact ? Alignment.center : Alignment.centerLeft,
              foregroundDecoration: !focused
                  ? BoxDecoration(
                      borderRadius: radius,
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x2BFFFFFF), Color(0x00FFFFFF), Color(0x00FFFFFF)],
                        stops: [0, 0.03, 1],
                      ),
                    )
                  : null,
              child: Stack(clipBehavior: Clip.none, children: [
                if (focused)
                  Positioned(
                    left: compact ? -3.0 : -16.0,
                    top: 0,
                    bottom: 0,
                    width: compact ? 5 : 9,
                    child: ColoredBox(color: look.edge), // orange edge on the selected show
                  ),
                Positioned.fill(child: Padding(
                  // room for the orange edge on the selected show
                  padding: EdgeInsets.only(left: !focused ? 0 : compact ? 4 : 5),
                  child: Align(alignment: compact ? Alignment.center : Alignment.centerLeft, child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
                    children: [
                      if (leading != null) leading!,
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: (compact ? 11 : 14) * textScale,
                            fontWeight: FontWeight.w700,
                            color: focused
                                ? look.selected
                                : TameText.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (times != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        times!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11.4 * textScale,
                          fontWeight: FontWeight.w500,
                          // clean white on every color theme, dark on the white box you're on
                          color: focused ? const Color(0xFF33373E) : const Color(0xF2FFFFFF),
                        ),
                      ),
                    ),
                ],
              )))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// The left channel cell: the same frosted glass, a bit brighter on the current row.
class GlassChannelCell extends StatelessWidget {
  final bool current;
  final Widget child;
  const GlassChannelCell({
    super.key,
    required this.current,
    required this.child,
  });
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: BackdropFilter.grouped(
      enabled: false,
      filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
      child: AnimatedContainer(
        duration: Duration.zero,
        color: Color(current ? 0x1FFFFFFF : 0x0DFFFFFF), // 16% / 7% white
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: child,
      ),
    ),
  );
}

/// The "now" line: a thin line in the accent color with a dot at the top, drawn BEHIND the tiles.
class NowLine extends StatelessWidget {
  final Color accent;
  const NowLine({super.key, required this.accent});
  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: accent.withValues(alpha: .55),
            borderRadius: BorderRadius.circular(1),
          ),
        ),
      ),
      Positioned(
        top: -5,
        left: -4,
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
        ),
      ),
    ],
  );
}


/// Charcoal used by cards that float over the guide, so they never fight the color theme.
const kCharcoal = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xF72E3035), Color(0xF71D1E22)],
);

/// Brushed silver behind the Tamé logo and name.
class SilverPlate extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const SilverPlate({super.key, required this.child, this.padding = EdgeInsets.zero});
  @override
  Widget build(BuildContext context) => Container(
        padding: padding,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFE2E6EA), Color(0xFFC6CDD4), Color(0xFFA5AEB8)],
            stops: [0, .5, 1],
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 14, offset: Offset(0, 5))],
        ),
        child: child,
      );
}

/// Fades the top and bottom of a list, so rows never look chopped in half.
class SoftEdges extends StatelessWidget {
  final Widget child;
  const SoftEdges({super.key, required this.child});
  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
          stops: [0, .06, .94, 1],
        ).createShader(r),
        child: child,
      );
}

/// Marks what's playing: a small gold play triangle with a soft glow.
class PlayMark extends StatelessWidget {
  final double size;
  final Color color;
  const PlayMark({super.key, this.size = 20, this.color = TameText.gold});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: size * .72,
        child: OverflowBox(
          maxWidth: size * 1.4,
          maxHeight: size * 1.4,
          child: Icon(Icons.play_arrow_rounded, size: size, color: color, shadows: [
            Shadow(color: color.withValues(alpha: .7), blurRadius: size * .5),
          ]),
        ),
      );
}
