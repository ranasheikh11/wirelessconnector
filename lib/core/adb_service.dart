import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:multicast_dns/multicast_dns.dart';

import 'device_model.dart';
import 'logger.dart';
import 'tools_installer.dart';

class AdbResult {
  final int exitCode;
  final Uint8List stdoutBytes;
  final String stderr;
  AdbResult(this.exitCode, this.stdoutBytes, this.stderr);

  String get stdout => utf8.decode(stdoutBytes, allowMalformed: true);
  bool get ok => exitCode == 0;
}

class RawDevice {
  final String id;
  final String state;
  final String model;
  RawDevice(this.id, this.state, this.model);

  Transport get transport =>
      id.contains(':') || id.contains('_adb-tls-connect') ? Transport.wifi : Transport.usb;
}

class DeviceDetails {
  final String model, manufacturer, android, serial;
  final int battery;
  DeviceDetails(this.model, this.manufacturer, this.android, this.serial, this.battery);
}

class LaunchResult {
  final bool ok;
  final Process? process;
  final String? error;
  LaunchResult.ok(this.process)
      : ok = true,
        error = null;
  LaunchResult.fail(this.error)
      : ok = false,
        process = null;
}

class AdbFile {
  final String name;
  final String path;
  final bool isDirectory;
  final int size;
  final DateTime? modifiedAt;
  AdbFile({
    required this.name,
    required this.path,
    required this.isDirectory,
    required this.size,
    this.modifiedAt,
  });
}

class MdnsDevice {
  final String name;
  final String type;
  final String ip;
  final String port;
  MdnsDevice({required this.name, required this.type, required this.ip, required this.port});

  bool get isPairing => type.contains('pairing');
  bool get isConnect => type.contains('connect');
}

enum Reach { open, closed, unreachable, timeout }
enum PairResult { success, failed, timeout }
enum ConnectResult { success, refused, failed, timeout }

/// Wraps every adb / scrcpy invocation.
///
/// Paths are resolved from the environment, never hard-coded to a user.
/// Everything stays on this computer and the local network.
class AdbService {
  AdbService(this.tools);

  final ToolsInstaller tools;
  static const _defaultTimeout = Duration(seconds: 10);

  String? _adbPath;
  String? _scrcpyPath;

  // ── Path resolution ───────────────────────────────────────

  String get _sep => Platform.isWindows ? r'\' : '/';
  String get _ext => Platform.isWindows ? '.exe' : '';

  Future<String?> _which(String name) async {
    try {
      final r = Platform.isWindows
          ? await Process.run('where', [name]).timeout(const Duration(seconds: 5))
          : await Process.run('/bin/bash', ['-l', '-c', 'command -v $name']).timeout(const Duration(seconds: 5));
      if (r.exitCode == 0) {
        final first = (r.stdout as String).trim().split(RegExp(r'\r?\n')).first.trim();
        if (first.isNotEmpty && await File(first).exists()) return first;
      }
    } catch (_) {}
    return null;
  }

  Future<String?> _firstExisting(Iterable<String> paths) async {
    for (final p in paths) {
      if (p.isNotEmpty && await File(p).exists()) return p;
    }
    return null;
  }

  /// Forget cached paths (after installing tools).
  void resetPaths() {
    _adbPath = null;
    _scrcpyPath = null;
  }

  Future<String?> resolveAdb() async {
    if (_adbPath != null) return _adbPath;
    final env = Platform.environment;
    final home = env['HOME'] ?? env['USERPROFILE'] ?? '';
    final sdk = env['ANDROID_HOME'] ?? env['ANDROID_SDK_ROOT'];

    _adbPath = await _which('adb') ??
        await _firstExisting([
          if (sdk != null && sdk.isNotEmpty) '$sdk${_sep}platform-tools${_sep}adb$_ext',
          '$home${_sep}Library${_sep}Android${_sep}sdk${_sep}platform-tools${_sep}adb',
          '$home${_sep}Android${_sep}Sdk${_sep}platform-tools${_sep}adb',
          '${env['LOCALAPPDATA'] ?? ''}${_sep}Android${_sep}Sdk${_sep}platform-tools${_sep}adb.exe',
          '/opt/homebrew/bin/adb',
          '/usr/local/bin/adb',
          '/usr/bin/adb',
        ]) ??
        await tools.find('adb');
    return _adbPath;
  }

