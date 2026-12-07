import '../../core/i18n.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

/// Écran de départ « blue energy », affiché à chaque ouverture de l'application.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  static const _total = Duration(milliseconds: 2800);

  late final AnimationController _c =
      AnimationController(vsync: this, duration: _total)..forward();
  Timer? _timer;

  late final Animation<double> _symbol = CurvedAnimation(
      parent: _c, curve: const Interval(0.05, 0.45, curve: Curves.easeOutBack));
  late final Animation<double> _word = CurvedAnimation(
      parent: _c, curve: const Interval(0.32, 0.62, curve: Curves.easeOutCubic));
  late final Animation<double> _tagline = CurvedAnimation(
      parent: _c, curve: const Interval(0.55, 0.85, curve: Curves.easeOut));
  late final Animation<double> _footer = CurvedAnimation(
      parent: _c, curve: const Interval(0.7, 1, curve: Curves.easeOut));

  @override
  void initState() {
    super.initState();
    _timer = Timer(_total + const Duration(milliseconds: 250), widget.onDone);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [BE.blue, BE.blueDeep],
            ),
          ),
          child: AnimatedBuilder(
            animation: _c,
            builder: (context, _) => Stack(children: [
              // Halos qui s'élargissent derrière le symbole
              Positioned.fill(child: CustomPaint(painter: _RipplePainter(_c.value))),
              SafeArea(
                child: Column(children: [
                  const Spacer(flex: 5),
                  Transform.scale(
                    scale: 0.4 + 0.6 * _symbol.value,
                    child: Opacity(
                      opacity: _symbol.value.clamp(0.0, 1.0).toDouble(),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(34),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withAlpha(50),
                                blurRadius: 30,
                                offset: const Offset(0, 14)),
                          ],
                        ),
                        child: const BlueSymbol(size: 112, bg: Colors.white, fg: BE.blue),
                      ),
                    ),
                  ),
                  const SizedBox(height: 26),
                  Opacity(
                    opacity: _word.value,
                    child: Transform.translate(
                      offset: Offset(0, 14 * (1 - _word.value)),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('blue',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 46,
                                  fontWeight: FontWeight.w500,
                                  height: 1)),
                          SizedBox(width: 9),
                          Padding(
                            padding: EdgeInsets.only(bottom: 4),
                            child: Text('energy',
                                style: TextStyle(color: Colors.white70, fontSize: 23, height: 1)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Opacity(
                    opacity: _tagline.value,
                    child: Text(tr('Livré. Pesé. Sécurisé.', 'Delivered. Weighed. Secured.'),
                        style: const TextStyle(
                            color: Color(0xFFC7D6F3), fontSize: 16, letterSpacing: .4)),
                  ),
                  const Spacer(flex: 4),
                  Opacity(
                    opacity: _footer.value,
                    child: Column(children: [
                      SizedBox(
                        width: 120,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: _c.value,
                            minHeight: 3,
                            backgroundColor: Colors.white.withAlpha(40),
                            valueColor: const AlwaysStoppedAnimation(Colors.white),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text('Blue Energy SARL · Conakry',
                          style: TextStyle(color: Color(0xFF9DB6E3), fontSize: 12)),
                    ]),
                  ),
                  const SizedBox(height: 28),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Deux cercles concentriques qui grandissent et s'effacent derrière le logo.
class _RipplePainter extends CustomPainter {
  _RipplePainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * .38);
    for (var i = 0; i < 2; i++) {
      final p = ((t * 1.6) - i * .28).clamp(0.0, 1.0);
      if (p <= 0) continue;
      final radius = 70 + p * size.width * .75;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white.withAlpha(((1 - p) * 60).round()),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RipplePainter old) => old.t != t;
}
