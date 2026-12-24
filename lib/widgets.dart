import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart' show Player;
import 'package:media_kit_video/media_kit_video.dart';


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
  final Color from, to; // the theme's own colors
  final String title, sub;
  StripesPainter(this.t, this.from, this.to, this.title, this.sub);

  @override
  void paint(Canvas c, Size s) {
    final rect = Offset.zero & s;
    final g = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [from, to],
    );
    c.drawRect(rect, Paint()..shader = g.createShader(rect));
    final k = s.width / 960;
    final p = Paint()..color = const Color(0x0DFFFFFF);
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
        text: TextSpan(text: str, style: TextStyle(fontFamily: 'Roboto', fontSize: size * k, fontWeight: w, color: col)),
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
  bool shouldRepaint(covariant StripesPainter o) => o.t != t || o.title != title || o.sub != sub || o.from != from;
}

/// A remote button and what it does.
class Kbd extends StatelessWidget {
  final String k, label;
  final Color labelColor;
  const Kbd(this.k, this.label, {super.key, this.labelColor = Colors.white});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        KeyCap(k),
        const SizedBox(width: 10),
        Text(label, style: ts(20.5, w: FontWeight.w500, c: labelColor)),
      ]);
}

/// Solid charcoal with a thin light edge: buttons, labels and cards that look the same on every color theme.
BoxDecoration charcoalBox({double radius = 8, double edge = 1.4, Color line = const Color(0x6BFFFFFF)}) => BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF3B3E45), Color(0xFF24262B)],
      ),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: line, width: edge),
    );

/// NEW, PREMIERE and the like, the same size as the red LIVE label.
class NewLabel extends StatelessWidget {
  final String text;
  final double size;
  const NewLabel(this.text, {super.key, this.size = 14});
  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: size * .5, vertical: size * .12),
        decoration: charcoalBox(radius: size * .43, edge: 1.2),
        child: Text(text.toUpperCase(), style: ts(size, w: FontWeight.w700, c: Colors.white)),
      );
}

/// A progress bar (orange on dark).
Widget progressBar(double width, double value) => Container(
      width: width,
      height: 6,
      decoration: BoxDecoration(color: const Color(0x66FFFFFF), borderRadius: BorderRadius.circular(3)),
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        widthFactor: value < 0 ? 0.0 : (value > 1 ? 1.0 : value),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            color: const Color(0xFFF4752A),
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


/// The favorites mark: a tiny Tamé logo, with a little pop when a channel becomes a favorite.
class FavMark extends StatelessWidget {
  final double size;
  final bool filled; // false = just removed from Favorites: faded
  const FavMark({super.key, this.size = 18, this.filled = true});

  @override
  Widget build(BuildContext context) {
    final mark = Image.asset('assets/logo.png',
        width: size, height: size, fit: BoxFit.contain, filterQuality: FilterQuality.medium, semanticLabel: 'Favorite');
    if (!filled) return Opacity(opacity: 0.4, child: mark);
    return TweenAnimationBuilder<double>(
      key: const ValueKey('fav-on'),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 450),
      builder: (context, v, child) =>
          Transform.scale(scale: 1 + 0.35 * (v < 0.5 ? v / 0.5 : (1 - v) / 0.5), child: child),
      child: mark,
    );
  }
}

/// Splits a provider tag like "ᴺᵉʷ" or "ᴸᶦᵛᵉ" (tiny raised letters) off the end of a show title.
/// Returns the clean title and the tag word (NEW, LIVE, …) or null.
/// Provider names, tidied: "Adul_ Swim" → Adult Swim, "MTV_Classic" → MTV Classic.
final _xmas = RegExp(r'^\s*[(\[{|]?\s*(x-?mas|christmas)\s*[)\]}|:]+\s*|\s*[(\[{|]+\s*(x-?mas|christmas)\s*[)\]}|]*\s*$', caseSensitive: false);

/// "(Xmas) Hallmark" → "Hallmark": the tag says nothing about the channel.
String _noXmas(String n) {
  final t = n.replaceAll(_xmas, '').trim();
  return t.isEmpty ? n : t;
}

String tidyName(String n) => _noXmas(n)
    .replaceAll(RegExp(r'\bAdul_\s*Swim', caseSensitive: false), 'Adult Swim')
    .replaceAll('_', ' ')
    .replaceAll(RegExp(r'\s{2,}'), ' ')
    .trim();

