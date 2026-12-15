import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'dart:ui' show Size;
import 'package:pasteboard/pasteboard.dart';

import 'adb_service.dart';
import 'logger.dart';
import 'device_model.dart';
import 'tools_installer.dart';

class Notice {
  final String text;
  final bool isError;
  final String? actionLabel;
  final VoidCallback? action;
  Notice(this.text, {this.isError = false, this.actionLabel, this.action});
}

class ConnectOutcome {
  final bool ok;
  final String message;
  const ConnectOutcome(this.ok, [this.message = '']);
}

class DeviceProvider extends ChangeNotifier {
  DeviceProvider() {
    tools = ToolsInstaller();
    adb = AdbService(tools);
    tools.addListener(notifyListeners);
  }

  late final ToolsInstaller tools;
  late final AdbService adb;

  // ── State ─────────────────────────────────────────────────
  List<DeviceInfo> _all = [];
  String? selectedId;

  bool isCheckingAdb = true;
  bool isAdbAvailable = false;
  bool isScrcpyAvailable = false;

  Notice? notice;
  Timer? _noticeTimer;

  final Map<String, Process> _mirrors = {};
  final Set<String> _launching = {};

  // Screen preview (screenshots)
  Uint8List? previewBytes;
  Size? previewSize;
  bool previewLoading = false;
  bool livePreview = false;
  Timer? _liveTimer;
  Timer? _devicePoll;
  bool _refreshing = false;
  final Map<String, DateTime> _batteryAt = {};

  // ── Derived ───────────────────────────────────────────────

  /// Devices to show. The same phone on USB and Wi-Fi appears once (USB wins).
  List<DeviceInfo> get devices {
    final seen = <String, DeviceInfo>{};
    final out = <DeviceInfo>[];
    final sorted = [..._all]..sort((a, b) {
        if (a.isConnected != b.isConnected) return a.isConnected ? -1 : 1;
        if (a.transport != b.transport) return a.transport == Transport.usb ? -1 : 1;
        return 0;
      });
    for (final d in sorted) {
      if (d.serial.isNotEmpty) {
        final prev = seen[d.serial];
        if (prev != null && prev.isConnected == d.isConnected) continue;
        if (prev != null && !d.isConnected) continue;
        seen[d.serial] = d;
      }
      out.add(d);
    }
    return out;
  }

  List<DeviceInfo> get connectedDevices => devices.where((d) => d.isConnected).toList();

  DeviceInfo? get selectedDevice {
    for (final d in devices) {
      if (d.id == selectedId) return d;
    }
    return null;
  }

  bool isMirroring(String id) => _mirrors.containsKey(id);
  bool isLaunching(String id) => _launching.contains(id);

  // ── Start-up ──────────────────────────────────────────────

  Future<void> initialize() async {
    AppLogger.log('Starting up');
    isCheckingAdb = true;
    notifyListeners();

    isAdbAvailable = await adb.isAdbInstalled();
    if (isAdbAvailable) {
      await adb.startServer();
      isScrcpyAvailable = await adb.resolveScrcpy() != null;
      AppLogger.log('adb: ${await adb.resolveAdb()}');
      AppLogger.log('scrcpy: ${await adb.resolveScrcpy() ?? 'not installed'}');
      _startPolling();
    }
    isCheckingAdb = false;
    notifyListeners();
  }

  /// Downloads scrcpy + adb into the app's data folder (user-approved).
  Future<bool> installTools() async {
    final ok = await tools.install();
    if (ok) {
      adb.resetPaths();
      await initialize();
      say('Setup finished. You are ready to connect.');
    } else {
      fail(tools.error ?? 'Setup failed.');
    }
    return ok;
  }

  Future<void> restartAdb() async {
    say('Restarting ADB…');
    await adb.restartServer();
    await refreshDevices();
    say('ADB restarted.');
  }

  // ── Notices ───────────────────────────────────────────────

  void say(String text) => _show(Notice(text), const Duration(seconds: 4));

  void fail(String text) {
    AppLogger.error(text);
    _show(Notice(text, isError: true), const Duration(seconds: 8));
  }

  void _show(Notice n, Duration d) {
    notice = n;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(d, clearNotice);
    notifyListeners();
  }

  void clearNotice() {
    _noticeTimer?.cancel();
    notice = null;
    notifyListeners();
  }

  // ── Device polling ────────────────────────────────────────

