import '../../core/animations.dart';
import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../common/profile_screen.dart';
import '../../common/scanner_screen.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'course_screens.dart';
import 'courses_screen.dart';

/// Espace livreur : courses affectées par le dispatch.
class DriverShell extends StatefulWidget {
  const DriverShell({super.key});
  @override
  State<DriverShell> createState() => _DriverShellState();
}

class _DriverShellState extends State<DriverShell> {
  int _index = 0;

  /// Scan au dépôt : affecte la bouteille à la première course qui l'attend.
  Future<void> _scan() async {
    final app = AppScope.read(context);
    final waiting = app.courses.where((c) => c.bottleCode == null && c.status != 'done' && c.status != 'failed');
    if (waiting.isEmpty) {
      toast(context, tr('Aucune course n\'attend de bouteille', 'No run is waiting for a bottle'));
      return;
    }
    final code = await ScannerScreen.open(context,
        title: tr('Scan au dépôt', 'Depot scan'),
        hint: tr('Scannez la bouteille pleine à affecter à la course', 'Scan the full bottle to assign to the run'),
        validator: (c) => formatFromCode(c) == null ? tr('Ce QR n\'est pas une collerette blue energy.', 'This QR code is not a blue energy collar.') : null);
    if (code == null || !mounted) return;
    final f = formatFromCode(code)!;
    Course? target;
    for (final c in waiting) {
      if (c.format == f) {
        target = c;
        break;
      }
    }
    if (target == null) {
      toast(context, tr('Aucune course ${f.label} en attente', 'No ${f.label} run waiting'), error: true);
      return;
    }
    final Course t = target;
    app.courseBottleScanned(t, code);
    toast(context, tr('$code affectée à ${t.ref}', '$code assigned to ${t.ref}'));
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CourseDetailScreen(course: t)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FadeIndexedStack(index: _index, children: const [CoursesScreen(), ProfileScreen()]),
      bottomNavigationBar: ScanNavBar(
        items: const [Icons.format_list_bulleted, Icons.person_outline],
        labels: [tr('Courses', 'Runs'), tr('Compte', 'Account')],
        index: _index,
        onTap: (i) => setState(() => _index = i),
        onScan: _scan,
      ),
    );
  }
}
