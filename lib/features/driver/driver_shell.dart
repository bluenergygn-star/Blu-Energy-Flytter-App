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
      toast(context, 'Aucune course n\'attend de bouteille');
      return;
    }
    final code = await ScannerScreen.open(context,
        title: 'Scan au dépôt',
        hint: 'Scannez la bouteille pleine à affecter à la course',
        validator: (c) => formatFromCode(c) == null ? 'Ce QR n\'est pas une collerette blue energy.' : null);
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
      toast(context, 'Aucune course ${f.label} en attente', error: true);
      return;
    }
    final Course t = target!;
    app.courseBottleScanned(t, code);
    toast(context, '$code affectée à ${t.ref}');
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => CourseDetailScreen(course: t)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: const [CoursesScreen(), ProfileScreen()]),
      bottomNavigationBar: ScanNavBar(
        items: const [Icons.format_list_bulleted, Icons.person_outline],
        index: _index,
        onTap: (i) => setState(() => _index = i),
        onScan: _scan,
      ),
    );
  }
}
