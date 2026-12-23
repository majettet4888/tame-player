import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'main.dart';
import 'state.dart';
import 'xtream.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  const size = String.fromEnvironment('SIZE', defaultValue: 'large');
  SharedPreferences.setMockInitialValues({'opt_guidesize': size, 'opt_introsound': 'off', 'opt_guideLook': const String.fromEnvironment('LOOK', defaultValue: 'cocoa'), 'opt_tvcolor': const String.fromEnvironment('TVC', defaultValue: 'on')});
  FlutterSecureStorage.setMockInitialValues({});
  final app = AppState();
  await app.load();
  app.resetRange();
  final h = floor30(DateTime.now());
  DateTime t(int m) => h.add(Duration(minutes: m));
  Program p(int a, int b, String s, [String d = '']) => Program(t(a), t(b), s, d);
  String ic(String n) => 'http://127.0.0.1:8099/$n.png';
  const news = 'Hyper-local news, weather, traffic, politics, investigative reports and more from across the county.';
  final data = <(Channel, List<Program>)>[
    (Channel(id: 227, num: 227, name: 'Washington DC MY20 WDCA', catId: 'a', hue: 200, icon: ic('20')),
      [p(0, 30, '25 Words or Less'), p(30, 60, 'Divorce Court'), p(60, 90, 'Divorce Court'), p(90, 150, 'Tamron Hall')]),
    (Channel(id: 228, num: 228, name: 'Greensboro NC CBS 2 WFMY', catId: 'a', hue: 100, icon: ic('2'), catchup: true),
      [p(-150, -90, 'CBS Mornings'), p(-90, -30, 'WFMY News 2 Early'), p(-30, 30, 'WFMY News 2 This Morning'), p(30, 90, "Let's Make a Deal"), p(90, 150, 'The Price Is Right')]),
    (Channel(id: 229, num: 229, name: 'NBC US National WNBC', catId: 'a', hue: 20, icon: ic('4')),
      [p(-90, -30, 'Today'), p(-30, 30, 'Today 3rd Hour'), p(30, 90, 'Today With Jenna & Sheinelle'), p(90, 115, 'News 4 NY at 11'), p(115, 150, 'NBC News Daily')]),
    (Channel(id: 230, num: 230, name: 'News 12 Westchester', catId: 'a', hue: 210, icon: ic('12')),
      [p(0, 30, 'News 12 Westchester ᴺᵉʷ', news), p(30, 60, 'News 12 Westchester', news), p(60, 90, 'Be Well'), p(90, 120, 'News 12 Westchester'), p(120, 150, 'News 12')]),
    (Channel(id: 231, num: 231, name: 'Flint Michigan ABC 12 WJRT', catId: 'a', hue: 300, icon: ic('7')),
      [p(-30, 30, 'The Lord of the Rings: The Fellowship of the Ring Extended', news), p(30, 90, 'Live with Kelly and Mark'), p(90, 150, 'The View')]),
    (Channel(id: 1232, num: 1232, name: 'Cartoons', catId: 'a', hue: 60),
      [p(0, 10, 'Short One'), p(10, 15, 'Tiny'), p(15, 30, 'Quarter Hour'), p(30, 45, 'Mister Rogers'), p(45, 110, 'Movie'), p(110, 150, 'Edge Show')]),
    (Channel(id: 233, num: 233, name: 'No Guide TV', catId: 'a', hue: 60), []),
    (Channel(id: 234, num: 234, name: 'Premium Channel', catId: 'b', hue: 60), [p(0, 300, 'A Very Long Movie Marathon')]),
  ];
  app.accounts = [Account(name: 'Demo', server: 'http://127.0.0.1:8099', user: 'x', pass: 'x')];
  app.active = 0;
  app.cats = const [ChannelGroup('a', 'Demo'), ChannelGroup('b', 'Premium')];
  app.lastChannelId = 229;
  app.favs = {228, 229, 231, 234};
  app.channels = [for (final d in data) d.$1];
  app.byId = {for (final c in app.channels) c.id: c};
  app.catCounts = {'a': data.length - 1, 'b': 1};
  for (final d in data) {
    if (d.$2.isNotEmpty) app.loadedEpg[d.$1.id] = d.$2;
  }
  app.reminders = [{'ch': 231, 'start': DateTime.now().add(const Duration(seconds: 165)).millisecondsSinceEpoch, 'title': 'Live with Kelly and Mark'}];
  timeDilation = 1;
  runApp(TameApp(app: app));
}
