import '../core/i18n.dart';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/ticket.dart';

/// Les polices PDF intégrées gèrent le français (Latin-1) mais pas les tirets
/// longs, apostrophes courbes, etc. : on les remplace pour ne rien perdre à l'impression.
String pdfSafe(String s) {
  const map = {
    '–': '-', '—': '-', '‘': "'", '’': "'", '“': '"', '”': '"',
    '•': '*', '…': '...', ' ': ' ', ' ': ' ',
  };
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    b.write(map[ch] ?? (r <= 0xFF ? ch : '?'));
  }
  return b.toString();
}

/// Ticket au format rouleau thermique 80 mm (hauteur adaptée au contenu).
/// Sur une imprimante A4, il s'imprime en haut de page à la même largeur.
Future<Uint8List> buildTicketPdf(TicketData t) async {
  final doc = pw.Document(title: pdfSafe('${t.title} ${t.number}'), author: 'Blue Energy SARL');
  final mono = pw.Font.courier();
  final monoBold = pw.Font.courierBold();
  final bold = pw.Font.helveticaBold();
  const ink = PdfColors.black;
  const grey = PdfColor.fromInt(0xFF555555);
  final stars = '*' * 34;

  pw.Widget starLine() =>
      pw.Center(child: pw.Text(stars, style: pw.TextStyle(font: mono, fontSize: 9)));

  pw.Widget row(String l, String r, {pw.Font? font, double size = 9, bool boldRow = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 1.2),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
              child: pw.Text(pdfSafe(l),
                  style: pw.TextStyle(font: boldRow ? monoBold : (font ?? mono), fontSize: size))),
          pw.SizedBox(width: 6),
          pw.Text(pdfSafe(r), style: pw.TextStyle(font: boldRow ? monoBold : (font ?? mono), fontSize: size)),
        ]),
      );

  pw.Widget rule() => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 5),
        child: pw.Container(height: 0.6, color: ink),
      );

  const fmt = PdfPageFormat(80 * PdfPageFormat.mm, double.infinity, marginAll: 4 * PdfPageFormat.mm);

  doc.addPage(pw.Page(
    pageFormat: fmt,
    build: (ctx) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
      starLine(),
      pw.SizedBox(height: 4),
      pw.Center(
          child: pw.Text(pdfSafe(t.title),
              style: pw.TextStyle(font: bold, fontSize: 13, letterSpacing: 1.2))),
      pw.SizedBox(height: 4),
      starLine(),
      pw.SizedBox(height: 8),
      pw.Center(child: pw.Text(TicketData.company, style: pw.TextStyle(font: bold, fontSize: 12))),
      pw.Center(
          child: pw.Text(pdfSafe(TicketData.baseline),
              style: pw.TextStyle(font: mono, fontSize: 8, color: grey))),
      pw.SizedBox(height: 8),
      for (final (k, v) in t.info)
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 1),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.SizedBox(width: 62, child: pw.Text(pdfSafe('$k :'), style: pw.TextStyle(font: mono, fontSize: 8, color: grey))),
            pw.Expanded(
                child: pw.Text(pdfSafe(v), textAlign: pw.TextAlign.right, style: pw.TextStyle(font: mono, fontSize: 8))),
          ]),
        ),
      rule(),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Description', style: pw.TextStyle(font: bold, fontSize: 10)),
        pw.Text(tr('Prix', 'Price'), style: pw.TextStyle(font: bold, fontSize: 10)),
      ]),
      pw.SizedBox(height: 4),
      for (final l in t.lines)
        l.detail
            ? pw.Padding(
                padding: const pw.EdgeInsets.only(left: 6, top: 1, bottom: 1),
                child: pw.Text(pdfSafe(l.label), style: pw.TextStyle(font: mono, fontSize: 7.5, color: grey)))
            : row(l.label, l.price ?? ''),
      rule(),
      row(tr('Paiement', 'Payment'), t.paymentLabel, size: 8.5),
      pw.SizedBox(height: 3),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('TOTAL', style: pw.TextStyle(font: bold, fontSize: 12)),
        pw.Text(pdfSafe(t.totalText), style: pw.TextStyle(font: bold, fontSize: 12)),
      ]),
      if (t.note != null) ...[
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.all(4),
          decoration: pw.BoxDecoration(border: pw.Border.all(width: t.noteIsAlert ? 1.2 : 0.5)),
          child: pw.Center(
              child: pw.Text(pdfSafe(t.note!),
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(font: t.noteIsAlert ? monoBold : mono, fontSize: 8))),
        ),
      ],
      pw.SizedBox(height: 14),
      pw.Center(
          child: pw.Text(pdfSafe(trv(t.thanks)),
              style: pw.TextStyle(font: bold, fontSize: 13, letterSpacing: 2))),
      pw.SizedBox(height: 8),
      starLine(),
      pw.SizedBox(height: 8),
      if (t.code != null) ...[
        pw.Center(
            child: pw.Text(tr('QR DE LA BOUTEILLE', 'BOTTLE QR CODE'),
                style: pw.TextStyle(font: mono, fontSize: 6.5, letterSpacing: 1.2, color: grey))),
        pw.SizedBox(height: 3),
      ],
      pw.Container(
        alignment: pw.Alignment.center,
        padding: const pw.EdgeInsets.symmetric(vertical: 16),
        child: pw.BarcodeWidget(
          barcode: pw.Barcode.qrCode(),
          data: t.barcodeData,
          width: 84,
          height: 84,
          drawText: false,
        ),
      ),
      pw.SizedBox(height: 3),
      pw.Center(
          child: pw.Text(pdfSafe(t.barcodeData),
              style: pw.TextStyle(font: mono, fontSize: 8, letterSpacing: 1.5))),
      if (t.code != null)
        pw.Center(
            child: pw.Text(pdfSafe('N° ${t.number}'),
                style: pw.TextStyle(font: mono, fontSize: 6.5, color: grey))),
      pw.SizedBox(height: 6),
      pw.Center(
          child: pw.Text('Blue Energy SARL - Conakry',
              style: pw.TextStyle(font: mono, fontSize: 7, color: grey))),
    ]),
  ));

  return doc.save();
}
