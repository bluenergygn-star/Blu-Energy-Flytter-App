/// Lecture de la réponse `my_workspace()` : courses du livreur, stock, matériel
/// et réassort du vendeur.
library;

import 'models.dart';

PaymentMethod _payment(Object? v) => switch (v) {
      'orange_money' => PaymentMethod.orangeMoney,
      'momo' => PaymentMethod.momo,
      'portefeuille' => PaymentMethod.wallet,
      _ => PaymentMethod.cash,
    };

BottleFormat _format(Object? v) => v == 'kg6' ? BottleFormat.kg6 : BottleFormat.kg12;

List<Map<String, dynamic>> _list(Object? v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];

int _int(Object? v, [int fallback = 0]) => (v as num?)?.toInt() ?? fallback;

String _since(Object? createdAt, DateTime now) {
  final d = DateTime.tryParse('$createdAt');
  if (d == null) return '1 mois';
  final months = now.difference(d).inDays ~/ 30;
  if (months < 12) return '${months < 1 ? 1 : months} mois';
  final years = months ~/ 12;
  return '$years an${years > 1 ? 's' : ''}';
}

List<Course> coursesFromWorkspace(Map<String, dynamic> ws, {DateTime? now}) {
  // `locations` : réponse de `driver_order_locations()`, jointe par l'application.
  final points = {for (final p in _list(ws['locations'])) p['ref']: p};
  return [
      for (final r in _list(ws['courses']))
        Course(
          lat: (points[r['ref']]?['lat'] as num?)?.toDouble(),
          lng: (points[r['ref']]?['lng'] as num?)?.toDouble(),
          ref: r['ref'] as String,
          clientName: (r['client'] as String?) ?? '+${r['phone']}',
          clientSince: _since(r['client_since'], now ?? DateTime.now()),
          clientOrders: _int(r['client_orders']),
          area: (r['area'] as String?) ?? '',
          landmark: (r['landmark'] as String?) ?? '',
          note: (r['note'] as String?) ?? '',
          format: _format(r['format']),
          slot: (r['slot'] as String?) ?? '',
          payment: _payment(r['payment']),
          status: switch (r['status']) {
            'preparee' => 'ready',
            'en_route' => 'inProgress',
            _ => 'toPrepare',
          },
          bottleCode: r['bottle'] as String?,
          type: OrderType.fromServer(r),
        ),
    ];
}

SiteStock stockFromWorkspace(Map<String, dynamic> ws) {
  final stock = (ws['stock'] as Map?) ?? const {};
  final site = (ws['site'] as Map?) ?? const {};
  return SiteStock(
    full6: _int(stock['full_6']),
    full12: _int(stock['full_12']),
    empty6: _int(stock['empty_6']),
    empty12: _int(stock['empty_12']),
    capacity6: _int(site['capacity_6'], 25),
    capacity12: _int(site['capacity_12'], 30),
    threshold6: _int(site['threshold_6'], 5),
    threshold12: _int(site['threshold_12'], 6),
    fullSerials: ((ws['full_serials'] as List?) ?? const []).map((e) => '$e').toSet(),
  );
}

const _icons = {
  'balance': 'scale',
  'extincteur': 'shield',
  'presentoir': 'store',
  'detendeur': 'build',
};

List<Equipment> equipmentFromWorkspace(Map<String, dynamic> ws) => [
      for (final r in _list(ws['equipment']))
        Equipment(
          id: r['code'] as String,
          name: r['name'] as String,
          detail: (r['detail'] as String?) ?? '',
          kind: r['kind'] == 'accessoire' ? EquipmentKind.accessory : EquipmentKind.fixed,
          quantity: _int(r['quantity']),
          threshold: _int(r['threshold']),
          ok: (r['ok'] as bool?) ?? true,
          icon: _icons[r['code']] ?? 'tag',
        ),
    ];

/// Le premier réassort en route, ou null.
Restock? restockFromWorkspace(Map<String, dynamic> ws) {
  final r = _list(ws['restocks']).firstOrNull;
  if (r == null) return null;
  return Restock(
    ref: r['ref'] as String,
    from: (r['from'] as String?) ?? '',
    driver: (r['driver'] as String?) ?? '',
    format: _format(r['format']),
    expected: ((r['expected'] as List?) ?? const []).map((e) => '$e').toList(),
  );
}
