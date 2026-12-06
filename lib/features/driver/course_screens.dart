import 'package:flutter/material.dart';

import '../../common/chat_screen.dart';
import '../../common/city_map.dart';
import '../../common/order_type_chip.dart';
import '../../common/scanner_screen.dart';
import '../../common/ticket_screen.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../data/ticket.dart';
import '../../state/app_state.dart';

/// Fiche de la course : le client, son repère, ses consignes, le montant.
class CourseDetailScreen extends StatelessWidget {
  const CourseDetailScreen({super.key, required this.course});
  final Course course;

  Future<void> _scanAndGo(BuildContext context) async {
    final app = AppScope.read(context);
    if (course.bottleCode == null) {
      final code = await ScannerScreen.open(context,
          title: 'Scan au dépôt',
          hint: 'Scannez la bouteille ${course.format.label} pour ${course.clientName}',
          validator: (c) {
            final f = formatFromCode(c);
            if (f == null) return 'Ce QR n\'est pas une collerette blue energy.';
            if (f != course.format) return 'La course demande une ${course.format.label}.';
            return null;
          });
      if (code == null || !context.mounted) return;
      app.courseBottleScanned(course, code);
    } else {
      app.courseBottleScanned(course, course.bottleCode!);
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EnRouteScreen(course: course)));
  }

  Future<void> _fail(BuildContext context) async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListView(shrinkWrap: true, children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('Motif d\'échec', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
        ),
        for (final r in ['Client absent', 'Adresse introuvable', 'Client injoignable', 'Refus du client', 'Autre'])
          ListTile(title: Text(r), onTap: () => Navigator.pop(ctx, r)),
      ]),
    );
    if (reason == null || !context.mounted) return;
    AppScope.read(context).failCourse(course, reason);
    toast(context, 'Course renvoyée au dispatch · relance automatique');
    Navigator.pop(context);
  }

  /// Livraison de matériel : pas de bouteille à scanner ni à peser, on remet la pièce au client.
  Future<void> _handOverEquipment(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Matériel remis ?'),
        content: Text('${course.type.what(course.format)} remis à ${course.clientName}. '
            '${gnf(course.amount, withUnit: true)} · ${course.payment.label}.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Pas encore')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Oui, remis')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await AppScope.read(context).deliverEquipment(course);
    if (!context.mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    AppScope.of(context);
    final c = course;
    final done = c.status == 'done' || c.status == 'failed';
    return Scaffold(
      body: Stack(children: [
        const CityMap(route: true, height: 330),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: RoundIconButton(Icons.arrow_back, onTap: () => Navigator.pop(context)),
          ),
        ),
        DraggableScrollableSheet(
          initialChildSize: .66,
          minChildSize: .6,
          maxChildSize: .95,
          builder: (context, scroll) => Container(
            decoration: const BoxDecoration(
              color: BE.bg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 10, 16, 24), children: [
              Center(
                child: Container(
                    width: 40, height: 4, decoration: BoxDecoration(color: BE.border, borderRadius: BorderRadius.circular(2))),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: Text('Créneau : ${c.slot}',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
                ),
                if (!done)
                  PopupMenuButton<String>(
                    onSelected: (_) => _fail(context),
                    itemBuilder: (_) => const [PopupMenuItem(value: 'fail', child: Text('Signaler un échec'))],
                  ),
              ]),
              const SizedBox(height: 6),
              Align(alignment: Alignment.centerLeft, child: OrderTypeChip(c.type)),
              const SizedBox(height: 8),
              Row(children: [
                Avatar(c.clientName, size: 44),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.clientName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                    Text('Client depuis ${c.clientSince} · ${c.clientOrders} commandes',
                        style: const TextStyle(color: BE.muted, fontSize: 12.5)),
                  ]),
                ),
                RoundIconButton(Icons.chat_bubble_outline,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => ChatScreen(
                            title: c.clientName,
                            subtitle: 'Commande ${c.ref} · numéros masqués',
                            initial: MockData.driverChat.map((m) => ChatMessage(m.text, mine: !m.mine, time: m.time)).toList())))),
                const SizedBox(width: 8),
                Material(
                  color: BE.blue,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => toast(context, 'Appel masqué vers ${c.clientName}…'),
                    child: const SizedBox(width: 40, height: 40, child: Icon(Icons.call, color: Colors.white, size: 19)),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.place_outlined, color: BE.blue, size: 20),
                const SizedBox(width: 6),
                Expanded(child: Text('${c.area} · ${c.landmark}')),
              ]),
              if (c.note.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFFFF8EC), borderRadius: BorderRadius.circular(12)),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.sticky_note_2_outlined, color: BE.orange, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text('« ${c.note} »', style: const TextStyle(color: Color(0xFF8A5300)))),
                  ]),
                ),
              ],
              const SizedBox(height: 10),
              BeCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Column(children: [
                  KeyValue('Type', c.type.label),
                  if (c.type.isGas)
                    KeyValue('Bouteille', '${c.format.label} · échange')
                  else
                    KeyValue('Matériel à remplacer', c.type.what(c.format)),
                  if (c.bottleCode != null) KeyValue('Référence', c.bottleCode!),
                  KeyValue('Montant', gnf(c.amount, withUnit: true)),
                  KeyValue('Paiement', '${c.payment.label} à la livraison'),
                ]),
              ),
              const SizedBox(height: 14),
              if (!done)
                Row(children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(100, 50)),
                    onPressed: () => toast(context, 'Appel du dispatch…'),
                    child: const Text('Dispatch'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: c.type.isEquipment
                        ? FilledButton(
                            onPressed: () => _handOverEquipment(context),
                            child: const Text('Remettre le matériel'),
                          )
                        : FilledButton(
                            onPressed: () => _scanAndGo(context),
                            child: Text(c.bottleCode == null ? 'Scanner la bouteille et partir' : 'Partir'),
                          ),
                  ),
                ]),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// En route : itinéraire, heure d'arrivée, glisser pour signaler l'arrivée.
