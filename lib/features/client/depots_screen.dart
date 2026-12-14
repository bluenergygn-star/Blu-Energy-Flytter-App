import '../../core/i18n.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../common/city_map.dart';
import '../../core/contact.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'order_screen.dart';

/// Carte et liste des dépôts et points relais, avec le stock en direct.
class DepotsScreen extends StatefulWidget {
  const DepotsScreen({super.key});
  @override
  State<DepotsScreen> createState() => _DepotsScreenState();
}

class _DepotsScreenState extends State<DepotsScreen> {
  bool _list = false;
  String _q = '';
  bool _openOnly = false;
  bool _kg12Only = false;

  void _open(Depot d) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => DepotDetailScreen(depot: d)));

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final depots = app.depots
        .where((d) => _q.isEmpty || d.name.toLowerCase().contains(_q.toLowerCase()))
        .where((d) => !_openOnly || d.open)
        .where((d) => !_kg12Only || d.stock12 > 0)
        .toList()
      ..sort(Depot.byDistance);
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(_list ? tr('Dépôts et disponibilité', 'Depots and availability') : tr('Dépôts près de vous', 'Depots near you')),
        actions: [
          IconButton(
            tooltip: _list ? tr('Carte', 'Map') : tr('Liste', 'List'),
            onPressed: () => setState(() => _list = !_list),
            icon: Icon(_list ? Icons.map_outlined : Icons.view_list_outlined),
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: TextField(
            onChanged: (v) => setState(() => _q = v),
            decoration: InputDecoration(
                hintText: tr('Quartier ou nom du dépôt', 'Neighbourhood or depot name'), prefixIcon: const Icon(Icons.search)),
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16), children: [
            for (final (label, on, tap) in [
              (
                tr('Tous · ${app.depots.length}', 'All · ${app.depots.length}'),
                !_openOnly && !_kg12Only,
                () => setState(() => _openOnly = _kg12Only = false)
              ),
              (tr('Ouverts maintenant', 'Open now'), _openOnly, () => setState(() => _openOnly = !_openOnly)),
              (tr('12,5 kg', '12.5 kg'), _kg12Only, () => setState(() => _kg12Only = !_kg12Only)),
            ])
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 8),
                child: ChoicePill(label: label, selected: on, onTap: tap),
              ),
          ]),
        ),
        if (app.depots.isEmpty)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                    tr('La liste des points de vente apparaîtra dès que le téléphone sera connecté.',
                        'The list of sales points will appear as soon as the phone is connected.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: BE.muted)),
              ),
            ),
          )
        else
          Expanded(child: _list ? _table(depots) : _map(depots)),
      ]),
    );
  }

  Widget _map(List<Depot> depots) => Stack(children: [
        Positioned.fill(
          child: CityMap(
            height: double.infinity,
            markers: [
              for (final d in depots)
                if (d.latitude != null && d.longitude != null)
                  MapMarker(d.mapX, d.mapY, point: LatLng(d.latitude!, d.longitude!), onTap: () => _open(d)),
            ],
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            height: 228,
            padding: const EdgeInsets.fromLTRB(16, 12, 0, 12),
            decoration: const BoxDecoration(
              color: BE.bg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Row(children: [
                  Text(tr('Les plus proches', 'Nearest'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                  const Spacer(),
                  TextButton(onPressed: () => setState(() => _list = true), child: Text(tr('Voir tout', 'See all'))),
                ]),
              ),
              Expanded(
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: depots.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => DepotCard(depot: depots[i]),
                ),
              ),
            ]),
          ),
        ),
      ]);

  Widget _table(List<Depot> depots) => ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: BE.blue, borderRadius: BorderRadius.circular(30)),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.verified_outlined, color: Colors.white, size: 16),
            const SizedBox(width: 6),
            Text(tr('Prix homologué partout · 12,5 kg : ${gnf(BottleFormat.kg12.price, withUnit: true)}', 'Regulated price everywhere · 12.5 kg: ${gnf(BottleFormat.kg12.price, withUnit: true)}'),
                style: const TextStyle(color: Colors.white, fontSize: 13)),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text(tr('Dépôt', 'Depot'), style: const TextStyle(color: BE.muted, fontSize: 12))),
          const SizedBox(width: 46, child: Text('6 kg', textAlign: TextAlign.center, style: TextStyle(color: BE.muted, fontSize: 12))),
          SizedBox(width: 56, child: Text(tr('12,5 kg', '12.5 kg'), textAlign: TextAlign.center, style: const TextStyle(color: BE.muted, fontSize: 12))),
          SizedBox(width: 44, child: Text(tr('Ferme', 'Closes'), textAlign: TextAlign.end, style: const TextStyle(color: BE.muted, fontSize: 12))),
        ]),
        for (final d in depots)
          InkWell(
            onTap: () => _open(d),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: BE.border))),
              child: Row(children: [
                const IconBubble(Icons.storefront_outlined, size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                    if (d.distanceKm case final km?)
                      Text('${dec(km.toStringAsFixed(1))} km',
                          style: const TextStyle(color: BE.muted, fontSize: 12)),
                  ]),
                ),
                SizedBox(width: 46, child: _stockCell(d.stock6)),
                SizedBox(width: 56, child: _stockCell(d.stock12)),
                SizedBox(
                    width: 44,
                    child: Text(d.open ? d.closes : tr('Fermé', 'Closed'),
                        textAlign: TextAlign.end, style: TextStyle(color: d.open ? BE.text : BE.red))),
              ]),
            ),
          ),
      ]);

  Widget _stockCell(int n) => Text(n == 0 ? '—' : '$n',
      textAlign: TextAlign.center,
      style: TextStyle(color: n == 0 ? BE.red : BE.text, fontSize: 15, fontWeight: FontWeight.w500));
}

