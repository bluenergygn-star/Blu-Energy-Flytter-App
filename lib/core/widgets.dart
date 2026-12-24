import 'animations.dart';
import 'i18n.dart';
import 'package:flutter/material.dart';

import '../common/notifications_screen.dart';

import '../state/app_state.dart';
import 'format.dart';
import 'theme.dart';

/// Symbole blue energy : goutte blanche dans un carré bleu à coins arrondis.
class BlueSymbol extends StatelessWidget {
  const BlueSymbol({super.key, this.size = 40, this.bg = BE.blue, this.fg = Colors.white});
  final double size;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _DropPainter(bg, fg));
}

class _DropPainter extends CustomPainter {
  _DropPainter(this.bg, this.fg);
  final Color bg;
  final Color fg;

  Path _drop(double cx, double top, double r, double bottom) {
    // goutte : pointe en haut, cercle en bas
    final p = Path()..moveTo(cx, top);
    p.cubicTo(cx + r * .45, top + (bottom - top) * .35, cx + r, bottom - r * 1.3, cx + r, bottom - r);
    p.arcToPoint(Offset(cx - r, bottom - r), radius: Radius.circular(r), clockwise: true);
    p.cubicTo(cx - r, bottom - r * 1.3, cx - r * .45, top + (bottom - top) * .35, cx, top);
    p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(s * .26)),
        Paint()..color = bg);
    canvas.drawPath(_drop(s / 2, s * .17, s * .24, s * .86), Paint()..color = fg);
    canvas.drawPath(_drop(s / 2, s * .50, s * .09, s * .75), Paint()..color = bg);
  }

  @override
  bool shouldRepaint(covariant _DropPainter old) => old.bg != bg || old.fg != fg;
}

/// Logo complet « blue energy ».
class BlueLogo extends StatelessWidget {
  const BlueLogo({super.key, this.size = 28, this.light = false});
  final double size;
  final bool light;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      BlueSymbol(
          size: size,
          bg: light ? Colors.white : BE.blue,
          fg: light ? BE.blue : Colors.white),
      SizedBox(width: size * .3),
      Text('blue',
          style: TextStyle(
              fontSize: size * .72,
              fontWeight: FontWeight.w500,
              color: light ? Colors.white : BE.blue,
              height: 1)),
      SizedBox(width: size * .18),
      Padding(
        padding: EdgeInsets.only(top: size * .14),
        child: Text('energy',
            style: TextStyle(
                fontSize: size * .38,
                color: light ? Colors.white70 : BE.muted,
                height: 1)),
      ),
    ]);
  }
}

class BeCard extends StatelessWidget {
  const BeCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.color = Colors.white,
    this.borderColor,
    this.onTap,
    this.radius = 22,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color? borderColor;
  final VoidCallback? onTap;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? BE.border.withAlpha(150)),
        boxShadow: BE.shadow,
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(
          borderRadius: BorderRadius.circular(radius), onTap: onTap, child: box),
    );
  }
}

enum ChipTone { blue, lightBlue, green, red, orange, dark, grey }

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.tone = ChipTone.lightBlue, this.icon});
  final String label;
  final ChipTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      ChipTone.blue => (BE.blue, Colors.white),
      ChipTone.lightBlue => (BE.blueLight, BE.blue),
      ChipTone.green => (BE.greenLight, BE.green),
      ChipTone.red => (BE.redLight, BE.red),
      ChipTone.orange => (BE.orangeLight, BE.orange),
      ChipTone.dark => (BE.dark, Colors.white),
      ChipTone.grey => (const Color(0xFFF1F3F6), const Color(0xFF4A5260)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 4)],
        Flexible(
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: fg, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }
}

class Avatar extends StatelessWidget {
  const Avatar(this.name,
      {super.key, this.size = 40, this.bg = BE.blueLight, this.fg = BE.blue, this.online = false});
  final String name;
  final double size;
  final Color bg;
  final Color fg;
  final bool online;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Text(initials(name),
              style: TextStyle(color: fg, fontSize: size * .36, fontWeight: FontWeight.w700)),
        ),
        if (online)
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: size * .28,
              height: size * .28,
              decoration: BoxDecoration(
                  color: BE.green,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2)),
            ),
          ),
      ]),
    );
  }
}

class IconBubble extends StatelessWidget {
  const IconBubble(this.icon, {super.key, this.size = 36, this.bg = BE.blueLight, this.fg = BE.blue});
  final IconData icon;
  final double size;
  final Color bg;
  final Color fg;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        child: Icon(icon, size: size * .5, color: fg),
      );
}

class RoundIconButton extends StatelessWidget {
  const RoundIconButton(this.icon, {super.key, this.onTap, this.dark = false, this.size = 40});
  final IconData icon;
  final VoidCallback? onTap;
  final bool dark;
  final double size;
  @override
  Widget build(BuildContext context) => Material(
        color: dark ? Colors.white.withAlpha(30) : Colors.white,
        elevation: 0,
        shape: CircleBorder(
            side: dark ? BorderSide.none : const BorderSide(color: BE.border)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
              width: size,
              height: size,
              child: Icon(icon, size: size * .45, color: dark ? Colors.white : BE.text)),
        ),
      );
}