/// Group names: also without "(Sports)" at the end, so long ones fit.
String tidyGroup(String n) {
  final t = tidyName(n).replaceFirst(RegExp(r'\s*\(sports?\)\s*$', caseSensitive: false), '');
  return t.isEmpty ? n : t;
}

/// Movie and network names: also "Abc" → ABC, "Amc+" → AMC+.
String tidyVod(String n) {
  const caps = {'abc', 'amc', 'bbc', 'bet', 'cbs', 'cnn', 'cw', 'espn', 'fx', 'hbo', 'hgtv', 'itv', 'mgm', 'mtv', 'nbc', 'nfl', 'own', 'pbs', 'sbs', 'tbs', 'tlc', 'tnt', 'tv', 'uk', 'usa', 'vh1', 'we', 'cbc', 'syfy', 'uktv', 'a&e'};
  return tidyGroup(n).split(' ').map((w) {
    final core = w.replaceAll('+', '').toLowerCase();
    return caps.contains(core) && core != 'we' && core != 'own' ? w.toUpperCase() : w;
  }).join(' ');
}

/// Listings that say nothing is on ("No Game Today") don't get the LIVE tag.
bool nothingOn(String title) =>
    RegExp(r'^\s*(no (game|games|event|events|match|matches|race|fight|program|programming)\b|off[ -]?air)', caseSensitive: false).hasMatch(title);

/// "NHL Hockey on 2026-12-27 at 08:00PM EST" → "NHL Hockey, Sunday, Dec 27 at 8:00 PM"
String tidyDates(String s) => s.replaceAllMapped(
      RegExp(r'(\s+on)?\s+(20\d\d)-(\d\d)-(\d\d)(?:\s+at)?\s+(\d{1,2}):(\d\d)\s*([AaPp][Mm])(\s+[A-Z]{2,4}\b)?'),
      (m) {
        const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
        const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
        final mo = int.parse(m[3]!), d = int.parse(m[4]!);
        if (mo < 1 || mo > 12 || d < 1 || d > 31) return m[0]!;
        final day = DateTime(int.parse(m[2]!), mo, d);
        // the time zone only shows when it isn't yours
        final zone = (m[8] ?? '').trim();
        final z = zone.isEmpty || zone == day.timeZoneName ? '' : ' $zone';
        return '${m[1] == null ? ' ' : ', '}${days[day.weekday - 1]}, ${months[mo - 1]} $d at ${int.parse(m[5]!)}:${m[6]} ${m[7]!.toUpperCase()}$z';
      },
    );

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

/// Small soft-gold word shown after a show title (New, Live…): no box, not bold.
class TagPill extends StatelessWidget {
  final String text;
  final double scale;
  const TagPill(this.text, {super.key, this.scale = 1});
  @override
  Widget build(BuildContext context) {
    final word = text.isEmpty ? text : text[0].toUpperCase() + text.substring(1).toLowerCase();
    return Transform.translate(
      offset: Offset(0, -5 * scale),
      child: Text(word, style: ts(10 * scale, w: FontWeight.w400, c: TP.softGold)),
    );
  }
}


/// Gets the place for the picture ready before a channel starts. Without this the box sets the picture up
/// twice (once to learn its size, then again), which is slower and could leave a channel stuck.
Future<void> readyPicture(Player p, VideoController vc, {int w = 1280, int h = 720}) async {
  if (!Platform.isAndroid) return;
  try {
    final handle = await p.handle.timeout(const Duration(seconds: 3));
    await vc.platform.future.timeout(const Duration(seconds: 3));
    await const MethodChannel('com.alexmercerind/media_kit_video').invokeMethod(
        'VideoOutputManager.SetSurfaceSize', {'handle': '$handle', 'width': '$w', 'height': '$h'}).timeout(const Duration(seconds: 2));
    for (var i = 0; i < 20 && vc.rect.value == null; i++) {
      await Future.delayed(const Duration(milliseconds: 25));
    }
    await Future.delayed(const Duration(milliseconds: 60));
  } catch (_) {}
}

/// The picture size to get ready for: the same as last time, which it nearly always is.
(int, int) sizeFrom(String saved) {
  final s = saved.split('x').map(int.tryParse).toList();
  return s.length == 2 && s[0] != null && s[1] != null ? (s[0]!, s[1]!) : (1280, 720);
}

