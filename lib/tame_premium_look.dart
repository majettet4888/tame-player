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
  const TameLook(this.name, this.base, this.background, this.accent);

  // In-between depth: rich and deep, not near-black and not bright. Pure blues stay blue on Samsung TVs.
  static const sapphireGold = TameLook(
    'Sapphire & gold',
    Color(0xFF071A55),
    LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF0B2668), Color(0xFF071A55), Color(0xFF04113A)],
      stops: [0, 0.55, 1],
    ),
    Color(0xFFE8B84A),
  );

  static const royalOrange = TameLook(
    'Royal & orange',
    Color(0xFF0A2463),
    LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF12347E), Color(0xFF0A2463), Color(0xFF061845)],
      stops: [0, 0.55, 1],
    ),
    Color(0xFFFF8A2B),
  );

  static const midnightNavy = TameLook(
    'Midnight navy',
    Color(0xFF0A1C3F),
    LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF13305E), Color(0xFF0A1C3F), Color(0xFF06122B)],
      stops: [0, 0.55, 1],
    ),
    Color(0xFFF0A04B),
  );

  static const oceanBlue = TameLook(
    'Ocean blue',
    Color(0xFF07275A),
    LinearGradient(
      begin: Alignment(-0.6, -1),
      end: Alignment(0.6, 1),
      colors: [Color(0xFF0C3B7A), Color(0xFF07275A), Color(0xFF051A40)],
      stops: [0, 0.55, 1],
    ),
    Color(0xFFFFA94D),
  );

  static const sapphireViolet = TameLook(
    'Sapphire to violet',
    Color(0xFF11164C),
    LinearGradient(
      begin: Alignment(-0.6, -1),
      end: Alignment(0.6, 1),
      colors: [Color(0xFF0C2462), Color(0xFF14174E), Color(0xFF241444)],
      stops: [0, 0.55, 1],
    ),
    Color(0xFFFF9F6B),
  );

  static const twilight = TameLook(
    'Twilight',
    Color(0xFF111748),
    LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF0C1F5C), Color(0xFF151A4C), Color(0xFF2A1C4A), Color(0xFF3A2046)],
      stops: [0, 0.45, 0.8, 1],
    ),
    Color(0xFFFFB07A),
  );

  static const byId = {
    'sapgold': sapphireGold,
    'royal': royalOrange,
    'navy': midnightNavy,
    'ocean': oceanBlue,
    'sapviolet': sapphireViolet,
    'twilight': twilight,
  };
}

/// Text colors used on top of the looks (white, never gray boxes).
class TameText {
  static const primary = Colors.white;
  static const secondary = Color(0xB3FFFFFF); // 70% white: times, descriptions
  static const tertiary = Color(
    0x99FFFFFF,
  ); // 60% white: channel numbers, hints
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
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    final duration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 250);
    return AnimatedScale(
      scale: focused ? 1.045 : 1.0,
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
                    color: Color(0x73000000),
                    blurRadius: 40,
                    offset: Offset(0, 18),
                  ),
                ]
              : const [],
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: BackdropFilter.grouped(
            enabled: !focused,
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: AnimatedContainer(
              duration: duration,
              decoration: BoxDecoration(
                color: focused
                    ? Colors.white
                    : Color(onNow ? 0x29FFFFFF : 0x1CFFFFFF), // clearly lighter than the dark background
                borderRadius: radius,
                border: outlined ? Border.all(color: TameText.tertiary) : null,
              ),
              padding: EdgeInsets.symmetric(horizontal: compact ? 3 : 16),
              alignment: compact ? Alignment.center : Alignment.centerLeft,
              foregroundDecoration: focused
                  ? BoxDecoration(
                      borderRadius: radius,
                      // orange edge on the left of the selected show
                      gradient: const LinearGradient(
                        colors: [Color(0xFFE08A2C), Color(0xFFE08A2C), Color(0x00E08A2C), Color(0x00E08A2C)],
                        stops: [0, 0.012, 0.012, 1],
                      ),
                    )
                  : null,
              child: Column(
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
                            fontSize: (compact ? 12 : 16) * textScale,
                            fontWeight: FontWeight.w600,
                            color: focused
                                ? TameText.onSelected
                                : TameText.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (times != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        times!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12 * textScale,
                          color: focused
                              ? TameText.onSelectedSub
                              : TameText.secondary,
                        ),
                      ),
                    ),
                ],
              ),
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
      filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
      child: AnimatedContainer(
        duration: MediaQuery.of(context).disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 250),
        color: Color(current ? 0x29FFFFFF : 0x12FFFFFF), // 16% / 7% white
        padding: const EdgeInsets.symmetric(horizontal: 14),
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
