import '../../core/animations.dart';
import '../../core/contact.dart';
import '../../core/i18n.dart';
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
          title: tr('Scan au dépôt', 'Depot scan'),
          hint: tr('Scannez la bouteille ${course.format.label} pour ${course.clientName}', 'Scan the ${course.format.label} bottle for ${course.clientName}'),
          validator: (c) {
            final f = formatFromCode(c);
            if (f == null) return tr('Ce QR n\'est pas une collerette blue energy.', 'This QR code is not a blue energy collar.');
            if (f != course.format) return tr('La course demande une ${course.format.label}.', 'The run requires a ${course.format.label}.');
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
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(tr('Motif d\'échec', 'Reason for failure'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
        ),
        for (final r in ['Client absent', 'Adresse introuvable', 'Client injoignable', 'Refus du client', 'Autre'])
          ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 24), title: Text(trv(r)), onTap: () => Navigator.pop(ctx, r)),
      ]),
    );
    if (reason == null || !context.mounted) return;
    AppScope.read(context).failCourse(course, reason);
    toast(context, tr('Course renvoyée au dispatch · relance automatique', 'Run sent back to dispatch · automatic retry'));
    Navigator.pop(context);
  }

  /// Livraison de matériel : pas de bouteille à scanner ni à peser, on remet la pièce au client.
  Future<void> _handOverEquipment(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Matériel remis ?', 'Equipment handed over?')),
        content: Text(tr('${course.type.what(course.format)} remis à ${course.clientName}. '
            '${gnf(course.amount, withUnit: true)} · ${course.payment.label}.', '${course.type.what(course.format)} handed to ${course.clientName}. ${gnf(course.amount, withUnit: true)} · ${course.payment.label}.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Pas encore', 'Not yet'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Oui, remis', 'Yes, handed over'))),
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
                  child: Text(tr('Créneau : ${c.slot}', 'Time slot: ${trv(c.slot)}'),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
                ),
                if (!done)
                  PopupMenuButton<String>(
                    onSelected: (_) => _fail(context),
                    itemBuilder: (_) => [PopupMenuItem(value: 'fail', child: Text(tr('Signaler un échec', 'Report a failure')))],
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
                    Text(tr('Client depuis ${c.clientSince} · ${c.clientOrders} commandes', 'Customer for ${trv(c.clientSince)} · ${c.clientOrders} orders'),
                        style: const TextStyle(color: BE.muted, fontSize: 12.5)),
                  ]),
                ),
                RoundIconButton(Icons.chat_bubble_outline,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => ChatScreen(
                            title: c.clientName,
                            thread: 'order:${c.ref}',
                            subtitle: tr('Commande ${c.ref} · numéros masqués', 'Order ${c.ref} · numbers hidden'),
                            initial: MockData.driverChat.map((m) => ChatMessage(m.text, mine: !m.mine, time: m.time)).toList())))),
              ]),
              const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.place_outlined, color: BE.blue, size: 20),
                const SizedBox(width: 6),
                Expanded(child: Text('${c.area} · ${trv(c.landmark)}')),
              ]),
              if (c.lat != null && c.lng != null && !done)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => openDirections(context, c.lat!, c.lng!),
                    icon: const Icon(Icons.directions_outlined, size: 18),
                    label: Text(tr('Itinéraire', 'Directions')),
                  ),
                ),
              if (c.note.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFFFF8EC), borderRadius: BorderRadius.circular(12)),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.sticky_note_2_outlined, color: BE.orange, size: 18),
                    const SizedBox(width: 8),
                    Expanded(child: Text('« ${trv(c.note)} »', style: const TextStyle(color: Color(0xFF8A5300)))),
                  ]),
                ),
              ],
              const SizedBox(height: 10),
              BeCard(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Column(children: [
                  KeyValue('Type', c.type.label),
                  if (c.type.isGas)
                    KeyValue(tr('Bouteille', 'Bottle'), tr('${c.format.label} · échange', '${c.format.label} · exchange'))
                  else
                    KeyValue(tr('Matériel à remplacer', 'Equipment to replace'), c.type.what(c.format)),
                  if (c.bottleCode != null) KeyValue(tr('Référence', 'Reference'), c.bottleCode!),
                  KeyValue(tr('Montant', 'Amount'), gnf(c.amount, withUnit: true)),
                  KeyValue(tr('Paiement', 'Payment'), tr('${c.payment.label} à la livraison', '${c.payment.label} on delivery')),
                ]),
              ),
              const SizedBox(height: 14),
              if (!done)
                Row(children: [
                  if (canCallSupport) ...[
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(100, 50)),
                      onPressed: () => callSupport(context),
                      child: Text(tr('Dispatch', 'Dispatch')),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: c.type.isEquipment
                        ? FilledButton(
                            onPressed: () => _handOverEquipment(context),
                            child: Text(tr('Remettre le matériel', 'Hand over equipment')),
                          )
                        : FilledButton(
                            onPressed: () => _scanAndGo(context),
                            child: Text(c.bottleCode == null ? tr('Scanner la bouteille et partir', 'Scan the bottle and leave') : tr('Partir', 'Leave')),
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
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.turn_right, color: Colors.white, size: 28),
                      const SizedBox(width: 8),
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('300 m', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
                        Text(tr('à droite, après la mosquée', 'turn right, after the mosque'), style: const TextStyle(color: Color(0xFFC9D0DA), fontSize: 12)),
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
                _metric(tr('1,4 km', '1.4 km'), tr('distance', 'distance')),
                _metric('6 min', tr('restantes', 'remaining')),
                _metric(hhmm(eta), tr('arrivée', 'arrival'), end: true),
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
                StatusChip(trv(c.slot), tone: ChipTone.dark),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                const Icon(Icons.place_outlined, size: 16, color: BE.blue),
                const SizedBox(width: 4),
                Expanded(child: Text(trv(c.landmark), style: const TextStyle(color: BE.muted, fontSize: 12.5))),
              ]),
              const SizedBox(height: 14),
              SlideToConfirm(
                label: tr('Glisser : je suis arrivé', 'Slide: I have arrived'),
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
            ? tr('Étape 3 sur 7', 'Step 3 of 7')
            : _step == 4
                ? tr('Étapes 4 à 6 sur 7', 'Steps 4 to 6 of 7')
                : tr('Livraison terminée', 'Delivery complete')),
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
              Text(tr('Chez ${c.clientName}', 'At ${c.clientName}’s'), style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 15)),
              Text(tr('${c.ref} · bouteille ${c.bottleCode ?? '—'}', '${c.ref} · bottle ${c.bottleCode ?? '—'}'),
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
          Text(tr('Pesez la bouteille devant le client', 'Weigh the bottle in front of the customer'), style: const TextStyle(color: Color(0xFFC9D0DA))),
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
            StatusChip(conform ? tr('Conforme au poids annoncé', 'Matches the stated weight') : tr('Écart avec ${kg(target)} annoncés', 'Differs from the stated ${kg(target)}'),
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
      Text(tr('La livraison ne peut pas être clôturée sans le poids.', 'The delivery cannot be closed without the weight.'),
          textAlign: TextAlign.center, style: const TextStyle(color: BE.muted, fontSize: 12.5)),
      const SizedBox(height: 12),
      FilledButton(
        // Blocage volontaire : impossible de continuer sans poids saisi.
        onPressed: w == null || w <= 0
            ? null
            : () {
                AppScope.read(context).courseWeighed(c, w);
                setState(() => _step = 4);
              },
        child: Text(tr('Valider la pesée', 'Confirm weight')),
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
          Text(tr('Contrôle sécurité, avec le client', 'Safety check, with the customer'), style: const TextStyle(color: BE.muted)),
          for (final item in c.safety.keys)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(children: [
                Expanded(child: Text(trv(item), style: const TextStyle(fontSize: 16))),
                GestureDetector(
                  onTap: () => setState(() => c.safety[item] = !(c.safety[item] ?? true)),
                  child: (c.safety[item] ?? true)
                      ? StatusChip(tr('Bon état', 'Good condition'), tone: ChipTone.green)
                      : StatusChip(tr('À remplacer', 'To replace'), tone: ChipTone.dark),
                ),
              ]),
            ),
          if (c.safety.values.any((ok) => !ok)) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: BE.bg, borderRadius: BorderRadius.circular(10)),
              child: Text(tr('Remplacement proposé sur place. Le refus du client est noté sur le reçu.', 'Replacement offered on site. A refusal by the customer is noted on the receipt.'),
                  style: const TextStyle(color: BE.muted, fontSize: 12.5)),
            ),
          ],
        ]),
      ),
      const SizedBox(height: 10),
      BeCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(children: [
          KeyValue(tr('Bouteille', 'Bottle'), tr('${kg(c.weight ?? 0)} pesée', '${kg(c.weight ?? 0)} weighed')),
          KeyValue(tr('Montant', 'Amount'), gnf(c.amount, withUnit: true), bold: true),
          KeyValue(tr('Paiement', 'Payment'), c.payment.label),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _paid,
            onChanged: (v) => setState(() => _paid = v ?? false),
            title: Text(c.payment == PaymentMethod.cash ? tr('Espèces reçues', 'Cash received') : tr('Paiement mobile reçu', 'Mobile payment received')),
          ),
        ]),
      ),
      const SizedBox(height: 18),
      SlideToConfirm(
        label: tr('Glisser pour envoyer le reçu', 'Slide to send the receipt'),
        enabled: _paid,
        onConfirmed: () => setState(() => _step = 7),
      ),
      if (!_paid)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(tr('Confirmez l\'encaissement pour envoyer le reçu.', 'Confirm the payment to send the receipt.'),
              textAlign: TextAlign.center, style: const TextStyle(color: BE.muted, fontSize: 12.5)),
        ),
    ]);
  }

  // ÉTAPE 7 — Reprise du vide et clôture
  Widget _done() {
    final app = AppScope.of(context);
    final next = app.nextCourse(c);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
      const SizedBox(height: 10),
      const Center(child: SuccessPop(child: IconBubble(Icons.check, size: 70, bg: BE.green, fg: Colors.white))),
      const SizedBox(height: 12),
      Center(child: Text(tr('Livraison terminée', 'Delivery complete'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w500))),
      const SizedBox(height: 4),
      Text(tr('Livraison enregistrée à ${hhmm(DateTime.now())}, avec ${kg(c.weight ?? 0)} et la référence ${c.bottleCode ?? ''}.', 'Delivery recorded at ${hhmm(DateTime.now())}, with ${kg(c.weight ?? 0)} and reference ${c.bottleCode ?? ''}.'),
          textAlign: TextAlign.center, style: const TextStyle(color: BE.muted)),
      const SizedBox(height: 18),
      Text(tr('Reprendre la bouteille vide · étape 7', 'Collect the empty bottle · step 7'), style: const TextStyle(color: BE.muted)),
      const SizedBox(height: 6),
      BeCard(
        onTap: _empty != null
            ? null
            : () async {
                final code = await ScannerScreen.open(context,
                    title: tr('Reprise du vide', 'Empty collection'),
                    hint: tr('Scannez la bouteille vide du client', 'Scan the customer’s empty bottle'),
                    validator: (v) => formatFromCode(v) == null ? tr('Ce QR n\'est pas une collerette blue energy.', 'This QR code is not a blue energy collar.') : null);
                if (code != null && mounted) setState(() => _empty = code);
              },
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          const Icon(Icons.qr_code_scanner, color: BE.blue),
          const SizedBox(width: 10),
          Expanded(child: Text(_empty == null ? tr('Scanner le vide', 'Scan the empty') : tr('Vide $_empty scannée', 'Empty $_empty scanned'))),
          if (_empty != null) const StatusChip('OK', tone: ChipTone.green),
        ]),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => TicketScreen.open(
            context, TicketData.fromCourse(c, driverName: app.session?.name, emptyCode: _empty)),
        icon: const Icon(Icons.receipt_long_outlined),
        label: Text(tr('Voir et imprimer le ticket', 'View and print receipt')),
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
        child: Text(next == null ? tr('Clôturer la livraison', 'Close the delivery') : tr('Clôturer · course suivante', 'Close · next run')),
      ),
      if (next != null) ...[
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: BE.dark, borderRadius: BorderRadius.circular(18)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Prochaine course', 'Next run'), style: const TextStyle(color: Color(0xFFAEB6C2), fontSize: 12)),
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
