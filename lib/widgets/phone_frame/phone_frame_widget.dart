import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/adb_service.dart';
import '../../core/app_theme.dart';
import '../../core/device_model.dart';
import '../../core/device_provider.dart';
import '../../features/home/home_screen.dart';

/// The centre of the window: a welcome view, or the phone with its live
/// preview. Click to tap, drag to swipe.
class PhoneStage extends StatelessWidget {
  const PhoneStage({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<DeviceProvider>();
    final d = p.selectedDevice;

    Widget child;
    if (d == null) {
      child = p.devices.isEmpty ? const _Welcome() : const _Hint('Pick a device on the left.');
    } else if (!d.isConnected) {
      child = _Offline(device: d);
    } else if (d.isUnauthorized) {
      child = const _Hint(
        'Approve the “Allow USB debugging” prompt on your phone.\nTick “Always allow” so it does not ask again.',
        icon: Icons.phonelink_lock_outlined,
      );
    } else if (!d.isReady) {
      child = const _Hint('The phone is not responding yet…', icon: Icons.hourglass_empty_rounded);
    } else {
      child = const _PhonePreview();
    }

    return Container(color: AppColors.bg, child: Center(child: child));
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Connect your phone', style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            const Text(
              'See your phone on this computer, control it with the mouse, '
              'take screenshots and move files, without cables.',
              style: TextStyle(color: AppColors.textMuted, height: 1.5),
            ),
            const SizedBox(height: 22),
            _step(Icons.settings_outlined, 'On the phone, turn on Developer options, then Wireless debugging.'),
            _step(Icons.qr_code_2_rounded, 'Press “Add device” and scan the QR code.'),
            _step(Icons.usb_rounded, 'Prefer a cable? Plug it in and allow USB debugging.'),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => showAddDevice(context),
              icon: const Icon(Icons.add_link_rounded, size: 18),
              label: const Text('Add device'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _step(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: AppColors.textMuted),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.45))),
          ],
        ),
      );
}

class _Hint extends StatelessWidget {
  final String text;
  final IconData icon;
  const _Hint(this.text, {this.icon = Icons.smartphone_rounded});

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 34, color: AppColors.textFaint),
          const SizedBox(height: 14),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textMuted, height: 1.5)),
        ],
      ),
    );
  }
}

class _Offline extends StatelessWidget {
  final DeviceInfo device;
  const _Offline({required this.device});

  @override
  Widget build(BuildContext context) {
    final p = context.read<DeviceProvider>();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.wifi_off_rounded, size: 34, color: AppColors.textFaint),
        const SizedBox(height: 14),
        Text('${device.displayName} is offline', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        const Text(
          'Check that the phone is awake and on the same Wi-Fi.',
          style: TextStyle(color: AppColors.textMuted),
        ),
        const SizedBox(height: 18),
        if (device.address != null)
          FilledButton(onPressed: () => p.reconnect(device), child: const Text('Reconnect'))
        else
          OutlinedButton(onPressed: () => showAddDevice(context), child: const Text('Add device')),
      ],
    );
  }
}

class _PhonePreview extends StatefulWidget {
  const _PhonePreview();

  @override
  State<_PhonePreview> createState() => _PhonePreviewState();
}

class _PhonePreviewState extends State<_PhonePreview> {
  Offset? _dragStart;
  Offset? _dragLast;

  static const double _w = 252;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<DeviceProvider>();
    final size = p.previewSize;
    final aspect = (size != null && size.height > 0) ? size.width / size.height : 9 / 19.5;
    final h = (_w / aspect).clamp(300.0, 640.0);

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: const Color(0xFF0A0A0B),
                borderRadius: BorderRadius.circular(34),
                border: Border.all(color: AppColors.line, width: 1.5),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(27),
                child: SizedBox(width: _w, height: h, child: _screen(p, h)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _NavButton(icon: Icons.arrow_back_ios_new_rounded, tip: 'Back', onTap: () => p.pressKey(AdbKeyCodes.back)),
                const SizedBox(width: 10),
                _NavButton(icon: Icons.circle_outlined, tip: 'Home', onTap: () => p.pressKey(AdbKeyCodes.home), big: true),
                const SizedBox(width: 10),
                _NavButton(icon: Icons.crop_square_rounded, tip: 'Recent apps', onTap: () => p.pressKey(AdbKeyCodes.recents)),
                const SizedBox(width: 18),
                _NavButton(icon: Icons.refresh_rounded, tip: 'Refresh preview', onTap: p.refreshPreview),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _screen(DeviceProvider p, double h) {
    final bytes = p.previewBytes;
    if (bytes == null) {
      return Container(
        color: const Color(0xFF0A0A0B),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: p.previewLoading
            ? const CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Could not read the screen.\nIt may be locked, or an app is blocking screenshots.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: AppColors.textMuted, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton(onPressed: p.refreshPreview, child: const Text('Try again')),
                ],
              ),
      );
    }

    final dev = p.previewSize!;
    Offset toDevice(Offset local) => Offset(
          (local.dx / _w * dev.width).clamp(0, dev.width - 1),
          (local.dy / h * dev.height).clamp(0, dev.height - 1),
        );

    return MouseRegion(
      cursor: SystemMouseCursors.precise,
      child: GestureDetector(
        onTapUp: (d) {
          final o = toDevice(d.localPosition);
          p.tap(o.dx.round(), o.dy.round());
        },
        onPanStart: (d) {
          _dragStart = d.localPosition;
          _dragLast = d.localPosition;
        },
        onPanUpdate: (d) => _dragLast = d.localPosition,
        onPanEnd: (_) {
          final a = _dragStart, b = _dragLast;
          _dragStart = _dragLast = null;
          if (a == null || b == null) return;
          final s = toDevice(a), e = toDevice(b);
          if ((s - e).distance < 12) {
            p.tap(s.dx.round(), s.dy.round());
          } else {
            p.swipe(s.dx.round(), s.dy.round(), e.dx.round(), e.dy.round());
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(bytes, fit: BoxFit.fill, gaplessPlayback: true, filterQuality: FilterQuality.medium),
            if (p.previewLoading && !p.livePreview)
              const Positioned(
                top: 10,
                right: 10,
                child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent)),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavButton extends StatefulWidget {
  final IconData icon;
  final String tip;
  final VoidCallback onTap;
  final bool big;
  const _NavButton({required this.icon, required this.tip, required this.onTap, this.big = false});

  @override
  State<_NavButton> createState() => _NavButtonState();
}

class _NavButtonState extends State<_NavButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.big ? 44.0 : 38.0;
    return Tooltip(
      message: widget.tip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: s,
            height: s,
            decoration: BoxDecoration(
              color: _hover ? AppColors.hover : AppColors.raised,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.line),
            ),
            child: Icon(widget.icon, size: widget.big ? 19 : 15, color: AppColors.text),
          ),
        ),
      ),
    );
  }
}