/// How video is drawn. On Android TV boxes the "fast" path hands the stream straight to the
/// box's hardware decoder and onto the screen (no copying frames around), which keeps
/// live TV smooth and in sync on a Shield or Onn.
/// If a channel won't play that way, the app tries again with [compat], the slower but safer way.
VideoControllerConfiguration videoConfig({bool compat = false}) {
  if (Platform.isAndroid) {
    return compat
        ? const VideoControllerConfiguration()
        : const VideoControllerConfiguration(vo: 'mediacodec_embed', hwdec: 'mediacodec');
  }
  return VideoControllerConfiguration(enableHardwareAcceleration: !compat);
}


/// A remote button drawn as a thin glowing-blue outline with a white arrow or label inside.
class KeyCap extends StatelessWidget {
  final String k;
  const KeyCap(this.k, {super.key});
  @override
  Widget build(BuildContext context) {
    // every button name sits in its own soft box, so it never runs into the words next to it
    const icons = {
      '◀': [Icons.arrow_left_rounded],
      '▶': [Icons.arrow_right_rounded],
      '◀▶': [Icons.arrow_left_rounded, Icons.arrow_right_rounded],
      '▲▼': [Icons.arrow_drop_up_rounded, Icons.arrow_drop_down_rounded],
      '▲': [Icons.arrow_drop_up_rounded],
      '▼': [Icons.arrow_drop_down_rounded],
      '♥': [Icons.shield_rounded],
      'rw': [Icons.fast_rewind_rounded],
      'ff': [Icons.fast_forward_rounded],
    };
    final held = k.startsWith('Hold ') && icons.containsKey(k.substring(5));
    final ic = icons[held ? k.substring(5) : k];
    final small = k == '♥' || k == 'rw' || k == 'ff';
    return Container(
      height: 34,
      constraints: const BoxConstraints(minWidth: 38),
      padding: EdgeInsets.symmetric(horizontal: ic == null || held ? 11 : 5),
      decoration: charcoalBox(),
      child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        if (ic == null || held) Text(held ? 'Hold' : k, style: ts(17.5, w: FontWeight.w800, c: Colors.white)),
        if (held) const SizedBox(width: 2),
        for (final d in ic ?? const <IconData>[])
          // the triangles have a lot of empty space around them: trim it
          SizedBox(
            width: 23,
            child: OverflowBox(maxWidth: 52, maxHeight: 52, child: Icon(d, size: small ? 24 : 43, color: Colors.white)),
          ),
      ]),
    );
  }
}

/// Knows a held button from quick taps. Most remotes say "still held"; some wheels send a fast
/// string of separate presses instead, faster and shorter than a thumb can tap.
/// Goes by when the button was really pressed, not by when a busy screen got around to reading it.
class HoldSense {
  static final Stopwatch _clock = Stopwatch()..start();
  // Android stamps its keys in milliseconds, but Flutter hands them over as if they were microseconds
  static int _at(KeyEvent e) => Platform.isAndroid ? e.timeStamp.inMicroseconds : _clock.elapsedMilliseconds;

  /// How long a press has to last, in milliseconds. Back needs longer: a slow press must never count as a hold.
  final int? least;
  HoldSense({this.least});

  int _start = 0, _down = 0, _up = 0, _n = 0;
  bool _any = false, _blink = false, _repeated = false, _long = false;
  bool get blink => _blink; // let go faster than a thumb can
  bool repeats = false; // this remote says "still held", so a tap never has to wait to be sure
  bool fired = false; // this press has become a hold
  bool isNew = false; // the first signal of a press

  /// Feed it every down and repeat. True at the moment the press becomes a hold.
  bool down(KeyEvent e) {
    final t = _at(e);
    final repeat = e is KeyRepeatEvent;
    final gap = (t - _down).abs();
    // a thumb can lose the button for a moment in the middle of a long press
    final lost = !repeat && _long && !fired && (t - _up).abs() < 90;
    isNew = !_any || (!repeat && !lost && (_repeated || !(gap < 150 || (gap < 260 && _blink))));
    if (isNew) {
      _start = t;
      _n = 0;
      fired = false;
      _repeated = false;
    }
    _any = true;
    if (repeat) {
      _repeated = true;
      repeats = true;
    } else {
      _down = t;
    }
    _n++;
    // "still held" is only ever sent after a real hold; a string of quick presses has to last a bit longer
    return _check(t, repeat ? 330 : 430, repeat || lost || _n >= 4);
  }

