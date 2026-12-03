import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../cubit/store_offers_cubit.dart';

/// "Offers" pill for a store card. It asks [StoreOffersCubit] about its own
/// store once and listens only to that store's answer, so no other card (and
/// not the list) rebuilds when it arrives. Shows nothing without an offer.
class StoreOfferBadge extends StatefulWidget {
  const StoreOfferBadge({required this.storeId, super.key});
  final String storeId;

  @override
  State<StoreOfferBadge> createState() => _StoreOfferBadgeState();
}

class _StoreOfferBadgeState extends State<StoreOfferBadge> {
  @override
  void initState() {
    super.initState();
    context.read<StoreOffersCubit>().ensure(widget.storeId);
  }

  @override
  void didUpdateWidget(covariant StoreOfferBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.storeId != widget.storeId) {
      context.read<StoreOffersCubit>().ensure(widget.storeId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.storeId.toLowerCase();
    return BlocSelector<StoreOffersCubit, Map<String, bool>, bool>(
      selector: (offers) => offers[id] ?? false,
      builder: (context, hasOffers) {
        if (!hasOffers) return const SizedBox.shrink();
        final theme = Theme.of(context);
        final colors =
            theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
        final label = AppLocalizations.of(context).catalog.offers;
        return Semantics(
          label: label,
          excludeSemantics: true,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primary,
              borderRadius: BorderRadius.circular(999),
              boxShadow: const <BoxShadow>[
                BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2)),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm, vertical: AppSpacing.xxs + 1),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Text('🔥', style: TextStyle(fontSize: 13)),
                const SizedBox(width: AppSpacing.xxs),
                Text(label,
                    style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onPrimary, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        );
      },
    );
  }
}
