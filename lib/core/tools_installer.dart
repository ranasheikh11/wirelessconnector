import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'logger.dart';

/// Downloads scrcpy (which ships adb too) into the app's own data folder.
///
/// * Source: the official Genymobile/scrcpy GitHub release, nothing else.
/// * Every archive is checked against a SHA-256 pinned in this file.
/// * Runs only when the user asks for it. Nothing else is sent anywhere.
class ToolsInstaller extends ChangeNotifier {
  static const version = 'v5.1';
  static const _base = 'https://github.com/Genymobile/scrcpy/releases/download/$version';

  static const _assets = <String, ({String name, String sha256, int mb})>{
    'macos-arm64': (
      name: 'scrcpy-macos-aarch64-$version.tar.gz',
      sha256: '7b7a3323ab4936bcfee60b4312c58406a8367339f528f5d3a0b871798a8eaa26',
      mb: 13,
    ),
    'macos-x64': (
      name: 'scrcpy-macos-x86_64-$version.tar.gz',
      sha256: '54a6b3184c72d6fb1a0dda7cb1f38cc6c83ea76f1d8d5ff221fe1a6870a2af93',
      mb: 14,
    ),
    'linux-x64': (
      name: 'scrcpy-linux-x86_64-$version.tar.gz',
      sha256: '2baf9aa7ce484f23fea9acde48dc9d339a271c04ba36df301a6741ffa96e769e',
      mb: 18,
    ),
    'windows-x64': (
      name: 'scrcpy-win64-$version.zip',
      sha256: 'c605b06a5875f54dcceecc499dcee0eca0e3102ecfacf738660c12dbcbdc78d4',
      mb: 12,
    ),
    'windows-x86': (
      name: 'scrcpy-win32-$version.zip',
      sha256: 'cc2a110e7caa93f32aa2c9a0cc2d5e8158fabfb07e30e38a276f04839986b641',
      mb: 10,
    ),
    'windows-arm64': (
      name: 'scrcpy-winarm64-$version.zip',
      sha256: 'd8ef91552640f896fd79a8d09e0ed7b8dac7fc43263e26e4203b680c7a287ddc',
      mb: 10,
    ),
  };

  bool busy = false;
  double? progress; // 0..1, null = indeterminate
  String stage = '';
  String? error;

  Directory? _root;

  String get _exeExt => Platform.isWindows ? '.exe' : '';

  Future<String> _platformKey() async {
    if (Platform.isMacOS) {
      final r = await Process.run('uname', ['-m']);
      return (r.stdout as String).trim() == 'arm64' ? 'macos-arm64' : 'macos-x64';
    }
    if (Platform.isWindows) {
      final a = (Platform.environment['PROCESSOR_ARCHITEW6432'] ??
              Platform.environment['PROCESSOR_ARCHITECTURE'] ??
              'AMD64')
          .toUpperCase();
      if (a == 'ARM64') return 'windows-arm64';
      if (a == 'X86') return 'windows-x86';
      return 'windows-x64';
    }
    final r = await Process.run('uname', ['-m']);
    final m = (r.stdout as String).trim();
    return m == 'x86_64' ? 'linux-x64' : 'linux-$m';
  }

  /// Approximate download size in MB, for the consent text.
  Future<int?> get downloadSizeMb async => _assets[await _platformKey()]?.mb;

  Future<Directory> _toolsDir() async {
    if (_root != null) return _root!;
    final support = await getApplicationSupportDirectory();
    _root = Directory('${support.path}${Platform.pathSeparator}tools');
    return _root!;
  }

  /// Returns the path of a tool installed by us, or null.
  Future<String?> find(String tool) async {
    try {
      final dir = Directory('${(await _toolsDir()).path}${Platform.pathSeparator}scrcpy-$version');
      if (!await dir.exists()) return null;
      final wanted = '$tool$_exeExt';
      await for (final e in dir.list(recursive: true, followLinks: false)) {
        if (e is File && e.uri.pathSegments.last == wanted) return e.path;
      }
    } catch (_) {}
    return null;
  }

  void _set({String? stage, double? progress, bool keepProgress = false}) {
    if (stage != null) this.stage = stage;
    if (!keepProgress) this.progress = progress;
    notifyListeners();
  }

  Future<bool> install() async {
    if (busy) return false;
    busy = true;
    error = null;
    _set(stage: 'Preparing…', progress: null);

    final tools = await _toolsDir();
    final tmp = Directory('${tools.path}${Platform.pathSeparator}.tmp');
    try {
      final key = await _platformKey();
      final asset = _assets[key];
      if (asset == null) {
        throw 'No prebuilt scrcpy for this computer ($key). Install it with your package manager.';
      }
      if (await tmp.exists()) await tmp.delete(recursive: true);
      await tmp.create(recursive: true);

      final archive = File('${tmp.path}${Platform.pathSeparator}${asset.name}');
      await _download('$_base/${asset.name}', archive);

      _set(stage: 'Verifying download…', progress: null);
      final digest = await sha256.bind(archive.openRead()).first;
      if (digest.toString() != asset.sha256) {
        throw 'The downloaded file failed its integrity check, so it was deleted. Please try again.';
      }

      _set(stage: 'Unpacking…', progress: null);
      final out = Directory('${tmp.path}${Platform.pathSeparator}out');
      await out.create();
      final r = await Process.run('tar', ['-xf', archive.path, '-C', out.path]);
      if (r.exitCode != 0) throw 'Could not unpack the download: ${r.stderr}';

      final dest = Directory('${tools.path}${Platform.pathSeparator}scrcpy-$version');
      if (await dest.exists()) await dest.delete(recursive: true);
      await out.rename(dest.path);

      if (!Platform.isWindows) {
        for (final t in ['scrcpy', 'adb']) {
          final p = await find(t);
          if (p != null) await Process.run('chmod', ['+x', p]);
        }
      }
      if (await find('scrcpy') == null) throw 'The download did not contain scrcpy.';

      AppLogger.log('Setup: scrcpy $version installed');
      return true;
    } catch (e) {
      error = e.toString();
      AppLogger.error('Setup failed: $e');
      return false;
    } finally {
      try {
        if (await tmp.exists()) await tmp.delete(recursive: true);
      } catch (_) {}
      busy = false;
      progress = null;
      stage = '';
      notifyListeners();
    }
  }

  Future<void> _download(String url, File target) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set(HttpHeaders.userAgentHeader, 'WirelessConnect');
      final res = await req.close().timeout(const Duration(seconds: 30));
      if (res.statusCode != 200) {
        throw 'Download failed (HTTP ${res.statusCode}). Check your internet connection.';
      }
      final total = res.contentLength;
      var got = 0;
      final sink = target.openWrite();
      try {
        await for (final chunk in res.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          got += chunk.length;
          _set(
            stage: 'Downloading… ${(got / 1048576).toStringAsFixed(1)} MB',
            progress: total > 0 ? got / total : null,
          );
        }
      } finally {
        await sink.close();
      }
    } on SocketException {
      throw 'No internet connection.';
    } on TimeoutException {
      throw 'The download timed out. Please try again.';
    } finally {
      client.close(force: true);
    }
  }
}
