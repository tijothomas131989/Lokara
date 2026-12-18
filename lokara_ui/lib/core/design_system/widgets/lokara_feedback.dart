import 'package:flutter/material.dart';

import '../theme/lokara_color_tokens.dart';
import 'lokara_cards.dart';

/// Theme-compliant confirmation dialog with 48dp touch targets (Phase 1.2.10).
class LokaraConfirmDialog extends StatelessWidget {
  const LokaraConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.cancelLabel = 'Cancel',
    this.destructive = false,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;

  static Future<bool> show(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    String cancelLabel = 'Cancel',
    bool destructive = false,
  }) async {
    final res = await showDialog<bool>(
      context: context,
      builder: (_) => LokaraConfirmDialog(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        destructive: destructive,
      ),
    );
    return res ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return AlertDialog(
      backgroundColor: c.elevatedSurfaceMiddle,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: destructive ? c.error : c.cardBorder),
      ),
      title: Text(
        title,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(color: c.heading),
      ),
      content: Text(
        message,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: c.textSecondary),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(110, 48),
            foregroundColor: c.textPrimary,
            side: BorderSide(color: c.cardBorder),
          ),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelLabel),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(120, 48),
            backgroundColor: destructive ? c.error : c.accent,
            foregroundColor: c.primaryActionIcon,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    );
  }
}

/// Center-aligned reusable progress card supporting determinate or indeterminate
/// progress plus optional cancellation (Phase 1.2.10 & 1.3.6).
class LokaraProgressView extends StatelessWidget {
  const LokaraProgressView({
    super.key,
    required this.title,
    this.subtitle,
    this.progress,
    this.onCancel,
    this.cancelLabel = 'Cancel',
  });

  final String title;
  final String? subtitle;
  final double? progress;
  final VoidCallback? onCancel;
  final String cancelLabel;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    final pct = progress != null ? '${(progress! * 100).round()}%' : null;
    return Semantics(
      liveRegion: true,
      label: '$title${pct != null ? ' $pct' : ''}',
      child: LokaraCard(
        type: LokaraCardType.blueprint,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              pct != null ? '$title ($pct)' : title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: c.heading),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textSecondary),
              ),
            ],
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: c.sliderTrack,
                valueColor: AlwaysStoppedAnimation<Color>(c.accent),
              ),
            ),
            if (onCancel != null) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(120, 48),
                  foregroundColor: c.textPrimary,
                  side: BorderSide(color: c.cardBorder),
                ),
                onPressed: onCancel,
                icon: const Icon(Icons.close_rounded, size: 18),
                label: Text(cancelLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Readable UI error view mapping native/Rust or validation errors into
/// structured recovery actions without exposing raw stack traces (Phase 1.2.10).
class LokaraErrorView extends StatelessWidget {
  const LokaraErrorView({
    super.key,
    required this.title,
    required this.message,
    this.onRetry,
    this.onDismiss,
    this.retryLabel = 'Retry',
  });

  final String title;
  final String message;
  final VoidCallback? onRetry;
  final VoidCallback? onDismiss;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final c = LokaraColors.of(context);
    return Semantics(
      liveRegion: true,
      label: 'Error: $title. $message',
      child: LokaraCard(
        type: LokaraCardType.standard,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: c.error.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.error, width: 1.2),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline_rounded, color: c.error, size: 30),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(color: c.heading, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: c.textPrimary),
              ),
              if (onRetry != null || onDismiss != null) ...[
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (onRetry != null)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(110, 48),
                          foregroundColor: c.heading,
                          side: BorderSide(color: c.error),
                        ),
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: Text(retryLabel),
                      ),
                    if (onDismiss != null)
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(88, 48),
                          foregroundColor: c.textSecondary,
                        ),
                        onPressed: onDismiss,
                        child: const Text('Dismiss'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
