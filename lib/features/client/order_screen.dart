import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Nouvelle commande : format, adresse, créneau, paiement.
/// Hors ligne, la commande est préparée et envoyée à la reconnexion.
class OrderScreen extends StatefulWidget {
  const OrderScreen({super.key, this.depot});
  final Depot? depot;
  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  BottleFormat _format = BottleFormat.kg12;
  int _address = 0;
  String _slot = '14h – 16h';
  PaymentMethod _pay = PaymentMethod.orangeMoney;
  bool _busy = false;

  static const _addresses = [
    ('Kipé · domicile', 'Près de la pharmacie Aïcha, portail vert'),
    ('Taouyah · sœur', 'Après la mosquée, portail bleu'),
  ];

  Future<void> _confirm() async {
    setState(() => _busy = true);
    final app = AppScope.read(context);
    final a = _addresses[_address];
    final o = await app.placeOrder(
        format: _format, address: a.$1, landmark: a.$2, slot: _slot, payment: _pay);
    if (!mounted) return;
    toast(
        context,
        app.online
            ? 'Commande ${o.ref} enregistrée'
            : 'Hors ligne : commande préparée, envoyée dès la reconnexion');
    Navigator.of(context).pop(o);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nouvelle commande')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        const OfflineBanner(),
        if (widget.depot != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: StatusChip('Depuis ${widget.depot!.name}', icon: Icons.storefront_outlined),
          ),
        const SectionTitle('Format'),
        Row(children: [
          for (final f in BottleFormat.values) ...[
            Expanded(
              child: ChoicePill(
                label: f.label,
                sub: f == BottleFormat.kg12 ? gnf(f.price, withUnit: true) : 'prix homologué',
                selected: _format == f,
                onTap: () => setState(() => _format = f),
              ),
            ),
            if (f == BottleFormat.kg6) const SizedBox(width: 10),
          ],
        ]),
        const SectionTitle('Adresse'),
        for (var i = 0; i < _addresses.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ChoicePill(
              label: _addresses[i].$1,
              sub: _addresses[i].$2,
              selected: _address == i,
              onTap: () => setState(() => _address = i),
            ),
          ),
        const SectionTitle('Créneau'),
        Row(children: [
          for (final s in ['Au plus tôt', '14h – 16h', '18h – 20h']) ...[
            Expanded(child: ChoicePill(label: s, selected: _slot == s, onTap: () => setState(() => _slot = s))),
            if (s != '18h – 20h') const SizedBox(width: 8),
          ],
        ]),
        const SectionTitle('Paiement'),
        Row(children: [
          for (final p in [PaymentMethod.orangeMoney, PaymentMethod.momo, PaymentMethod.cash]) ...[
            Expanded(child: ChoicePill(label: p.label, selected: _pay == p, onTap: () => setState(() => _pay = p))),
            if (p != PaymentMethod.cash) const SizedBox(width: 8),
          ],
        ]),
        const SizedBox(height: 22),
        Row(children: [
          const Text('Total', style: TextStyle(color: BE.muted, fontSize: 16)),
          const Spacer(),
          Text(gnf(_format.price, withUnit: true),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500)),
        ]),
        const SizedBox(height: 14),
        FilledButton(onPressed: _busy ? null : _confirm, child: const Text('Confirmer la commande')),
        const SizedBox(height: 10),
        const Text('Le livreur pèse la bouteille devant vous et contrôle le détendeur gratuitement.',
            textAlign: TextAlign.center, style: TextStyle(color: BE.muted, fontSize: 12.5)),
      ]),
    );
  }
}
