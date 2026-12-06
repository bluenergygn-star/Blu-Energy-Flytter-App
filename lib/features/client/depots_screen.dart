import 'package:flutter/material.dart';

import '../../common/city_map.dart';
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

  void _open(Depot d) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => DepotDetailScreen(depot: d)));

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final depots = app.depots
        .where((d) => _q.isEmpty || d.name.toLowerCase().contains(_q.toLowerCase()))
        .toList()
      ..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(_list ? 'Dépôts et disponibilité' : 'Dépôts près de vous'),
        actions: [
          IconButton(
            tooltip: _list ? 'Carte' : 'Liste',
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
            decoration: const InputDecoration(
                hintText: 'Quartier ou nom du dépôt', prefixIcon: Icon(Icons.search)),
          ),
        ),
        Expanded(child: _list ? _table(depots) : _map(depots)),
      ]),
    );
  }

  Widget _map(List<Depot> depots) => Stack(children: [
        Positioned.fill(
          child: CityMap(
            height: double.infinity,
            markers: [
              for (final d in depots) MapMarker(d.mapX, d.mapY, onTap: () => _open(d)),
              const MapMarker(.45, .45,
                  child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Center(
                          child: CircleAvatar(
                              radius: 9,
                              backgroundColor: BE.blue,
                              child: CircleAvatar(radius: 4, backgroundColor: Colors.white))))),
            ],
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            height: 230,
            padding: const EdgeInsets.fromLTRB(16, 12, 0, 12),
            decoration: const BoxDecoration(
              color: BE.bg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Row(children: [
                  const Text('Les plus proches', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                  const Spacer(),
                  TextButton(onPressed: () => setState(() => _list = true), child: const Text('Voir tout')),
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
            Text('Prix homologué partout · 12,5 kg : ${gnf(BottleFormat.kg12.price, withUnit: true)}',
                style: const TextStyle(color: Colors.white, fontSize: 13)),
          ]),
        ),
        const SizedBox(height: 12),
        const Row(children: [
          Expanded(child: Text('Dépôt', style: TextStyle(color: BE.muted, fontSize: 12))),
          SizedBox(width: 46, child: Text('6 kg', textAlign: TextAlign.center, style: TextStyle(color: BE.muted, fontSize: 12))),
          SizedBox(width: 56, child: Text('12,5 kg', textAlign: TextAlign.center, style: TextStyle(color: BE.muted, fontSize: 12))),
          SizedBox(width: 44, child: Text('Ferme', textAlign: TextAlign.end, style: TextStyle(color: BE.muted, fontSize: 12))),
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
                    Text('${d.distanceKm.toStringAsFixed(1).replaceAll('.', ',')} km',
                        style: const TextStyle(color: BE.muted, fontSize: 12)),
                  ]),
                ),
                SizedBox(width: 46, child: _stockCell(d.stock6)),
                SizedBox(width: 56, child: _stockCell(d.stock12)),
                SizedBox(
                    width: 44,
                    child: Text(d.open ? d.closes : 'Fermé',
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
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DepotDetailScreen(depot: d))),
      child: Container(
        width: 170,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: BE.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            height: 78,
            color: const Color(0xFFDCE7F8),
            alignment: Alignment.center,
            child: Stack(alignment: Alignment.center, children: [
              Container(
                width: 120,
                height: 26,
                margin: const EdgeInsets.only(bottom: 22),
                decoration: BoxDecoration(color: BE.blue, borderRadius: BorderRadius.circular(4)),
                alignment: Alignment.center,
                child: const Text('blue', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500)),
              ),
              Positioned(
                right: 8,
                top: 8,
                child: StatusChip(d.open ? 'Ouvert' : 'Fermé', tone: d.open ? ChipTone.green : ChipTone.red),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w500)),
              Text('${d.distanceKm.toStringAsFixed(1).replaceAll('.', ',')} km',
                  style: const TextStyle(color: BE.muted, fontSize: 12)),
              const SizedBox(height: 6),
              Row(children: [
                StatusChip('6 kg', tone: d.stock6 > 0 ? ChipTone.green : ChipTone.red),
                const SizedBox(width: 4),
                StatusChip('12,5 kg', tone: d.stock12 > 0 ? ChipTone.green : ChipTone.red),
              ]),
            ]),
          ),
        ]),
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
        Text('${d.address} · ${d.distanceKm.toStringAsFixed(1).replaceAll('.', ',')} km',
            style: const TextStyle(color: BE.muted)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          StatusChip(d.open ? 'Ouvert · ferme à ${d.closes}' : (d.forceClosed ? 'Fermé' : 'Fermé · ouvre à ${d.opens}'), tone: d.open ? ChipTone.green : ChipTone.red),
          StatusChip(d.isRelay ? 'Point relais' : 'Dépôt blue energy'),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _stock('Stock 6 kg', d.stock6)),
          const SizedBox(width: 10),
          Expanded(child: _stock('Stock 12,5 kg', d.stock12)),
        ]),
        const SizedBox(height: 16),
        const Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _Service(Icons.inventory_2_outlined, 'Recharge'),
          _Service(Icons.monitor_weight_outlined, 'Pesée sur place'),
          _Service(Icons.shield_outlined, 'Contrôle détendeur'),
          _Service(Icons.savings_outlined, 'Consigne'),
        ]),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => toast(context, 'Ouverture de l\'itinéraire…'),
              icon: const Icon(Icons.directions_outlined),
              label: const Text('Itinéraire'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => toast(context, 'Appel du dépôt…'),
              icon: const Icon(Icons.call_outlined),
              label: const Text('Appeler'),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: d.open
              ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => OrderScreen(depot: d)))
              : null,
          child: const Text('Commander depuis ce dépôt'),
        ),
      ]),
    );
  }

  Widget _stock(String l, int n) => BeCard(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l, style: const TextStyle(color: BE.muted, fontSize: 12.5)),
          Text(n == 0 ? 'Rupture' : '$n',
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