class KeyValue extends StatelessWidget {
  const KeyValue(this.k, this.v, {super.key, this.bold = false, this.vColor});
  final String k;
  final String v;
  final bool bold;
  final Color? vColor;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Text(k, style: const TextStyle(color: BE.muted, fontSize: 14)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(v,
                textAlign: TextAlign.right,
                style: TextStyle(
                    fontSize: 14,
                    color: vColor ?? BE.text,
                    fontWeight: bold ? FontWeight.w600 : FontWeight.w400)),
          ),
        ]),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Row(children: [
          Expanded(
              child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -.2))),
          if (action != null)
            GestureDetector(
                onTap: onAction,
                child: Text(action!, style: const TextStyle(color: BE.blue, fontSize: 13, fontWeight: FontWeight.w700))),
        ]),
      );
}

/// Barre de progression fine (stock, capacité).
class ThinBar extends StatelessWidget {
  const ThinBar(this.value, {super.key, this.color = BE.blue, this.height = 6, this.background = const Color(0xFFE8EDF4)});
  final double value;
  final Color color;
  final double height;
  final Color background;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: LinearProgressIndicator(
          value: value.clamp(0.0, 1.0).toDouble(),
          minHeight: height,
          backgroundColor: background,
          valueColor: AlwaysStoppedAnimation(color),
        ),
      );
}

/// Choix sélectionnable (format, créneau, paiement…).
class ChoicePill extends StatelessWidget {
  const ChoicePill(
      {super.key, required this.label, required this.selected, required this.onTap, this.sub});
  final String label;
  final String? sub;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(horizontal: 12, vertical: sub == null ? 11 : 10),
        decoration: BoxDecoration(
          color: selected ? (sub == null ? BE.ink : const Color(0xFFF3F7FE)) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? (sub == null ? BE.ink : BE.blue) : BE.border, width: selected ? 1.5 : 1),
        ),
        child: Column(
          crossAxisAlignment: sub == null ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: sub == null ? 13 : 16,
                    fontWeight: FontWeight.w700,
                    color: selected && sub == null ? Colors.white : BE.text)),
            if (sub != null)
              Text(sub!, style: TextStyle(fontSize: 11.5, color: selected ? BE.blue : BE.muted)),
          ],
        ),
      ),
    ));
  }
}

/// Bouton « glisser pour confirmer » (arrivée, envoi du reçu).
class SlideToConfirm extends StatefulWidget {
  const SlideToConfirm({super.key, required this.label, required this.onConfirmed, this.enabled = true});
  final String label;
  final VoidCallback onConfirmed;
  final bool enabled;
  @override
  State<SlideToConfirm> createState() => _SlideToConfirmState();
}

class _SlideToConfirmState extends State<SlideToConfirm> {
  double _dx = 0;
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      const knob = 48.0;
      final max = c.maxWidth - knob - 8;
      return Opacity(
        opacity: widget.enabled ? 1 : .45,
        child: Container(
          height: 58,
          decoration: BoxDecoration(color: BE.dark, borderRadius: BorderRadius.circular(30)),
          child: Stack(alignment: Alignment.centerLeft, children: [
            Padding(
              padding: const EdgeInsets.only(left: 70),
              child: Text(widget.label,
                  style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w500)),
            ),
            Positioned(
              left: 4 + _dx,
              child: GestureDetector(
                onHorizontalDragUpdate: !widget.enabled || _done
                    ? null
                    : (d) => setState(() => _dx = (_dx + d.delta.dx).clamp(0.0, max).toDouble()),
                onHorizontalDragEnd: !widget.enabled || _done
                    ? null
                    : (_) {
                        if (_dx > max * .85) {
                          setState(() {
                            _dx = max;
                            _done = true;
                          });
                          widget.onConfirmed();
                        } else {
                          setState(() => _dx = 0);
                        }
                      },
                child: Container(
                  width: knob,
                  height: knob,
                  decoration: const BoxDecoration(color: BE.blue, shape: BoxShape.circle),
                  child: Icon(_done ? Icons.check : Icons.keyboard_double_arrow_right,
                      color: Colors.white),
                ),
              ),
            ),
          ]),
        ),
      );
    });
  }
}

/// Indicateur de synchronisation (en ligne / hors ligne / en attente).
class HeaderRow extends StatelessWidget {
  const HeaderRow({super.key, required this.avatar, required this.title});
  final Widget avatar;
  final Widget title;

  /// Sur un petit écran ou avec un grand texte, l'état de synchronisation passe à la ligne.
  @override
  Widget build(BuildContext context) {
    final roomy = MediaQuery.sizeOf(context).width >= 360 &&
        MediaQuery.textScalerOf(context).scale(10) <= 11.5;
    final top = Row(children: [
      avatar,
      const SizedBox(width: 10),
      Expanded(child: title),
      if (roomy) const SyncBadge(onDark: true),
      const SizedBox(width: 8),
      const NotificationBell(dark: true),
    ]);
    if (roomy) return top;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      top,
      const SizedBox(height: 8),
      const FittedBox(fit: BoxFit.scaleDown, child: SyncBadge(onDark: true)),
    ]);
  }
}

