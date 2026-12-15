import 'package:flutter/material.dart';

import '../../core/app_theme.dart';

/// Small flat icon button with a hover background.
class IconTap extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;
  final Color? color;
  final Color? hoverColor;

  const IconTap({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.size = 16,
    this.color,
    this.hoverColor,
  });

  @override
  State<IconTap> createState() => _IconTapState();
}

class _IconTapState extends State<IconTap> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            width: widget.size + 16,
            height: widget.size + 16,
            decoration: BoxDecoration(
              color: _hover && enabled ? (widget.hoverColor ?? AppColors.hover) : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(
              widget.icon,
              size: widget.size,
              color: enabled ? (widget.color ?? AppColors.textMuted) : AppColors.textFaint,
            ),
          ),
        ),
      ),
    );
  }
}

/// A tile button: icon above label. Used for the quick actions.
class TileButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool busy;

  const TileButton({super.key, required this.icon, required this.label, this.onTap, this.busy = false});

  @override
  State<TileButton> createState() => _TileButtonState();
}

class _TileButtonState extends State<TileButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null && !widget.busy;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: enabled ? widget.onTap : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: _hover && enabled ? AppColors.hover : AppColors.raised,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.line),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              widget.busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent),
                    )
                  : Icon(widget.icon, size: 19, color: enabled ? AppColors.text : AppColors.textFaint),
              const SizedBox(height: 7),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12,
                  color: enabled ? AppColors.text : AppColors.textFaint,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          text,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textMuted),
        ),
      );
}

class InlineNote extends StatelessWidget {
  final String text;
  final bool error;
  const InlineNote(this.text, {super.key, this.error = true});

  @override
  Widget build(BuildContext context) {
    final c = error ? AppColors.danger : AppColors.accent;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(error ? Icons.error_outline_rounded : Icons.info_outline_rounded, size: 16, color: c),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 12.5, color: AppColors.text, height: 1.4))),
        ],
      ),
    );
  }
}
