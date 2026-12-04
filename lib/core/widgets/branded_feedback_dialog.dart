import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class BrandedFeedbackDialog extends StatelessWidget {
  const BrandedFeedbackDialog({
    required this.icon,
    required this.title,
    required this.message,
    required this.action,
    required this.onAction,
    this.cancel,
    super.key,
  });

  final IconData icon;
  final String title, message, action;
  final String? cancel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.border));
    final primary = FilledButton(
      style: FilledButton.styleFrom(backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary, minimumSize: const Size(0, 50)),
      onPressed: onAction, child: Text(action),
    );
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 34, vertical: 24),
      backgroundColor: colors.surface,
      shape: shape,
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 340),
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
          child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(shape: BoxShape.circle, color: colors.iconSurface,
                  border: Border.all(color: colors.accent.withValues(alpha: .4))),
              child: Container(
                width: 58, height: 58,
                decoration: BoxDecoration(shape: BoxShape.circle,
                    border: Border.all(color: colors.accent.withValues(alpha: .35))),
                child: Icon(icon, size: 29, color: colors.link),
              ),
            )),
            const SizedBox(height: 22),
            Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleLarge?.copyWith(
                color: colors.headingText, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: colors.mutedText)),
            const SizedBox(height: 30),
            if (cancel case final label?)
              Row(children: [
                Expanded(child: primary),
                const SizedBox(width: 12),
                Expanded(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50),
                    side: BorderSide(color: colors.border), foregroundColor: colors.link),
                  onPressed: () => Navigator.pop(context, false), child: Text(label),
                )),
              ])
            else primary,
          ]),
        ),
      ),
    );
  }
}
