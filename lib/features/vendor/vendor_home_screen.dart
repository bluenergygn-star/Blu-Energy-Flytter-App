import '../../core/animations.dart';
import '../../core/design.dart';
import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../common/ticket_screen.dart';
import '../../data/ticket.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'hours_screen.dart';
import 'site_orders_screen.dart';
import 'vendor_shell.dart';

class VendorHomeScreen extends StatelessWidget {
  const VendorHomeScreen({
    super.key,
    required this.onOpenStock,
    required this.onOpenSales,
    required this.onOpenOrders,
    required this.onOpenClients,
  });
  final VoidCallback onOpenStock;
  final VoidCallback onOpenSales;
  final VoidCallback onOpenOrders;
  final VoidCallback onOpenClients;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.session;
    if (s == null) return const SizedBox.shrink();
    final today = app.salesToday;
    final st = app.stock;
    final lowFormats = BottleFormat.values.where(st.low).toList();
    final lowAccessories = app.equipment.where((e) => e.low).toList();
    final openOrders = app.siteOrdersOpen;
    final clientCount = app.siteClients.length;

    // Cumul des ventes du jour, dans l'ordre des scans.
    final curve = <int>[0];
    for (final v in [...today]
      ..sort((a, b) => a.scannedAt.compareTo(b.scannedAt))) {
      if (v.sync != SyncStatus.rejected) curve.add(curve.last + v.amount);
    }
    final eve = DateUtils.addDaysToDate(DateTime.now(), -1);
    final yesterday = app.sales
        .where((v) =>
            v.sync != SyncStatus.rejected &&
            DateUtils.isSameDay(v.scannedAt, eve))
        .fold(0, (sum, v) => sum + v.amount);
    final change = yesterday == 0
        ? null
        : ((app.revenueToday / yesterday - 1) * 100).round();

