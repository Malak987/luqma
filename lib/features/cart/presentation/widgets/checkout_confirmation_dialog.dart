import 'package:flutter/material.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/payments/insta_pay_destination.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';

class CheckoutConfirmationDialog extends StatelessWidget {
  const CheckoutConfirmationDialog({this.instaPay, super.key});

  final InstaPayDestination? instaPay;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final destination = instaPay;
    final theme = Theme.of(context);
    final colors = theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return Dialog(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      constraints: const BoxConstraints(maxWidth: 380),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              child: DecoratedBox(
                decoration: BoxDecoration(color: colors.iconSurface, shape: BoxShape.circle),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Icon(Icons.shopping_bag_outlined, color: colors.link, size: 28),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              destination == null ? l.orders.confirmSendTitle : l.orders.instaPayConfirmTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                color: colors.headingText, fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              destination == null
                  ? l.orders.confirmSendMessage
                  : l.orders.instaPayConfirmMessage(opensLink: destination.link != null),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: colors.mutedText),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              key: const Key('checkout_send_confirm'),
              style: FilledButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(destination == null ? l.orders.submit : l.orders.instaPayContinue,
                  textAlign: TextAlign.center),
            ),
            const SizedBox(height: AppSpacing.xs),
            TextButton(
              key: const Key('checkout_send_cancel'),
              style: TextButton.styleFrom(foregroundColor: colors.link,
                minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l.common.cancel, textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}
