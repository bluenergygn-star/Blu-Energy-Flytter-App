import 'package:flutter_test/flutter_test.dart';

import 'package:blue_energy/core/format.dart';
import 'package:blue_energy/data/models.dart';

void main() {
  test('format GNF', () {
    expect(gnf(143500), '143 500');
    expect(gnf(72000, withUnit: true), '72 000 GNF');
  });

  test('lecture du format depuis le QR de collerette', () {
    expect(formatFromCode('BLU-12K-004587'), BottleFormat.kg12);
    expect(formatFromCode('blu-06k-001377'), BottleFormat.kg6);
    expect(formatFromCode('XYZ'), isNull);
  });

  test('prix et consigne', () {
    expect(BottleFormat.kg12.price + BottleFormat.kg12.deposit, 393500);
  });
}
