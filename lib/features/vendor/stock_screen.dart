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
          title: const Text('Mon stock'),
          automaticallyImplyLeading: false,
          bottom: const TabBar(tabs: [Tab(text: 'Bouteilles'), Tab(text: 'Matériel')]),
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
            const Text('Demander un réassort', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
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
              const Text('Quantité', style: TextStyle(fontSize: 15)),
              const Spacer(),
              IconButton(
                  onPressed: qty > 5 ? () => set(() => qty -= 5) : null,
                  icon: const Icon(Icons.remove_circle_outline)),
              Text('$qty', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
              IconButton(onPressed: () => set(() => qty += 5), icon: const Icon(Icons.add_circle_outline)),
            ]),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Envoyer la demande')),
          ]),
        ),
      ),
    );
    if (ok == true) {
      await app.requestRestock(format, qty);
      if (context.mounted) {
        toast(context, app.online ? 'Demande envoyée au dépôt' : 'Demande gardée, envoyée au retour du réseau');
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
                  ? const StatusChip('Sous le seuil', tone: ChipTone.red)
                  : const StatusChip('Correct', tone: ChipTone.green),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              _num('Pleines', st.full(f), st.low(f) ? BE.red : BE.text),
              _num('Vides', st.empty(f), BE.text),
              _num('Capacité', st.capacity(f), BE.faint),
              _num('Seuil', st.threshold(f), BE.faint),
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
                const Text('Réassort en route', style: TextStyle(fontWeight: FontWeight.w500)),
                Text('${r.from} · ${r.expected.length} × ${r.format.label} · bon ${r.ref}',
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
            label: const Text('Réceptionner'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton(onPressed: () => _request(context), child: const Text('Demander')),
        ),
      ]),
      const SizedBox(height: 12),
      const Text('Le stock est aussi visible au dashboard et sur la carte des dépôts.',
          textAlign: TextAlign.center, style: TextStyle(color: BE.muted, fontSize: 12.5)),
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

  Future<void> _report(BuildContext context, Equipment e) async {
    final app = AppScope.read(context);
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Signaler : ${e.name}'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'Ex. : la balance affiche un écart'),
          maxLines: 3,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Signaler')),
        ],
      ),
    );
    if (ok == true) {
      await app.reportEquipment(e, ctrl.text);
      if (context.mounted) toast(context, 'Signalement transmis au dashboard');
    }
  }

  Widget _row(BuildContext context, Equipment e) {
    final app = AppScope.read(context);
    final Widget status;
    if (e.kind == EquipmentKind.fixed) {
      status = e.ok
          ? const StatusChip('OK', tone: ChipTone.green)
          : const StatusChip('Signalé', tone: ChipTone.red);
    } else {
      status = e.low ? const StatusChip('Bas', tone: ChipTone.red) : const SizedBox.shrink();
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
              Text(e.name, style: const TextStyle(fontWeight: FontWeight.w500)),
              Text(e.detail, style: const TextStyle(color: BE.muted, fontSize: 12.5)),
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
              tooltip: 'Vendre 1',
              onPressed: e.quantity > 0
                  ? () async {
                      await app.sellAccessory(e);
                      if (context.mounted) toast(context, '1 × ${e.name} vendu');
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
      const Text('Équipement du point de vente', style: TextStyle(color: BE.muted)),
      const SizedBox(height: 6),
      group(fixed),
      const SizedBox(height: 16),
      const Text('Accessoires à vendre', style: TextStyle(color: BE.muted)),
      const SizedBox(height: 6),
      group(acc),
      const SizedBox(height: 16),
      OutlinedButton.icon(
        onPressed: () async {
          final e = await showModalBottomSheet<Equipment>(
            context: context,
            showDragHandle: true,
            builder: (ctx) => ListView(shrinkWrap: true, children: [
              for (final e in app.equipment)
                ListTile(
                  leading: Icon(equipmentIcon(e.icon)),
                  title: Text(e.name),
                  onTap: () => Navigator.pop(ctx, e),
                ),
            ]),
          );
          if (e != null && context.mounted) await _report(context, e);
        },
        icon: const Icon(Icons.report_problem_outlined),
        label: const Text('Signaler un matériel défaillant'),
      ),
      const SizedBox(height: 8),
      const Text('Appui long sur une ligne pour la signaler.',
          textAlign: TextAlign.center, style: TextStyle(color: BE.muted, fontSize: 12)),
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
      title: 'Réception du réassort',
      hint: 'Scannez chaque bouteille pleine reçue du dépôt',
      validator: (c) {
        final r = app.restock;
        if (r == null) return 'Aucun réassort en cours.';
        if (!r.expected.contains(c)) return 'Bouteille absente du bon ${r.ref}.';
        if (r.scanned.contains(c)) return 'Déjà scannée.';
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
        appBar: AppBar(title: const Text('Réception du réassort')),
        body: const Center(child: Text('Aucun réassort en cours.')),
      );
    }
    final done = r.scanned.length;
    final total = r.expected.length;
    return Scaffold(
      appBar: AppBar(title: const Text('Réception du réassort')),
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
                  Text('Bon ${r.ref} · ${r.driver}', style: const TextStyle(color: BE.muted, fontSize: 12.5)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('$done', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w500)),
              Text(' / $total', style: const TextStyle(fontSize: 18, color: BE.faint)),
              const Spacer(),
              StatusChip('${r.format.label} pleines'),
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
                  Text(r.scanned.contains(c) ? 'reçue' : 'à scanner',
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
                child: Text('${app.stock.empty(r.format)} vides repartent avec le tricycle à la clôture')),
          ]),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: done < total ? () => _scan(context) : null,
          icon: const Icon(Icons.qr_code_scanner),
          label: Text(done == 0 ? 'Commencer le scan' : 'Continuer le scan'),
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
                        title: const Text('Réception incomplète'),
                        content: Text('${total - done} bouteille(s) manquante(s). Elles seront signalées au dashboard.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clôturer')),
                        ],
                      ),
                    );
                    if (ok != true) return;
                  }
                  await app.closeRestock();
                  if (context.mounted) {
                    toast(context, 'Réassort réceptionné · stock mis à jour');
                    Navigator.pop(context);
                  }
                },
          child: const Text('Clôturer la réception'),
        ),
      ]),
    );
  }
}
