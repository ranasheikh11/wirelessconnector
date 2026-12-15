import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../core/app_theme.dart';
import 'ui.dart';

/// Custom title bar. The window has no native frame, so this provides the
/// drag area and, on Windows and Linux, the minimise / maximise / close
/// buttons. On macOS the system traffic lights stay.
class AppTitleBar extends StatefulWidget {
  final List<Widget> actions;
  const AppTitleBar({super.key, this.actions = const []});

  @override
  State<AppTitleBar> createState() => _AppTitleBarState();
}

class _AppTitleBarState extends State<AppTitleBar> with WindowListener {
  bool _maximized = false;

  bool get _customControls => !Platform.isMacOS;

  @override
  void initState() {
    super.initState();
    if (_customControls) {
      windowManager.addListener(this);
      windowManager.isMaximized().then((v) {
        if (mounted) setState(() => _maximized = v);
      });
    }
  }

  @override
  void dispose() {
    if (_customControls) windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);
  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 40,
      decoration: const BoxDecoration(
        color: AppColors.panel,
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: DragToMoveArea(
              child: Row(
                children: [
                  SizedBox(width: Platform.isMacOS ? 80 : 14),
                  Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: const Icon(Icons.phone_android_rounded, size: 12, color: AppColors.onAccent),
                  ),
                  const SizedBox(width: 9),
                  const Text(
                    'WirelessConnect',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
          ),
          ...widget.actions,
          const SizedBox(width: 6),
          if (_customControls) ...[
            _WinButton(icon: Icons.remove_rounded, tooltip: 'Minimise', onTap: windowManager.minimize),
            _WinButton(
              icon: _maximized ? Icons.filter_none_rounded : Icons.crop_square_rounded,
              iconSize: _maximized ? 12 : 14,
              tooltip: _maximized ? 'Restore' : 'Maximise',
              onTap: () => _maximized ? windowManager.unmaximize() : windowManager.maximize(),
            ),
            _WinButton(
              icon: Icons.close_rounded,
              tooltip: 'Close',
              danger: true,
              onTap: windowManager.close,
            ),
          ],
        ],
      ),
    );
  }
}

class _WinButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool danger;
  final double iconSize;

  const _WinButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.danger = false,
    this.iconSize = 15,
  });

  @override
  State<_WinButton> createState() => _WinButtonState();
}

class _WinButtonState extends State<_WinButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Container(
          width: 46,
          height: 40,
          color: _hover ? (widget.danger ? const Color(0xFFE5484D) : AppColors.hover) : Colors.transparent,
          child: Icon(widget.icon, size: widget.iconSize, color: _hover && widget.danger ? Colors.white : AppColors.textMuted),
        ),
      ),
    );
  }
}

/// Header action used in the title bar.
class TitleAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  const TitleAction({super.key, required this.icon, required this.tooltip, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) =>
      IconTap(icon: icon, tooltip: tooltip, onTap: onTap, color: active ? AppColors.accent : null);
}
