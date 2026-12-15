import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/device_provider.dart';
import '../../core/logger.dart';
import '../../widgets/common/ui.dart';

/// Right-hand activity panel. Shows what the app is doing so a problem can be
/// understood, copied or saved. Nothing here leaves the computer.
class LogConsole extends StatefulWidget {
  final VoidCallback onClose;
  const LogConsole({super.key, required this.onClose});

  @override
  State<LogConsole> createState() => _LogConsoleState();
}

class _LogConsoleState extends State<LogConsole> {
  bool _problemsOnly = false;

  Future<void> _save() async {
    final p = context.read<DeviceProvider>();
    final text = AppLogger.instance.export();
    final path = await FilePicker.platform.saveFile(dialogTitle: 'Save log', fileName: 'wirelessconnect-log.txt');
    if (path == null) return;
    try {
      await File(path).writeAsString(text);
      p.say('Log saved.');
    } catch (e) {
      p.fail('Could not save the log: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final logger = context.watch<AppLogger>();
    final all = logger.entries;
    final shown = _problemsOnly ? all.where((e) => e.level != LogLevel.info).toList() : all;

    return Container(
      width: 380,
      decoration: const BoxDecoration(
        color: AppColors.panel,
        border: Border(left: BorderSide(color: AppColors.line)),
        boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 24)],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 6),
            child: Row(
              children: [
                const Text('Activity log', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                const Spacer(),
                IconTap(
                  icon: Icons.copy_rounded,
                  tooltip: 'Copy everything',
                  size: 15,
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: logger.export()));
                    context.read<DeviceProvider>().say('Log copied to the clipboard.');
                  },
                ),
                IconTap(icon: Icons.save_alt_rounded, tooltip: 'Save to a file', size: 15, onTap: _save),
                IconTap(icon: Icons.delete_outline_rounded, tooltip: 'Clear', size: 15, onTap: logger.clear),
                IconTap(icon: Icons.close_rounded, tooltip: 'Close', size: 15, onTap: widget.onClose),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text(
              'What the app is doing, step by step. It stays on this computer. '
              'It may contain IP addresses, so look it over before sharing.',
              style: TextStyle(fontSize: 11.5, color: AppColors.textFaint, height: 1.4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Row(
              children: [
                _Filter(label: 'All', selected: !_problemsOnly, onTap: () => setState(() => _problemsOnly = false)),
                const SizedBox(width: 8),
                _Filter(
                  label: 'Problems (${all.where((e) => e.level != LogLevel.info).length})',
                  selected: _problemsOnly,
                  onTap: () => setState(() => _problemsOnly = true),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: shown.isEmpty
                ? Center(
                    child: Text(_problemsOnly ? 'No problems logged.' : 'Nothing yet.',
                        style: const TextStyle(fontSize: 12, color: AppColors.textFaint)),
                  )
                : SelectionArea(
                    child: ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      itemCount: shown.length,
                      itemBuilder: (_, i) {
                        final e = shown[shown.length - 1 - i];
                        final c = switch (e.level) {
                          LogLevel.error => AppColors.danger,
                          LogLevel.warn => AppColors.warn,
                          LogLevel.info => AppColors.textMuted,
                        };
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Text.rich(
                            TextSpan(children: [
                              TextSpan(text: '${e.clock}  ', style: const TextStyle(color: AppColors.textFaint)),
                              TextSpan(text: e.message, style: TextStyle(color: c)),
                            ]),
                            style: const TextStyle(
                              fontFamily: 'Menlo',
                              fontFamilyFallback: ['Consolas', 'DejaVu Sans Mono', 'monospace'],
                              fontSize: 11.5,
                              height: 1.45,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Filter extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Filter({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? AppColors.accentSoft : AppColors.raised,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.5) : AppColors.line),
          ),
          child: Text(label, style: TextStyle(fontSize: 12, color: selected ? AppColors.accent : AppColors.text)),
        ),
      ),
    );
  }
}