  /// Feed it the release. True when the press turns out to have been a hold all along: a busy box can
  /// skip every "still held" in between, but the times on the press and the release are still right.
  bool up(KeyEvent e) {
    _up = _at(e);
    _blink = _up - _down < 25;
    _long = _up - _down > 150;
    return _check(_up, 480, _up - _down >= 480);
  }

  /// Another button on the wheel was touched while this one was held (a thumb that slid). Same hold, same clock.
  bool slip(KeyEvent e) {
    _up = _at(e);
    return _check(_up, 430, true);
  }

  /// How long ago this button was let go, by the times on the buttons themselves.
  int sinceUp(KeyEvent e) => _at(e) - _up;
  int get lasted => _up - _start;

  bool _check(int t, int ms, bool sure) {
    if (fired || !sure || t - _start < (least ?? ms)) return false;
    return fired = true;
  }
}

/// Keeps the highlighted row of a list in the middle of the view. The list moves together with the highlight:
/// at once while you scroll fast or jump from the last to the first, and with a short glide for a single press.
class Follow {
  final ScrollController list = ScrollController();
  DateTime _last = DateTime(2000);
  int _at = 0;

  void to(int i, double rowH) {
    void go() {
      if (!list.hasClients || !list.position.hasContentDimensions) return;
      final p = list.position;
      final t = (i * rowH + rowH / 2 - p.viewportDimension / 2).clamp(0.0, p.maxScrollExtent).toDouble();
      final now = DateTime.now();
      final quick = now.difference(_last).inMilliseconds < 260 || (i - _at).abs() > 1;
      _last = now;
      _at = i;
      if (quick) {
        list.jumpTo(t);
      } else {
        list.animateTo(t, duration: const Duration(milliseconds: 120), curve: Curves.easeOut);
      }
    }

    if (list.hasClients && list.position.hasContentDimensions) {
      go(); // before the next frame is drawn, so the highlight never shows without its row
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => go());
    }
  }

  /// For a list that is just being put on the screen.
  void fresh(int i, double rowH) => WidgetsBinding.instance.addPostFrameCallback((_) {
        _last = DateTime.now();
        to(i, rowH);
      });

  void dispose() => list.dispose();
}

/// A tile with depth: the one you're on rises toward you, with a soft shadow under it and light along the top.
class Lift3D extends StatelessWidget {
  final bool focused, ring;
  final double radius, grow;
  final Widget child;
  const Lift3D({super.key, required this.focused, required this.child, this.radius = 16, this.grow = 1.08, this.ring = true});

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return AnimatedScale(
      scale: focused ? grow : 1,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: r,
          boxShadow: focused
              ? const [
                  BoxShadow(color: Color(0x99000000), blurRadius: 34, offset: Offset(0, 20)),
                  BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 4)),
                ]
              : const [BoxShadow(color: Color(0x4D000000), blurRadius: 9, offset: Offset(0, 4))],
        ),
        child: ClipRRect(
          borderRadius: r,
          child: Stack(fit: StackFit.expand, children: [
            child,
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: const Alignment(.1, .6),
                    colors: [Color(focused ? 0x38FFFFFF : 0x0FFFFFFF), const Color(0x00FFFFFF)],
                  ),
                ),
              ),
            ),
            if (ring)
              IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: r,
                    border: Border.all(color: focused ? Colors.white : const Color(0x24FFFFFF), width: focused ? 3 : 1),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// "Takedown - S01E01 - Dump Truck Guy" → "Dump Truck Guy": the show and number are already on the screen.
String tidyEpisode(String title, String show) {
  var t = title.trim();
  if (show.isNotEmpty && t.toLowerCase().startsWith(show.toLowerCase())) {
    final rest = t.substring(show.length);
    if (RegExp(r'^\s*($|[-–:·|(]|[Ss]\d{1,2}\s*[Ee]\d)').hasMatch(rest)) t = rest;
  }
  return t
      .replaceFirst(RegExp(r'^[\s\-–:·|]*(\((19|20)\d\d\))?[\s\-–:·|]*'), '')
      .replaceFirst(RegExp(r'^[Ss]\d{1,2}\s*[Ee]\d{1,4}[\s\-–:·|.]*'), '')
      .trim();
}

/// Artwork from the big movie picture site comes in several sizes: ask for a sharp one.
String sharp(String url, {bool wide = false}) => url.replaceFirstMapped(
    RegExp(r'(image\.tmdb\.org/t/p/)w(\d+)(?=/)'),
    (m) => int.parse(m[2]!) < (wide ? 1280 : 500) ? '${m[1]}${wide ? 'w1280' : 'w500'}' : m[0]!);


