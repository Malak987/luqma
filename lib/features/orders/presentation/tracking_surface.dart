import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

class TrackingSurface extends StatelessWidget {
  const TrackingSurface({
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.radius = 18,
    this.color,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppSemanticColors>() ??
        AppSemanticColors.light;
    return Material(
      color: color ?? colors.surface,
      elevation: 1,
      shadowColor: colors.accent.withValues(alpha: .34),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}
