import 'dart:math' as math;
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'state.dart';

import 'theme.dart';
import 'xtream.dart';

String abbr(String n) {
  final s = n
      .split(RegExp(r'[\s&|:\-]+'))
      .where((w) => w.isNotEmpty)
      .map((w) => RegExp(r'^\d+$').hasMatch(w) ? w : w[0])
      .join()
      .toUpperCase();
  return s.length > 4 ? s.substring(0, 4) : s;
}

Color hueColor(int hue, double s, double l, [double a = 1]) =>
    HSLColor.fromAHSL(a, (hue % 360).toDouble(), s, l).toColor();

/// Channel logo, or colored initials when there is no logo.
class ChannelBadge extends StatelessWidget {
  final Channel ch;
  final double w, h, fontSize;
  const ChannelBadge({super.key, required this.ch, this.w = 54, this.h = 36, this.fontSize = 14});

  @override
  Widget build(BuildContext context) {
    final initials = Container(
      alignment: Alignment.center,
      color: hueColor(ch.hue, .5, .3),
      child: Text(abbr(ch.name), style: ts(fontSize, w: FontWeight.w800, c: Colors.white)),
    );
    final icon = ch.icon;
    return ClipRRect(
      borderRadius: BorderRadius.circular(h * 0.2),
      child: SizedBox(
        width: w,
        height: h,
        child: icon == null
            ? initials
            : Image.network(
                icon,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                errorBuilder: (ctx, err, st) => initials,
              ),
      ),
    );
  }
}

/// The moving channel-colored stripes shown while a channel loads or can't play.
class StripesPainter extends CustomPainter {
  final double t;
  final int hue;
  final String title, sub;
  StripesPainter(this.t, this.hue, this.title, this.sub);

  @override
  void paint(Canvas c, Size s) {
    final rect = Offset.zero & s;
    final g = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [hueColor(hue, .55, .24), hueColor(hue + 40, .65, .09)],
    );
    c.drawRect(rect, Paint()..shader = g.createShader(rect));
    final k = s.width / 960;
    final p = Paint()..color = hueColor(hue, .8, .7, .07);
    final span = s.width + 300 * k;
    for (var i = 0; i < 7; i++) {
      final x = ((t * span + i * 170 * k) % span) - 150 * k;
      final path = Path()
        ..moveTo(x, 0)
        ..lineTo(x + 90 * k, 0)
        ..lineTo(x - 60 * k, s.height)
        ..lineTo(x - 150 * k, s.height)
        ..close();
      c.drawPath(path, p);
    }
    void text(String str, double size, FontWeight w, Color col, double dy) {
      final tp = TextPainter(
        text: TextSpan(text: str, style: TextStyle(fontSize: size * k, fontWeight: w, color: col)),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        maxLines: 2,
        ellipsis: '…',
      )..layout(maxWidth: s.width * 0.9);
      tp.paint(c, Offset((s.width - tp.width) / 2, s.height / 2 + dy * k - tp.height / 2));
    }

    text(title, 64, FontWeight.w800, Colors.white, -24);
    if (sub.isNotEmpty) text(sub, 30, FontWeight.w500, const Color(0xFFCFD8E3), 44);
  }

  @override
  bool shouldRepaint(covariant StripesPainter o) => o.t != t || o.title != title || o.sub != sub || o.hue != hue;
}

/// A small key cap used in the hint bar.
class Kbd extends StatelessWidget {
  final String k, label;
  const Kbd(this.k, this.label, {super.key});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        KeyCap(k),
        const SizedBox(width: 7),
        Text(label, style: ts(16, c: const Color(0xFFDCE6F4))),
      ]);
}

/// A progress bar (orange on dark).
Widget progressBar(double width, double value) => Container(
      width: width,
      height: 6,
      decoration: BoxDecoration(color: const Color(0xFF3B5675), borderRadius: BorderRadius.circular(3)),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: value < 0 ? 0.0 : (value > 1 ? 1.0 : value),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            gradient: const LinearGradient(colors: [TP.orange, TP.orangeLight]),
          ),
        ),
      ),
    );

/// A focusable-looking row (silver + lift when selected), used in menus and settings.
class LiftItem extends StatelessWidget {
  final bool focused;
  final String fx;
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  const LiftItem({
    super.key,
    required this.focused,
    required this.fx,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
  });

