import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/adb_service.dart';
import '../../core/app_theme.dart';
import '../../core/device_provider.dart';
import '../../widgets/common/ui.dart';

class FileManagerView extends StatefulWidget {
  final String deviceId;
  final String deviceName;
  final VoidCallback onClose;

  const FileManagerView({super.key, required this.deviceId, required this.deviceName, required this.onClose});

  @override
  State<FileManagerView> createState() => _FileManagerViewState();
}

class _FileManagerViewState extends State<FileManagerView> {
  static const _root = '/sdcard';
  String _path = _root;
  List<AdbFile> _files = [];
  bool _loading = true;
  bool _failed = false;
  String? _working; // label of a running transfer

  static const _shortcuts = <(String, IconData, String)>[
    ('Internal storage', Icons.smartphone_rounded, '/sdcard'),
    ('Camera', Icons.photo_camera_outlined, '/sdcard/DCIM'),
    ('Pictures', Icons.image_outlined, '/sdcard/Pictures'),
    ('Downloads', Icons.download_outlined, '/sdcard/Download'),
    ('Music', Icons.music_note_outlined, '/sdcard/Music'),
    ('Movies', Icons.movie_outlined, '/sdcard/Movies'),
  ];

  AdbService get _adb => context.read<DeviceProvider>().adb;
  DeviceProvider get _p => context.read<DeviceProvider>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final list = await _adb.listFiles(widget.deviceId, _path);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = list == null;
      _files = list ?? [];
    });
  }

  void _go(String path) {
    _path = path;
    _load();
  }

  void _up() {
    final parts = _path.split('/')..removeLast();
    final next = parts.join('/');
    _go(next.length < _root.length ? _root : next);
  }

  Future<void> _upload() async {
    final pick = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (pick == null) return;
    var ok = 0;
    for (final f in pick.files) {
      if (f.path == null) continue;
      setState(() => _working = 'Uploading ${f.name}…');
      if (await _adb.push(widget.deviceId, f.path!, '$_path/${f.name}')) ok++;
    }
    setState(() => _working = null);
    ok == pick.files.length ? _p.say('Uploaded $ok file${ok == 1 ? '' : 's'}.') : _p.fail('Some files could not be uploaded.');
    _load();
  }

  Future<void> _download(AdbFile f) async {
    final dir = await FilePicker.platform.getDirectoryPath(dialogTitle: 'Save “${f.name}” to');
    if (dir == null) return;
    setState(() => _working = 'Downloading ${f.name}…');
    final ok = await _adb.pull(widget.deviceId, f.path, '$dir${Platform.pathSeparator}${f.name}');
    if (!mounted) return;
    setState(() => _working = null);
    ok ? _p.say('Saved “${f.name}” to your computer.') : _p.fail('Could not download “${f.name}”.');
  }

  Future<void> _delete(AdbFile f) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.panel,
        title: Text('Delete “${f.name}”?', style: const TextStyle(fontSize: 16)),
        content: Text(
          f.isDirectory
              ? 'This folder and everything inside it will be permanently deleted from the phone.'
              : 'This file will be permanently deleted from the phone. It does not go to a recycle bin.',
          style: const TextStyle(color: AppColors.textMuted, height: 1.45),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    setState(() => _working = 'Deleting…');
    final ok = await _adb.delete(widget.deviceId, f.path);
    if (!mounted) return;
    setState(() => _working = null);
    if (!ok) _p.fail('Could not delete “${f.name}”.');
    _load();
  }

  String _size(int b) {
    if (b < 1024) return '$b B';
    if (b < 1048576) return '${(b / 1024).toStringAsFixed(0)} KB';
    if (b < 1073741824) return '${(b / 1048576).toStringAsFixed(1)} MB';
    return '${(b / 1073741824).toStringAsFixed(2)} GB';
  }

  String _date(DateTime? d) {
    if (d == null) return '';
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final crumbs = _path.split('/').where((e) => e.isNotEmpty).toList();

    return Container(
      color: AppColors.panel,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Row(
              children: [
                IconTap(icon: Icons.arrow_upward_rounded, tooltip: 'Up one folder', onTap: _path == _root ? null : _up),
                const SizedBox(width: 4),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Row(
                      children: [
                        for (var i = 0; i < crumbs.length; i++) ...[
                          if (i > 0) const Icon(Icons.chevron_right_rounded, size: 16, color: AppColors.textFaint),
                          InkWell(
                            borderRadius: BorderRadius.circular(5),
                            onTap: i == crumbs.length - 1 ? null : () => _go('/${crumbs.sublist(0, i + 1).join('/')}'),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                              child: Text(
                                i == 0 ? widget.deviceName : crumbs[i],
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: i == crumbs.length - 1 ? FontWeight.w600 : FontWeight.w400,
                                  color: i == crumbs.length - 1 ? AppColors.text : AppColors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: _working != null ? null : _upload,
                  icon: const Icon(Icons.upload_rounded, size: 17),
                  label: const Text('Upload'),
                ),
                const SizedBox(width: 4),
                IconTap(icon: Icons.close_rounded, tooltip: 'Close', onTap: widget.onClose),
              ],
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [
                for (final s in _shortcuts)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: _Pill(icon: s.$2, label: s.$1, selected: _path == s.$3, onTap: () => _go(s.$3)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          const Divider(),
          if (_working != null)
            LinearProgressIndicator(minHeight: 2, color: AppColors.accent, backgroundColor: AppColors.raised)
          else
            const SizedBox(height: 2),
          Expanded(child: _content()),
          if (_working != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.line))),
              child: Text(_working!, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ),
        ],
      ),
    );
  }

  Widget _content() {
    if (_loading && _files.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent));
    }
    if (_failed) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Could not open this folder.', style: TextStyle(color: AppColors.textMuted)),
            const SizedBox(height: 4),
            const Text('Android may restrict it, or the phone is locked.', style: TextStyle(fontSize: 12, color: AppColors.textFaint)),
            const SizedBox(height: 14),
            OutlinedButton(onPressed: _load, child: const Text('Try again')),
          ],
        ),
      );
    }
    if (_files.isEmpty) {
      return const Center(child: Text('This folder is empty.', style: TextStyle(color: AppColors.textFaint)));
    }
    return ListView.builder(
      itemCount: _files.length,
      itemBuilder: (_, i) => _FileRow(
        file: _files[i],
        meta: _files[i].isDirectory ? _date(_files[i].modifiedAt) : '${_size(_files[i].size)}  ·  ${_date(_files[i].modifiedAt)}',
        onOpen: _files[i].isDirectory ? () => _go(_files[i].path.replaceAll(RegExp(r'/+$'), '')) : null,
        onDownload: () => _download(_files[i]),
        onDelete: () => _delete(_files[i]),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Pill({required this.icon, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: selected ? AppColors.accentSoft : AppColors.raised,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? AppColors.accent.withValues(alpha: 0.5) : AppColors.line),
          ),
          child: Row(
            children: [
              Icon(icon, size: 14, color: selected ? AppColors.accent : AppColors.textMuted),
              const SizedBox(width: 6),
              Text(label, style: TextStyle(fontSize: 12, color: selected ? AppColors.accent : AppColors.text)),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileRow extends StatefulWidget {
  final AdbFile file;
  final String meta;
  final VoidCallback? onOpen;
  final VoidCallback onDownload;
  final VoidCallback onDelete;
  const _FileRow({required this.file, required this.meta, required this.onOpen, required this.onDownload, required this.onDelete});

  @override
  State<_FileRow> createState() => _FileRowState();
}

class _FileRowState extends State<_FileRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final f = widget.file;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: widget.onOpen != null ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onOpen,
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          color: _hover ? AppColors.raised : Colors.transparent,
          child: Row(
            children: [
              Icon(
                f.isDirectory ? Icons.folder_rounded : Icons.insert_drive_file_outlined,
                size: 20,
                color: f.isDirectory ? AppColors.warn : AppColors.textMuted,
              ),
              const SizedBox(width: 14),
              Expanded(child: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
              const SizedBox(width: 12),
              Text(widget.meta, style: const TextStyle(fontSize: 12, color: AppColors.textFaint)),
              const SizedBox(width: 10),
              SizedBox(
                width: 72,
                child: Opacity(
                  opacity: _hover ? 1 : 0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      IconTap(icon: Icons.download_rounded, tooltip: 'Save to computer', size: 15, onTap: _hover ? widget.onDownload : null),
                      IconTap(
                        icon: Icons.delete_outline_rounded,
                        tooltip: 'Delete',
                        size: 15,
                        color: AppColors.danger,
                        onTap: _hover ? widget.onDelete : null,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
