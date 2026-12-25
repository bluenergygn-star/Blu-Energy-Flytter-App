import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../common/scanner_screen.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Stock du point de vente : bouteilles par format et matériel.
class StockScreen extends StatelessWidget {
  const StockScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Mon stock', 'My stock')),
          automaticallyImplyLeading: false,
          bottom: TabBar(tabs: [Tab(text: tr('Bouteilles', 'Bottles')), Tab(text: tr('Matériel', 'Equipment'))]),
        ),
        body: const TabBarView(children: [_BottlesTab(), _EquipmentTab()]),
      ),
    );
  }
}

class _BottlesTab extends StatelessWidget {
  const _BottlesTab();

  Future<void> _request(BuildContext context) async {
    final app = AppScope.read(context);
    var format = BottleFormat.kg12;
    var qty = 20;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Demander un réassort', 'Request a restock'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
            const SizedBox(height: 14),
            Row(children: [
              for (final f in BottleFormat.values) ...[
                Expanded(
                  child: ChoicePill(label: f.label, selected: format == f, onTap: () => set(() => format = f)),
                ),
                if (f == BottleFormat.kg6) const SizedBox(width: 10),
              ],
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Text(tr('Quantité', 'Quantity'), style: const TextStyle(fontSize: 15)),
              const Spacer(),
              IconButton(
                  onPressed: qty > 5 ? () => set(() => qty -= 5) : null,
                  icon: const Icon(Icons.remove_circle_outline)),
              Text('$qty', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
              IconButton(onPressed: () => set(() => qty += 5), icon: const Icon(Icons.add_circle_outline)),
            ]),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Envoyer la demande', 'Send request'))),
          ]),
        ),
      ),
    );
    if (ok == true) {
      await app.requestRestock(format, qty);
      if (context.mounted) {
        toast(context, app.online ? tr('Demande envoyée au dépôt', 'Request sent to the depot') : tr('Demande gardée, envoyée au retour du réseau', 'Request saved, sent when the network returns'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final st = app.stock;
    final r = app.restock;
    return ListView(padding: const EdgeInsets.all(16), children: [
      const OfflineBanner(),
      for (final f in BottleFormat.values) ...[
        BeCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(f.label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
              const Spacer(),
              st.low(f)
                  ? StatusChip(tr('Sous le seuil', 'Below threshold'), tone: ChipTone.red)
                  : StatusChip(tr('Correct', 'OK'), tone: ChipTone.green),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              _num(tr('Pleines', 'Full'), st.full(f), st.low(f) ? BE.red : BE.text),
              _num(tr('Vides', 'Empty'), st.empty(f), BE.text),
              _num(tr('Capacité', 'Capacity'), st.capacity(f), BE.faint),
              _num(tr('Seuil', 'Threshold'), st.threshold(f), BE.faint),
            ]),
            const SizedBox(height: 10),
            ThinBar(st.full(f) / st.capacity(f), color: st.low(f) ? BE.red : BE.blue),
          ]),
        ),
        const SizedBox(height: 10),
      ],
      if (r != null)
        BeCard(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RestockScreen())),
          child: Row(children: [
            const IconBubble(Icons.local_shipping_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Réassort en route', 'Restock on the way'), style: const TextStyle(fontWeight: FontWeight.w500)),
                Text(tr('${r.from} · ${r.expected.length} × ${r.format.label} · bon ${r.ref}', '${r.from} · ${r.expected.length} × ${r.format.label} · note ${r.ref}'),
                    style: const TextStyle(color: BE.muted, fontSize: 12.5)),
              ]),
            ),
            const Icon(Icons.chevron_right, color: BE.faint),
          ]),
        ),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: r == null
                ? null
                : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RestockScreen())),
            icon: const Icon(Icons.qr_code_scanner),
            label: Text(tr('Réceptionner', 'Receive')),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton(onPressed: () => _request(context), child: Text(tr('Demander', 'Request'))),
        ),
      ]),
      const SizedBox(height: 12),
      Text(tr('Le stock est aussi visible au dashboard et sur la carte des dépôts.', 'Stock is also visible on the dashboard and the depot map.'),
          textAlign: TextAlign.center, style: const TextStyle(color: BE.muted, fontSize: 12.5)),
    ]);
  }

  Widget _num(String l, int v, Color c) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l, style: const TextStyle(color: BE.muted, fontSize: 12)),
          Text('$v', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w500, color: c)),
        ]),
      );
}

IconData equipmentIcon(String key) => switch (key) {
      'scale' => Icons.monitor_weight_outlined,
      'shield' => Icons.fire_extinguisher,
      'store' => Icons.storefront_outlined,
      'build' => Icons.build_outlined,
      _ => Icons.sell_outlined,
    };

class _EquipmentTab extends StatelessWidget {
  const _EquipmentTab();