  void _startPolling() {
    _devicePoll?.cancel();
    _devicePoll = Timer.periodic(const Duration(seconds: 3), (_) => refreshDevices());
    refreshDevices();
  }

  Future<void> refreshDevices() async {
    if (_refreshing) return; // never let polls pile up
    _refreshing = true;
    try {
      final raw = await adb.listDevices();
      final known = {for (final d in _all) d.id: d};

      final next = <DeviceInfo>[];
      for (final r in raw) {
        final old = known[r.id];
        next.add((old ?? DeviceInfo(id: r.id, model: r.model, transport: r.transport))
            .copyWith(state: r.state, isConnected: true));
      }

      final now = DateTime.now();
      await Future.wait([
        for (var i = 0; i < next.length; i++)
          if (next[i].state == 'device')
            () async {
              final d = next[i];
              if (d.serial.isEmpty) {
                final info = await adb.fetchDetails(d.id);
                if (info != null) {
                  next[i] = d.copyWith(
                    model: info.model,
                    manufacturer: info.manufacturer,
                    androidVersion: info.android,
                    serial: info.serial,
                    batteryLevel: info.battery,
                  );
                  _batteryAt[d.id] = now;
                }
              } else if (now.difference(_batteryAt[d.id] ?? DateTime(2000)) > const Duration(seconds: 30)) {
                _batteryAt[d.id] = now;
                final b = await adb.batteryLevel(d.id);
                if (b >= 0) next[i] = d.copyWith(batteryLevel: b);
              }
            }(),
      ]);

      // Keep devices that just went away so the user can see what happened,
      // unless the same phone is already back under another id.
      final liveSerials = next.map((d) => d.serial).where((s) => s.isNotEmpty).toSet();
      for (final old in _all) {
        if (next.any((d) => d.id == old.id)) continue;
        if (old.serial.isNotEmpty && liveSerials.contains(old.serial)) continue;
        if (old.id == selectedId || old.transport == Transport.wifi) {
          next.add(old.copyWith(isConnected: false));
        }
      }

      final before = {for (final d in _all) d.id: d.state + d.isConnected.toString()};
      for (final d in next) {
        if (before[d.id] != d.state + d.isConnected.toString()) {
          AppLogger.log('Device ${d.id}: ${d.isConnected ? d.state : 'offline'}${d.model.isNotEmpty ? ' (${d.model})' : ''}');
        }
      }
      _all = next;

      // Mirrors end when the device does.
      for (final id in _mirrors.keys.toList()) {
        if (!next.any((d) => d.id == id && d.isConnected)) _mirrors.remove(id)?.kill();
      }

      // One ready phone and nothing chosen: choose it.
      if (selectedDevice == null) {
        final ready = connectedDevices.where((d) => d.isReady).toList();
        if (ready.length == 1) {
          selectDevice(ready.first.id);
        }
      }
      if (selectedDevice?.isReady != true) _stopLive();

      notifyListeners();
    } finally {
      _refreshing = false;
    }
  }

  void removeDevice(String id) {
    _all.removeWhere((d) => d.id == id);
    if (selectedId == id) {
      selectedId = null;
      previewBytes = null;
      _stopLive();
    }
    notifyListeners();
  }

  // ── Selection & preview ───────────────────────────────────

  void selectDevice(String id) {
    if (selectedId == id) return;
    selectedId = id;
    previewBytes = null;
    previewSize = null;
    _stopLive();
    notifyListeners();
    refreshPreview();
  }

  Future<void> refreshPreview() async {
    final d = selectedDevice;
    if (d == null || !d.isReady || previewLoading) return;
    previewLoading = true;
    final id = d.id;
    notifyListeners();
    final bytes = await adb.screenshot(id);
    previewLoading = false;
    if (selectedId == id && bytes != null) {
      previewBytes = bytes;
      previewSize = _pngSize(bytes);
    }
    notifyListeners();
  }

  static Size? _pngSize(Uint8List b) {
    if (b.length < 24) return null;
    final bd = ByteData.sublistView(b);
    return Size(bd.getUint32(16).toDouble(), bd.getUint32(20).toDouble());
  }

  void setLivePreview(bool on) {
    livePreview = on;
    _liveTimer?.cancel();
    if (on) {
      _liveTimer = Timer.periodic(const Duration(milliseconds: 1200), (_) => refreshPreview());
      refreshPreview();
    }
    notifyListeners();
  }

