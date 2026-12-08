import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../cubit/main_shell_state.dart';

const _burgundy = Color(0xFF7B1E28);
const _cream = Color(0xFFF6F1E7);
const _badgeFontSize = 9.0;
const _navTouchTarget = 48.0;

/// One destination of [AppBottomNavBar].
class AppNavItem {
  const AppNavItem({
    required this.tab,
    required this.icon,
    required this.label,
    this.badgeCount = 0,
  });

  final MainShellTab tab;
  final IconData icon;
  final String label;
  final int badgeCount;
}

/// Floating, pill-shaped shell navigation. The shell remains responsible for
/// navigation and badge values; this widget only displays those inputs.
class AppBottomNavBar extends StatelessWidget {
  const AppBottomNavBar({
    required this.items,
    required this.currentTab,
    required this.onSelected,
    super.key,
  });

  final List<AppNavItem> items;
  final MainShellTab currentTab;
  final ValueChanged<MainShellTab> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors =
        theme.extension<AppSemanticColors>() ?? AppSemanticColors.light;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Material(
              key: const Key('bottom_navigation_pill'),
              color: _burgundy,
              borderRadius: AppRadius.pillRadius,
              elevation: 6,
              shadowColor: colors.bodyText.withValues(alpha: .20),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                child: LayoutBuilder(builder: (context, constraints) {
                  if (items.isEmpty) return const SizedBox.shrink();
                  final available = constraints.maxWidth;
                  final scaler = MediaQuery.textScalerOf(context);
                  final badgeSize = scaler.scale(_badgeFontSize);
                  final labelSize =
                      theme.textTheme.labelLarge?.fontSize ?? 14.0;
                  final labelScale = scaler.scale(labelSize) / labelSize;
                  final adaptive = labelScale > 1 || badgeSize > _badgeFontSize;
                  final selectedIndex =
                      items.indexWhere((item) => item.tab == currentTab);
                  final minimumWidths = [
                    for (final item in items)
                      item.badgeCount > 0
                          ? math.max(_navTouchTarget, badgeSize * 3 + 14)
                          : _navTouchTarget,
                  ];
                  final minimumTotal =
                      minimumWidths.fold(0.0, (sum, width) => sum + width);
                  final fit = math.min(1.0, available / minimumTotal);
                  final inactiveCount =
                      selectedIndex == -1 ? items.length : items.length - 1;
                  final inactiveMinimum = (minimumTotal -
                          (selectedIndex == -1
                              ? 0
                              : minimumWidths[selectedIndex])) *
                      fit;
                  final selectedWidth = selectedIndex == -1
                      ? 0.0
                      : inactiveCount == 0
                          ? available
                          : math.min(144.0 * math.max(labelScale, 1.0),
                              available - inactiveMinimum);
                  final inactiveExtra = inactiveCount == 0
                      ? 0.0
                      : (available - selectedWidth - inactiveMinimum) /
                          inactiveCount;
                  return Row(
                    children: <Widget>[
                      for (final (index, item) in items.indexed)
                        SizedBox(
                          width: index == selectedIndex
                              ? selectedWidth
                              : minimumWidths[index] * fit + inactiveExtra,
                          child: _NavButton(
                            key: Key('nav_${item.tab.name}'),
                            item: item,
                            selected: index == selectedIndex,
                            adaptive: adaptive,
                            onTap: () => onSelected(item.tab),
                          ),
                        ),
                    ],
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.item,
    required this.selected,
    required this.adaptive,
    required this.onTap,
    super.key,
  });

  final AppNavItem item;
  final bool selected;
  final bool adaptive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final duration = media.disableAnimations || media.accessibleNavigation
        ? Duration.zero
        : const Duration(milliseconds: 200);
    final count = item.badgeCount > 99
        ? '99+'
        : MaterialLocalizations.of(context).formatDecimal(item.badgeCount);
    final label = item.badgeCount > 0 ? '${item.label}, $count' : item.label;
    final iconColor = selected ? _burgundy : _cream;
    final icon = _NavIcon(
      item: item,
      color: iconColor,
      selected: selected,
      count: item.badgeCount > 0 ? count : null,
      adaptive: adaptive,
    );
    final title = Text(
      item.label,
      textAlign: TextAlign.center,
      maxLines: adaptive ? null : 2,
      overflow: adaptive ? null : TextOverflow.ellipsis,
      style: theme.textTheme.labelLarge?.copyWith(
        color: iconColor,
        fontWeight: FontWeight.w700,
      ),
    );

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Tooltip(
        message: item.label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: AppRadius.pillRadius,
            child: AnimatedContainer(
              duration: duration,
              constraints: const BoxConstraints(minHeight: _navTouchTarget),
              decoration: BoxDecoration(
                color: selected ? _cream : Colors.transparent,
                borderRadius: AppRadius.pillRadius,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: adaptive
                  ? Center(
                      heightFactor: 1,
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 2,
                        children: [icon, if (selected) title],
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        icon,
                        if (selected) ...<Widget>[
                          const SizedBox(width: 6),
                          Flexible(child: title),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavIcon extends StatelessWidget {
  const _NavIcon(
      {required this.item,
      required this.color,
      required this.selected,
      required this.count,
      required this.adaptive});

  final AppNavItem item;
  final Color color;
  final bool selected;
  final String? count;
  final bool adaptive;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(item.icon, color: color, size: 22);
    final count = this.count;
    final badge = count == null
        ? null
        : Container(
            constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
            padding: const EdgeInsets.symmetric(horizontal: 3),
            decoration: BoxDecoration(
              color: selected ? _burgundy : _cream,
              borderRadius: AppRadius.pillRadius,
            ),
            child: Center(
              widthFactor: 1,
              heightFactor: 1,
              child: Text(
                count,
                textAlign: TextAlign.center,
                maxLines: adaptive ? null : 1,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: selected ? _cream : _burgundy,
                      fontSize: _badgeFontSize,
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ),
          );
    if (adaptive && badge != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [icon, badge],
      );
    }
    return SizedBox(
      width: item.tab == MainShellTab.cart ? 36 : 24,
      height: 32,
      child: Stack(
        alignment: item.tab == MainShellTab.cart
            ? AlignmentDirectional.centerStart
            : Alignment.center,
        clipBehavior: Clip.hardEdge,
        children: <Widget>[
          icon,
          if (badge != null)
            PositionedDirectional(
              top: 0,
              end: 0,
              child: badge,
            ),
        ],
      ),
    );
  }
}