    return SafeArea(
      bottom: false,
      child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          children: [
            // En-tête sombre
            Backdrop(
              dark: true,
              radius: BorderRadius.circular(28),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      HeaderRow(
                        avatar: Avatar(s.name,
                            size: 40,
                            bg: const Color(0xFFF5A524),
                            fg: Colors.white),
                        title: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(app.site.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Color(0xFFAEB6C2),
                                        fontSize: 12.5)),
                                Text(s.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w500)),
                              ]),
                      ),
                      const SizedBox(height: 14),
                      Eyebrow(tr('Caisse du jour', 'Today\'s takings'),
                          color: const Color(0xFF9DB6E3)),
                      const SizedBox(height: 4),
                      FittedBox(
                        child: CountUp(app.revenueToday,
                            format: (v) => gnf(v, withUnit: true),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 36,
                                fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(height: 4),
                      Wrap(spacing: 16, children: [
                        _stat('${today.length}', tr('ventes', 'sales')),
                        _stat('${app.emptiesToday}',
                            tr('vides repris', 'empties back')),
                        if (change != null)
                          Text(
                              '${change >= 0 ? '+' : ''}$change % ${tr('vs hier', 'vs yesterday')}',
                              style: TextStyle(
                                  color: change >= 0
                                      ? const Color(0xFF4ADE80)
                                      : const Color(0xFFF87171),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700)),
                      ]),
                      if (curve.length > 2) ...[
                        const SizedBox(height: 12),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: 1),
                          duration: motion(context, 1100),
                          curve: Curves.easeInOut,
                          builder: (_, v, __) => CustomPaint(
                              size: const Size(double.infinity, 56),
                              painter: _SalesCurve(curve, v)),
                        ),
                      ],
                      const SizedBox(height: 10),
                      InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const HoursScreen())),
                        child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              StatusChip(openLabel(app.site),
                                  tone: app.site.open
                                      ? ChipTone.green
                                      : ChipTone.red),
                              Row(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.edit_outlined,
                                    size: 15, color: Color(0xFFAEB6C2)),
                                const SizedBox(width: 3),
                                Text(tr('Horaires', 'Hours'),
                                    style: const TextStyle(
                                        color: Color(0xFFAEB6C2), fontSize: 12.5)),
                              ]),
                            ]),
                      ),
                      const SizedBox(height: 14),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: BE.blue),
                        onPressed: () => startSaleFlow(context),
                        icon: const Icon(Icons.qr_code_scanner),
                        label: Text(tr('Scanner une vente', 'Scan a sale')),
                      ),
                    ]),
              ),
            ),
            if (!app.online && app.pendingSales > 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: BeCard(
                  onTap: onOpenSales,
                  color: BE.orangeLight,
                  borderColor: const Color(0xFFFBE3B8),
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    const Icon(Icons.wifi_off, color: BE.orange),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                          tr('${app.pendingSales} vente(s) gardée(s) sur le téléphone. Elles partiront seules au retour du réseau.',
                              '${app.pendingSales} sale(s) kept on the phone. They will be sent automatically when the network returns.'),
                          style: const TextStyle(
                              color: Color(0xFF8A5300), fontSize: 13)),
                    ),
                  ]),
                ),
              ),
            SectionTitle(tr('Commandes à suivre', 'Orders to follow'),
                action: tr('Tout voir', 'See all'), onAction: onOpenOrders),
            if (openOrders.isEmpty)
              BeCard(
                  onTap: onOpenOrders,
                  child: Text(
                      tr('Aucune commande en cours pour votre site.',
                          'No order in progress for your site.'),
                      style: const TextStyle(color: BE.muted)))
            else
              for (final o in openOrders.take(3))
                Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: SiteOrderTile(order: o)),
            BeCard(
              onTap: onOpenClients,
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                const IconBubble(Icons.people_outline),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('Mes clients', 'My customers'),
                            style:
                                const TextStyle(fontWeight: FontWeight.w500)),
                        Text(
                            tr('${clientCount == 0 ? 'Aucun' : clientCount} client${clientCount > 1 ? 's' : ''} sur votre site',
                                '${clientCount == 0 ? 'No' : clientCount} customer${clientCount > 1 ? 's' : ''} at your site'),
                            style: const TextStyle(
                                color: BE.muted, fontSize: 12.5)),
                      ]),
                ),
                const Icon(Icons.chevron_right, color: BE.faint),
              ]),
            ),
            SectionTitle(tr('Stock en boutique', 'Shop stock'),
                action: tr('Détails', 'Details'), onAction: onOpenStock),
            Row(children: [
              for (final f in BottleFormat.values) ...[
                Expanded(
                  child: BeCard(
                    onTap: onOpenStock,
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr('Pleines ${f.label}', 'Full ${f.label}'),
                              style: const TextStyle(
                                  color: BE.muted, fontSize: 13)),
                          Text('${st.full(f)}',
                              style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.w500,
                                  color: st.low(f) ? BE.red : BE.text)),
                          const SizedBox(height: 6),
                          ThinBar(st.full(f) / st.capacity(f),
                              color: st.low(f) ? BE.red : BE.blue),
                        ]),
                  ),
                ),
                if (f == BottleFormat.kg6) const SizedBox(width: 10),
              ],
            ]),
            for (final f in lowFormats)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: _alert(tr(
                    '${f.label} sous le seuil de ${st.threshold(f)} · demandez un réassort',
                    '${f.label} below the threshold of ${st.threshold(f)} · request a restock')),
              ),
            for (final e in lowAccessories)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: _alert(tr(
                    '${e.name} : ${e.quantity} restant(s), seuil ${e.threshold}',
                    '${trv(e.name)}: ${e.quantity} left, threshold ${e.threshold}')),
              ),
            if (app.restock != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: BeCard(
                  onTap: onOpenStock,
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    const IconBubble(Icons.local_shipping_outlined),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(tr('Réassort en route', 'Restock on the way'),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w500)),
                            Text(
                                '${app.restock!.from} · ${app.restock!.expected.length} × ${app.restock!.format.label}',
                                style: const TextStyle(
                                    color: BE.muted, fontSize: 12.5)),
                          ]),
                    ),
                    const Icon(Icons.chevron_right, color: BE.faint),
                  ]),
                ),
              ),
            SectionTitle(tr('Dernières ventes', 'Latest sales'),
                action: tr('Tout voir', 'See all'), onAction: onOpenSales),
            if (today.isEmpty)
              BeCard(
                  child: Text(
                      tr('Aucune vente aujourd\'hui. Scannez la première bouteille vendue.',
                          'No sales today. Scan the first bottle sold.'),
                      style: const TextStyle(color: BE.muted)))
            else
              BeCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Column(children: [
                  for (var i = 0; i < today.length && i < 4; i++) ...[
                    if (i > 0) const Divider(height: 1, color: BE.border),
                    SaleTile(sale: today[i]),
                  ],
                ]),
              ),
          ]),
    );
  }

  Widget _stat(String v, String l) => Text.rich(TextSpan(children: [
        TextSpan(
            text: '$v ',
            style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500)),
        TextSpan(
            text: l,
            style: const TextStyle(color: Color(0xFFC9D0DA), fontSize: 13)),
      ]));

  Widget _alert(String text) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF8EC),
          border: Border.all(color: const Color(0xFFFBE3B8)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          const Icon(Icons.warning_amber_rounded, color: BE.orange, size: 20),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text,
                  style:
                      const TextStyle(color: Color(0xFF8A5300), fontSize: 13))),
        ]),
      );
}