/// Captions: big white letters with a soft dark edge, no box behind them.
SubtitleViewConfiguration captionLook(String size, {double lift = 0}) => SubtitleViewConfiguration(
      style: TextStyle(
        fontFamily: 'Roboto',
        fontSize: const {'m': 38.0, 'xl': 66.0}[size] ?? 52.0,
        height: 1.25,
        fontWeight: FontWeight.w600,
        color: Colors.white,
        decoration: TextDecoration.none,
        shadows: const [
          Shadow(color: Color(0xE6000000), blurRadius: 3, offset: Offset(1.5, 1.5)),
          Shadow(color: Color(0xE6000000), blurRadius: 3, offset: Offset(-1.5, -1.5)),
          Shadow(color: Color(0xE6000000), blurRadius: 3, offset: Offset(1.5, -1.5)),
          Shadow(color: Color(0xE6000000), blurRadius: 3, offset: Offset(-1.5, 1.5)),
          Shadow(color: Color(0x99000000), blurRadius: 14),
        ],
      ),
      padding: EdgeInsets.fromLTRB(40, 0, 40, 40 + lift),
    );

/// The same pop-up message everywhere: charcoal, down in the corner.
class CornerNote extends StatelessWidget {
  final String text;
  const CornerNote(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(maxWidth: 520),
        padding: const EdgeInsets.fromLTRB(20, 17, 26, 17),
        decoration: charcoalBox(radius: 14, line: const Color(0x40FFFFFF)).copyWith(
          boxShadow: const [BoxShadow(color: Color(0xA6000000), blurRadius: 30, offset: Offset(0, 12))],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const FavMark(size: 38),
          const SizedBox(width: 16),
          Flexible(child: Text(text, maxLines: 3, style: ts(22, w: FontWeight.w600, c: Colors.white, h: 1.25))),
        ]),
      );
}

/// "Are you sure?": a charcoal box that owns the screen. The safe answer is on the left.
class AskBox extends StatelessWidget {
  final String title, sub, no, yes;
  final int at;
  final void Function(int) onTap;
  const AskBox({super.key, required this.title, required this.sub, required this.no, required this.yes, required this.at, required this.onTap});

  @override
  Widget build(BuildContext context) {
    Widget btn(String label, int i) {
      final on = at == i;
      return Expanded(
        child: GestureDetector(
          onTap: () => onTap(i),
          child: AnimatedScale(
            scale: on ? 1.04 : 1,
            duration: const Duration(milliseconds: 150),
            child: Container(
              height: 45,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: on ? Colors.white : const Color(0x14FFFFFF),
                borderRadius: BorderRadius.circular(12),
                // the one that ends something has a hint of orange
                border: Border.all(color: on ? Colors.white : (i == 1 ? const Color(0xB3F4752A) : const Color(0x66FFFFFF)), width: 1.6),
                boxShadow: on ? const [BoxShadow(color: Color(0x80000000), blurRadius: 18, offset: Offset(0, 8))] : null,
              ),
              child: Text(label, style: ts(17.5, w: FontWeight.w800, c: on ? const Color(0xFF1A1C20) : Colors.white)),
            ),
          ),
        ),
      );
    }

    return ColoredBox(
      color: const Color(0xC7050608), // the screen behind goes dark, so the box owns it
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: .94, end: 1),
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeOutCubic,
          builder: (context, v, child) => Transform.scale(scale: v, child: child),
          child: Container(
            width: 380,
            padding: const EdgeInsets.fromLTRB(28, 24, 28, 26),
            decoration: charcoalBox(radius: 22, line: const Color(0x47FFFFFF)).copyWith(
              boxShadow: const [BoxShadow(color: Color(0xCC000000), blurRadius: 60, offset: Offset(0, 24))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/logo.png', width: 60, filterQuality: FilterQuality.medium),
              const SizedBox(height: 12),
              Text(title, textAlign: TextAlign.center, style: ts(22.5, w: FontWeight.w800, c: Colors.white)),
              if (sub.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(sub, textAlign: TextAlign.center, style: ts(15.5, c: const Color(0xE6FFFFFF), h: 1.35)),
              ],
              const SizedBox(height: 20),
              Row(children: [btn(no, 0), const SizedBox(width: 13), btn(yes, 1)]),
            ]),
          ),
        ),
      ),
    );
  }
}