/// Vignette de dépôt (accueil et carte).
class DepotCard extends StatelessWidget {
  const DepotCard({super.key, required this.depot});
  final Depot depot;

  @override
  Widget build(BuildContext context) {
    final d = depot;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(Rd.lg),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DepotDetailScreen(depot: d))),
        child: Container(
          width: 184,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(Rd.lg),
            border: Border.all(color: BE.border),
            boxShadow: BE.shadow,
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              height: 70,
              padding: const EdgeInsets.all(10),
              decoration: const BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2B6BDD), Color(0xFF0A3A92)])),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const BlueSymbol(size: 36, bg: Colors.white, fg: BE.blue),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(color: BE.ink.withAlpha(180), borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.circle, size: 7, color: d.open ? const Color(0xFF4ADE80) : const Color(0xFFF87171)),
                    const SizedBox(width: 5),
                    Text(d.open ? tr('Ouvert', 'Open') : tr('Fermé', 'Closed'),
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.name,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: BeText.title.copyWith(fontSize: 15)),
                const SizedBox(height: 2),
                Row(children: [
                  const Icon(Icons.near_me_outlined, size: 13, color: BE.muted),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                        d.distanceKm == null ? trv(d.address) : '${dec(d.distanceKm!.toStringAsFixed(1))} km',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BeText.caption),
                  ),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  StatusChip('6 kg', tone: d.stock6 > 0 ? ChipTone.green : ChipTone.red),
                  const SizedBox(width: 4),
                  StatusChip(tr('12,5 kg', '12.5 kg'), tone: d.stock12 > 0 ? ChipTone.green : ChipTone.red),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class DepotDetailScreen extends StatelessWidget {
  const DepotDetailScreen({super.key, required this.depot});
  final Depot depot;

  @override
  Widget build(BuildContext context) {
    final d = depot;
    return Scaffold(
      appBar: AppBar(title: Text(d.name)),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Container(
          height: 150,
          decoration: BoxDecoration(color: const Color(0xFFDCE7F8), borderRadius: BorderRadius.circular(20)),
          alignment: Alignment.center,
          child: Container(
            width: 220,
            height: 46,
            decoration: BoxDecoration(color: BE.blue, borderRadius: BorderRadius.circular(6)),
            alignment: Alignment.center,
            child: const Text('blue', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w500)),
          ),
        ),
        const SizedBox(height: 14),
        Text(d.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w500)),
        Text(
            [
              if (d.address.isNotEmpty) trv(d.address),
              if (d.distanceKm case final km?) '${dec(km.toStringAsFixed(1))} km',
            ].join(' · '),
            style: const TextStyle(color: BE.muted)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          StatusChip(d.open ? tr('Ouvert · ferme à ${d.closes}', 'Open · closes at ${d.closes}') : (d.forceClosed ? tr('Fermé', 'Closed') : tr('Fermé · ouvre à ${d.opens}', 'Closed · opens at ${d.opens}')), tone: d.open ? ChipTone.green : ChipTone.red),
          StatusChip(d.isRelay ? tr('Point relais', 'Relay point') : tr('Dépôt blue energy', 'blue energy depot')),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _stock(tr('Stock 6 kg', 'Stock 6 kg'), d.stock6)),
          const SizedBox(width: 10),
          Expanded(child: _stock(tr('Stock 12,5 kg', 'Stock 12.5 kg'), d.stock12)),
        ]),
        const SizedBox(height: 16),
        Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _Service(Icons.inventory_2_outlined, tr('Recharge', 'Refill')),
          _Service(Icons.monitor_weight_outlined, tr('Pesée sur place', 'On-site weighing')),
          _Service(Icons.shield_outlined, tr('Contrôle détendeur', 'Regulator check')),
          _Service(Icons.savings_outlined, tr('Consigne', 'Deposit')),
        ]),
        const SizedBox(height: 18),
        Row(children: [
          if (d.latitude != null && d.longitude != null)
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => openDirections(context, d.latitude!, d.longitude!),
                icon: const Icon(Icons.directions_outlined),
                label: Text(tr('Itinéraire', 'Directions')),
              ),
            ),
          if (d.latitude != null && canCallSupport) const SizedBox(width: 10),
          if (canCallSupport)
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => callSupport(context),
                icon: const Icon(Icons.call_outlined),
                label: Text(tr('Appeler blue energy', 'Call blue energy')),
              ),
            ),
        ]),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: d.open
              ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => OrderScreen(depot: d)))
              : null,
          child: Text(tr('Commander depuis ce dépôt', 'Order from this depot')),
        ),
      ]),
    );
  }

  Widget _stock(String l, int n) => BeCard(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l, style: const TextStyle(color: BE.muted, fontSize: 12.5)),
          Text(n == 0 ? tr('Rupture', 'Out') : '$n',
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w500, color: n == 0 ? BE.red : BE.text)),
        ]),
      );
}

class _Service extends StatelessWidget {
  const _Service(this.icon, this.label);
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 78,
        child: Column(children: [
          IconBubble(icon, size: 44),
          const SizedBox(height: 6),
          Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
        ]),
      );
}
