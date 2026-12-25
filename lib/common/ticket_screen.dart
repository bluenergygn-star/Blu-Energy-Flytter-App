import '../core/i18n.dart';
import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/ticket.dart';
import 'ticket_pdf.dart';

/// Ticket virtuel façon ticket de caisse : bords en dents de scie, lignes
/// d'astérisques, total et code-barres. Imprimable ou partageable en PDF.
class TicketScreen extends StatelessWidget {
  const TicketScreen({super.key, required this.data});
  final TicketData data;

  static Future<void> open(BuildContext context, TicketData data) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TicketScreen(data: data)));

  Future<void> _print(BuildContext context) async {
    try {
      await Printing.layoutPdf(name: data.fileName, onLayout: (_) => buildTicketPdf(data));
    } catch (e) {
      if (context.mounted) toast(context, tr('Impression impossible : $e', 'Cannot print: $e'), error: true);
    }
  }

  Future<void> _share(BuildContext context) async {
    try {
      await Printing.sharePdf(bytes: await buildTicketPdf(data), filename: data.fileName);
    } catch (e) {
      if (context.mounted) toast(context, tr('Partage impossible : $e', 'Cannot share: $e'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFE6EAF0),
      appBar: AppBar(
        backgroundColor: const Color(0xFFE6EAF0),
        title: Text(tr('Ticket', 'Receipt')),
        actions: [
          IconButton(
            tooltip: tr('Imprimer', 'Print'),
            icon: const Icon(Icons.print_outlined),
            onPressed: () => _print(context),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            // le ticket « sort » de l'imprimante
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 750),
              curve: Curves.easeOutCubic,
              builder: (context, t, child) => ClipRect(
                child: Align(alignment: Alignment.topCenter, heightFactor: t, child: child),
              ),
              child: TicketPaper(data: data),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _share(context),
                icon: const Icon(Icons.ios_share, size: 19),
                label: Text(tr('Partager PDF', 'Share PDF')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _print(context),
                icon: const Icon(Icons.print_outlined, size: 19),
                label: Text(tr('Imprimer', 'Print')),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

const _mono = TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: ['Courier New', 'Courier', 'Roboto Mono'],
  color: Color(0xFF1A1F26),
  fontSize: 12.5,
  height: 1.35,
);

/// Le papier du ticket (aussi utilisé tel quel dans les tests).
class TicketPaper extends StatelessWidget {
  const TicketPaper({super.key, required this.data});
  final TicketData data;

  Widget _stars() =>
      Text('*' * 40, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: _mono);

  @override
  Widget build(BuildContext context) {
    return PhysicalShape(
      clipper: const _ZigZagClipper(),
      color: const Color(0xFFFCFCFB),
      elevation: 5,
      shadowColor: Colors.black54,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 30, 20, 30),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _stars(),
          const SizedBox(height: 6),
          Text(data.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: 2.2, color: BE.text)),
          const SizedBox(height: 6),
          _stars(),
          const SizedBox(height: 16),
          const Text(TicketData.company,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 1.6, color: BE.text)),
          const SizedBox(height: 2),
          Text(TicketData.baseline,
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5, color: BE.muted)),
          const SizedBox(height: 14),
          for (final (k, v) in data.info)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 108, child: Text('$k :', style: _mono.copyWith(fontSize: 11.5, color: BE.muted))),
                Expanded(child: Text(v, textAlign: TextAlign.right, style: _mono.copyWith(fontSize: 11.5))),
              ]),
            ),
          const _Rule(),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('Description',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: .8, color: BE.text)),
            Text(tr('Prix', 'Price'),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: .8, color: BE.text)),
          ]),
          const SizedBox(height: 8),
          for (final l in data.lines)
            l.detail
                ? Padding(
                    padding: const EdgeInsets.only(left: 10, top: 1, bottom: 1),
                    child: Text(l.label, style: _mono.copyWith(fontSize: 11, color: BE.muted)),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: Text(l.label, style: _mono)),
                      const SizedBox(width: 8),
                      Text(l.price ?? '', style: _mono),
                    ]),
                  ),
          const _Rule(),
          Row(children: [
            Text(tr('Paiement', 'Payment'), style: _mono.copyWith(color: BE.muted)),
            const Spacer(),
            Text(data.paymentLabel, style: _mono),
          ]),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            const Text('TOTAL',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: 1, color: BE.text)),
            const SizedBox(width: 12),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(data.totalText,
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: BE.text)),
              ),
            ),
          ]),
          if (data.note != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: data.noteIsAlert ? BE.redLight : BE.bg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: data.noteIsAlert ? BE.red : const Color(0xFFD5DAE2)),
              ),
              child: Text(data.note!,
                  textAlign: TextAlign.center,
                  style: _mono.copyWith(
                      fontSize: 11.5,
                      color: data.noteIsAlert ? BE.red : BE.text,
                      fontWeight: data.noteIsAlert ? FontWeight.w700 : FontWeight.w400)),
            ),
          ],
          const SizedBox(height: 22),
          Text(trv(data.thanks),
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 3, color: BE.text)),
          const SizedBox(height: 12),
          _stars(),
          const SizedBox(height: 14),
          if (data.code != null) ...[
            Text(tr('QR DE LA BOUTEILLE', 'BOTTLE QR CODE'),
                textAlign: TextAlign.center,
                style: _mono.copyWith(fontSize: 10, letterSpacing: 1.6, color: BE.muted)),
            const SizedBox(height: 6),
          ],
          Center(child: Container(color: Colors.white, padding: const EdgeInsets.all(24),
              child: SizedBox.square(dimension: 126, child: _BarcodeView(data.barcodeData)))),
          const SizedBox(height: 6),
          Text(data.barcodeData,
              textAlign: TextAlign.center, style: _mono.copyWith(fontSize: 12, letterSpacing: 2.4)),
          if (data.code != null) ...[
            const SizedBox(height: 4),
            Text('N° ${data.number}',
                textAlign: TextAlign.center, style: _mono.copyWith(fontSize: 10.5, color: BE.muted)),
          ],
        ]),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule();
  @override
  Widget build(BuildContext context) =>
      const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider(height: 1, thickness: 1, color: BE.text));
}

