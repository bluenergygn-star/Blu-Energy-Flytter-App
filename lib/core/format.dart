import 'i18n.dart';
/// Formats d'affichage (GNF, heures, dates) sans dépendance externe.
String gnf(int amount, {bool withUnit = false}) {
  final negative = amount < 0;
  final digits = amount.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final fromEnd = digits.length - i;
    buf.write(digits[i]);
    if (fromEnd > 1 && fromEnd % 3 == 1) buf.write(isEnglish ? ',' : ' ');
  }
  final s = '${negative ? '−' : ''}$buf';
  return withUnit ? '$s GNF' : s;
}

/// 2 614 500 -> "2,6 M"
String gnfShort(int amount) {
  if (amount.abs() >= 1000000) {
    final m = amount / 1000000;
    return '${dec(m.toStringAsFixed(1))} M';
  }
  return gnf(amount);
}

String two(int n) => n.toString().padLeft(2, '0');

String hhmm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';

List<String> get _months => [
  tr('janv.', 'Jan'), tr('févr.', 'Feb'), tr('mars', 'Mar'), tr('avr.', 'Apr'), tr('mai', 'May'), tr('juin', 'Jun'),
  tr('juil.', 'Jul'), tr('août', 'Aug'), tr('sept.', 'Sep'), tr('oct.', 'Oct'), tr('nov.', 'Nov'), tr('déc.', 'Dec')
];

String dayMonth(DateTime d) => '${d.day} ${_months[d.month - 1]}';

String dayMonthYear(DateTime d) => '${dayMonth(d)} ${d.year}';

String kg(double v) {
  final s = v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  return '${dec(s)} kg';
}

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts.first.substring(0, 1) + parts.last.substring(0, 1)).toUpperCase();
}