/// Courbe du cumul des ventes, tracée de gauche à droite.
class _SalesCurve extends CustomPainter {
  _SalesCurve(this.values, this.t);
  final List<int> values;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final max = values.last == 0 ? 1 : values.last;
    final line = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = 4 + (size.height - 8) * (1 - values[i] / max);
      i == 0 ? line.moveTo(x, y) : line.lineTo(x, y);
    }
    final area = Path.from(line)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * t, size.height));
    canvas.drawPath(
        area,
        Paint()
          ..shader = const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x664C8DFF), Color(0x004C8DFF)])
              .createShader(Offset.zero & size));
    canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFF7FB0FF));
  }

  @override
  bool shouldRepaint(covariant _SalesCurve old) =>
      old.t != t || old.values.last != values.last;
}

/// Ligne de vente avec son état de synchronisation.
class SaleTile extends StatelessWidget {
  const SaleTile({super.key, required this.sale});
  final Sale sale;

  @override
  Widget build(BuildContext context) {
    final (icon, color, bg, label) = switch (sale.sync) {
      SyncStatus.synced => (
          Icons.check,
          BE.green,
          BE.greenLight,
          tr('synchronisée', 'synced')
        ),
      SyncStatus.pending => (
          Icons.cloud_off_outlined,
          BE.orange,
          BE.orangeLight,
          tr('en attente', 'pending')
        ),
      SyncStatus.rejected => (
          Icons.block,
          BE.red,
          BE.redLight,
          tr('refusée', 'rejected')
        ),
    };
    return InkWell(
        onTap: () => _openTicket(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(children: [
            IconBubble(icon, size: 36, bg: bg, fg: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sale.bottleCode,
                        style: const TextStyle(
                            fontWeight: FontWeight.w500, fontSize: 14)),
                    Text(saleSubtitle(sale),
                        style: const TextStyle(color: BE.muted, fontSize: 12)),
                    if (sale.rejectReason != null)
                      Text(sale.rejectReason!,
                          style: const TextStyle(color: BE.red, fontSize: 12)),
                  ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(gnf(sale.amount), style: const TextStyle(fontSize: 14)),
              Text(label, style: TextStyle(color: color, fontSize: 11.5)),
            ]),
            const SizedBox(width: 6),
            const Icon(Icons.receipt_long_outlined, size: 18, color: BE.faint),
          ]),
        ));
  }

  void _openTicket(BuildContext context) => openSaleTicket(context, sale);
}

/// Ouvre le ticket d'une vente (aperçu, impression, PDF).
void openSaleTicket(BuildContext context, Sale sale) {
  final app = AppScope.read(context);
  final site =
      app.depots.firstWhere((d) => d.id == sale.siteId, orElse: () => app.site);
  final mine = app.session?.phone == sale.vendorPhone;
  TicketScreen.open(
    context,
    TicketData.fromSale(sale,
        siteName: site.name,
        siteAddress: site.address,
        vendorName: mine ? app.session?.name : null),
  );
}