  Future<void> _requestEquipment(BuildContext context) async {
    final app = AppScope.read(context);
    final form = GlobalKey<FormState>();
    String? selected;
    var custom = '';
    var qty = 1;
    final send = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, update) => AlertDialog(
        scrollable: true,
        title: Text(tr('Demander du matériel', 'Request equipment')),
        content: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('Article', 'Item')),
            items: [
              for (final name in app.equipment.map((e) => e.name).toSet())
                DropdownMenuItem(value: name, child: Text(trv(name))),
              DropdownMenuItem(value: '', child: Text(tr('Autre', 'Other'))),
            ],
            onChanged: (value) => update(() => selected = value),
            validator: (v) => v == null ? tr('Choisissez un article', 'Choose an item') : null,
          ),
          if (selected == '')
            TextFormField(
              decoration: InputDecoration(labelText: tr('Nom du matériel', 'Item name')),
              maxLength: 100,
              onChanged: (v) => custom = v.trim(),
              validator: (_) => custom.isEmpty ? tr('Nom requis', 'Name required') : null,
            ),
          TextFormField(
            key: const ValueKey('equipmentQuantity'),
            initialValue: '1',
            decoration: InputDecoration(labelText: tr('Quantité', 'Quantity')),
            keyboardType: TextInputType.number,
            onChanged: (v) => qty = int.tryParse(v.trim(), radix: 10) ?? 0,
            validator: (_) => qty < 1 ? tr('Quantité invalide', 'Invalid quantity') : null,
          ),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Annuler', 'Cancel'))),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, true);
            },
            child: Text(tr('Envoyer la demande', 'Send request')),
          ),
        ],
      )),
    );
    if (send != true) return;
    await app.requestEquipment(selected == '' ? custom : selected!, qty);
    if (context.mounted) {
      toast(context, app.online
          ? tr('Demande de matériel enregistrée', 'Equipment request recorded')
          : tr('Demande gardée, envoyée au retour du réseau', 'Request saved, sent when the network returns'));
    }
  }

  Future<void> _report(BuildContext context, Equipment e) async {
    final app = AppScope.read(context);
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Signaler : ${e.name}', 'Report: ${trv(e.name)}')),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(hintText: tr('Ex. : la balance affiche un écart', 'E.g. the scale shows a discrepancy')),
          maxLines: 3,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler', 'Cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Signaler', 'Report'))),
        ],
      ),
    );
    if (ok == true) {
      await app.reportEquipment(e, ctrl.text);
      if (context.mounted) toast(context, tr('Signalement transmis au dashboard', 'Report sent to the dashboard'));
    }
  }

  Widget _row(BuildContext context, Equipment e) {
    final app = AppScope.read(context);
    final Widget status;
    if (e.kind == EquipmentKind.fixed) {
      status = e.ok
          ? const StatusChip('OK', tone: ChipTone.green)
          : StatusChip(tr('Signalé', 'Reported'), tone: ChipTone.red);
    } else {
      status = e.low ? StatusChip(tr('Bas', 'Low'), tone: ChipTone.red) : const SizedBox.shrink();
    }
    return InkWell(
      onLongPress: () => _report(context, e),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(children: [
          IconBubble(equipmentIcon(e.icon)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(trv(e.name), style: const TextStyle(fontWeight: FontWeight.w500)),
              Text(trv(e.detail), style: const TextStyle(color: BE.muted, fontSize: 12.5)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${e.quantity}',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w500, color: e.low ? BE.red : BE.text)),
            status,
          ]),
          if (e.kind == EquipmentKind.accessory)
            IconButton(
              tooltip: tr('Vendre 1', 'Sell 1'),
              onPressed: e.quantity > 0
                  ? () async {
                      await app.sellAccessory(e);
                      if (context.mounted) toast(context, tr('1 × ${e.name} vendu', '1 × ${trv(e.name)} sold'));
                    }
                  : null,
              icon: const Icon(Icons.remove_shopping_cart_outlined, size: 20),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final fixed = app.equipment.where((e) => e.kind == EquipmentKind.fixed).toList();
    final acc = app.equipment.where((e) => e.kind == EquipmentKind.accessory).toList();
    Widget group(List<Equipment> l) => BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          child: Column(children: [
            for (var i = 0; i < l.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: BE.border),
              _row(context, l[i]),
            ],
          ]),
        );
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text(tr('Équipement du point de vente', 'Point of sale equipment'), style: const TextStyle(color: BE.muted)),
      const SizedBox(height: 6),
      group(fixed),
      const SizedBox(height: 16),
      Text(tr('Accessoires à vendre', 'Accessories for sale'), style: const TextStyle(color: BE.muted)),
      const SizedBox(height: 6),
      group(acc),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: () => _requestEquipment(context),
        icon: const Icon(Icons.add_shopping_cart),
        label: Text(tr('Demander du matériel', 'Request equipment')),
      ),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: () async {
          final e = await showModalBottomSheet<Equipment>(
            context: context,
            showDragHandle: true,
            builder: (ctx) => ListView(shrinkWrap: true, children: [
              for (final e in app.equipment)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  leading: Icon(equipmentIcon(e.icon)),
                  title: Text(trv(e.name)),
                  onTap: () => Navigator.pop(ctx, e),
                ),
            ]),
          );
          if (e != null && context.mounted) await _report(context, e);
        },
        icon: const Icon(Icons.report_problem_outlined),
        label: Text(tr('Signaler un matériel défaillant', 'Report faulty equipment')),
      ),
      const SizedBox(height: 8),
      Text(tr('Appui long sur une ligne pour la signaler.', 'Long-press a line to report it.'),
          textAlign: TextAlign.center, style: const TextStyle(color: BE.muted, fontSize: 12)),
    ]);
  }
}

