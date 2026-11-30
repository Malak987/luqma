import 'package:flutter/material.dart';

/// Burgundy gradient stops for the Home header (top-start → bottom-end).
List<Color> homeHeaderGradient(Brightness brightness) {
  return brightness == Brightness.dark
      ? const <Color>[Color(0xFF74202B), Color(0xFF4A0F18)]
      : const <Color>[Color(0xFF93283A), Color(0xFF65151F)];
}

class BrandHeaderSurface extends StatelessWidget {
  const BrandHeaderSurface({required this.child, this.surfaceKey, super.key});
  final Widget child;
  final Key? surfaceKey;

  @override
  Widget build(BuildContext context) {
    final gradient = homeHeaderGradient(Theme.of(context).brightness);
    const radius = BorderRadius.vertical(bottom: Radius.circular(34));
    return DecoratedBox(
      key: surfaceKey,
      // The shadow lives on the outer box; the clip below would cut it.
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: gradient.last.withValues(alpha: .38),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: gradient,
            ),
          ),
          child: Stack(
            children: <Widget>[
              // Key light: a wide, faint glow from the top corner.
              const Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: AlignmentDirectional(.95, -1.1),
                        radius: 1.05,
                        colors: <Color>[
                          Color(0x2EFFFFFF),
                          Color(0x00FFFFFF),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Fill light: a smaller, softer glow low on the other side
              // so the band does not look lit from one point only.
              const Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: AlignmentDirectional(-1, 1.2),
                        radius: .9,
                        colors: <Color>[
                          Color(0x14FFFFFF),
                          Color(0x00FFFFFF),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
