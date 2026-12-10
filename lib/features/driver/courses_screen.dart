import '../../core/design.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../common/notifications_screen.dart';
import '../../common/order_type_chip.dart';
import '../../common/ticket_screen.dart';
import '../../data/ticket.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'course_screens.dart';

class CoursesScreen extends StatefulWidget {
  const CoursesScreen({super.key});
  @override
  State<CoursesScreen> createState() => _CoursesScreenState();
}

class _CoursesScreenState extends State<CoursesScreen> {
  int _tab = 0;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.session;
    if (s == null) return const SizedBox.shrink();
    bool inTab(Course c) => switch (_tab) {
          0 => c.status == 'ready' || c.status == 'toPrepare',
          1 => c.status == 'inProgress',
          2 => c.status == 'done',
          _ => c.status == 'failed',
        };
    final list = app.courses
        .where(inTab)
        .where((c) =>
            _q.isEmpty ||
            c.clientName.toLowerCase().contains(_q.toLowerCase()) ||
            c.ref.toLowerCase().contains(_q.toLowerCase()))
        .toList();
    final assigned = app.courses
        .where((c) => c.status == 'ready' || c.status == 'toPrepare')
        .length;

    return SafeArea(
      bottom: false,
      child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          children: [
            Backdrop(
              dark: true,
              radius: BorderRadius.circular(28),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Avatar(s.name, size: 40, bg: BE.blue, fg: Colors.white),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(tr('Bonjour', 'Hello'),
                                    style: const TextStyle(
                                        color: Color(0xFFAEB6C2),
                                        fontSize: 12.5)),
                                Text(s.name.split(' ').first,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w500)),
                              ]),
                        ),
                        const SyncBadge(onDark: true),
                        const SizedBox(width: 8),
                        const NotificationBell(dark: true),
                      ]),
                      const SizedBox(height: 14),
                      Eyebrow(dayMonthYear(DateTime.now()),
                          color: const Color(0xFF9DB6E3)),
                      Text(tr('Mes courses', 'My runs'),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 30,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      Row(children: [
                        _stat(app.deliveredToday, tr('livrées', 'delivered')),
                        const SizedBox(width: 8),
                        _stat(app.coursesTodo, tr('à faire', 'to do'),
                            highlight: true),
                        const SizedBox(width: 8),
                        _stat(100, tr('pesées', 'weighed'), suffix: ' %'),
                      ]),
                      const SizedBox(height: 14),
                      TextField(
                        onChanged: (v) => setState(() => _q = v),
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: tr('Rechercher une course ou un client',
                              'Search a run or a customer'),
                          hintStyle: const TextStyle(color: Color(0xFFAEB6C2)),
                          prefixIcon: const Icon(Icons.search,
                              color: Color(0xFFAEB6C2)),
                          fillColor: Colors.white.withAlpha(20),
                          enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(30),
                              borderSide: BorderSide(
                                  color: Colors.white.withAlpha(40))),
                          focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(30),
                              borderSide:
                                  const BorderSide(color: Colors.white70)),
                        ),
                      ),
                    ]),
              ),
            ),
            const SizedBox(height: 10),
            const OfflineBanner(),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final (i, l) in [
                  (0, tr('Affectées $assigned', 'Assigned $assigned')),
                  (1, tr('En cours', 'In progress')),
                  (2, tr('Terminées', 'Done')),
                  (3, tr('Échecs', 'Failed'))
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoicePill(
                        label: l,
                        selected: _tab == i,
                        onTap: () => setState(() => _tab = i)),
                  ),
              ]),
            ),
            const SizedBox(height: 10),
            if (list.isEmpty)
              BeCard(
                  child: Text(tr('Aucune course ici.', 'No runs here.'),
                      style: const TextStyle(color: BE.muted))),
            for (final (i, c) in list.indexed) ...[
              Rise(
                  key: ValueKey(c.ref),
                  order: i,
                  child: _CourseCard(course: c, next: i == 0 && _tab == 0)),
              const SizedBox(height: 10),
            ],
          ]),
    );
  }

  Widget _stat(int value, String label,
          {bool highlight = false, String suffix = ''}) =>
      Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: highlight ? BE.blue : Colors.white.withAlpha(22),
              borderRadius: BorderRadius.circular(18)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CountUp(value,
                format: (v) => '$v$suffix',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800)),
            Text(label,
                style:
                    const TextStyle(color: Color(0xFFC9D0DA), fontSize: 11.5)),
          ]),
        ),
      );
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({required this.course, this.next = false});
  final Course course;

  /// Prochaine course à faire : mise en avant.
  final bool next;

  @override
  Widget build(BuildContext context) {
    final c = course;
    final chip = switch (c.status) {
      'ready' =>
        StatusChip(tr('Prête au départ', 'Ready to go'), tone: ChipTone.blue),
      'toPrepare' => StatusChip(tr('À préparer', 'To prepare')),
      'inProgress' =>
        StatusChip(tr('En cours', 'In progress'), tone: ChipTone.orange),
      'done' => StatusChip(tr('Livrée', 'Delivered'), tone: ChipTone.green),
      _ => StatusChip(tr('Échec', 'Failed'), tone: ChipTone.red),
    };
    return BeCard(
      borderColor: next ? BE.blue : null,
      onTap: () {
        // Course terminée : on ouvre son ticket de livraison
        if (c.status == 'done') {
          TicketScreen.open(
              context,
              TicketData.fromCourse(c,
                  driverName: AppScope.read(context).session?.name));
        } else {
          Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => CourseDetailScreen(course: c)));
        }
      },
      child: Column(children: [
        Row(children: [
          Avatar(c.clientName, size: 42),
          const SizedBox(width: 10),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.clientName,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w500)),
              Text('${c.ref} · ${c.area}',
                  style: const TextStyle(color: BE.muted, fontSize: 12.5)),
            ]),
          ),
          chip,
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Flexible(
            child: Text(c.type.isGas ? c.format.label : c.type.what(c.format),
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 22, fontWeight: FontWeight.w500)),
          ),
          const SizedBox(width: 8),
          OrderTypeChip(c.type),
          const Spacer(),
          const Icon(Icons.chevron_right, color: BE.muted),
        ]),
        const Divider(height: 22, color: BE.border),
        Row(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Créneau', 'Time slot'),
                style: const TextStyle(color: BE.muted, fontSize: 12)),
            Text(trv(c.slot),
                style: const TextStyle(fontWeight: FontWeight.w500)),
          ]),
          const Spacer(),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(tr('Paiement', 'Payment'),
                style: const TextStyle(color: BE.muted, fontSize: 12)),
            Text(c.payment.label,
                style: const TextStyle(fontWeight: FontWeight.w500)),
          ]),
        ]),
      ]),
    );
  }
}
