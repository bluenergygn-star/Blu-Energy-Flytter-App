import '../../core/animations.dart';
import '../../core/design.dart';
import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'address_sheet.dart';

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
      toast(context, tr('Choisissez le point de vente où vous passerez', 'Choose the point of sale you will visit'), error: true);
      return;
    }
    final addresses = app.addresses;
    final a = _mode == OrderMode.delivery && _address < addresses.length ? addresses[_address] : null;
    if (_mode == OrderMode.delivery && a == null) {
      toast(context, tr('Ajoutez une adresse de livraison', 'Add a delivery address'), error: true);
      return;
    }
    setState(() => _busy = true);
    final o = await app.placeOrder(
      format: _format,
      address: site?.name ?? a!.label,
      landmark: site == null ? a!.landmark : 'À retirer au point de vente',
      lat: a?.lat,
      lng: a?.lng,
      slot: _slot,
      payment: _pay,
      type: _type,
      siteId: site?.id,
    );
    if (!mounted) return;
    toast(
        context,
        app.online
            ? tr('Commande ${o.ref} enregistrée', 'Order ${o.ref} saved')
            : tr('Hors ligne : commande préparée, envoyée dès la reconnexion', 'Offline: order prepared, sent as soon as you reconnect'));
    Navigator.of(context).pop(o);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final type = _type;
    final selectedSite = _siteId ?? widget.depot?.id;
    return Scaffold(
      appBar: AppBar(title: Text(widget.refill ? tr('Demander une recharge', 'Request a refill') : tr('Nouvelle commande', 'New order'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        const OfflineBanner(),
        if (widget.refill)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: Text(
                tr('Votre bouteille vide est reprise à la livraison et échangée contre une pleine, pesée devant vous.', 'Your empty bottle is collected on delivery and swapped for a full one, weighed in front of you.'),
                style: const TextStyle(color: BE.muted, fontSize: 13)),
          ),
        if (widget.depot != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: StatusChip(tr('Depuis ${widget.depot!.name}', 'From ${widget.depot!.name}'), icon: Icons.storefront_outlined),
          ),
        SectionTitle(tr('Que voulez-vous ?', 'What do you want?')),
        SlidingSegment(
          options: [
            (tr('Du gaz', 'Gas'), tr('recharge ou bouteille', 'refill or bottle')),
            (tr('Du matériel', 'Equipment'), tr('pièce à remplacer', 'part to replace')),
          ],
          index: _item == OrderItem.gas ? 0 : 1,
          onChanged: (i) => setState(() => _item = i == 0 ? OrderItem.gas : OrderItem.equipment),
        ),
        SectionTitle(tr('Comment ?', 'How?')),
        SlidingSegment(
          options: [
            (tr('Livraison', 'Delivery'), tr('chez moi', 'to my home')),
            (tr('Achat sur place', 'Buy on site'), tr('je passe le prendre', 'I pick it up')),
          ],
          index: _mode == OrderMode.delivery ? 0 : 1,
          onChanged: (i) => setState(() => _mode = i == 0 ? OrderMode.delivery : OrderMode.purchase),
        ),
        if (_item == OrderItem.equipment) ...[
          SectionTitle(tr('Matériel à remplacer', 'Equipment to replace')),
          for (final e in equipmentCatalog)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ChoicePill(
                label: trv(e.name),
                sub: gnf(e.price, withUnit: true),
                selected: _equip.code == e.code,
                onTap: () => setState(() => _equip = e),
              ),
            ),
          Row(children: [
            Text(tr('Quantité', 'Quantity'), style: const TextStyle(color: BE.muted)),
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
        SectionTitle(tr('Format', 'Format')),
        Row(children: [
          for (final f in BottleFormat.values) ...[
            Expanded(child: _formatCard(f)),
            if (f == BottleFormat.kg6) const SizedBox(width: 10),
          ],
        ]),
        ],
        if (_mode == OrderMode.delivery) ...[
          SectionTitle(tr('Adresse', 'Address')),
          for (final (i, a) in app.addresses.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(
                  child: ChoicePill(
                    label: trv(a.label),
                    sub: a.hasPoint ? '${trv(a.landmark)} · GPS' : trv(a.landmark),
                    selected: _address == i,
                    onTap: () => setState(() => _address = i),
                  ),
                ),
                // Les adresses d'exemple de la démonstration ne se suppriment pas.
                if (!app.api.isDemo)
                  IconButton(
                    tooltip: tr('Supprimer l\'adresse', 'Delete the address'),
                    onPressed: () {
                      setState(() => _address = 0);
                      app.removeAddress(i);
                    },
                    icon: const Icon(Icons.delete_outline, color: BE.muted),
                  ),
              ]),
            ),
          OutlinedButton.icon(
            onPressed: () async {
              final added = await showAddressSheet(context);
              if (added && mounted) setState(() => _address = app.addresses.length - 1);
            },
            icon: const Icon(Icons.add_location_alt_outlined),
            label: Text(tr('Ajouter une adresse', 'Add an address')),
          ),
        ] else ...[
          SectionTitle(tr('Point de vente', 'Point of sale')),
          if (app.depots.isEmpty)
            Text(
                tr('Connectez-vous à Internet pour charger les points de vente.',
                    'Connect to the internet to load the sales points.'),
                style: const TextStyle(color: BE.muted)),
          for (final d in app.depots)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ChoicePill(
                label: d.name,
                sub: d.open ? tr('Ouvert · ferme à ${d.closes}', 'Open · closes at ${d.closes}') : (d.forceClosed ? tr('Fermé', 'Closed') : tr('Fermé · ouvre à ${d.opens}', 'Closed · opens at ${d.opens}')),
                selected: selectedSite == d.id,
                onTap: () => setState(() => _siteId = d.id),
              ),
            ),
        ],
        SectionTitle(_mode == OrderMode.purchase ? tr('Heure de passage', 'Visit time') : tr('Créneau', 'Time slot')),
        Row(children: [
          for (final s in ['Au plus tôt', '14h – 16h', '18h – 20h']) ...[
            Expanded(child: ChoicePill(label: trv(s), selected: _slot == s, onTap: () => setState(() => _slot = s))),
            if (s != '18h – 20h') const SizedBox(width: 8),
          ],
        ]),
        SectionTitle(tr('Paiement', 'Payment')),
        Row(children: [
          for (final p in [PaymentMethod.orangeMoney, PaymentMethod.momo, PaymentMethod.cash]) ...[
            Expanded(child: ChoicePill(label: p.label, selected: _pay == p, onTap: () => setState(() => _pay = p))),
            if (p != PaymentMethod.cash) const SizedBox(width: 8),
          ],
        ]),
        const SizedBox(height: 10),
        Text(
            switch ((type.isGas, type.isPurchase)) {
              (true, false) => tr('Le livreur pèse la bouteille devant vous et contrôle le détendeur gratuitement.', 'The driver weighs the bottle in front of you and checks the regulator for free.'),
              (true, true) => tr('Le vendeur pèse la bouteille devant vous. Vous payez sur place.', 'The seller weighs the bottle in front of you. You pay on site.'),
              (false, false) => tr('Le livreur vous remet la pièce neuve et reprend l\'ancienne.', 'The driver hands you the new part and takes back the old one.'),
              (false, true) => tr('Le vendeur vous remet la pièce neuve au point de vente. Vous payez sur place.', 'The seller hands you the new part at the point of sale. You pay on site.'),
            },
            textAlign: TextAlign.center,
            style: const TextStyle(color: BE.muted, fontSize: 12.5)),
      ]),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: BE.shadow),
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Text(tr('Total', 'Total'), style: const TextStyle(color: BE.muted)),
              const Spacer(),
              CountUp(type.amountFor(_format),
                  format: (v) => gnf(v, withUnit: true),
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: BE.ink)),
            ]),
            const SizedBox(height: 10),
            FilledButton(
                onPressed: _busy ? null : _confirm,
                child: Text(widget.refill && type.isGas && type.isDelivery
                    ? tr('Envoyer ma demande de recharge', 'Send my refill request')
                    : tr('Confirmer · ${type.label.toLowerCase()}', 'Confirm · ${type.label.toLowerCase()}'))),
          ]),
        ),
      ),
    );
  }

  Widget _formatCard(BottleFormat f) {
    final selected = _format == f;
    return GestureDetector(
      onTap: () => setState(() => _format = f),
      child: AnimatedContainer(
        duration: motion(context, 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: selected ? BE.blue : Colors.white, width: 2),
            boxShadow: BE.shadow),
        child: Column(children: [
          Align(
            alignment: Alignment.centerRight,
            child: AnimatedScale(
              scale: selected ? 1 : 0,
              duration: motion(context, 250),
              curve: Curves.easeOutBack,
              child: const Icon(Icons.check_circle, color: BE.blue, size: 20),
            ),
          ),
          AnimatedScale(
              scale: selected ? 1.08 : .92,
              duration: motion(context, 250),
              child: GasBottle(height: f == BottleFormat.kg6 ? 62 : 80)),
          const SizedBox(height: 10),
          Text(f.label, style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(f == BottleFormat.kg12 ? gnf(f.price, withUnit: true) : tr('prix homologué', 'regulated price'),
              textAlign: TextAlign.center, style: const TextStyle(color: BE.muted, fontSize: 12)),
        ]),
      ),
    );
  }
}
