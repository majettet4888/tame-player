import 'package:flutter/material.dart';
const a = Color(0xFF5A3826), b = Color(0xFF33201A), c = Color(0xFF160C09);
void main() {
  Widget g(Gradient x) => Expanded(child: DecoratedBox(decoration: BoxDecoration(gradient: x), child: const SizedBox.expand()));
  const t = Alignment.topCenter, d = Alignment.bottomCenter;
  final many = [for (var i = 0; i <= 20; i++) i / 20 < .46 ? Color.lerp(a, b, i / 20 / .46)! : Color.lerp(b, c, (i / 20 - .46) / .54)!];
  runApp(Directionality(textDirection: TextDirection.ltr, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    g(const LinearGradient(begin: t, end: d, colors: [a, b, c], stops: [0, .46, 1])),
    g(const LinearGradient(begin: Alignment(-.02, -1), end: Alignment(.02, 1), colors: [a, b, c], stops: [0, .46, 1])),
    g(const LinearGradient(begin: Alignment(-.5, -1), end: Alignment(.5, 1), colors: [a, b, c], stops: [0, .46, 1])),
    g(const LinearGradient(begin: t, end: d, colors: [a, b, c])),
    g(const LinearGradient(begin: t, end: d, colors: [a, c])),
    g(LinearGradient(begin: t, end: d, colors: many)),
    g(const RadialGradient(center: Alignment(0, -12), radius: 60, colors: [a, a, b, c], stops: [0, .1, .5, 1])),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(flex: 46, child: DecoratedBox(decoration: const BoxDecoration(gradient: LinearGradient(begin: t, end: d, colors: [a, b])))),
      Expanded(flex: 54, child: DecoratedBox(decoration: const BoxDecoration(gradient: LinearGradient(begin: t, end: d, colors: [b, c])))),
    ])),
  ])));
}
