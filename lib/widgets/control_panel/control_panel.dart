import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/adb_service.dart';
import '../../core/app_theme.dart';
import '../../core/device_model.dart';
import '../../core/device_provider.dart';
import '../../features/file_manager/file_manager_view.dart';
import '../../features/setup/setup_dialog.dart';
import '../common/ui.dart';

/// Right-hand panel: info and actions for the selected phone.
class ControlPanel extends StatefulWidget {
  const ControlPanel({super.key});

  @override
  State<ControlPanel> createState() => _ControlPanelState();
}

class _ControlPanelState extends State<ControlPanel> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send(DeviceProvider p) async {
    final value = _text.text;
    if (await p.typeText(value)) _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<DeviceProvider>();
    final d = p.selectedDevice;

    return Container(
      width: 268,
      color: AppColors.panel,
      child: d == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Select a device to see its details and controls.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: AppColors.textFaint, height: 1.5)),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(18),
              children: [
                _header(d),
                const SizedBox(height: 20),
                if (d.isReady) ..._controls(p, d),
                if (d.isConnected && d.transport == Transport.wifi) ...[
                  const SizedBox(height: 26),
                  TextButton.icon(
                    onPressed: () => p.disconnect(d),
                    style: TextButton.styleFrom(foregroundColor: AppColors.danger, alignment: Alignment.centerLeft),
                    icon: const Icon(Icons.link_off_rounded, size: 16),
                    label: const Text('Disconnect'),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _header(DeviceInfo d) {
    final meta = [
      if (d.manufacturer.isNotEmpty) d.manufacturer,
      if (d.androidVersion.isNotEmpty) 'Android ${d.androidVersion}',
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(d.displayName, style: Theme.of(context).textTheme.headlineSmall, maxLines: 2, overflow: TextOverflow.ellipsis),
        if (meta.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(meta, style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            _Chip(d.transport == Transport.usb ? Icons.usb_rounded : Icons.wifi_rounded, d.connectionLabel),
            if (d.isReady && d.batteryLevel >= 0)
              _Chip(
                d.batteryLevel <= 20 ? Icons.battery_alert_rounded : Icons.battery_full_rounded,
                '${d.batteryLevel}%',
                color: d.batteryLevel <= 20 ? AppColors.danger : null,
              ),
          ],
        ),
      ],
    );
  }

  List<Widget> _controls(DeviceProvider p, DeviceInfo d) {
    final mirroring = p.isMirroring(d.id);
    final launching = p.isLaunching(d.id);

    return [
      if (p.isScrcpyAvailable)
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: (mirroring || launching) ? null : p.launchMirror,
            icon: launching
                ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.onAccent))
                : Icon(mirroring ? Icons.check_rounded : Icons.cast_rounded, size: 17),
            label: Text(mirroring ? 'Mirror is open' : (launching ? 'Opening…' : 'Mirror screen')),
          ),
        )
      else ...[
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () async {
              final ok = await showDialog<bool>(context: context, builder: (_) => const SetupDialog());
              if (ok == true) await p.initialize();
            },
            icon: const Icon(Icons.download_rounded, size: 17),
            label: const Text('Set up mirroring'),
          ),
        ),
        const SizedBox(height: 6),
        const Text('A small one-time download. You can still use the preview, screenshots and files.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textFaint, height: 1.4)),
      ],
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(child: TileButton(icon: Icons.photo_camera_outlined, label: 'Screenshot', onTap: p.takeScreenshot)),
          const SizedBox(width: 10),
          Expanded(
            child: TileButton(
              icon: Icons.folder_open_rounded,
              label: 'Files',
              onTap: () => showDialog(
                context: context,
                builder: (_) => Dialog(
                  insetPadding: const EdgeInsets.all(28),
                  child: SizedBox(
                    width: 820,
                    height: 560,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: FileManagerView(deviceId: d.id, deviceName: d.displayName, onClose: () => Navigator.pop(context)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 26),
      const SectionLabel('Type on the phone'),
      Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 38,
              child: TextField(
                controller: _text,
                style: const TextStyle(fontSize: 13),
                decoration: const InputDecoration(hintText: 'Text to send…'),
                onSubmitted: (_) => _send(p),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconTap(icon: Icons.send_rounded, tooltip: 'Send', size: 17, color: AppColors.accent, onTap: () => _send(p)),
        ],
      ),
      const SizedBox(height: 4),
      const Text('Click a text field on the phone first.', style: TextStyle(fontSize: 11.5, color: AppColors.textFaint)),
      const SizedBox(height: 22),
      const SectionLabel('Buttons'),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _Key(Icons.volume_down_rounded, 'Volume down', () => p.pressKey(AdbKeyCodes.volumeDown)),
          _Key(Icons.volume_up_rounded, 'Volume up', () => p.pressKey(AdbKeyCodes.volumeUp)),
          _Key(Icons.power_settings_new_rounded, 'Power / lock screen', () => p.pressKey(AdbKeyCodes.power)),
          _Key(Icons.notifications_none_rounded, 'Notifications', () => p.pressKey(AdbKeyCodes.notifications)),
          _Key(Icons.backspace_outlined, 'Delete', () => p.pressKey(AdbKeyCodes.delete)),
        ],
      ),
      const SizedBox(height: 22),
      const SectionLabel('Preview'),
      Row(
        children: [
          const Expanded(
            child: Text('Keep the preview updating', style: TextStyle(fontSize: 12.5)),
          ),
          Switch(
            value: p.livePreview,
            onChanged: p.setLivePreview,
            activeThumbColor: AppColors.onAccent,
            activeTrackColor: AppColors.accent,
            inactiveTrackColor: AppColors.raised,
            inactiveThumbColor: AppColors.textMuted,
            trackOutlineColor: WidgetStateProperty.all(AppColors.line),
          ),
        ],
      ),
      const Text('Refreshes about once a second. For smooth video use “Mirror screen”.',
          style: TextStyle(fontSize: 11.5, color: AppColors.textFaint, height: 1.4)),
    ];
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  const _Chip(this.icon, this.label, {this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.raised,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color ?? AppColors.textMuted),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 11.5, color: color ?? AppColors.text)),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  const _Key(this.icon, this.tip, this.onTap);

  @override
  Widget build(BuildContext context) => IconTap(
        icon: icon,
        tooltip: tip,
        onTap: onTap,
        size: 18,
        color: AppColors.text,
        hoverColor: AppColors.raised,
      );
}