  Future<String?> resolveScrcpy() async {
    if (_scrcpyPath != null) return _scrcpyPath;
    _scrcpyPath = await _which('scrcpy') ??
        await _firstExisting(['/opt/homebrew/bin/scrcpy', '/usr/local/bin/scrcpy', '/usr/bin/scrcpy']) ??
        await tools.find('scrcpy');
    return _scrcpyPath;
  }

  Map<String, String> _env(String? adb) {
    final env = Map<String, String>.from(Platform.environment);
    // macOS uses the system Bonjour backend by default and works with it.
    // Windows and Linux need adb's built-in mDNS for discovery.
    if (!Platform.isMacOS) env['ADB_MDNS_OPENSCREEN'] = '1';
    if (adb != null) env['ADB'] = adb;
    return env;
  }

  // ── Process runner ────────────────────────────────────────

  /// Runs adb. Kills it on timeout, drains both pipes, never throws on a
  /// non-zero exit code.
  Future<AdbResult> run(
    List<String> args, {
    bool quiet = false,
    Duration timeout = _defaultTimeout,
  }) async {
    final exe = await resolveAdb();
    if (exe == null) throw const ProcessException('adb', [], 'adb not found');

    if (!quiet) AppLogger.log('adb ${_redact(args).join(' ')}');

    final p = await Process.start(exe, args, environment: _env(exe));
    final out = BytesBuilder(copy: false);
    final err = BytesBuilder(copy: false);
    final subs = [
      p.stdout.listen(out.add),
      p.stderr.listen(err.add),
    ];
    try {
      final code = await p.exitCode.timeout(timeout);
      // `adb start-server` leaves a daemon holding the pipes open, so never
      // wait for EOF: give the pipes a moment to flush, then let go.
      await Future.wait(subs.map((s) => s.asFuture<void>().catchError((_) {})))
          .timeout(const Duration(milliseconds: 400), onTimeout: () => const <void>[]);
      for (final s in subs) {
        s.cancel();
      }
      final res = AdbResult(code, out.takeBytes(), utf8.decode(err.takeBytes(), allowMalformed: true));
      if (!res.ok && !quiet && res.stderr.trim().isNotEmpty) {
        AppLogger.error('adb: ${res.stderr.trim()}');
      }
      return res;
    } on TimeoutException {
      p.kill();
      rethrow;
    }
  }

  /// Hide the pairing code from the activity log.
  List<String> _redact(List<String> args) {
    if (args.isNotEmpty && args.first == 'pair' && args.length >= 3) {
      return [args[0], args[1], '••••••'];
    }
    return args;
  }

  // ── Server ────────────────────────────────────────────────

  Future<bool> isAdbInstalled() async {
    try {
      return (await run(['version'], quiet: true)).ok;
    } catch (_) {
      return false;
    }
  }

  Future<void> startServer() async {
    try {
      await run(['start-server'], quiet: true, timeout: const Duration(seconds: 20));
    } catch (_) {}
  }

  /// Restarts only adb's own server. Never kills unrelated processes.
  Future<void> restartServer() async {
    try {
      await run(['kill-server'], timeout: const Duration(seconds: 10));
    } catch (_) {}
    await startServer();
  }

  // ── Devices ───────────────────────────────────────────────