class EnRouteScreen extends StatelessWidget {
  const EnRouteScreen({super.key, required this.course});
  final Course course;

  @override
  Widget build(BuildContext context) {
    final c = course;
    final eta = DateTime.now().add(const Duration(minutes: 6));
    return Scaffold(
      body: Column(children: [
        Expanded(
          child: Stack(children: [
            const Positioned.fill(child: CityMap(route: true, height: double.infinity)),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(color: BE.dark, borderRadius: BorderRadius.circular(16)),
                    child: const Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.turn_right, color: Colors.white, size: 28),
                      SizedBox(width: 8),
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('300 m', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
                        Text('à droite, après la mosquée', style: TextStyle(color: Color(0xFFC9D0DA), fontSize: 12)),
                      ]),
                    ]),
                  ),
                  const Spacer(),
                  RoundIconButton(Icons.close, onTap: () => Navigator.pop(context)),
                ]),
              ),
            ),
          ]),
        ),
        Container(
          color: BE.bg,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                _metric('1,4 km', 'distance'),
                _metric('6 min', 'restantes'),
                _metric(hhmm(eta), 'arrivée', end: true),
              ]),
              const SizedBox(height: 12),
              const ThinBar(.7, height: 5),
              const SizedBox(height: 14),
              Row(children: [
                Avatar(c.clientName, size: 40),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(c.clientName, style: const TextStyle(fontWeight: FontWeight.w500)),
                    Text('${c.ref} · ${c.format.label}', style: const TextStyle(color: BE.muted, fontSize: 12.5)),
                  ]),
                ),
                StatusChip(c.slot, tone: ChipTone.dark),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.place_outlined, size: 16, color: BE.blue),
                const SizedBox(width: 4),
                Expanded(child: Text(c.landmark, style: const TextStyle(color: BE.muted, fontSize: 12.5))),
              ]),
              const SizedBox(height: 14),
              SlideToConfirm(
                label: 'Glisser : je suis arrivé',
                onConfirmed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute(builder: (_) => DeliveryFlowScreen(course: c))),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _metric(String v, String l, {bool end = false}) => Expanded(
        child: Column(crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
          Text(v, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w500)),
          Text(l, style: const TextStyle(color: BE.muted, fontSize: 12)),
        ]),
      );
}

/// Chez le client : pesée (obligatoire), contrôle sécurité, encaissement,
/// reçu, reprise du vide. La livraison ne peut pas être clôturée sans poids.
class DeliveryFlowScreen extends StatefulWidget {
  const DeliveryFlowScreen({super.key, required this.course});
  final Course course;
  @override
  State<DeliveryFlowScreen> createState() => _DeliveryFlowScreenState();
}