/// Code QR : la collerette de la bouteille, sinon le numéro du ticket.
class _BarcodeView extends StatelessWidget {
  const _BarcodeView(this.data);
  final String data;

  @override
  Widget build(BuildContext context) => CustomPaint(painter: _BarcodePainter(data), size: Size.infinite);
}

class _BarcodePainter extends CustomPainter {
  _BarcodePainter(this.data);
  final String data;

  @override
  void paint(Canvas canvas, Size size) {
    try {
      final bars = Barcode.qrCode().make(data, width: size.width, height: size.height, drawText: false);
      final paint = Paint()..isAntiAlias = false..color = const Color(0xFF111111);
      for (final e in bars) {
        if (e is BarcodeBar && e.black) {
          canvas.drawRect(Rect.fromLTWH(e.left, e.top, e.width, e.height), paint);
        }
      }
    } catch (e) {
      debugPrint('QR non dessiné : $e');
    }
  }

  @override
  bool shouldRepaint(covariant _BarcodePainter old) => old.data != data;
}

/// Bords supérieur et inférieur en dents de scie, comme un ticket arraché.
class _ZigZagClipper extends CustomClipper<Path> {
  const _ZigZagClipper();
  static const _tooth = 9.0;
  static const _depth = 5.0;

  @override
  Path getClip(Size s) {
    final n = (s.width / _tooth).round().clamp(4, 200);
    final w = s.width / n;
    final p = Path()..moveTo(0, _depth);
    for (var i = 0; i < n; i++) {
      p.lineTo(w * i + w / 2, 0);
      p.lineTo(w * (i + 1), _depth);
    }
    p.lineTo(s.width, s.height - _depth);
    for (var i = n; i > 0; i--) {
      p.lineTo(w * i - w / 2, s.height);
      p.lineTo(w * (i - 1), s.height - _depth);
    }
    p.close();
    return p;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> old) => false;
}
