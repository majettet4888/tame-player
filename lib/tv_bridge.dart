import 'dart:io';

import 'package:flutter/services.dart';

/// An app installed on this TV box.
class TvApp {
  final String pkg, label;
  const TvApp(this.pkg, this.label);
}

/// Things only the TV box itself can do: open other apps, listen when you press the microphone.
/// On a laptop every call quietly answers "not available".
class TvBridge {
  static const _ch = MethodChannel('tame/tv');

  static Future<T?> _call<T>(String m, [Object? args]) async {
    try {
      return await _ch.invokeMethod<T>(m, args);
    } catch (_) {
      return null;
    }
  }

  static Future<List<TvApp>> apps() async {
    final l = await _call<List<Object?>>('apps') ?? const [];
    return [
      for (final e in l)
        if (e is Map) TvApp('${e['pkg']}', '${e['label']}'),
    ];
  }

  /// The app's own wide picture (or its icon), straight from the box.
  static Future<Uint8List?> picture(String pkg) => _call<Uint8List>('picture', pkg);
  static Future<bool> open(String pkg) async => await _call<bool>('open', pkg) ?? false;
  static Future<bool> store(String pkg) async => await _call<bool>('store', pkg) ?? false;

  /// Opens the listening screen and gives back what was said. null = nothing heard or not available.
  static Future<String?> listen(String prompt) => _call<String>('listen', prompt);
  /// Holding BACK in another app brings you back here, once you've turned it on in the box's settings.
  static Future<bool> backOn() async => await _call<bool>('backOn') ?? false;
  static Future<bool> backSettings() async => await _call<bool>('backSettings') ?? false;
  static Future<bool> mayInstall() async => await _call<bool>('mayInstall') ?? false;
  static Future<bool> install(String path) async => await _call<bool>('install', path) ?? false;
  static Future<String?> cacheDir() => _call<String>('cacheDir');

  // the backup file: on a TV box in the app's own space and in Downloads, on a laptop in Documents
  static File get _file => File('${Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '.'}${Platform.pathSeparator}Documents${Platform.pathSeparator}Tame Player backup.json');

  static Future<String?> saveBackup(String text) async {
    if (Platform.isAndroid) return _call<String>('saveBackup', text);
    try {
      await _file.parent.create(recursive: true);
      await _file.writeAsString(text);
      return _file.path;
    } catch (_) {
      return null;
    }
  }

  static Future<String?> readBackup() async {
    if (Platform.isAndroid) return _call<String>('readBackup');
    try {
      return await _file.readAsString();
    } catch (_) {
      return null;
    }
  }

  static Future<String> maker() async => (await _call<String>('maker') ?? '').toLowerCase();

  /// When and why Android closed the app without being asked, the newest first. Empty = it never did.
  static const _pretend = bool.fromEnvironment('APPS'); // only in the picture tests on a laptop
  static Future<List<Map<String, dynamic>>> lastCrash() async => [
        if (_pretend) ...[
          {'when': 'Dec 24, 10:06 AM', 'why': 'video', 'code': 'SIGSEGV', 'trace': 'thread: demux\nav_read_frame  libavformat.so\nmpv_render  libmpv.so'},
          {'when': 'Dec 22, 8:41 PM', 'why': 'memory', 'code': '9'},
        ],
        for (final e in await _call<List<Object?>>('lastCrash') ?? const [])
          if (e is Map) {for (final x in e.entries) '${x.key}': x.value},
      ];
  static Future<bool> canListen() async => await _call<bool>('canListen') ?? _pretend;
}
