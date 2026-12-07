/// Éléments graphiques du nouveau design : fonds, bouteille, mouvements.
/// Toutes les animations sont finies (aucune boucle sans fin) et coupées
/// quand le téléphone demande de réduire les mouvements.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'animations.dart';
import 'theme.dart';

/// Italique à empattements des accroches.
TextStyle serif(double size, {Color color = Colors.white}) => TextStyle(
    fontFamily: 'InstrumentSerif', fontStyle: FontStyle.italic, fontSize: size, color: color, height: 1.1);

/// Petit intertitre espacé en capitales.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color = BE.faint});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 2));
}

/// Fond en dégradé avec des cercles concentriques qui s'élargissent à l'apparition.
class Backdrop extends StatelessWidget {
  const Backdrop({
    super.key,
    required this.child,
    this.dark = false,
    this.radius = BorderRadius.zero,
    this.ringCenter = const Alignment(.8, -.5),
  });
  final Widget child;
  final bool dark;
  final BorderRadius radius;
  final Alignment ringCenter;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(.7, -.9),
              radius: 1.5,
              colors: dark
                  ? const [Color(0xFF1B3A75), BE.ink, BE.ink]
                  : const [Color(0xFF2B6BDD), BE.blue, Color(0xFF041C52)],
              stops: const [0, .45, 1],
            ),
          ),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: motion(context, 1400),
            curve: Curves.easeOutCubic,
            builder: (_, v, c) => CustomPaint(painter: _Rings(v, ringCenter), child: c),
            child: child,
          ),
        ),
      );
}

class _Rings extends CustomPainter {
  _Rings(this.t, this.center);
  final double t;
  final Alignment center;

  @override
  void paint(Canvas canvas, Size size) {
    final c = center.alongSize(size);
    for (var i = 1; i <= 3; i++) {
      canvas.drawCircle(
          c,
          size.width * .2 * i * (.5 + .5 * t),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = Colors.white.withAlpha((t * (34 - i * 8)).round()));
    }
  }

  @override
  bool shouldRepaint(covariant _Rings old) => old.t != t || old.center != center;
}

/// Apparition en glissant vers le haut ; [order] décale les éléments entre eux.
class Rise extends StatelessWidget {
  const Rise({super.key, required this.child, this.order = 0});
  final Widget child;
  final int order;

  @override
  Widget build(BuildContext context) {
    final start = math.min(order * .12, .6);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: motion(context, 650),
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
      builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: c)),
      child: child,
    );
  }
}

/// Flottement de quelques secondes (bouteille, étiquettes), puis immobile.
class Floating extends StatelessWidget {
  const Floating({super.key, required this.child, this.amplitude = 6, this.phase = 0});
  final Widget child;
  final double amplitude;
  final double phase;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: motion(context, 6000),
        builder: (_, v, c) => Transform.translate(
          // L'enveloppe sin(πv) fait partir et finir le mouvement à zéro.
          offset: Offset(0, amplitude * math.sin(v * math.pi) * math.sin(v * math.pi * 6 + phase)),
          child: c,
        ),
        child: child,
      );
}

/// Nombre qui monte jusqu'à sa valeur.
class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, required this.format, required this.style});
  final int value;
  final String Function(int) format;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: value.toDouble()),
        duration: motion(context, 700),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Text(format(v.round()), style: style),
      );
}

/// Bouteille de gaz blue energy, dessinée (aucune image à charger).
class GasBottle extends StatelessWidget {
  const GasBottle({super.key, this.height = 140, this.label = '', this.tilt = 0});
  final double height;
  final String label;
  final double tilt;

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: tilt,
        child: SizedBox(
          width: height * .5,
          height: height,
          child: CustomPaint(
            painter: _BottlePainter(),
            child: Align(
              alignment: const Alignment(0, .35),
              child: FractionallySizedBox(
                heightFactor: .22,
                widthFactor: .8,
                child: FittedBox(
                  child: Column(children: [
                    const Text('blue', style: TextStyle(color: BE.blue, fontWeight: FontWeight.w800, fontSize: 14)),
                    Text(label, style: const TextStyle(color: BE.ink, fontWeight: FontWeight.w700, fontSize: 9)),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

class _BottlePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    RRect rr(double l, double t, double r, double b, double radius) =>
        RRect.fromRectAndRadius(Rect.fromLTRB(w * l, h * t, w * r, h * b), Radius.circular(w * radius));
    // Poignée métallique et ses deux ouvertures
    canvas.drawRRect(rr(.17, .02, .83, .2, .1), Paint()..color = const Color(0xFFC3CBD6));
    final hole = Paint()..color = const Color(0xFF59657A);
    canvas.drawRRect(rr(.31, .07, .45, .15, .06), hole);
    canvas.drawRRect(rr(.55, .07, .69, .15, .06), hole);
    // Corps cylindrique
    final body = Rect.fromLTRB(w * .04, h * .17, w * .96, h * .98);
    canvas.drawRRect(
        RRect.fromRectAndCorners(body,
            topLeft: Radius.circular(w * .34),
            topRight: Radius.circular(w * .34),
            bottomLeft: Radius.circular(w * .14),
            bottomRight: Radius.circular(w * .14)),
        Paint()
          ..shader = const LinearGradient(
              colors: [Color(0xFF06307F), Color(0xFF3E7BEA), Color(0xFF0B4FBF), Color(0xFF041F58)],
              stops: [0, .3, .6, 1]).createShader(body));
    canvas.drawRect(Rect.fromLTRB(w * .04, h * .55, w * .96, h * .8), Paint()..color = const Color(0xFFF2F5FA));
    canvas.drawRRect(rr(.17, .27, .23, .5, .04), Paint()..color = Colors.white.withAlpha(90));
    canvas.drawRect(Rect.fromLTRB(w * .04, h * .9, w * .96, h * .915), Paint()..color = const Color(0x55000000));
  }

  @override
  bool shouldRepaint(covariant _BottlePainter old) => false;
}

/// Sélecteur à deux choix dont la pastille blanche glisse vers le choix retenu.
class SlidingSegment extends StatelessWidget {
  const SlidingSegment({super.key, required this.options, required this.index, required this.onChanged});

  /// (titre, sous-titre)
  final List<(String, String)> options;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: const Color(0xFFE8EBF3), borderRadius: BorderRadius.circular(20)),
        child: Stack(children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: motion(context, 260),
              curve: Curves.easeOutCubic,
              alignment: Alignment(-1 + 2 * index / (options.length - 1), 0),
              child: FractionallySizedBox(
                widthFactor: 1 / options.length,
                heightFactor: 1,
                child: DecoratedBox(
                    decoration: BoxDecoration(
                        color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: BE.shadow)),
              ),
            ),
          ),
          Row(children: [
            for (var i = 0; i < options.length; i++)
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(options[i].$1,
                          style: TextStyle(fontWeight: FontWeight.w700, color: i == index ? BE.ink : BE.muted)),
                      Text(options[i].$2, style: const TextStyle(fontSize: 11.5, color: BE.muted)),
                    ]),
                  ),
                ),
              ),
          ]),
        ]),
      );
}
