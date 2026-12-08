import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luqma_app/core/localization/app_localizations.dart';
import 'package:luqma_app/features/shell/presentation/cubit/main_shell_state.dart';
import 'package:luqma_app/features/shell/presentation/widgets/app_bottom_nav_bar.dart';

import '../../../support/responsive_sweep.dart';

/// Sweeps the custom bottom navigation with every tab selected, using the
/// same four destinations and a 3-digit cart badge as the shell.
void main() {
  responsiveSweep('bottom nav', (tester, locale, scale) async {
    for (final selected in <MainShellTab>[
      MainShellTab.home,
      MainShellTab.restaurants,
      MainShellTab.cart,
      MainShellTab.account,
    ]) {
      await tester.pumpWidget(sweepApp(
        locale: locale,
        scale: scale,
        home: Builder(builder: (context) {
          final nav = AppLocalizations.of(context).navigation;
          return Scaffold(
            body: const SizedBox.expand(),
            bottomNavigationBar: AppBottomNavBar(
              currentTab: selected,
              onSelected: (_) {},
              items: <AppNavItem>[
                AppNavItem(
                    tab: MainShellTab.home,
                    icon: Icons.home_rounded,
                    label: nav.home),
                AppNavItem(
                    tab: MainShellTab.restaurants,
                    icon: Icons.storefront_rounded,
                    label: nav.restaurants),
                AppNavItem(
                    tab: MainShellTab.cart,
                    icon: Icons.shopping_cart_outlined,
                    label: nav.cart,
                    badgeCount: 120),
                AppNavItem(
                    tab: MainShellTab.account,
                    icon: Icons.person_outline_rounded,
                    label: nav.account),
              ],
            ),
          );
        }),
      ));
      await tester.pumpAndSettle();
      final badge = tester.renderObject<RenderParagraph>(find.text('99+'));
      expect(badge.textScaler.scale(9), closeTo(9 * scale, 0.01));
      expect(badge.didExceedMaxLines, isFalse);
      expect(tester.takeException(), isNull, reason: 'selected=$selected');
    }
  });
}
