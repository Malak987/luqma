import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/branded_feedback_dialog.dart';
import '../cubit/favorites_cubit.dart';
import '../cubit/favorites_state.dart';

/// Reusable, API-backed menu-item heart. It contains no endpoint knowledge:
/// the shell-scoped [FavoritesCubit] is the only owner of membership and
/// mutations. Outside an authenticated shell it degrades to a disabled visual
/// affordance, which keeps catalog widgets independently renderable in tests.
class FavoriteToggleButton extends StatefulWidget {
  const FavoriteToggleButton({
    required this.menuItemId,
    this.backgroundColor,
    this.foregroundColor,
    this.size = 44,
    super.key,
  });

  final String menuItemId;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final double size;

  @override
  State<FavoriteToggleButton> createState() => _FavoriteToggleButtonState();
}

class _FavoriteToggleButtonState extends State<FavoriteToggleButton> {
  FavoritesCubit? _findFavoritesCubit(BuildContext context) {
    if (context.findAncestorWidgetOfExactType<BlocProvider<FavoritesCubit>>() ==
        null) {
      return null;
    }
    return BlocProvider.of<FavoritesCubit>(context, listen: false);
  }

  Future<void> _toggle(BuildContext context) async {
    final cubit = _findFavoritesCubit(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (cubit == null || messenger == null) return;
    final id = widget.menuItemId;
    if (cubit.state.isFavorite(id)) {
      final l = AppLocalizations.of(context);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => BrandedFeedbackDialog(
          icon: Icons.heart_broken_rounded,
          title: l.favorites.remove,
          message: l.orders.ar
              ? 'هل أنت متأكد من رغبتك في إزالة هذا الطبق من قائمة المفضلة؟'
              : 'Are you sure you want to remove this dish from your favourites?',
          action: l.orders.ar ? 'حذف' : 'Remove',
          cancel: l.common.cancel,
          onAction: () => Navigator.pop(dialog, true),
        ),
      );
      if (!mounted || confirmed != true || cubit.isClosed ||
          widget.menuItemId != id || !cubit.state.isFavorite(id)) return;
    }
    // Keep the messenger: an optimistic removal can dispose this heart before
    // its request settles, but rollback/error feedback must still be visible.
    final result = await cubit.toggle(id);
    if (!messenger.mounted ||
        cubit.isClosed ||
        result == FavoriteMutationResult.busy) {
      return;
    }
    final copy = AppLocalizations.of(messenger.context).favorites;
    final message = switch (result) {
      FavoriteMutationResult.success =>
        cubit.state.isFavorite(id) ? copy.added : copy.removed,
      FavoriteMutationResult.failed => copy.actionFailed,
      FavoriteMutationResult.busy => '',
    };
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final cubit = _findFavoritesCubit(context);
    if (cubit == null) {
      return _FavoriteButtonVisual(
        menuItemId: widget.menuItemId,
        favorite: false,
        membershipKnown: false,
        pending: false,
        enabled: false,
        size: widget.size,
        backgroundColor: widget.backgroundColor,
        foregroundColor: widget.foregroundColor,
      );
    }
    // Only this heart's own membership is selected, so toggling one heart
    // never rebuilds the others, and a pending request never disables it.
    return BlocSelector<FavoritesCubit, FavoritesState, (bool?, bool)>(
      selector: (state) => (
        state.knowsFavorite(widget.menuItemId)
            ? state.isFavorite(widget.menuItemId)
            : null,
        state.isPending(widget.menuItemId),
      ),
      builder: (context, selection) => _FavoriteButtonVisual(
        menuItemId: widget.menuItemId,
        favorite: selection.$1 ?? false,
        membershipKnown: selection.$1 != null,
        pending: selection.$2,
        enabled: true,
        size: widget.size,
        backgroundColor: widget.backgroundColor,
        foregroundColor: widget.foregroundColor,
        onPressed: () => _toggle(context),
      ),
    );
  }
}

class _FavoriteButtonVisual extends StatelessWidget {
  const _FavoriteButtonVisual({
    required this.menuItemId,
    required this.favorite,
    required this.membershipKnown,
    required this.pending,
    required this.enabled,
    required this.size,
    this.backgroundColor,
    this.foregroundColor,
    this.onPressed,
  });

  final String menuItemId;
  final bool favorite;
  final bool membershipKnown;
  final bool pending;
  final bool enabled;
  final double size;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    final copy = AppLocalizations.of(context).favorites;
    final activeColor = foregroundColor ?? colors.link;
    final effectiveBackground = backgroundColor ?? colors.surface;
    final tooltip = favorite ? copy.remove : copy.add;
    final canPress = enabled && onPressed != null;

    return Semantics(
      button: true,
      selected: membershipKnown ? favorite : null,
      enabled: canPress,
      label: pending ? '$tooltip, ${copy.updating}' : tooltip,
      liveRegion: pending,
      child: Material(
        color: effectiveBackground,
        shape: const CircleBorder(),
        child: Tooltip(
          message: tooltip,
          child: IconButton(
            key: ValueKey('favorite_toggle_${menuItemId.toLowerCase()}'),
            onPressed: canPress ? onPressed : null,
            constraints: BoxConstraints.tightFor(width: size, height: size),
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            icon: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                AnimatedSwitcher(
                  duration: MediaQuery.of(context).disableAnimations ||
                          MediaQuery.of(context).accessibleNavigation
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  transitionBuilder: (child, animation) =>
                      ScaleTransition(scale: animation, child: child),
                  child: Icon(
                    favorite
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    key: ValueKey(favorite),
                    color: activeColor,
                  ),
                ),
                if (pending)
                  PositionedDirectional(
                    bottom: -5,
                    end: -5,
                    child: ExcludeSemantics(
                      child: MediaQuery.of(context).disableAnimations ||
                              MediaQuery.of(context).accessibleNavigation
                          ? Icon(Icons.sync, size: 12, color: activeColor)
                          : SizedBox.square(
                              dimension: 11,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: activeColor,
                              ),
                            ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