  void _stopLive() {
    _liveTimer?.cancel();
    livePreview = false;
  }

  // ── Mirror (scrcpy) ───────────────────────────────────────

  Future<void> launchMirror() async {
    final d = selectedDevice;
    if (d == null || !d.isReady) return;
    if (isMirroring(d.id) || isLaunching(d.id)) {
      say('The mirror window for ${d.displayName} is already open.');
      return;
    }
    _launching.add(d.id);
    notifyListeners();

    final res = await adb.launchScrcpy(d.id, title: 'Mirror · ${d.displayName}');
    _launching.remove(d.id);

    if (res.ok) {
      _mirrors[d.id] = res.process!;
      res.process!.exitCode.then((_) {
        _mirrors.remove(d.id);
        notifyListeners();
      });
    } else {
      fail(res.error ?? 'Could not open the mirror.');
    }
    notifyListeners();
  }

  // ── Screenshot ────────────────────────────────────────────

  Directory _shotDir() {
    final env = Platform.environment;
    final home = env['USERPROFILE'] ?? env['HOME'] ?? '.';
    final s = Platform.pathSeparator;
    return Directory('$home${s}Pictures${s}WirelessConnect');
  }

  Future<void> takeScreenshot() async {
    final d = selectedDevice;
    if (d == null || !d.isReady) return;
    final bytes = await adb.screenshot(d.id);
    if (bytes == null) {
      fail('Could not capture the screen. Some apps block screenshots; try again from the home screen.');
      return;
    }
    previewBytes = bytes;
    previewSize = _pngSize(bytes);

    final t = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final name = 'Screenshot ${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}.${two(t.minute)}.${two(t.second)}.png';
    try {
      final dir = _shotDir();
      await dir.create(recursive: true);
      final path = '${dir.path}${Platform.pathSeparator}$name';
      await File(path).writeAsBytes(bytes);
      try {
        await Pasteboard.writeImage(bytes);
      } catch (_) {}
      _show(
        Notice('Screenshot saved and copied to the clipboard.',
            actionLabel: 'Show', action: () => revealInFolder(path)),
        const Duration(seconds: 7),
      );
    } catch (e) {
      fail('Captured, but could not save the file: $e');
    }
  }

  Future<void> revealInFolder(String path) async {
    try {
      if (Platform.isMacOS) {
        await Process.run('open', ['-R', path]);
      } else if (Platform.isWindows) {
        await Process.run('explorer', ['/select,', path]);
      } else {
        await Process.run('xdg-open', [File(path).parent.path]);
      }
    } catch (_) {}
  }

  // ── Input ─────────────────────────────────────────────────

  Timer? _afterInput;
  void _soon() {
    if (livePreview) return;
    _afterInput?.cancel();
    _afterInput = Timer(const Duration(milliseconds: 600), refreshPreview);
  }

  Future<void> tap(int x, int y) async {
    final d = selectedDevice;
    if (d == null || !d.isReady) return;
    await adb.tap(d.id, x, y);
    _soon();
  }

  Future<void> swipe(int x1, int y1, int x2, int y2) async {
    final d = selectedDevice;
    if (d == null || !d.isReady) return;
    await adb.swipe(d.id, x1, y1, x2, y2);
    _soon();
  }

  Future<void> pressKey(int code) async {
    final d = selectedDevice;
    if (d == null || !d.isReady) return;
    await adb.key(d.id, code);
    _soon();
  }

  Future<bool> typeText(String text) async {
    final d = selectedDevice;
    if (d == null || !d.isReady || text.isEmpty) return false;
    if (text.runes.any((r) => r > 126 || r < 32)) {
      fail('Only English letters, numbers and common symbols can be typed from here. '
          'Use the mirror window for other languages.');
      return false;
    }
    await adb.text(d.id, text);
    _soon();
    return true;
  }

  // ── Connecting ────────────────────────────────────────────

  static const _isolationHelp =
      'This computer cannot reach the phone at all, even though both show the same Wi-Fi. '
      'That is almost always the router: “AP / client isolation” is on, or one device is on a guest network or a different band. '
      'Quick ways around it: plug the phone in with a USB cable (works on any network), '
      'or connect the computer to the phone’s hotspot.';

  Future<String?> _unreachableNote(String ip, String port) async {
    final r = await adb.probe(ip, port);
    AppLogger.log('Reachability of $ip:$port → ${r.name}');
    if (r == Reach.unreachable || r == Reach.timeout) {
      AppLogger.warn('Cannot reach $ip. Likely router client isolation / guest network.');
      return _isolationHelp;
    }
    return null;
  }

