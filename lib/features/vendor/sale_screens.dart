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
      title: 'Bouteille vide reprise',
      hint: 'Scannez la collerette de la bouteille vide rendue par le client',
      validator: (c) {
        final f = formatFromCode(c);
        if (f == null) return 'Ce QR n\'est pas une collerette blue energy.';
        if (f != _format) return 'Le vide doit être du même format (${_format.label}).';
        if (c == widget.bottleCode) return 'C\'est la bouteille vendue.';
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
          title: const Text('Vide non scanné'),
          content: const Text(
              'Pour un échange, scannez la bouteille vide reprise. Elle met à jour le parc. Enregistrer quand même ?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Scanner le vide')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enregistrer')),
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
      appBar: AppBar(title: const Text('Nouvelle vente')),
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
                Text('${_format.label} · pleine',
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
              child: const Text(
                  'Bouteille non enregistrée dans le stock de votre site. La vente sera vérifiée par le dashboard.',
                  style: TextStyle(color: BE.orange, fontSize: 13)),
            ),
          ),
        const SectionTitle('Type de vente'),
        Row(children: [
          Expanded(
            child: ChoicePill(
              label: 'Échange',
              sub: 'vide repris · ${gnf(_format.price)}',
              selected: _type == SaleType.exchange,
              onTap: () => setState(() => _type = SaleType.exchange),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: ChoicePill(
              label: '1re bouteille',
              sub: '+ consigne ${gnf(_format.deposit)}',
              selected: _type == SaleType.firstBottle,
              onTap: () => setState(() {
                _type = SaleType.firstBottle;
                _empty = null;
              }),
            ),
          ),
        ]),
        if (_type == SaleType.exchange) ...[
          const SectionTitle('Bouteille vide reprise'),
          BeCard(
            onTap: _scanEmpty,
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              IconBubble(_empty == null ? Icons.qr_code_scanner : Icons.check,
                  bg: _empty == null ? BE.blueLight : BE.greenLight,
                  fg: _empty == null ? BE.blue : BE.green),
              const SizedBox(width: 10),
              Expanded(
                child: Text(_empty ?? 'Scanner le vide rendu par le client',
                    style: TextStyle(
                        fontWeight: _empty == null ? FontWeight.w400 : FontWeight.w500,
                        color: _empty == null ? BE.blue : BE.text)),
              ),
              if (_empty != null) const StatusChip('OK', tone: ChipTone.green),
            ]),
          ),
        ],
        const SectionTitle('Paiement'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in [PaymentMethod.cash, PaymentMethod.orangeMoney, PaymentMethod.momo])
            ChoicePill(label: p.label, selected: _pay == p, onTap: () => setState(() => _pay = p)),
        ]),
        const SectionTitle('Client (facultatif)'),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Nom du client'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _phone,
          keyboardType: TextInputType.phone,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(9),
          ],
          decoration: const InputDecoration(
              hintText: 'Numéro du client (reçu SMS)', prefixText: '+224 '),
        ),
        const SizedBox(height: 18),
        BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: KeyValue('Total', gnf(amount, withUnit: true), bold: true),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: const Text('Enregistrer la vente'),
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
          const Center(
            child: StatusChip('Hors ligne · la vente est gardée sur le téléphone',
                tone: ChipTone.orange, icon: Icons.wifi_off),
          ),
        const SizedBox(height: 18),
        Center(
          child: Container(
            width: 84,
            height: 84,
            decoration: const BoxDecoration(color: BE.greenLight, shape: BoxShape.circle),
            alignment: Alignment.center,
            child: const IconBubble(Icons.check, size: 60, bg: BE.green, fg: Colors.white),
          ),
        ),
        const SizedBox(height: 12),
        const Center(
          child: Text('Vente enregistrée', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500)),
        ),
        const SizedBox(height: 4),
        Text(
          pending
              ? 'Elle partira seule vers le dashboard dès le retour du réseau. Rien à refaire.'
              : 'Elle est arrivée au dashboard.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: BE.muted),
        ),
        const SizedBox(height: 18),
        BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(children: [
            KeyValue('Bouteille vendue', sale.bottleCode, bold: true),
            KeyValue('Type', sale.type.label),
            if (sale.emptyReturned != null) KeyValue('Vide repris', sale.emptyReturned!),
            KeyValue('Paiement', '${sale.payment.label} · ${gnf(sale.amount)} GNF'),
            KeyValue('Heure de vente', hhmm(sale.scannedAt)),
            const Divider(height: 10),
            Row(children: [
              const Text('Statut', style: TextStyle(color: BE.muted)),
              const Spacer(),
              pending
                  ? const StatusChip('En attente d\'envoi',
                      tone: ChipTone.orange, icon: Icons.cloud_off_outlined)
                  : sale.sync == SyncStatus.synced
                      ? const StatusChip('Synchronisée', tone: ChipTone.green, icon: Icons.check)
                      : const StatusChip('Refusée', tone: ChipTone.red),
            ]),
            const SizedBox(height: 6),
          ]),
        ),
        if (sale.customerPhone != null) ...[
          const SizedBox(height: 10),
          BeCard(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              const Icon(Icons.sms_outlined, color: BE.blue),
              const SizedBox(width: 10),
              Expanded(
                child: Text(pending
                    ? 'Reçu SMS envoyé avec la synchronisation'
                    : 'Reçu SMS envoyé au +224 ${sale.customerPhone}'),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 10),
        BeCard(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Stock ${sale.format.label} après vente',
                style: const TextStyle(color: BE.muted, fontSize: 13)),
            Text('${st.full(sale.format)} pleines · ${st.empty(sale.format)} vides',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
          ]),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: () => openSaleTicket(context, sale),
          icon: const Icon(Icons.receipt_long_outlined),
          label: const Text('Voir et imprimer le ticket'),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, true),
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Vente suivante'),
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Terminer')),
      ]),
    );
  }
}
