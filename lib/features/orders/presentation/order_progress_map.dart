import 'package:flutter/material.dart';

import '../../../core/localization/app_localizations.dart';

/// A schematic for the order milestones, using the status received from Luqma.
class OrderProgressMap extends StatelessWidget {
  const OrderProgressMap({required this.status, super.key});

  final int status;

  @override
  Widget build(BuildContext context) {
    final ar = AppLocalizations.of(context).orders.ar;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    const start = Alignment(-.72, .30);
    const courier = Alignment(-.07, -.07);
    const destination = Alignment(.63, -.46);
    return Semantics(
      image: true,
      label: ar ? 'خريطة توضيحية لمسار الطلب' : 'Illustrated order route',
      child: RepaintBoundary(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 138,
            child: Stack(fit: StackFit.expand, children: [
              CustomPaint(painter: _StreetMap(dark: dark)),
              Align(alignment: start, child: _MapPin(
                icon: Icons.storefront_rounded, active: status < 4,
                duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 250),
              )),
              Align(alignment: courier, child: _MapPin(
                icon: Icons.delivery_dining_rounded, active: status == 4,
                duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 250),
              )),
              Align(alignment: destination, child: _MapPin(
                icon: Icons.home_rounded, active: status == 5,
                duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 250),
              )),
              PositionedDirectional(
                bottom: 6, end: 8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: dark ? const Color(0xff272421) : const Color(0xfffffaf2),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    child: Text(ar ? 'خريطة توضيحية' : 'Illustrated map',
                      style: TextStyle(fontSize: 10,
                        color: dark ? const Color(0xfff6f1e7) : const Color(0xff5a4a44))),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _MapPin extends StatelessWidget {
  const _MapPin({required this.icon, required this.active, required this.duration});
  final IconData icon;
  final bool active;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    const burgundy = Color(0xff7b1e28);
    return Transform.translate(
      offset: const Offset(0, -12),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        AnimatedContainer(
          duration: duration,
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: active ? burgundy : (dark ? const Color(0xff3d312b) : const Color(0xfffff7e8)),
            shape: BoxShape.circle,
            border: Border.all(color: active ? const Color(0xffffedca) : const Color(0xffc89f6a), width: 2),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 5, offset: Offset(0, 2))],
          ),
          child: Icon(icon, size: 18, color: active ? Colors.white :
            (dark ? const Color(0xfff4c886) : burgundy)),
        ),
        CustomPaint(size: const Size(10, 7), painter: _PinTip(
          active ? burgundy : const Color(0xffc89f6a),
        )),
      ]),
    );
  }
}

class _PinTip extends CustomPainter {
  const _PinTip(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(0, 0)..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PinTip oldDelegate) => oldDelegate.color != color;
}

class _StreetMap extends CustomPainter {
  const _StreetMap({required this.dark});
  final bool dark;

  static const _smallStreets = [
    [0, 34, 38, 46, 83, 71, 142, 144],
    [0, 88, 46, 100, 86, 124, 104, 160],
    [0, 129, 39, 148, 63, 160],
    [29, 0, 8, 55, 0, 65],
    [72, 0, 49, 39, 20, 78, 4, 120],
    [123, 0, 99, 44, 59, 92, 32, 160],
    [173, 0, 143, 45, 123, 80, 86, 160],
    [223, 0, 197, 37, 167, 86, 135, 160],
    [271, 0, 245, 33, 226, 60, 186, 160],
    [306, 0, 280, 37, 260, 77, 232, 160],
    [360, 68, 309, 85, 286, 118, 269, 160],
    [360, 115, 323, 120, 305, 159],
    [56, 19, 119, 40, 169, 52, 225, 72, 279, 99, 353, 124],
    [25, 72, 73, 92, 115, 106, 178, 113, 222, 124, 282, 145, 321, 160],
    [117, 3, 149, 22, 209, 36, 260, 54, 312, 67],
    [96, 160, 145, 132, 202, 142, 240, 160],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 360, size.height / 160);
    Path path(List<int> points) {
      final result = Path()..moveTo(points[0].toDouble(), points[1].toDouble());
      for (var i = 2; i < points.length; i += 2) {
        result.lineTo(points[i].toDouble(), points[i + 1].toDouble());
      }
      return result;
    }

    canvas.drawRect(const Rect.fromLTWH(0, 0, 360, 160),
      Paint()..color = dark ? const Color(0xff35302b) : const Color(0xffeee4d5));
    final park = Paint()..color = dark ? const Color(0xff465446) : const Color(0xffcbdcaf);
    canvas.drawPath(path([19, 65, 46, 33, 73, 48, 46, 83])..close(), park);
    canvas.drawPath(path([194, 14, 211, 0, 242, 7, 226, 29])..close(), park);
    canvas.drawPath(path([263, 112, 291, 98, 313, 116, 295, 142])..close(), park);
    final roads = Paint()
      ..color = dark ? const Color(0xff57504a) : const Color(0xfffaf6ee)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final street in _smallStreets) {
      canvas.drawPath(path(street), roads);
    }
    final river = Path()..moveTo(271, -9)..cubicTo(306, 8, 298, 51, 369, 65);
    canvas.drawPath(river, Paint()
      ..color = dark ? const Color(0xff455e68) : const Color(0xffbdcfdc)
      ..strokeWidth = 11..style = PaintingStyle.stroke);
    const route = [63, 113, 108, 107, 141, 114, 174, 88, 207, 68, 238, 76, 281, 62];
    final stroke = Paint()
      ..color = dark ? const Color(0xffe7c7a2) : const Color(0xfffffaf2)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    canvas.drawPath(path(route), stroke);
    canvas.drawPath(path(route), stroke..color = const Color(0xff92293a)..strokeWidth = 3.5);
  }

  @override
  bool shouldRepaint(_StreetMap oldDelegate) => oldDelegate.dark != dark;
}