class SyncBadge extends StatelessWidget {
  const SyncBadge({super.key, this.onDark = false});
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final IconData icon;
    final String label;
    final Color color;
    if (!app.online) {
      icon = Icons.cloud_off_outlined;
      label = app.pendingCount > 0 ? tr('Hors ligne · ${app.pendingCount}', 'Offline · ${app.pendingCount}') : tr('Hors ligne', 'Offline');
      color = onDark ? const Color(0xFFFFB547) : BE.orange;
    } else if (app.syncing || app.pendingCount > 0) {
      icon = Icons.sync;
      label = tr('Envoi…', 'Sending…');
      color = onDark ? const Color(0xFF8FB4F5) : BE.blue;
    } else {
      icon = Icons.cloud_done_outlined;
      label = app.lastSync == null ? tr('En ligne', 'Online') : tr('À jour · ${hhmm(app.lastSync!)}', 'Up to date · ${hhmm(app.lastSync!)}');
      color = onDark ? const Color(0xFF8FD19E) : BE.green;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: onDark ? Colors.white.withAlpha(36) : color.withAlpha(28),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 5),
        Text(label,
            style: TextStyle(
                fontSize: 12, color: onDark ? Colors.white : color, fontWeight: FontWeight.w500)),
      ]),
    );
  }
}

/// Barre de navigation avec bouton de scan central (livreur, vendeur).
class ScanNavBar extends StatelessWidget {
  const ScanNavBar({
    super.key,
    required this.items,
    required this.labels,
    required this.index,
    required this.onTap,
    required this.onScan,
  });
  final List<IconData> items; // nombre pair : moitié à gauche, moitié à droite
  final List<String> labels;
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final half = items.length ~/ 2;
    Widget item(int i) {
      final color = i == index ? BE.blue : BE.faint;
      return Expanded(
        child: InkWell(
          onTap: () => onTap(i),
          child: SizedBox(
            height: 68,
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedScale(
                scale: i == index ? 1.15 : 1,
                duration: motion(context, 220),
                curve: Curves.easeOutBack,
                child: Icon(items[i], color: color),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(labels[i], style: TextStyle(fontSize: 10.5, fontWeight: i == index ? FontWeight.w800 : FontWeight.w600, color: color)),
              ),
            ]),
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: BE.shadow),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 68,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < half; i++) item(i),
            SizedBox(
              width: 76,
              child: Transform.translate(
                offset: const Offset(0, -20),
                child: Center(
                  child: GestureDetector(
                    onTap: onScan,
                    child: Container(
                      width: 66,
                      height: 66,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF2B6BDD), BE.blue]),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: Colors.white, width: 5),
                        boxShadow: [BoxShadow(color: BE.blue.withAlpha(90), blurRadius: 18, offset: const Offset(0, 6))],
                      ),
                      child: const Icon(Icons.qr_code_scanner, color: Colors.white, size: 28),
                    ),
                  ),
                ),
              ),
            ),
            for (var i = half; i < items.length; i++) item(i),
          ]),
        ),
      ),
    );
  }
}

void toast(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        Icon(error ? Icons.error_outline : Icons.check_circle_outline, color: Colors.white, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(msg)),
      ]),
      backgroundColor: error ? BE.red : BE.dark,
    ));
}

/// Bandeau hors ligne affiché en haut des écrans de travail.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (app.online) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: BE.orangeLight, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        const Icon(Icons.wifi_off, size: 16, color: BE.orange),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            app.pendingCount == 0
                ? tr('Hors ligne · vous pouvez continuer à travailler', 'Offline · you can keep working')
                : tr('Hors ligne · ${app.pendingCount} envoi(s) gardé(s) sur le téléphone', 'Offline · ${app.pendingCount} item(s) kept on the phone'),
            style: const TextStyle(color: BE.orange, fontSize: 12.5),
          ),
        ),
      ]),
    );
  }
}

/// État vide : icône, titre, explication et action facultative.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.actionLabel, this.onAction});
  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(color: BE.blueLight, shape: BoxShape.circle),
              child: Icon(icon, size: 38, color: BE.blue),
            ),
            const SizedBox(height: 20),
            Text(title, textAlign: TextAlign.center, style: BeText.h2.copyWith(fontSize: 18)),
            if (message != null) ...[
              const SizedBox(height: 8),
              Text(message!, textAlign: TextAlign.center, style: BeText.caption.copyWith(fontSize: 14)),
            ],
            if (actionLabel != null) ...[
              const SizedBox(height: 20),
              SizedBox(
                width: 220,
                child: FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ),
            ],
          ]),
        ),
      );
}

/// Bloc gris pulsant pendant un chargement (finit seul si l'écran se ferme).
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 16, this.radius = 10});
  final double? width;
  final double height;
  final double radius;
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void initState() {
    super.initState();
    // Quelques passages seulement : aucune animation sans fin.
    _c.repeat(reverse: true, count: 12);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: Color.lerp(const Color(0xFFE8EDF4), const Color(0xFFF3F6FA), _c.value),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      );
}
