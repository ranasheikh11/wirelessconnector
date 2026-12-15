import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/adb_service.dart';
import '../../core/app_theme.dart';
import '../../core/device_provider.dart';
import '../../core/logger.dart';
import '../../widgets/common/ui.dart';

enum _Mode { qr, code, direct }

/// Adds a phone over Wi-Fi: scan a QR code, type a pairing code, or connect
/// straight to an IP and port.
class PairingDialog extends StatefulWidget {
  const PairingDialog({super.key});

  @override
  State<PairingDialog> createState() => _PairingDialogState();
}

class _PairingDialogState extends State<PairingDialog> {
  _Mode _mode = _Mode.qr;

  final _ip = TextEditingController();
  final _pairPort = TextEditingController();
  final _code = TextEditingController();
  final _connectPort = TextEditingController();

  String? _error;
  String _busyLabel = '';
  bool _busy = false;
  bool _done = false;

  // QR
  String _qrName = '';
  String _qrSecret = '';
  DateTime _qrMadeAt = DateTime.now();
  Timer? _timer;
  bool _checking = false;
  String _seen = 'Scanning…';
  String _lastSeenLogged = '';

  // Discovered phones (pairing-code tab)
  List<MdnsDevice> _found = [];

  @override
  void initState() {
    super.initState();
    _newQr();
    _startPolling();
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_ip, _pairPort, _code, _connectPort]) {
      c.dispose();
    }
    super.dispose();
  }

  // ── QR / discovery ────────────────────────────────────────

  void _newQr() {
    final r = Random.secure();
    String digits(int n) => List.generate(n, (_) => r.nextInt(10)).join();
    _qrName = 'wc-${digits(6)}';
    _qrSecret = digits(8);
    _qrMadeAt = DateTime.now();
  }

  void _startPolling() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
  }

  Future<void> _poll() async {
    if (!mounted || _busy || _done || _checking || _mode == _Mode.direct) return;
    _checking = true;
    try {
      final list = await context.read<DeviceProvider>().adb.discoverMdns();
      if (!mounted) return;

      final pairing = list.where((d) => d.isPairing).toList();
      final summary = pairing.isEmpty
          ? 'No phone in pairing mode seen on this network yet.'
          : 'Seen: ${pairing.map((d) => '${d.name} (${d.ip})').join(', ')}';
      if (summary != _lastSeenLogged) {
        _lastSeenLogged = summary;
        AppLogger.log('[Discovery] $summary  |  expecting $_qrName');
      }
      if (_seen != summary) setState(() => _seen = summary);

      if (_mode == _Mode.qr) {
        if (DateTime.now().difference(_qrMadeAt) > const Duration(minutes: 3)) {
          setState(_newQr); // keep the code short-lived
          return;
        }
        final hit = list.where((d) => d.isPairing && d.name == _qrName).firstOrNull;
        if (hit != null) {
          await _pair(hit.ip, hit.port, _qrSecret, fromQr: true);
        }
      } else {
        setState(() => _found = list.where((d) => d.isPairing).toList());
      }
    } finally {
      _checking = false;
    }
  }

  // ── Actions ───────────────────────────────────────────────

  Future<void> _pair(String ip, String port, String code, {bool fromQr = false}) async {
    setState(() {
      _busy = true;
      _busyLabel = 'Pairing…';
      _error = null;
    });
    final p = context.read<DeviceProvider>();
    final connectPort = _connectPort.text.trim();

    // Show the second phase as soon as pairing itself is over.
    final labelTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && _busy) setState(() => _busyLabel = 'Connecting…');
    });
    final r = await p.pairAndConnect(ip, port, code, connectPort: connectPort.isEmpty ? null : connectPort);
    labelTimer.cancel();
    if (!mounted) return;

    setState(() {
      _busy = false;
      if (r.ok) {
        _done = true;
      } else {
        _error = r.message;
        if (fromQr) _newQr();
      }
    });
  }

  void _submitCode() {
    final ip = _ip.text.trim();
    final port = _pairPort.text.trim();
    final code = _code.text.trim();
    final err = _validIp(ip) ?? _validPort(port, 'Pairing port') ?? (RegExp(r'^\d{6}$').hasMatch(code) ? null : 'The pairing code is 6 digits.');
    if (err != null) return setState(() => _error = err);
    _pair(ip, port, code);
  }

  Future<void> _submitDirect() async {
    final ip = _ip.text.trim();
    final port = _connectPort.text.trim();
    final err = _validIp(ip) ?? _validPort(port, 'Port');
    if (err != null) return setState(() => _error = err);
    setState(() {
      _busy = true;
      _busyLabel = 'Connecting…';
      _error = null;
    });
    final r = await context.read<DeviceProvider>().connectDirect(ip, port);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = r.ok;
      if (!r.ok) _error = r.message;
    });
  }

  String? _validIp(String ip) {
    final m = RegExp(r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$').firstMatch(ip);
    if (m == null || [1, 2, 3, 4].any((i) => int.parse(m.group(i)!) > 255)) {
      return 'Enter the IP address as shown on the phone, like 192.168.1.23.';
    }
    return null;
  }

  String? _validPort(String v, String what) {
    final n = int.tryParse(v);
    return (n == null || n < 1 || n > 65535) ? '$what must be a number between 1 and 65535.' : null;
  }

  void _setMode(_Mode m) => setState(() {
        _mode = m;
        _error = null;
      });

  // ── UI ────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: SizedBox(
        width: 460,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 22),
          child: _done ? _success() : _form(),
        ),
      ),
    );
  }

  Widget _form() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text('Add a phone', style: Theme.of(context).textTheme.headlineSmall)),
            IconTap(icon: Icons.close_rounded, tooltip: 'Close', onTap: () => Navigator.pop(context)),
          ],
        ),
        const SizedBox(height: 14),
        _Segments(
          value: _mode,
          onChanged: _busy ? null : _setMode,
          items: const {_Mode.qr: 'QR code', _Mode.code: 'Pairing code', _Mode.direct: 'IP & port'},
        ),
        const SizedBox(height: 18),
        switch (_mode) {
          _Mode.qr => _qr(),
          _Mode.code => _codeForm(),
          _Mode.direct => _directForm(),
        },
        if (_error != null) ...[
          const SizedBox(height: 14),
          InlineNote(_error!),
        ],
      ],
    );
  }

  Widget _qr() {
    return Column(
      children: [
        const _Steps([
          'On the phone: Settings → Developer options → Wireless debugging → On.',
          'Tap “Pair device with QR code” and scan this code.',
        ]),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
          child: QrImageView(
            data: 'WIFI:T:ADB;S:$_qrName;P:$_qrSecret;;',
            size: 184,
            padding: EdgeInsets.zero,
            eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF111111)),
            dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF111111)),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent)),
            const SizedBox(width: 9),
            Text(_busy ? _busyLabel : 'Waiting for the phone to scan…',
                style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
          ],
        ),
        const SizedBox(height: 6),
        Text(_seen, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
        const SizedBox(height: 6),
        const Text(
          'Nothing happens after 20 seconds? Your router may be blocking Wi-Fi devices from seeing each other '
          '(guest network or “client isolation”). A USB cable always works, or use the phone’s hotspot.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11.5, color: AppColors.textFaint, height: 1.45),
        ),
      ],
    );
  }

  Widget _codeForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Steps(['On the phone, tap “Pair device with pairing code”. Keep that screen open.']),
        if (_found.isNotEmpty) ...[
          const SizedBox(height: 14),
          const SectionLabel('Found on your network'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in _found)
                ActionChip(
                  avatar: const Icon(Icons.smartphone_rounded, size: 15, color: AppColors.accent),
                  label: Text(d.ip),
                  backgroundColor: AppColors.raised,
                  side: const BorderSide(color: AppColors.line),
                  onPressed: () => setState(() {
                    _ip.text = d.ip;
                    _pairPort.text = d.port;
                  }),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(flex: 3, child: _field('IP address', _ip, '192.168.1.23')),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: _field('Pairing port', _pairPort, '37215', digits: true)),
          ],
        ),
        const SizedBox(height: 12),
        _field('Pairing code', _code, '6 digits', digits: true, max: 6),
        const SizedBox(height: 20),
        _actions('Pair and connect', _submitCode),
      ],
    );
  }

  Widget _directForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Steps([
          'For a phone you already paired before.',
          'Open Wireless debugging and use the “IP address & Port” shown at the top.',
        ]),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(flex: 3, child: _field('IP address', _ip, '192.168.1.23')),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: _field('Port', _connectPort, '41235', digits: true)),
          ],
        ),
        const SizedBox(height: 20),
        _actions('Connect', _submitDirect),
      ],
    );
  }

  Widget _actions(String label, VoidCallback onTap) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: _busy ? null : onTap,
          child: _busy
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.onAccent)),
                  const SizedBox(width: 9),
                  Text(_busyLabel),
                ])
              : Text(label),
        ),
      ],
    );
  }

  Widget _field(String label, TextEditingController c, String hint, {bool digits = false, int? max}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(label),
        TextField(
          controller: c,
          style: const TextStyle(fontSize: 13),
          keyboardType: digits ? TextInputType.number : TextInputType.text,
          inputFormatters: [
            if (digits) FilteringTextInputFormatter.digitsOnly else FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            if (max != null) LengthLimitingTextInputFormatter(max),
          ],
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (_) => _mode == _Mode.code ? _submitCode() : _submitDirect(),
        ),
      ],
    );
  }

  Widget _success() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 10),
        Container(
          width: 52,
          height: 52,
          decoration: const BoxDecoration(color: AppColors.accentSoft, shape: BoxShape.circle),
          child: const Icon(Icons.check_rounded, color: AppColors.accent, size: 28),
        ),
        const SizedBox(height: 16),
        Text('Phone connected', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        const Text('You can unplug the cable. It stays connected over Wi-Fi.',
            textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted)),
        const SizedBox(height: 22),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
      ],
    );
  }
}

class _Steps extends StatelessWidget {
  final List<String> steps;
  const _Steps(this.steps);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final s in steps)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 6, right: 10),
                  child: CircleAvatar(radius: 2, backgroundColor: AppColors.textFaint),
                ),
                Expanded(child: Text(s, style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.45))),
              ],
            ),
          ),
      ],
    );
  }
}

class _Segments extends StatelessWidget {
  final _Mode value;
  final ValueChanged<_Mode>? onChanged;
  final Map<_Mode, String> items;
  const _Segments({required this.value, required this.onChanged, required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(9), border: Border.all(color: AppColors.line)),
      child: Row(
        children: [
          for (final e in items.entries)
            Expanded(
              child: GestureDetector(
                onTap: onChanged == null ? null : () => onChanged!(e.key),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: e.key == value ? AppColors.raised : Colors.transparent,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(
                      e.value,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: e.key == value ? AppColors.text : AppColors.textMuted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