  @override
  Widget build(BuildContext context) {
    final lift = focused && fx != 'off';
    final r = BorderRadius.circular(focused ? 10 : 0);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedScale(
        scale: lift ? 1.03 : 1,
        duration: const Duration(milliseconds: 150),
        child: Container(
          margin: EdgeInsets.symmetric(horizontal: focused ? 8 : 0),
          decoration: BoxDecoration(
            gradient: focused ? TP.silver : null,
            borderRadius: r,
            boxShadow: lift ? const [BoxShadow(color: Color(0x73000000), blurRadius: 26, offset: Offset(0, 12))] : null,
          ),
          child: ClipRRect(
            borderRadius: r,
            child: Stack(children: [
              if (lift)
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          stops: const [0, 0.55],
                          colors: [Colors.white.withAlpha(100), Colors.white.withAlpha(0)],
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: padding,
                child: DefaultTextStyle(
                  style: ts(20, w: focused ? FontWeight.w800 : FontWeight.w500, c: focused ? TP.selText : TP.text),
                  child: child,
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}


const kHeart = TP.orange;

/// Small heart that "fills in" with a little pop when a channel becomes a favorite.
class FavHeart extends StatelessWidget {
  final bool on;
  final double size;
  const FavHeart({super.key, required this.on, this.size = 18});

  @override
  Widget build(BuildContext context) {
    if (!on) return SizedBox(width: size, height: size);
    return TweenAnimationBuilder<double>(
      key: const ValueKey('fav-on'),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 650),
      builder: (context, v, _) {
        final fill = Curves.easeOutBack.transform(v < 0.25 ? 0 : (v - 0.25) / 0.75);
        final pop = 1 + 0.35 * (v < 0.6 ? v / 0.6 : (1 - v) / 0.4);
        return Transform.scale(
          scale: pop,
          child: SizedBox(
            width: size,
            height: size,
            child: Stack(alignment: Alignment.center, children: [
              Icon(Icons.favorite_border, size: size, color: kHeart),
              Transform.scale(scale: fill, child: Icon(Icons.favorite, size: size, color: kHeart)),
            ]),
          ),
        );
      },
    );
  }
}


/// Splits a provider tag like "ᴺᵉʷ" or "ᴸᶦᵛᵉ" (tiny raised letters) off the end of a show title.
/// Returns the clean title and the tag word (NEW, LIVE, …) or null.
(String, String?) splitTag(String title) {
  // tiny raised letters (ᴺᵉʷ) and small capitals (ʟɪᴠᴇ) that providers add to titles
  final m = RegExp(r'\s*([\u0250-\u02FF\u1D00-\u1DBF\u2070-\u209F\u2C7C\u2C7D\uA7F8-\uA7FF]{2,})\s*$').firstMatch(title);
  if (m == null) return (title, null);
  const letters = {
    'ᴬ': 'A', 'ᵃ': 'A', 'ᴀ': 'A', 'ᴮ': 'B', 'ᵇ': 'B', 'ʙ': 'B', 'ᶜ': 'C', 'ᴄ': 'C', 'ᴰ': 'D', 'ᵈ': 'D', 'ᴅ': 'D',
    'ᴱ': 'E', 'ᵉ': 'E', 'ᴇ': 'E', 'ᶠ': 'F', 'ꜰ': 'F', 'ᴳ': 'G', 'ᵍ': 'G', 'ɢ': 'G', 'ᴴ': 'H', 'ʰ': 'H', 'ʜ': 'H',
    'ᴵ': 'I', 'ᶦ': 'I', 'ⁱ': 'I', 'ɪ': 'I', 'ᴶ': 'J', 'ʲ': 'J', 'ᴊ': 'J', 'ᴷ': 'K', 'ᵏ': 'K', 'ᴋ': 'K',
    'ᴸ': 'L', 'ˡ': 'L', 'ʟ': 'L', 'ᴹ': 'M', 'ᵐ': 'M', 'ᴍ': 'M', 'ᴺ': 'N', 'ⁿ': 'N', 'ɴ': 'N', 'ᴼ': 'O', 'ᵒ': 'O', 'ᴏ': 'O',
    'ᴾ': 'P', 'ᵖ': 'P', 'ᴘ': 'P', 'ᴿ': 'R', 'ʳ': 'R', 'ʀ': 'R', 'ˢ': 'S', 'ꜱ': 'S', 'ᵀ': 'T', 'ᵗ': 'T', 'ᴛ': 'T',
    'ᵁ': 'U', 'ᵘ': 'U', 'ᴜ': 'U', 'ⱽ': 'V', 'ᵛ': 'V', 'ᴠ': 'V', 'ᵂ': 'W', 'ʷ': 'W', 'ᴡ': 'W', 'ˣ': 'X', 'ʸ': 'Y', 'ʏ': 'Y', 'ᶻ': 'Z', 'ᴢ': 'Z',
  };
  final raw = m.group(1)!;
  final word = raw.split('').map((c) => letters[c] ?? '').join();
  if (word.length < 2) return (title, null);
  return (title.substring(0, m.start).trimRight(), word);
}

/// Small orange tag shown after a show title (NEW, LIVE…).
class TagPill extends StatelessWidget {
  final String text;
  final double scale;
  const TagPill(this.text, {super.key, this.scale = 1});
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: 5 * scale, vertical: 1 * scale),
        decoration: BoxDecoration(color: TP.orange, borderRadius: BorderRadius.circular(4 * scale)),
        child: Text(text, style: ts(9.5 * scale, w: FontWeight.w800, c: const Color(0xFF1A1206))),
      );
}


/// How video is drawn. On Android TV boxes the "fast" path hands the stream straight to the
/// box's hardware decoder and onto the screen (no copying frames around), which keeps
/// live TV smooth and in sync on a Shield or Onn.
VideoControllerConfiguration videoConfig(AppState app) {
  final hw = app.opt('hw', 'on') == 'on';
  if (Platform.isAndroid && hw && app.opt('vout', 'fast') == 'fast') {
    return const VideoControllerConfiguration(vo: 'mediacodec_embed', hwdec: 'mediacodec');
  }
  return VideoControllerConfiguration(enableHardwareAcceleration: hw);
}


/// A remote button drawn as a thin glowing-blue outline with a white arrow or label inside.
class KeyCap extends StatelessWidget {
  final String k;
  const KeyCap(this.k, {super.key});
  @override
  Widget build(BuildContext context) {
    const icons = {
      '◀': Icons.arrow_left_rounded,
      '▶': Icons.arrow_right_rounded,
      '▲▼': Icons.unfold_more_rounded,
      '▲': Icons.arrow_drop_up_rounded,
      '▼': Icons.arrow_drop_down_rounded,
      '▲▼◀▶': Icons.open_with_rounded,
      '⏪ ⏩': Icons.fast_forward_rounded,
    };
    final ic = icons[k];
    return Container(
      height: 24,
      constraints: const BoxConstraints(minWidth: 30),
      padding: EdgeInsets.symmetric(horizontal: ic == null ? 7 : 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: TP.glow, width: 1.5)),
      child: ic != null ? Icon(ic, size: 22, color: Colors.white) : Text(k, style: ts(13, w: FontWeight.w800, c: Colors.white)),
    );
  }
}

/// The glowing blue dot that marks the channel that's playing.
class GlowDot extends StatelessWidget {
  final double size;
  const GlowDot({super.key, this.size = 12});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [Color(0xFF9CC4FF), Color(0xFF9CC4FF), Color(0xFF2F6DFF)], stops: [0, 0.32, 0.4]),
          boxShadow: [BoxShadow(color: Color(0xCC3F7DFF), blurRadius: 10)],
        ),
      );
}

/// Little bouncing sound bars shown next to "Playing".
class PlayingBars extends StatefulWidget {
  final Color color;
  const PlayingBars({super.key, this.color = TP.softBlue});
  @override
  State<PlayingBars> createState() => _PlayingBarsState();
}

class _PlayingBarsState extends State<PlayingBars> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) => SizedBox(
          width: 16,
          height: 18,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (final ph in const [0.0, 0.4, 0.7])
              Container(
                width: 3.5,
                height: 4 + 14 * (0.5 + 0.5 * math.sin((_c.value + ph) * 2 * math.pi)),
                decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(1.5)),
              ),
          ]),
        ),
      );
}
