import '../../core/i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';

class _Slide {
  const _Slide({
    required this.icon,
    required this.title,
    required this.text,
    required this.chips,
  });
  final IconData icon;
  final String title;
  final String text;
  final List<_FloatingChip> chips;
}

class _FloatingChip {
  const _FloatingChip(this.icon, this.label, this.tone, this.alignment);
  final IconData icon;
  final String label;
  final ChipTone tone;
  final Alignment alignment;
}

List<_Slide> get _slides => [
  _Slide(
    icon: Icons.local_shipping_outlined,
    title: tr('Votre gaz, livré chez vous', 'Your gas, delivered to your home'),
    text: tr('Choisissez votre bouteille, indiquez votre adresse et suivez '
        'votre livreur en temps réel jusqu\'à votre porte.', 'Choose your bottle, give your address and follow your driver in real time to your door.'),
    chips: [
      _FloatingChip(Icons.schedule, tr('Livraison en 30 min', 'Delivery in 30 min'), ChipTone.lightBlue, const Alignment(-.95, -.7)),
      _FloatingChip(Icons.place_outlined, tr('Relais près de vous', 'Relay near you'), ChipTone.green, const Alignment(.95, .72)),
    ],
  ),
  _Slide(
    icon: Icons.scale_outlined,
    title: tr('Livré. Pesé. Sécurisé.', 'Delivered. Weighed. Secured.'),
    text: tr('Chaque bouteille a son QR de collerette. Le poids est vérifié '
        'devant vous : vous payez le gaz réellement livré.', 'Each bottle has its own collar QR code. The weight is checked in front of you: you pay for the gas actually delivered.'),
    chips: [
      _FloatingChip(Icons.qr_code_scanner, tr('QR scanné', 'QR scanned'), ChipTone.lightBlue, const Alignment(.95, -.72)),
      _FloatingChip(Icons.verified_outlined, tr('Poids vérifié', 'Weight checked'), ChipTone.green, const Alignment(-.95, .7)),
    ],
  ),
  _Slide(
    icon: Icons.sync,
    title: tr('Un seul compte, même sans réseau', 'One account, even without network'),
    text: tr('Client, livreur ou vendeur : votre numéro ouvre le bon espace. '
        'Sans connexion, vos actions sont gardées puis envoyées automatiquement.', 'Customer, driver or seller: your number opens the right space. Without a connection, your actions are saved and sent automatically.'),
    chips: [
      _FloatingChip(Icons.cloud_off_outlined, tr('Hors ligne', 'Offline'), ChipTone.orange, const Alignment(-.95, -.7)),
      _FloatingChip(Icons.cloud_done_outlined, tr('Synchronisé', 'Synced'), ChipTone.green, const Alignment(.95, .72)),
    ],
  ),
];

/// Présentation affichée une seule fois, au premier lancement.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onFinish});
  final VoidCallback onFinish;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  bool get _last => _page == _slides.length - 1;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_last) {
      widget.onFinish();
    } else {
      _controller.nextPage(
          duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: Column(children: [
          Expanded(
            child: PageView.builder(
              controller: _controller,
              itemCount: _slides.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, i) => _SlideView(slide: _slides[i], onSkip: widget.onFinish),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 0; i < _slides.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _page ? 26 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _page ? BE.blue : const Color(0xFFD5DDEB),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                ]),
                const SizedBox(height: 22),
                FilledButton(
                  onPressed: _next,
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(_last ? tr('Commencer', 'Get started') : tr('Suivant', 'Next')),
                    const SizedBox(width: 8),
                    Icon(_last ? Icons.check : Icons.arrow_forward, size: 20),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide, required this.onSkip});
  final _Slide slide;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      // Zone bleue avec l'illustration
      Expanded(
        child: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [BE.blue, BE.blueDeep],
            ),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
          ),
          child: SafeArea(
            bottom: false,
            child: Stack(children: [
              const Positioned(
                top: 8,
                left: 20,
                child: BlueLogo(size: 30, light: true),
              ),
              Positioned(
                top: 6,
                right: 8,
                child: TextButton(
                  onPressed: onSkip,
                  style: TextButton.styleFrom(foregroundColor: Colors.white70),
                  child: Text(tr('Passer', 'Skip'), style: const TextStyle(fontSize: 14)),
                ),
              ),
              Positioned.fill(
                top: 56,
                child: Center(child: _Illustration(slide: slide)),
              ),
            ]),
          ),
        ),
      ),
      // Texte
      SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 26, 28, 12),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(slide.title,
                    style: const TextStyle(
                        fontSize: 25, fontWeight: FontWeight.w600, height: 1.2, color: BE.text)),
                const SizedBox(height: 10),
                Text(slide.text,
                    style: const TextStyle(fontSize: 15, height: 1.45, color: BE.muted)),
              ]),
        ),
      ),
    ]);
  }
}

class _Illustration extends StatelessWidget {
  const _Illustration({required this.slide});
  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final side = (c.biggest.shortestSide).clamp(0.0, 320.0).toDouble();
      return SizedBox(
        width: c.maxWidth,
        height: side,
        child: Stack(alignment: Alignment.center, children: [
          // cercles concentriques
          for (final f in const [1.0, .74, .5])
            Container(
              width: side * f,
              height: side * f,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withAlpha(f == .5 ? 30 : 16),
              ),
            ),
          // carte centrale
          Container(
            width: side * .36,
            height: side * .36,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(side * .1),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withAlpha(45),
                    blurRadius: 28,
                    offset: const Offset(0, 12)),
              ],
            ),
            child: Icon(slide.icon, size: side * .19, color: BE.blue),
          ),
          for (final ch in slide.chips)
            Align(
              alignment: ch.alignment,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withAlpha(35),
                        blurRadius: 14,
                        offset: const Offset(0, 6)),
                  ],
                ),
                child: _ChipOnWhite(ch),
              ),
            ),
        ]),
      );
    });
  }
}

/// Pastille blanche opaque (les StatusChip clairs seraient peu lisibles sur le bleu).
class _ChipOnWhite extends StatelessWidget {
  const _ChipOnWhite(this.chip);
  final _FloatingChip chip;

  @override
  Widget build(BuildContext context) {
    final color = switch (chip.tone) {
      ChipTone.green => BE.green,
      ChipTone.orange => BE.orange,
      _ => BE.blue,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(chip.icon, size: 16, color: color),
        const SizedBox(width: 6),
        Text(chip.label,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: color)),
      ]),
    );
  }
}
