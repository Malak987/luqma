import 'package:flutter/material.dart';

import '../theme/app_sizes.dart';

/// Centers a scroll viewport or form on tablets while letting it use all
/// available width on phones. Keep each screen's own padding and scroll logic.
class AppContentWidth extends StatelessWidget {
  const AppContentWidth({
    required this.child,
    this.maxWidth = AppSizes.pageContentMaxWidth,
    super.key,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}
