import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Nouvelle commande : format, adresse, créneau, paiement.
/// Hors ligne, la commande est préparée et envoyée à la reconnexion.
class OrderScreen extends StatefulWidget {
  const OrderScreen({super.key, this.depot, this.refill = false, this.initialFormat});
  final Depot? depot;

  /// Demande de recharge : même commande, présentée comme une recharge de ma bouteille.
  final bool refill;
  final BottleFormat? initialFormat;
  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  late BottleFormat _format = widget.initialFormat ?? BottleFormat.kg12;
  OrderItem _item = OrderItem.gas;
  late OrderMode _mode = widget.depot != null ? OrderMode.purchase : OrderMode.delivery;
  EquipmentOffer _equip = equipmentCatalog.first;
  int _qty = 1;
  String? _siteId;
  int _address = 0;
  String _slot = '14h – 16h';
  PaymentMethod _pay = PaymentMethod.orangeMoney;
  bool _busy = false;

  static const _addresses = [
    ('Kipé · domicile', 'Près de la pharmacie Aïcha, portail vert'),
    ('Taouyah · sœur', 'Après la mosquée, portail bleu'),
  ];

  OrderType get _type => OrderType(
        item: _item,
        mode: _mode,
        itemCode: _item == OrderItem.equipment ? _equip.code : null,
        itemName: _item == OrderItem.equipment ? _equip.name : null,
        qty: _item == OrderItem.equipment ? _qty : 1,
      );

  Future<void> _confirm() async {
    final app = AppScope.read(context);
    // Achat : le client vient retirer sa commande dans un point de vente qu'il a choisi.
    final site = _mode == OrderMode.purchase
        ? app.depots.where((d) => d.id == (_siteId ?? widget.depot?.id)).firstOrNull
        : null;
    if (_mode == OrderMode.purchase && site == null) {
      toast(context, 'Choisissez le point de vente où vous passerez', error: true);
      return;
    }
    setState(() => _busy = true);
    final a = _addresses[_address];
    final o = await app.placeOrder(
      format: _format,
      address: site?.name ?? a.$1,
      landmark: site == null ? a.$2 : 'À retirer au point de vente',
      slot: _slot,
      payment: _pay,
      type: _type,
      siteId: site?.id,
    );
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
    final app = AppScope.of(context);
    final type = _type;
    final selectedSite = _siteId ?? widget.depot?.id;
    return Scaffold(
      appBar: AppBar(title: Text(widget.refill ? 'Demander une recharge' : 'Nouvelle commande')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        const OfflineBanner(),
        if (widget.refill)
          const Padding(
            padding: EdgeInsets.only(top: 4, bottom: 6),
            child: Text(
                'Votre bouteille vide est reprise à la livraison et échangée contre une pleine, pesée devant vous.',
                style: TextStyle(color: BE.muted, fontSize: 13)),
          ),
        if (widget.depot != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: StatusChip('Depuis ${widget.depot!.name}', icon: Icons.storefront_outlined),
          ),
        const SectionTitle('Que voulez-vous ?'),
        Row(children: [
          Expanded(
              child: ChoicePill(
                  label: 'Du gaz',
                  sub: 'recharge ou bouteille',
                  selected: _item == OrderItem.gas,
                  onTap: () => setState(() => _item = OrderItem.gas))),
          const SizedBox(width: 10),
          Expanded(
              child: ChoicePill(
                  label: 'Du matériel',
                  sub: 'pièce à remplacer',
                  selected: _item == OrderItem.equipment,
                  onTap: () => setState(() => _item = OrderItem.equipment))),
        ]),
        const SectionTitle('Comment ?'),
        Row(children: [
          Expanded(
              child: ChoicePill(
                  label: 'Livraison',
                  sub: 'chez moi',
                  selected: _mode == OrderMode.delivery,
                  onTap: () => setState(() => _mode = OrderMode.delivery))),
          const SizedBox(width: 10),
          Expanded(
              child: ChoicePill(
                  label: 'Achat sur place',
                  sub: 'je passe le prendre',
                  selected: _mode == OrderMode.purchase,
                  onTap: () => setState(() => _mode = OrderMode.purchase))),
        ]),
        if (_item == OrderItem.equipment) ...[
          const SectionTitle('Matériel à remplacer'),
          for (final e in equipmentCatalog)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ChoicePill(
                label: e.name,
                sub: gnf(e.price, withUnit: true),
                selected: _equip.code == e.code,
                onTap: () => setState(() => _equip = e),
              ),
            ),
          Row(children: [
            const Text('Quantité', style: TextStyle(color: BE.muted)),
            const Spacer(),
            IconButton.outlined(
                onPressed: _qty > 1 ? () => setState(() => _qty--) : null, icon: const Icon(Icons.remove)),
            SizedBox(
                width: 44,
                child: Text('$_qty',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
            IconButton.outlined(
                onPressed: _qty < 5 ? () => setState(() => _qty++) : null, icon: const Icon(Icons.add)),
          ]),
        ] else ...[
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
        ],
        if (_mode == OrderMode.delivery) ...[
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
        ] else ...[
          const SectionTitle('Point de vente'),
          for (final d in app.depots)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ChoicePill(
                label: d.name,
                sub: d.open ? 'Ouvert · ferme à ${d.closes}' : (d.forceClosed ? 'Fermé' : 'Fermé · ouvre à ${d.opens}'),
                selected: selectedSite == d.id,
                onTap: () => setState(() => _siteId = d.id),
              ),
            ),
        ],
        SectionTitle(_mode == OrderMode.purchase ? 'Heure de passage' : 'Créneau'),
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
          Text(gnf(type.amountFor(_format), withUnit: true),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500)),
        ]),
        const SizedBox(height: 14),
        FilledButton(
            onPressed: _busy ? null : _confirm,
            child: Text(widget.refill && type.isGas && type.isDelivery
                ? 'Envoyer ma demande de recharge'
                : 'Confirmer · ${type.label.toLowerCase()}')),
        const SizedBox(height: 10),
        Text(
            switch ((type.isGas, type.isPurchase)) {
              (true, false) => 'Le livreur pèse la bouteille devant vous et contrôle le détendeur gratuitement.',
              (true, true) => 'Le vendeur pèse la bouteille devant vous. Vous payez sur place.',
              (false, false) => 'Le livreur vous remet la pièce neuve et reprend l\'ancienne.',
              (false, true) => 'Le vendeur vous remet la pièce neuve au point de vente. Vous payez sur place.',
            },
            textAlign: TextAlign.center,
            style: const TextStyle(color: BE.muted, fontSize: 12.5)),
      ]),
    );
  }
}