class _DeliveryFlowScreenState extends State<DeliveryFlowScreen> {
  int _step = 3; // 3 pesée, 4 contrôle et caisse, 7 terminée
  String _weight = '';
  bool _paid = false;
  String? _empty;

  Course get c => widget.course;

  double? get _w => double.tryParse(_weight.replaceAll(',', '.'));

  void _key(String k) {
    setState(() {
      if (k == '⌫') {
        if (_weight.isNotEmpty) _weight = _weight.substring(0, _weight.length - 1);
      } else if (k == ',') {
        if (!_weight.contains(',') && _weight.isNotEmpty) _weight += ',';
      } else if (_weight.length < 5) {
        _weight += k;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_step == 3
            ? 'Étape 3 sur 7'
            : _step == 4
                ? 'Étapes 4 à 6 sur 7'
                : 'Livraison terminée'),
        titleTextStyle: const TextStyle(color: BE.muted, fontSize: 14),
        centerTitle: false,
        automaticallyImplyLeading: _step != 7,
        leading: _step == 4 ? IconButton(onPressed: () => setState(() => _step = 3), icon: const Icon(Icons.arrow_back)) : null,
      ),
      body: SafeArea(
        child: switch (_step) {
          3 => _weighing(),
          4 => _control(),
          _ => _done(),
        },
      ),
    );
  }

  Widget _progressHeader() => Column(children: [
        Row(children: [
          for (var i = 1; i <= 7; i++)
            Expanded(
              child: Container(
                height: 5,
                margin: const EdgeInsets.symmetric(horizontal: 2),
                decoration: BoxDecoration(
                  color: i <= (_step == 3 ? 3 : 5) ? BE.blue : const Color(0xFFE3E7EE),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Avatar(c.clientName, size: 40),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Chez ${c.clientName}', style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 15)),
              Text('${c.ref} · bouteille ${c.bottleCode ?? '—'}',
                  style: const TextStyle(color: BE.muted, fontSize: 12.5)),
            ]),
          ),
        ]),
      ]);