/// Réception d'un réassort : chaque bouteille reçue est scannée.
class RestockScreen extends StatelessWidget {
  const RestockScreen({super.key});

  Future<void> _scan(BuildContext context) async {
    final app = AppScope.read(context);
    final code = await ScannerScreen.open(
      context,
      title: tr('Réception du réassort', 'Restock reception'),
      hint: tr('Scannez chaque bouteille pleine reçue du dépôt', 'Scan each full bottle received from the depot'),
      validator: (c) {
        final r = app.restock;
        if (r == null) return tr('Aucun réassort en cours.', 'No restock in progress.');
        if (!r.expected.contains(c)) return tr('Bouteille absente du bon ${r.ref}.', 'Bottle not on note ${r.ref}.');
        if (r.scanned.contains(c)) return tr('Déjà scannée.', 'Already scanned.');
        return null;
      },
    );
    if (code == null) return;
    app.scanRestockBottle(code);
    final r = app.restock;
    if (r != null && r.scanned.length < r.expected.length && context.mounted) {
      await _scan(context); // enchaîne les scans
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final r = app.restock;
    if (r == null) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('Réception du réassort', 'Restock reception'))),
        body: Center(child: Text(tr('Aucun réassort en cours.', 'No restock in progress.'))),
      );
    }
    final done = r.scanned.length;
    final total = r.expected.length;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Réception du réassort', 'Restock reception'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        const OfflineBanner(),
        BeCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const IconBubble(Icons.local_shipping_outlined),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${r.from} → ${app.site.name}', style: const TextStyle(fontWeight: FontWeight.w500)),
                  Text(tr('Bon ${r.ref} · ${r.driver}', 'Note ${r.ref} · ${r.driver}'), style: const TextStyle(color: BE.muted, fontSize: 12.5)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('$done', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w500)),
              Text(' / $total', style: const TextStyle(fontSize: 18, color: BE.faint)),
              const Spacer(),
              StatusChip(tr('${r.format.label} pleines', '${r.format.label} full')),
            ]),
            const SizedBox(height: 8),
            ThinBar(done / total),
          ]),
        ),
        const SizedBox(height: 10),
        BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Column(children: [
            for (final c in r.expected)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  r.scanned.contains(c)
                      ? const IconBubble(Icons.check, size: 26, bg: BE.greenLight, fg: BE.green)
                      : const IconBubble(Icons.circle_outlined, size: 26, bg: Color(0xFFF1F3F6), fg: BE.faint),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(c,
                          style: TextStyle(color: r.scanned.contains(c) ? BE.text : BE.faint))),
                  Text(r.scanned.contains(c) ? tr('reçue', 'received') : tr('à scanner', 'to scan'),
                      style: const TextStyle(color: BE.muted, fontSize: 12)),
                ]),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        BeCard(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            const Icon(Icons.autorenew, color: BE.blue),
            const SizedBox(width: 10),
            Expanded(
                child: Text(tr('${app.stock.empty(r.format)} vides repartent avec le tricycle à la clôture', '${app.stock.empty(r.format)} empties leave with the tricycle at closing'))),
          ]),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: done < total ? () => _scan(context) : null,
          icon: const Icon(Icons.qr_code_scanner),
          label: Text(done == 0 ? tr('Commencer le scan', 'Start scanning') : tr('Continuer le scan', 'Continue scanning')),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: done == 0
              ? null
              : () async {
                  if (done < total) {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(tr('Réception incomplète', 'Incomplete reception')),
                        content: Text(tr('${total - done} bouteille(s) manquante(s). Elles seront signalées au dashboard.', '${total - done} bottle(s) missing. They will be reported to the dashboard.')),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler', 'Cancel'))),
                          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Clôturer', 'Close'))),
                        ],
                      ),
                    );
                    if (ok != true) return;
                  }
                  await app.closeRestock();
                  if (context.mounted) {
                    toast(context, tr('Réassort réceptionné · stock mis à jour', 'Restock received · stock updated'));
                    Navigator.pop(context);
                  }
                },
          child: Text(tr('Clôturer la réception', 'Close reception')),
        ),
      ]),
    );
  }
}
