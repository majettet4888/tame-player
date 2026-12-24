import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'state.dart';
import 'tame_premium_look.dart';
import 'theme.dart';
import 'widgets.dart';
import 'xtream.dart';

/// One channel on the shelf along the bottom: its logo, what's on, and how much is left.
class ShelfCard extends StatelessWidget {
  final AppState app;
  final Channel ch;
  final int number;
  final bool playing, focused;
  final DateTime now;
  const ShelfCard({super.key, required this.app, required this.ch, required this.number, required this.playing, required this.focused, required this.now});

  @override
  Widget build(BuildContext context) {
    final f = focused;
    final p = app.progAt(ch, now);
    final noInfo = p.placeholder;
    final nx = noInfo ? p : app.progAt(ch, p.end);
    final next = noInfo || nx.placeholder || identical(nx, p) ? null : nx;
    final ink = f ? TameText.inkOnWhite : Colors.white;
    final soft = f ? const Color(0xFF33373E) : TameText.about;
    final m = math.max(0, (p.end.difference(now).inSeconds / 60).ceil());
    final left = m >= 60 ? '${m ~/ 60}h ${m % 60}m left' : '${m}m left';
    return Lift3D(
          focused: focused,
          ring: !f,
          grow: app.fx == 'off' ? 1 : 1.07,
          child: ColoredBox(
            color: f ? Colors.white : const Color(0xFF2C2E33),
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(width: 7, child: ColoredBox(color: f ? const Color(0xFFC8551B) : Colors.transparent)),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(9, 12, 14, 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      ChannelBadge(ch: ch, w: 54, h: 34, fontSize: 13),
                      const SizedBox(width: 9),
                      Text('$number', style: ts(16, w: FontWeight.w500, c: soft)),
                      const Spacer(),
                      if (app.favs.contains(ch.id))
                        Image.asset('assets/logo.png', width: 19, height: 19, filterQuality: FilterQuality.medium),
                      if (playing) ...[
                        const SizedBox(width: 6),
                        SizedBox(height: 24, child: PlayMark(size: 24, color: f ? const Color(0xFFC8551B) : TameText.gold)),
                      ],
                    ]),
                    const SizedBox(height: 5),
                    Text(app.nameOf(ch), maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(15, c: soft)),
                    const SizedBox(height: 2),
                    Text(noInfo ? 'No guide info' : splitTag(p.title).$1,
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: ts(17, w: FontWeight.w700, c: ink, h: 1.12)),
                    const Spacer(),
                    if (!noInfo)
                      Row(children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: SizedBox(
                              height: 4,
                              child: ColoredBox(
                                color: f ? const Color(0xFFD9DBE0) : const Color(0x4DFFFFFF),
                                child: FractionallySizedBox(
                                  alignment: Alignment.centerLeft,
                                  widthFactor: (now.difference(p.start).inSeconds / math.max(1, p.end.difference(p.start).inSeconds)).clamp(0.0, 1.0).toDouble(),
                                  child: const ColoredBox(color: TameText.progress),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(left, style: ts(13.5, c: soft)),
                      ]),
                    if (next != null) ...[
                      const SizedBox(height: 3),
                      Text('Next: ${splitTag(next.title).$1}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13.5, w: FontWeight.w500, c: soft)),
                    ],
                  ]),
                ),
              ),
            ]),
          ),
        );
  }
}