  /// Pairs, then finds the phone's connect port on its own and connects.
  Future<ConnectOutcome> pairAndConnect(String ip, String pairPort, String code, {String? connectPort}) async {
    AppLogger.log('Pairing with $ip:$pairPort…');
    final (result, detail) = await adb.pair(ip, pairPort, code);
    AppLogger.log('Pair result: ${result.name}${detail.isEmpty ? '' : ' ($detail)'}');
    if (result == PairResult.timeout) {
      final note = await _unreachableNote(ip, pairPort);
      if (note != null) return ConnectOutcome(false, note);
      return const ConnectOutcome(false,
          'The phone did not answer. Check that your computer and phone are on the same Wi-Fi, and that the pairing screen is still open on the phone.');
    }
    if (result != PairResult.success) {
      return ConnectOutcome(
        false,
        detail == 'wrong-code'
            ? 'That pairing code was not accepted. Codes change every time the pairing screen opens, so re-open it and try again.'
            : 'Pairing did not work. Keep the “Pair device” screen open on the phone and try again.',
      );
    }
    return connectAfterPair(ip, connectPort: connectPort);
  }

  Future<ConnectOutcome> connectAfterPair(String ip, {String? connectPort}) async {
    AppLogger.log('Waiting for $ip to offer a connect port…');
    for (var i = 0; i < 14; i++) {
      if (i > 0) await Future<void>.delayed(const Duration(seconds: 1));

      final raw = await adb.listDevices();
      if (raw.any((r) => r.id.contains(ip) && r.state != 'offline')) {
        await refreshDevices();
        return const ConnectOutcome(true);
      }
      final mdns = await adb.discoverMdns();
      for (final m in mdns.where((m) => m.ip == ip && m.isConnect)) {
        if (raw.any((r) => r.id.startsWith(m.name) && r.state != 'offline')) {
          await refreshDevices();
          return const ConnectOutcome(true);
        }
        AppLogger.log('Found connect service ${m.name} at ${m.ip}:${m.port}, connecting');
        if (await adb.connect(ip, m.port) == ConnectResult.success) {
          await refreshDevices();
          return const ConnectOutcome(true);
        }
      }
    }
    final p = int.tryParse(connectPort ?? '');
    if (p != null && await adb.connect(ip, '$p') == ConnectResult.success) {
      await refreshDevices();
      return const ConnectOutcome(true);
    }
    AppLogger.warn('No connect service appeared for $ip within 14 s');
    return const ConnectOutcome(false,
        'Paired, but the phone did not show up. Open Wireless debugging on the phone, note the “IP address & Port” at the top, and use “Connect directly”.');
  }

  Future<ConnectOutcome> connectDirect(String ip, String port) async {
    AppLogger.log('Connecting to $ip:$port…');
    final r = await adb.connect(ip, port);
    AppLogger.log('Connect result: ${r.name}');
    if (r == ConnectResult.success) {
      await refreshDevices();
      return const ConnectOutcome(true);
    }
    final note = await _unreachableNote(ip, port);
    if (note != null) return ConnectOutcome(false, note);
    return ConnectOutcome(
        false,
        r == ConnectResult.refused
            ? 'The phone refused the connection. Check the port and that Wireless debugging is on.'
            : 'Could not reach the phone. Check the IP address and port.');
  }

  Future<void> reconnect(DeviceInfo d) async {
    final a = d.address;
    if (a == null) {
      say('Plug the phone in or pair it again from “Add device”.');
      return;
    }
    final parts = a.split(':');
    final r = await connectDirect(parts[0], parts[1]);
    if (!r.ok) fail(r.message);
  }

  Future<void> disconnect(DeviceInfo d) async {
    _mirrors.remove(d.id)?.kill();
    await adb.disconnect(d.id);
    if (selectedId == d.id) {
      selectedId = null;
      previewBytes = null;
      _stopLive();
    }
    await refreshDevices();
  }

  @override
  void dispose() {
    _devicePoll?.cancel();
    _liveTimer?.cancel();
    _noticeTimer?.cancel();
    _afterInput?.cancel();
    for (final p in _mirrors.values) {
      p.kill();
    }
    tools.removeListener(notifyListeners);
    tools.dispose();
    super.dispose();
  }
}
