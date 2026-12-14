import '../../core/animations.dart';
import '../../core/i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../common/scanner_screen.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'vendor_home_screen.dart';

/// Après le scan : type de vente, paiement, reprise du vide. Retourne la [Sale].
class SaleFormScreen extends StatefulWidget {
  const SaleFormScreen({super.key, required this.bottleCode});
  final String bottleCode;
  @override
  State<SaleFormScreen> createState() => _SaleFormScreenState();
}

class _SaleFormScreenState extends State<SaleFormScreen> {
  SaleType _type = SaleType.exchange;
  PaymentMethod _pay = PaymentMethod.cash;
  String? _empty;
  final _phone = TextEditingController();
  final _name = TextEditingController();
  bool _busy = false;

  late final BottleFormat _format = formatFromCode(widget.bottleCode)!;

  @override
  void dispose() {
    _phone.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _scanEmpty() async {
    final code = await ScannerScreen.open(
      context,
      title: tr('Bouteille vide reprise', 'Returned empty bottle'),
      hint: tr('Scannez la collerette de la bouteille vide rendue par le client', 'Scan the collar of the empty bottle returned by the customer'),
      validator: (c) {
        final f = formatFromCode(c);
        if (f == null) return tr('Ce QR n\'est pas une collerette blue energy.', 'This QR code is not a blue energy collar.');
        if (f != _format) return tr('Le vide doit être du même format (${_format.label}).', 'The empty must be the same format (${_format.label}).');
        if (c == widget.bottleCode) return tr('C\'est la bouteille vendue.', 'That is the bottle being sold.');
        return null;
      },
    );
    if (code != null) setState(() => _empty = code);
  }

  Future<void> _save() async {
    if (_type == SaleType.exchange && _empty == null) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('Vide non scanné', 'Empty not scanned')),
          content: Text(
              tr('Pour un échange, scannez la bouteille vide reprise. Elle met à jour le parc. Enregistrer quand même ?', 'For an exchange, scan the returned empty bottle. It updates the bottle fleet. Save anyway?')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Scanner le vide', 'Scan the empty'))),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Enregistrer', 'Save'))),
          ],
        ),
      );
      if (go != true) {
        await _scanEmpty();
        return;
      }
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final app = AppScope.read(context);
    final sale = await app.recordSale(
      bottleCode: widget.bottleCode,
      type: _type,
      payment: _pay,
      emptyReturned: _empty,
      customerPhone: _phone.text.isEmpty ? null : _phone.text,
      customerName: _name.text,
    );
    if (mounted) Navigator.of(context).pop(sale);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final unknown = app.isUnknownForSite(widget.bottleCode);
    final amount = _type == SaleType.exchange ? _format.price : _format.price + _format.deposit;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Nouvelle vente', 'New sale'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        const OfflineBanner(),
        BeCard(
          child: Row(children: [
            const IconBubble(Icons.check, bg: BE.green, fg: Colors.white, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.bottleCode,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
                Text(tr('${_format.label} · pleine', '${_format.label} · full'),
                    style: const TextStyle(color: BE.muted, fontSize: 13)),
              ]),
            ),
          ]),
        ),
        if (unknown)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: BE.orangeLight, borderRadius: BorderRadius.circular(14)),
              child: Text(
                  tr('Bouteille non enregistrée dans le stock de votre site. La vente sera vérifiée par le dashboard.', 'This bottle is not registered in your site’s stock. The sale will be checked by the dashboard.'),
                  style: const TextStyle(color: BE.orange, fontSize: 13)),
            ),
          ),
        SectionTitle(tr('Type de vente', 'Sale type')),
        Row(children: [
          Expanded(
            child: ChoicePill(
              label: tr('Échange', 'Exchange'),
              sub: tr('vide repris · ${gnf(_format.price)}', 'empty returned · ${gnf(_format.price)}'),
              selected: _type == SaleType.exchange,
              onTap: () => setState(() => _type = SaleType.exchange),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ChoicePill(
              label: tr('1re bouteille', '1st bottle'),
              sub: tr('+ consigne ${gnf(_format.deposit)}', '+ deposit ${gnf(_format.deposit)}'),
              selected: _type == SaleType.firstBottle,
              onTap: () => setState(() {
                _type = SaleType.firstBottle;
                _empty = null;
              }),
            ),
          ),
        ]),
        if (_type == SaleType.exchange) ...[
          SectionTitle(tr('Bouteille vide reprise', 'Returned empty bottle')),
          BeCard(
            onTap: _scanEmpty,
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              IconBubble(_empty == null ? Icons.qr_code_scanner : Icons.check,
                  bg: _empty == null ? BE.blueLight : BE.greenLight,
                  fg: _empty == null ? BE.blue : BE.green),
              const SizedBox(width: 10),
              Expanded(
                child: Text(_empty ?? tr('Scanner le vide rendu par le client', 'Scan the empty returned by the customer'),
                    style: TextStyle(
                        fontWeight: _empty == null ? FontWeight.w400 : FontWeight.w500,
                        color: _empty == null ? BE.blue : BE.text)),
              ),
              if (_empty != null) const StatusChip('OK', tone: ChipTone.green),
            ]),
          ),
        ],
        SectionTitle(tr('Paiement', 'Payment')),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in [PaymentMethod.cash, PaymentMethod.orangeMoney, PaymentMethod.momo])
            ChoicePill(label: p.label, selected: _pay == p, onTap: () => setState(() => _pay = p)),
        ]),
        SectionTitle(tr('Client (facultatif)', 'Customer (optional)')),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: tr('Nom du client', 'Customer name')),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(9),
          ],
          decoration: InputDecoration(
              hintText: tr('Numéro du client', 'Customer number'), prefixText: '+224 '),
        ),
        const SizedBox(height: 18),
        BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: KeyValue(tr('Total', 'Total'), gnf(amount, withUnit: true), bold: true),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(tr('Enregistrer la vente', 'Save sale')),
        ),
      ]),
    );
  }
}

