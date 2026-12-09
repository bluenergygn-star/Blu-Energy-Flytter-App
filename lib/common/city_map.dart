import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Carte stylisée de Conakry (sans service de cartographie payant en V1).
/// Le suivi GPS temps réel n'est pas prévu en V1 (cahier des charges).
class CityMap extends StatelessWidget {
  const CityMap({super.key, this.route = false, this.markers = const [], this.height = 260});
  final bool route;
  final List<MapMarker> markers;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: LayoutBuilder(builder: (context, c) {
        return Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _MapPainter(route: route))),
          for (final m in markers)
            Positioned(
              left: m.x * c.maxWidth - 20,
              top: m.y * c.maxHeight - 40,
              child: GestureDetector(onTap: m.onTap, child: m.child ?? _pin(m.highlighted)),
            ),
        ]);
      }),
    );
  }

  Widget _pin(bool hi) => SizedBox(
        width: 40,
        height: 44,
        child: Column(children: [
          Container(
            width: 36,
            height: 28,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: hi ? Border.all(color: BE.blue, width: 1.6) : null,
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 3))],
            ),
            child: Icon(Icons.storefront, size: 18, color: hi ? BE.blue : BE.dark),
          ),
          Container(
            width: 12,
            height: 12,
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(
                color: BE.blue, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
          ),
        ]),
      );
}

class MapMarker {
  final double x;
  final double y;
  final bool highlighted;
  final VoidCallback? onTap;
  final Widget? child;
  const MapMarker(this.x, this.y, {this.highlighted = false, this.onTap, this.child});
}

class _MapPainter extends CustomPainter {
  _MapPainter({required this.route});
  final bool route;

  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFEDF0F4));

    // Quartiers : fines rues en damier, légèrement inclinées.
    canvas.save();
    canvas.clipRect(Offset.zero & s);
    canvas.translate(s.width / 2, s.height / 2);
    canvas.rotate(-.22);
    final grid = Paint()
      ..color = Colors.white.withAlpha(190)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    final span = s.longestSide * 1.3;
    for (var x = -span; x < span; x += 52) {
      canvas.drawLine(Offset(x, -span), Offset(x, span), grid);
    }
    for (var y = -span; y < span; y += 64) {
      canvas.drawLine(Offset(-span, y), Offset(span, y), grid);
    }
    canvas.restore();

    // Parcs
    final park = Paint()..color = const Color(0xFFDDEBDF);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(s.width * .62, s.height * .52, s.width * .26, s.height * .2), const Radius.circular(22)),
        park);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(s.width * .06, s.height * .08, s.width * .16, s.height * .16), const Radius.circular(18)),
        park);

    // Océan et sa côte
    final sea = Path()
      ..moveTo(0, s.height * .72)
      ..quadraticBezierTo(s.width * .25, s.height * .68, s.width * .32, s.height)
      ..lineTo(0, s.height)
      ..close();
    canvas.drawPath(sea, Paint()..color = const Color(0xFFCFE0F5));
    canvas.drawPath(
        sea,
        Paint()
          ..color = const Color(0xFFB9D2F0)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);

    // Grands axes : liseré gris puis chaussée blanche.
    void artery(Offset a, Offset b, double w) {
      canvas.drawLine(
          a, b, Paint()..color = const Color(0xFFD7DDE6)..strokeWidth = w + 3..strokeCap = StrokeCap.round);
      canvas.drawLine(a, b, Paint()..color = Colors.white..strokeWidth = w..strokeCap = StrokeCap.round);
    }

    artery(Offset(0, s.height * .35), Offset(s.width, s.height * .15), 11);
    artery(Offset(s.width * .1, s.height), Offset(s.width * .75, 0), 11);
    artery(Offset(0, s.height * .55), Offset(s.width, s.height * .70), 6);
    artery(Offset(s.width * .55, s.height), Offset(s.width * .95, s.height * .2), 6);
    artery(Offset(s.width * .2, 0), Offset(s.width * .4, s.height * .6), 6);
    if (route) {
      final p = Path()
        ..moveTo(s.width * .15, s.height * .85)
        ..cubicTo(s.width * .4, s.height * .55, s.width * .55, s.height * .6, s.width * .78, s.height * .2);
      canvas.drawPath(
          p,
          Paint()
            ..color = BE.blue
            ..strokeWidth = 5
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round);
      canvas.drawCircle(Offset(s.width * .15, s.height * .85), 10, Paint()..color = Colors.white);
      canvas.drawCircle(Offset(s.width * .15, s.height * .85), 7, Paint()..color = BE.blue);
      canvas.drawCircle(Offset(s.width * .78, s.height * .2), 12, Paint()..color = BE.dark);
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) => old.route != route;
}
