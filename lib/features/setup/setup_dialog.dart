import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_theme.dart';
import '../../core/device_provider.dart';
import '../../core/tools_installer.dart';
import '../../widgets/common/ui.dart';

/// Asks before downloading scrcpy + adb, and shows progress.
class SetupDialog extends StatefulWidget {
  const SetupDialog({super.key});

  @override
  State<SetupDialog> createState() => _SetupDialogState();
}

class _SetupDialogState extends State<SetupDialog> {
  int? _mb;

  @override
  void initState() {
    super.initState();
    context.read<DeviceProvider>().tools.downloadSizeMb.then((v) {
      if (mounted) setState(() => _mb = v);
    });
  }

  Future<void> _start() async {
    final ok = await context.read<DeviceProvider>().installTools();
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<DeviceProvider>().tools;

    return Dialog(
      child: SizedBox(
        width: 440,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Set up screen mirroring', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 10),
              Text(
                'WirelessConnect uses scrcpy to show and control your phone. '
                'It is not installed on this computer yet.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              _fact(Icons.cloud_download_outlined,
                  'Downloads scrcpy ${ToolsInstaller.version} from its official GitHub releases${_mb == null ? '' : ' (about $_mb MB)'}.'),
              _fact(Icons.verified_outlined, 'The file is checked against a fixed SHA-256 fingerprint before it is used.'),
              _fact(Icons.folder_outlined, 'Stored only in this app’s own folder. Nothing is installed system-wide.'),
              _fact(Icons.lock_outline_rounded, 'No personal data is sent. It is a plain file download.'),
              if (t.busy) ...[
                const SizedBox(height: 18),
                LinearProgressIndicator(
                  value: t.progress,
                  minHeight: 4,
                  borderRadius: BorderRadius.circular(2),
                  backgroundColor: AppColors.raised,
                  color: AppColors.accent,
                ),
                const SizedBox(height: 8),
                Text(t.stage, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              ],
              if (t.error != null && !t.busy) ...[
                const SizedBox(height: 14),
                InlineNote(t.error!),
              ],
              const SizedBox(height: 22),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: t.busy ? null : () => Navigator.pop(context, false),
                    child: const Text('Not now'),
                  ),
                  FilledButton(
                    onPressed: t.busy ? null : _start,
                    child: Text(t.error != null ? 'Try again' : 'Download and set up'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fact(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: AppColors.textMuted),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, height: 1.4))),
          ],
        ),
      );
}