/// Confirmation : la vente est enregistrée sur le téléphone, envoyée ou en attente.
class SaleRecordedScreen extends StatelessWidget {
  const SaleRecordedScreen({super.key, required this.sale});
  final Sale sale;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final pending = sale.sync == SyncStatus.pending;
    final st = app.stock;
    return Scaffold(
      appBar: AppBar(automaticallyImplyLeading: false, actions: [
        IconButton(onPressed: () => Navigator.pop(context, false), icon: const Icon(Icons.close)),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        if (!app.online)
          Center(
            child: StatusChip(tr('Hors ligne · la vente est gardée sur le téléphone', 'Offline · the sale is kept on the phone'),
                tone: ChipTone.orange, icon: Icons.wifi_off),
          ),
        const SizedBox(height: 18),
        Center(
          child: Container(
            width: 84,
            height: 84,
            decoration: const BoxDecoration(color: BE.greenLight, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: const SuccessPop(child: IconBubble(Icons.check, size: 60, bg: BE.green, fg: Colors.white)),
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: Text(tr('Vente enregistrée', 'Sale saved'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w500)),
        ),
        const SizedBox(height: 4),
        Text(
          pending
              ? tr('Elle partira seule vers le dashboard dès le retour du réseau. Rien à refaire.', 'It will be sent to the dashboard automatically when the network returns. Nothing else to do.')
              : tr('Elle est arrivée au dashboard.', 'It has reached the dashboard.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: BE.muted),
        ),
        const SizedBox(height: 18),
        BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(children: [
            KeyValue(tr('Bouteille vendue', 'Bottle sold'), sale.bottleCode, bold: true),
            KeyValue('Type', sale.type.label),
            if (sale.emptyReturned != null) KeyValue(tr('Vide repris', 'Empty returned'), sale.emptyReturned!),
            KeyValue(tr('Paiement', 'Payment'), '${sale.payment.label} · ${gnf(sale.amount)} GNF'),
            KeyValue(tr('Heure de vente', 'Sale time'), hhmm(sale.scannedAt)),
            const Divider(height: 10),
            Row(children: [
              Text(tr('Statut', 'Status'), style: const TextStyle(color: BE.muted)),
              const Spacer(),
              pending
                  ? StatusChip(tr('En attente d\'envoi', 'Waiting to be sent'),
                      tone: ChipTone.orange, icon: Icons.cloud_off_outlined)
                  : sale.sync == SyncStatus.synced
                      ? StatusChip(tr('Synchronisée', 'Synced'), tone: ChipTone.green, icon: Icons.check)
                      : StatusChip(tr('Refusée', 'Rejected'), tone: ChipTone.red),
            ]),
            const SizedBox(height: 6),
          ]),
        ),
        if (sale.customerPhone != null) ...[
          const SizedBox(height: 10),
          BeCard(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              const Icon(Icons.receipt_long_outlined, color: BE.blue),
              const SizedBox(width: 10),
              Expanded(
                child: Text(pending
                    ? tr('Vente gardée sur le téléphone, envoyée à la synchronisation', 'Sale kept on the phone, sent at the next sync')
                    : tr('Vente enregistrée pour le +224 ${sale.customerPhone}', 'Sale recorded for +224 ${sale.customerPhone}')),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 10),
        BeCard(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Stock ${sale.format.label} après vente', 'Stock ${sale.format.label} after sale'),
                style: const TextStyle(color: BE.muted, fontSize: 13)),
            Text(tr('${st.full(sale.format)} pleines · ${st.empty(sale.format)} vides', '${st.full(sale.format)} full · ${st.empty(sale.format)} empty'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
          ]),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: () => openSaleTicket(context, sale),
          icon: const Icon(Icons.receipt_long_outlined),
          label: Text(tr('Voir et imprimer le ticket', 'View and print receipt')),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, true),
          icon: const Icon(Icons.qr_code_scanner),
          label: Text(tr('Vente suivante', 'Next sale')),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Terminer', 'Finish'))),
      ]),
    );
  }
}