  // ÉTAPE 3 — Pesée devant le client
  Widget _weighing() {
    final w = _w;
    final target = c.format.weight;
    final conform = w != null && (w - target).abs() <= 0.1;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
      _progressHeader(),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(color: BE.dark, borderRadius: BorderRadius.circular(22)),
        child: Column(children: [
          const Text('Pesez la bouteille devant le client', style: TextStyle(color: Color(0xFFC9D0DA))),
          const SizedBox(height: 4),
          Row(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(_weight.isEmpty ? '—' : _weight,
                style: const TextStyle(color: Colors.white, fontSize: 64, fontWeight: FontWeight.w500, height: 1.05)),
            const Padding(
              padding: EdgeInsets.only(bottom: 10, left: 6),
              child: Text('kg', style: TextStyle(color: Color(0xFF8FB4F5), fontSize: 24)),
            ),
          ]),
          const SizedBox(height: 8),
          if (w != null)
            StatusChip(conform ? 'Conforme au poids annoncé' : 'Écart avec ${kg(target)} annoncés',
                tone: conform ? ChipTone.green : ChipTone.orange, icon: conform ? Icons.check : Icons.warning_amber),
        ]),
      ),
      const SizedBox(height: 14),
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 2.3,
        children: [
          for (final k in ['1', '2', '3', '4', '5', '6', '7', '8', '9', ',', '0', '⌫'])
            Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _key(k),
                child: Center(child: Text(k, style: const TextStyle(fontSize: 22))),
              ),
            ),
        ],
      ),
      const SizedBox(height: 10),
      const Text('La livraison ne peut pas être clôturée sans le poids.',
          textAlign: TextAlign.center, style: TextStyle(color: BE.muted, fontSize: 12.5)),
      const SizedBox(height: 12),
      FilledButton(
        // Blocage volontaire : impossible de continuer sans poids saisi.
        onPressed: w == null || w <= 0
            ? null
            : () {
                AppScope.read(context).courseWeighed(c, w);
                setState(() => _step = 4);
              },
        child: const Text('Valider la pesée'),
      ),
    ]);
  }

  // ÉTAPES 4 à 6 — Contrôle sécurité, encaissement, reçu
  Widget _control() {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
      _progressHeader(),
      const SizedBox(height: 14),
      BeCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Contrôle sécurité, avec le client', style: TextStyle(color: BE.muted)),
          for (final item in c.safety.keys)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                Expanded(child: Text(item, style: const TextStyle(fontSize: 16))),
                GestureDetector(
                  onTap: () => setState(() => c.safety[item] = !(c.safety[item] ?? true)),
                  child: (c.safety[item] ?? true)
                      ? const StatusChip('Bon état', tone: ChipTone.green)
                      : const StatusChip('À remplacer', tone: ChipTone.dark),
                ),
              ]),
            ),
          if (c.safety.values.any((ok) => !ok)) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: BE.bg, borderRadius: BorderRadius.circular(10)),
              child: const Text('Remplacement proposé sur place. Le refus du client est noté sur le reçu.',
                  style: TextStyle(color: BE.muted, fontSize: 12.5)),
            ),
          ],
        ]),
      ),
      const SizedBox(height: 10),
      BeCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(children: [
          KeyValue('Bouteille', '${kg(c.weight ?? 0)} pesée'),
          KeyValue('Montant', gnf(c.amount, withUnit: true), bold: true),
          KeyValue('Paiement', c.payment.label),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _paid,
            onChanged: (v) => setState(() => _paid = v ?? false),
            title: Text(c.payment == PaymentMethod.cash ? 'Espèces reçues' : 'Paiement mobile reçu'),
          ),
        ]),
      ),
      const SizedBox(height: 18),
      SlideToConfirm(
        label: 'Glisser pour envoyer le reçu',
        enabled: _paid,
        onConfirmed: () => setState(() => _step = 7),
      ),
      if (!_paid)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('Confirmez l\'encaissement pour envoyer le reçu.',
              textAlign: TextAlign.center, style: TextStyle(color: BE.muted, fontSize: 12.5)),
        ),
    ]);
  }

  // ÉTAPE 7 — Reprise du vide et clôture
  Widget _done() {
    final app = AppScope.of(context);
    final next = app.nextCourse(c);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
      const SizedBox(height: 10),
      const Center(child: IconBubble(Icons.check, size: 70, bg: BE.green, fg: Colors.white)),
      const SizedBox(height: 12),
      const Center(child: Text('Livraison terminée', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500))),
      const SizedBox(height: 4),
      Text('Reçu envoyé par WhatsApp à ${hhmm(DateTime.now())}, avec ${kg(c.weight ?? 0)} et la référence ${c.bottleCode ?? ''}.',
          textAlign: TextAlign.center, style: const TextStyle(color: BE.muted)),
      const SizedBox(height: 18),
      const Text('Reprendre la bouteille vide · étape 7', style: TextStyle(color: BE.muted)),
      const SizedBox(height: 6),
      BeCard(
        onTap: _empty != null
            ? null
            : () async {
                final code = await ScannerScreen.open(context,
                    title: 'Reprise du vide',
                    hint: 'Scannez la bouteille vide du client',
                    validator: (v) => formatFromCode(v) == null ? 'Ce QR n\'est pas une collerette blue energy.' : null);
                if (code != null && mounted) setState(() => _empty = code);
              },
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          const Icon(Icons.qr_code_scanner, color: BE.blue),
          const SizedBox(width: 10),
          Expanded(child: Text(_empty == null ? 'Scanner le vide' : 'Vide $_empty scannée')),
          if (_empty != null) const StatusChip('OK', tone: ChipTone.green),
        ]),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => TicketScreen.open(
            context, TicketData.fromCourse(c, driverName: app.session?.name, emptyCode: _empty)),
        icon: const Icon(Icons.receipt_long_outlined),
        label: const Text('Voir et imprimer le ticket'),
      ),
      const SizedBox(height: 10),
      FilledButton(
        onPressed: _empty == null
            ? null
            : () async {
                await app.closeCourse(c, emptyCode: _empty);
                if (!mounted) return;
                if (next != null) {
                  Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => CourseDetailScreen(course: next)));
                } else {
                  Navigator.of(context).pop();
                }
              },
        child: Text(next == null ? 'Clôturer la livraison' : 'Clôturer · course suivante'),
      ),
      if (next != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: BE.dark, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Prochaine course', style: TextStyle(color: Color(0xFFAEB6C2), fontSize: 12)),
                Text('${next.clientName} · ${next.area} · ${next.format.label}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500)),
              ]),
            ),
            const IconBubble(Icons.chevron_right, bg: BE.blue, fg: Colors.white),
          ]),
        ),
      ],
    ]);
  }
}