  Future<List<RawDevice>> listDevices() async {
    try {
      final r = await run(['devices', '-l'], quiet: true);
      final list = <RawDevice>[];
      for (final line in r.stdout.split(RegExp(r'\r?\n')).skip(1)) {
        final t = line.trim();
        if (t.isEmpty || t.startsWith('*')) continue;
        final parts = t.split(RegExp(r'\s+'));
        if (parts.length < 2) continue;
        final model = RegExp(r'model:(\S+)').firstMatch(t)?.group(1) ?? '';
        list.add(RawDevice(parts[0], parts[1], model));
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<DeviceDetails?> fetchDetails(String id) async {
    try {
      final r = await run([
        '-s', id, 'shell',
        'getprop ro.product.model; getprop ro.product.manufacturer; '
            'getprop ro.build.version.release; getprop ro.serialno; '
            'dumpsys battery | grep -m1 level',
      ], quiet: true);
      if (!r.ok) return null;
      final l = r.stdout.split(RegExp(r'\r?\n')).map((e) => e.trim()).toList();
      if (l.length < 4) return null;
      final battery = int.tryParse(RegExp(r'\d+').firstMatch(l.length > 4 ? l[4] : '')?.group(0) ?? '') ?? -1;
      return DeviceDetails(l[0], l[1], l[2], l[3], battery);
    } catch (_) {
      return null;
    }
  }

  Future<int> batteryLevel(String id) async {
    try {
      final r = await run(['-s', id, 'shell', 'dumpsys battery | grep -m1 level'], quiet: true);
      return int.tryParse(RegExp(r'\d+').firstMatch(r.stdout)?.group(0) ?? '') ?? -1;
    } catch (_) {
      return -1;
    }
  }

  // ── Wireless pairing ──────────────────────────────────────

  /// Finds phones on the local network. Uses our own mDNS query first (works
  /// on every network interface, e.g. Ethernet + Wi-Fi at once), then adds
  /// whatever adb's own discovery sees.
  Future<List<MdnsDevice>> discoverMdns() async {
    final own = await _discoverOwn();
    final viaAdb = await _discoverViaAdb();
    final seen = {for (final d in own) '${d.name}|${d.ip}|${d.port}'};
    return [...own, ...viaAdb.where((d) => !seen.contains('${d.name}|${d.ip}|${d.port}'))];
  }

  Future<List<MdnsDevice>> _discoverOwn() async {
    final out = <MdnsDevice>[];
    final client = MDnsClient();
    try {
      await client.start();
      for (final type in ['_adb-tls-pairing._tcp', '_adb-tls-connect._tcp']) {
        await for (final ptr in client.lookup<PtrResourceRecord>(
          ResourceRecordQuery.serverPointer('$type.local'),
          timeout: const Duration(milliseconds: 1500),
        )) {
          await for (final srv in client.lookup<SrvResourceRecord>(
            ResourceRecordQuery.service(ptr.domainName),
            timeout: const Duration(milliseconds: 1200),
          )) {
            await for (final a in client.lookup<IPAddressResourceRecord>(
              ResourceRecordQuery.addressIPv4(srv.target),
              timeout: const Duration(milliseconds: 1200),
            )) {
              out.add(MdnsDevice(
                name: ptr.domainName.split('.$type').first,
                type: '$type.',
                ip: a.address.address,
                port: '${srv.port}',
              ));
            }
          }
        }
      }
    } catch (_) {
    } finally {
      client.stop();
    }
    return out;
  }

  Future<List<MdnsDevice>> _discoverViaAdb() async {
    try {
      final r = await run(['mdns', 'services'], quiet: true, timeout: const Duration(seconds: 6));
      final found = <MdnsDevice>[];
      for (final raw in r.stdout.split(RegExp(r'\r?\n'))) {
        final line = raw.trim();
        if (line.isEmpty || line.startsWith('List of')) continue;
        final parts = line.split(RegExp(r'\s+'));
        if (parts.length < 3) continue;
        final addr = parts.last;
        final colon = addr.lastIndexOf(':');
        if (colon < 0) continue;
        final ip = addr.substring(0, colon);
        // IPv4 only: `adb pair` and our validation expect it.
        if (!RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(ip)) continue;
        found.add(MdnsDevice(
          name: parts.sublist(0, parts.length - 2).join(' '),
          type: parts[parts.length - 2],
          ip: ip,
          port: addr.substring(colon + 1),
        ));
      }
      return found;
    } catch (_) {
      return [];
    }
  }

  Future<(PairResult, String)> pair(String ip, String port, String code) async {
    try {
      final r = await run(['pair', '$ip:$port', code.trim()], timeout: const Duration(seconds: 25));
      final out = '${r.stdout} ${r.stderr}'.toLowerCase();
      if (out.contains('successfully paired')) return (PairResult.success, '');
      if (out.contains('wrong password') || out.contains('password')) {
        return (PairResult.failed, 'wrong-code');
      }
      return (PairResult.failed, out.trim());
    } on TimeoutException {
      return (PairResult.timeout, '');
    } catch (e) {
      return (PairResult.failed, e.toString());
    }
  }

  /// Plain TCP check, to tell "phone unreachable" (router isolation, other
  /// network) from "phone reachable but port closed".
  Future<Reach> probe(String ip, String port) async {
    try {
      final s = await Socket.connect(ip, int.parse(port), timeout: const Duration(seconds: 4));
      s.destroy();
      return Reach.open;
    } on SocketException catch (e) {
      final code = e.osError?.errorCode;
      // 61 / 111: connection refused (host is there). 64, 65, 113, 10065: host down / no route.
      if (code == 61 || code == 111 || code == 10061) return Reach.closed;
      if (code == 64 || code == 65 || code == 113 || code == 10065 || code == 10051) return Reach.unreachable;
      return Reach.timeout;
    } on TimeoutException {
      return Reach.timeout;
    } catch (_) {
      return Reach.timeout;
    }
  }

  Future<ConnectResult> connect(String ip, String port) async {
    try {
      final r = await run(['connect', '$ip:$port'], timeout: const Duration(seconds: 15));
      final out = '${r.stdout} ${r.stderr}'.toLowerCase();
      if (out.contains('connected to') || out.contains('already connected')) return ConnectResult.success;
      if (out.contains('refused')) return ConnectResult.refused;
      return ConnectResult.failed;
    } on TimeoutException {
      return ConnectResult.timeout;
    } catch (_) {
      return ConnectResult.failed;
    }
  }

  Future<void> disconnect(String id) async {
    try {
      await run(['disconnect', id]);
    } catch (_) {}
  }

  // ── Screen: scrcpy ────────────────────────────────────────

  /// Starts scrcpy. Waits briefly so a crash on start-up is reported to the
  /// user instead of silently doing nothing.
  Future<LaunchResult> launchScrcpy(String id, {required String title}) async {
    final scrcpy = await resolveScrcpy();
    if (scrcpy == null) return LaunchResult.fail('scrcpy is not installed.');
    final adb = await resolveAdb();

    try {
      final p = await Process.start(
        scrcpy,
        ['-s', id, '--no-audio', '--video-bit-rate=8M', '--max-size=1280', '--window-title=$title'],
        environment: _env(adb),
      );
      final errTail = <String>[];
      p.stderr.transform(const SystemEncoding().decoder).listen((d) {
        for (final l in d.split('\n')) {
          final t = l.trim();
          if (t.isEmpty) continue;
          errTail.add(t);
          if (errTail.length > 8) errTail.removeAt(0);
          AppLogger.log('scrcpy: $t');
        }
      });
      p.stdout.drain<void>();

      final early = await Future.any<int?>([
        p.exitCode,
        Future<int?>.delayed(const Duration(milliseconds: 2500)),
      ]);
      if (early != null) {
        return LaunchResult.fail(_friendlyScrcpyError(errTail.join('\n')));
      }
      return LaunchResult.ok(p);
    } catch (e) {
      return LaunchResult.fail('Could not start scrcpy: $e');
    }
  }

  String _friendlyScrcpyError(String log) {
    final l = log.toLowerCase();
    if (l.contains('unauthorized')) return 'Approve the debugging prompt on your phone, then try again.';
    if (l.contains('more than one device')) return 'More than one device is connected. Select one and try again.';
    if (l.contains('device') && l.contains('not found')) return 'The phone is no longer reachable. Check the connection.';
    if (l.contains('adb') && l.contains('not')) return 'scrcpy could not find adb. Try “Restart ADB”.';
    final last = log.split('\n').where((e) => e.trim().isNotEmpty).lastOrNull;
    return last == null ? 'The mirror window closed unexpectedly.' : 'Mirror stopped: $last';
  }

  // ── Screenshot ────────────────────────────────────────────

  Future<Uint8List?> screenshot(String id, {Duration timeout = const Duration(seconds: 12)}) async {
    bool isPng(Uint8List b) => b.length > 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47;
    try {
      final r = await run(['-s', id, 'exec-out', 'screencap', '-p'], quiet: true, timeout: timeout);
      if (r.ok && isPng(r.stdoutBytes)) return r.stdoutBytes;
    } catch (_) {}

    // Fallback for devices where exec-out is unreliable.
    try {
      const remote = '/data/local/tmp/wc_shot.png';
      final shot = await run(['-s', id, 'shell', 'screencap', '-p', remote], quiet: true, timeout: timeout);
      if (!shot.ok) return null;
      final dir = await Directory.systemTemp.createTemp('wc_shot');
      try {
        final local = '${dir.path}$_sep' 'shot.png';
        final pull = await run(['-s', id, 'pull', remote, local], quiet: true, timeout: timeout);
        await run(['-s', id, 'shell', 'rm', remote], quiet: true);
        if (!pull.ok) return null;
        final bytes = await File(local).readAsBytes();
        return isPng(bytes) ? bytes : null;
      } finally {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      return null;
    }
  }

  // ── Input ─────────────────────────────────────────────────

  Future<void> tap(String id, int x, int y) => _input(id, ['tap', '$x', '$y']);

  Future<void> swipe(String id, int x1, int y1, int x2, int y2, {int ms = 250}) =>
      _input(id, ['swipe', '$x1', '$y1', '$x2', '$y2', '$ms']);

  Future<void> key(String id, int code) => _input(id, ['keyevent', '$code']);

  /// Types ASCII text. `input text` cannot type other scripts.
  Future<void> text(String id, String text) async {
    final safe = text.replaceAll(' ', '%s').replaceAll("'", "'\\''");
    await _input(id, ['text', "'$safe'"]);
  }

  Future<void> _input(String id, List<String> a) async {
    try {
      await run(['-s', id, 'shell', 'input', ...a], quiet: true);
    } catch (_) {}
  }

  // ── Files ─────────────────────────────────────────────────

  /// Single-quote a value for the phone's shell.
  static String q(String s) => "'${s.replaceAll("'", "'\\''")}'";

  Future<List<AdbFile>?> listFiles(String id, String path) async {
    final dir = path.endsWith('/') ? path : '$path/';
    try {
      final r = await run([
        '-s', id, 'shell',
        "find ${q(dir)} -mindepth 1 -maxdepth 1 -exec stat -c '%F|%s|%Y|%n' {} +",
      ], quiet: true, timeout: const Duration(seconds: 20));
      if (!r.ok && r.stdout.trim().isEmpty) return null;

      final files = <AdbFile>[];
      for (final line in r.stdout.split('\n')) {
        final parts = line.trimRight().split('|');
        if (parts.length < 4) continue;
        final full = parts.sublist(3).join('|');
        final name = full.split('/').where((e) => e.isNotEmpty).lastOrNull;
        if (name == null) continue;
        final type = parts[0].toLowerCase();
        final secs = int.tryParse(parts[2]);
        files.add(AdbFile(
          name: name,
          path: full,
          isDirectory: type.contains('directory') || type.contains('symbolic'),
          size: int.tryParse(parts[1]) ?? 0,
          modifiedAt: secs == null ? null : DateTime.fromMillisecondsSinceEpoch(secs * 1000),
        ));
      }
      files.sort((a, b) {
        if (a.isDirectory != b.isDirectory) return a.isDirectory ? -1 : 1;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      return files;
    } catch (_) {
      return null;
    }
  }

  Future<bool> pull(String id, String remote, String local) async {
    try {
      AppLogger.log('Files: Downloading ${remote.split('/').last}');
      return (await run(['-s', id, 'pull', remote, local], quiet: true, timeout: const Duration(minutes: 30))).ok;
    } catch (_) {
      return false;
    }
  }

  Future<bool> push(String id, String local, String remote) async {
    try {
      AppLogger.log('Files: Uploading ${local.split(Platform.pathSeparator).last}');
      return (await run(['-s', id, 'push', local, remote], quiet: true, timeout: const Duration(minutes: 30))).ok;
    } catch (_) {
      return false;
    }
  }

  Future<bool> delete(String id, String remote) async {
    // Refuse anything that could wipe a whole storage root.
    final clean = remote.replaceAll(RegExp(r'/+$'), '');
    if (clean.isEmpty || clean.split('/').where((e) => e.isNotEmpty).length < 2) return false;
    try {
      AppLogger.log('Files: Deleting ${clean.split('/').last}');
      return (await run(['-s', id, 'shell', 'rm -rf ${q(clean)}'], quiet: true)).ok;
    } catch (_) {
      return false;
    }
  }
}

class AdbKeyCodes {
  static const int home = 3;
  static const int back = 4;
  static const int volumeUp = 24;
  static const int volumeDown = 25;
  static const int power = 26;
  static const int recents = 187;
  static const int enter = 66;
  static const int delete = 67;
  static const int notifications = 83;
}
