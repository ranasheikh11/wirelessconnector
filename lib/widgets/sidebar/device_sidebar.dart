import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/device_model.dart';
import '../../core/device_provider.dart';
import '../../features/home/home_screen.dart';
import '../common/ui.dart';

class DeviceSidebar extends StatelessWidget {
  const DeviceSidebar({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<DeviceProvider>();
    final devices = p.devices;

    return Container(
      width: 244,
      color: AppColors.panel,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 10, 8),
            child: Row(
              children: [
                const Text('Devices', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const Spacer(),
                IconTap(icon: Icons.add_rounded, tooltip: 'Add device', size: 18, onTap: () => showAddDevice(context)),
              ],
            ),
          ),
          Expanded(
            child: devices.isEmpty
                ? const _Empty()
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    itemCount: devices.length,
                    itemBuilder: (_, i) => _DeviceRow(device: devices[i]),
                  ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => showAddDevice(context),
                icon: const Icon(Icons.add_link_rounded, size: 17),
                label: const Text('Add device'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 24),
      child: Center(
        child: Text(
          'No phones yet.\nPlug one in with a USB cable, or add one over Wi-Fi.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.5),
        ),
      ),
    );
  }
}

class _DeviceRow extends StatefulWidget {
  final DeviceInfo device;
  const _DeviceRow({required this.device});

  @override
  State<_DeviceRow> createState() => _DeviceRowState();
}

class _DeviceRowState extends State<_DeviceRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.read<DeviceProvider>();
    final d = widget.device;
    final selected = context.select<DeviceProvider, bool>((p) => p.selectedId == d.id);
    final offline = !d.isConnected;

    final sub = [
      d.connectionLabel,
      if (d.isReady && d.batteryLevel >= 0) '${d.batteryLevel}%',
    ].join('  ·  ');

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => p.selectDevice(d.id),
        child: Container(
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.raised : (_hover ? AppColors.hover.withValues(alpha: 0.6) : Colors.transparent),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            children: [
              Icon(
                d.transport == Transport.usb ? Icons.usb_rounded : Icons.wifi_rounded,
                size: 17,
                color: offline ? AppColors.textFaint : (selected ? AppColors.accent : AppColors.textMuted),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: offline ? AppColors.textFaint : AppColors.text,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: d.isUnauthorized ? AppColors.warn : AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (offline)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  if (d.address != null)
                    IconTap(icon: Icons.refresh_rounded, tooltip: 'Reconnect', size: 14, onTap: () => p.reconnect(d)),
                  IconTap(icon: Icons.close_rounded, tooltip: 'Remove from list', size: 14, onTap: () => p.removeDevice(d.id)),
                ])
              else if (d.isReady)
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
