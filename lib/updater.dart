import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';

import 'package:http/http.dart' as http;

import 'tv_bridge.dart';

/// Build number baked in by GitHub when it builds the app (0 = built by hand).
const int kBuild = int.fromEnvironment('BUILD', defaultValue: 0);

const _latestUrl = 'https://api.github.com/repos/majettet4888/tame-player/releases/latest';

class UpdateInfo {
  final int build;
  final String url;
  const UpdateInfo(this.build, this.url);
}

/// Asks GitHub for the newest build. Returns it if it's newer than this one.
Future<UpdateInfo?> checkForUpdate() async {
  if (kBuild == 0) return null;
  try {
    final r = await http.get(
      Uri.parse(_latestUrl),
      headers: const {'Accept': 'application/vnd.github+json', 'User-Agent': 'TamePlayer'},
    ).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return null;
    final j = jsonDecode(r.body);
    if (j is! Map) return null;
    final n = int.tryParse('${j['tag_name']}'.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    if (n <= kBuild) return null;
    final want = Platform.isWindows ? 'TamePlayer-Windows.zip' : 'TamePlayer.apk';
    final assets = j['assets'];
    if (assets is! List) return null;
    for (final a in assets) {
      if (a is Map && a['name'] == want) return UpdateInfo(n, '${a['browser_download_url']}');
    }
  } catch (_) {}
  return null;
}

bool get canInstallUpdates => Platform.isWindows || Platform.isAndroid;

/// Gets the new version and installs it. Android always asks once before it installs.
Future<String?> installUpdate(UpdateInfo u, void Function(double progress) onProgress) async {
  if (!Platform.isAndroid) {
    await installWindowsUpdate(u, onProgress);
    return null;
  }
  if (!await TvBridge.mayInstall()) return 'permission';
  final dir = await TvBridge.cacheDir();
  if (dir == null) throw Exception('No room for the update');
  final f = File('$dir/TamePlayer.apk');
  await _download(u.url, f, onProgress);
  onProgress(1);
  if (!await TvBridge.install(f.path)) throw Exception('The installer did not open');
  return null;
}

Future<void> _download(String url, File to, void Function(double progress) onProgress) async {
  final client = http.Client();
  try {
    final res = await client.send(http.Request('GET', Uri.parse(url)));
    if (res.statusCode != 200) throw Exception('Download failed (${res.statusCode})');
    final total = res.contentLength ?? 0;
    var got = 0, told = 0;
    final sink = to.openWrite();
    await for (final chunk in res.stream) {
      sink.add(chunk);
      got += chunk.length;
      final pc = total > 0 ? got * 100 ~/ total : 0;
      if (pc > told && pc < 100) onProgress((told = pc) / 100);
    }
    await sink.close();
    if (total > 0 && got != total) throw Exception('The download stopped early');
  } finally {
    client.close();
  }
}

/// Windows: downloads the new build, then a small script swaps the files and reopens the app.
Future<void> installWindowsUpdate(UpdateInfo u, void Function(double progress) onProgress) async {
  final tmp = await Directory.systemTemp.createTemp('tameplayer_update');
  final zip = File('${tmp.path}\\update.zip');
  await _download(u.url, zip, onProgress);

  final exe = Platform.resolvedExecutable;
  final appDir = File(exe).parent.path;
  final unzipTo = '${tmp.path}\\new';
  String q(String v) => "'${v.replaceAll("'", "''")}'"; // PowerShell single-quoted string
  // unzip now, while the app is still open, so the closed time is just a quick copy
  final zipPath = zip.path;
  await Isolate.run(() => extractFileToDisk(zipPath, unzipTo));
  final script = File('${tmp.path}\\update.ps1');
  await script.writeAsString([
    r"$ProgressPreference = 'SilentlyContinue'",
    'Wait-Process -Id $pid -Timeout 20 -ErrorAction SilentlyContinue',
    'Start-Sleep -Milliseconds 300',
    "Copy-Item -Path ${q('$unzipTo\\*')} -Destination ${q(appDir)} -Recurse -Force",
    'Start-Process -FilePath ${q(exe)}',
    '',
  ].join('\r\n'));
  // Run the installer hidden through Windows Script Host (a windowless program), with a log for troubleshooting.
  final log = '${tmp.path}\\update.log';
  final ps = 'powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "${script.path}" > "$log" 2>&1';
  final vbs = File('${tmp.path}\\update.vbs');
  await vbs.writeAsString('CreateObject("WScript.Shell").Run "cmd /c ${ps.replaceAll('"', '""')}", 0, False\r\n');
  try {
    await Process.start('wscript.exe', ['//B', '//Nologo', vbs.path], mode: ProcessStartMode.detached);
  } catch (_) {
    // last resort: visible window, but it works
    await Process.start('powershell', ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', script.path], mode: ProcessStartMode.detached);
  }
  onProgress(1);
  await Future.delayed(const Duration(milliseconds: 1500)); // let the app show "installing"
  exit(0);
}
