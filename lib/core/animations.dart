import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Durée d'une animation, nulle si le téléphone demande de réduire les mouvements.
Duration motion(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duration(milliseconds: ms);

/// [IndexedStack] qui fait apparaître l'onglet choisi en fondu.
/// Les onglets gardent leur état.
class FadeIndexedStack extends StatefulWidget {
  const FadeIndexedStack({super.key, required this.index, required this.children});
  final int index;
  final List<Widget> children;

  @override
  State<FadeIndexedStack> createState() => _FadeIndexedStackState();
}

class _FadeIndexedStackState extends State<FadeIndexedStack> with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(vsync: this, value: 1);

  @override
  void didUpdateWidget(FadeIndexedStack old) {
    super.didUpdateWidget(old);
    if (old.index == widget.index) return;
    _fade.duration = motion(context, 220);
    _fade.forward(from: 0);
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: _fade,
        child: IndexedStack(index: widget.index, children: widget.children),
      );
}

/// Apparition avec un léger rebond, pour les confirmations.
class SuccessPop extends StatelessWidget {
  const SuccessPop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: motion(context, 400),
        curve: Curves.easeOutBack,
        builder: (_, v, c) => Transform.scale(scale: v, child: c),
        child: child,
      );
}

/// Trois battements pour attirer l'œil sur l'étape en cours, puis immobile.
class Pulse extends StatelessWidget {
  const Pulse({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 3),
        duration: motion(context, 2400),
        builder: (_, v, c) => Transform.scale(scale: 1 + .12 * math.sin(v * math.pi).abs(), child: c),
        child: child,
      );
}
