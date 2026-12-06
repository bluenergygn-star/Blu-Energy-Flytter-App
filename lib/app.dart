import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'data/models.dart';
import 'features/auth/login_screen.dart';
import 'features/client/client_shell.dart';
import 'features/driver/driver_shell.dart';
import 'features/vendor/vendor_shell.dart';
import 'state/app_state.dart';

class BlueEnergyApp extends StatelessWidget {
  const BlueEnergyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'blue energy',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const RootGate(),
    );
  }
}

/// Une seule application : l'espace affiché dépend du rôle du compte,
/// décidé par le serveur à la connexion.
class RootGate extends StatelessWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.session;
    if (s == null) return const LoginScreen();
    return switch (s.role) {
      Role.client => const ClientShell(),
      Role.driver => const DriverShell(),
      Role.vendor => const VendorShell(),
    };
  }
}
