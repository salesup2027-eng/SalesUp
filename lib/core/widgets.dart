import 'package:flutter/material.dart';

import 'theme.dart';

/// Brand icon square: mint background, brand icon, radius 12.
class MintIconTile extends StatelessWidget {
  const MintIconTile({
    super.key,
    required this.icon,
    this.size = 48,
    this.filled = false,
  });

  final IconData icon;
  final double size;

  /// Brand-filled (primary action) instead of mint.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? scheme.primary : scheme.primaryContainer,
        borderRadius: Radii.controlAll,
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: size / 2,
        color: filled ? scheme.onPrimary : scheme.onPrimaryContainer,
      ),
    );
  }
}

/// Empty state: mint icon tile, one sentence, one action.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.secondLabel,
    this.onSecond,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Optional second, quieter action.
  final String? secondLabel;
  final VoidCallback? onSecond;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MintIconTile(icon: icon, size: 64),
            const SizedBox(height: Space.lg),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: Space.lg),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
            if (secondLabel != null && onSecond != null) ...[
              const SizedBox(height: Space.sm),
              TextButton(onPressed: onSecond, child: Text(secondLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Fixed-size placeholder block shown while local data loads.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.height = 72, this.radius = Radii.card});

  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// Wraps a phone number so it always reads left-to-right, also inside
/// Arabic text.
String ltr(String s) => '\u2066$s\u2069';

/// Full-width primary button pinned above the system navigation bar
/// (Save on forms).
class SaveBar extends StatelessWidget {
  const SaveBar({
    super.key,
    required this.label,
    required this.onPressed,
    this.saving = false,
    this.icon = Icons.check,
  });

  final String label;

  /// Null = disabled.
  final VoidCallback? onPressed;
  final bool saving;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLowest,
      child: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.sm),
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.icon(
              onPressed: saving ? null : onPressed,
              icon: saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(icon),
              label: Text(label),
            ),
          ),
        ),
      ),
    );
  }
}
