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
  app.accounts = [Account(name: 'Subscription 1', server: 'http://${const String.fromEnvironment('HOST', defaultValue: '127.0.0.1')}:8099', user: 'x', pass: 'x')];
  app.openAccount(0).then((_) {
    app.favs.addAll({101, 103});
    app.reminders = [{'ch': 105, 'start': DateTime.now().add(const Duration(seconds: int.fromEnvironment('REMIND', defaultValue: 100000))).millisecondsSinceEpoch, 'title': 'Champs 2022'}];
  });
  timeDilation = 1;
  runApp(TameApp(app: app));
}
