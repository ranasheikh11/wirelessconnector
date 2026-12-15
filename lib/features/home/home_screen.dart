import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/app_theme.dart';
import '../../core/device_provider.dart';
import '../../widgets/common/title_bar.dart';
import '../../widgets/common/ui.dart';
import '../../widgets/control_panel/control_panel.dart';
import '../../widgets/phone_frame/phone_frame_widget.dart';
import '../../widgets/sidebar/device_sidebar.dart';
import '../pairing/pairing_dialog.dart';
import '../setup/setup_dialog.dart';
import 'log_console.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _showLog = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  Future<void> _boot() async {
    final p = context.read<DeviceProvider>();
    await p.initialize();
    if (!mounted) return;

    // Offer the one-time tool download if something is missing, unless the
    // user already said no.
    if (!p.isAdbAvailable || !p.isScrcpyAvailable) {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('setup_declined') == true && p.isAdbAvailable) return;
      if (!mounted) return;
      final ok = await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => const SetupDialog());
      if (ok == false) await prefs.setBool('setup_declined', true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<DeviceProvider>();

    return Scaffold(
      body: Column(
        children: [
          AppTitleBar(
            actions: [
              if (p.isAdbAvailable) ...[
                _DeviceCount(count: p.connectedDevices.length),
                const SizedBox(width: 4),
                TitleAction(
                  icon: Icons.restart_alt_rounded,
                  tooltip: 'Restart ADB (fixes “device not found” and version conflicts)',
                  onTap: p.restartAdb,
                ),
              ],
              TitleAction(
                icon: Icons.terminal_rounded,
                tooltip: _showLog ? 'Hide activity log' : 'Show activity log (for troubleshooting)',
                active: _showLog,
                onTap: () => setState(() => _showLog = !_showLog),
              ),
            ],
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: _body(p)),
                if (_showLog)
                  Positioned(
                    top: 0,
                    bottom: 0,
                    right: 0,
                    child: LogConsole(onClose: () => setState(() => _showLog = false)),
                  ),
                Positioned(left: 0, right: _showLog ? 380 : 0, bottom: 16, child: const Center(child: _Toast())),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(DeviceProvider p) {
    if (p.isCheckingAdb) {
      return const Center(child: CircularProgressIndicator(color: AppColors.accent, strokeWidth: 2.5));
    }
    if (!p.isAdbAvailable) return const _NeedsTools();

    return const Row(
      children: [
        DeviceSidebar(),
        VerticalDivider(),
        Expanded(child: PhoneStage()),
        VerticalDivider(),
        ControlPanel(),
      ],
    );
  }
}

class _DeviceCount extends StatelessWidget {
  final int count;
  const _DeviceCount({required this.count});

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: AppColors.accentSoft, borderRadius: BorderRadius.circular(20)),
      child: Text(
        count == 1 ? '1 device' : '$count devices',
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.accent),
      ),
    );
  }
}

/// Bottom-centre message. Disappears by itself.
class _Toast extends StatelessWidget {
  const _Toast();

  @override
  Widget build(BuildContext context) {
    final p = context.watch<DeviceProvider>();
    final n = p.notice;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: n == null
          ? const SizedBox.shrink()
          : Container(
              key: ValueKey(n.text),
              constraints: const BoxConstraints(maxWidth: 520),
              margin: const EdgeInsets.symmetric(horizontal: 20),
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              decoration: BoxDecoration(
                color: AppColors.raised,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: n.isError ? AppColors.danger.withValues(alpha: 0.6) : AppColors.line),
                boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 6))],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    n.isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
                    size: 17,
                    color: n.isError ? AppColors.danger : AppColors.accent,
                  ),
                  const SizedBox(width: 10),
                  Flexible(child: Text(n.text, style: const TextStyle(fontSize: 12.5, height: 1.4, color: AppColors.text))),
                  if (n.actionLabel != null) ...[
                    const SizedBox(width: 6),
                    TextButton(
                      onPressed: n.action,
                      style: TextButton.styleFrom(foregroundColor: AppColors.accent, minimumSize: const Size(0, 30)),
                      child: Text(n.actionLabel!),
                    ),
                  ],
                  IconTap(icon: Icons.close_rounded, tooltip: 'Dismiss', size: 13, onTap: p.clearNotice),
                ],
              ),
            ),
    );
  }
}

/// Shown when adb cannot be found anywhere.
class _NeedsTools extends StatelessWidget {
  const _NeedsTools();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.download_for_offline_outlined, size: 40, color: AppColors.textMuted),
            const SizedBox(height: 16),
            Text('One quick setup step', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            const Text(
              'To talk to your phone, WirelessConnect needs Android’s adb tool. '
              'We can download it for you, together with scrcpy for screen mirroring.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textMuted, height: 1.5),
            ),
            const SizedBox(height: 22),
            FilledButton(
              onPressed: () => showDialog(context: context, builder: (_) => const SetupDialog()),
              child: const Text('Set up'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => context.read<DeviceProvider>().initialize(),
              child: const Text('I installed adb myself, check again'),
            ),
          ],
        ),
      ),
    );
  }
}

void showAddDevice(BuildContext context) => showDialog(context: context, builder: (_) => const PairingDialog());
