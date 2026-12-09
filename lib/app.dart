import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'common/notification_overlay.dart';
import 'core/i18n.dart';
import 'core/theme.dart';
import 'data/models.dart';
import 'features/auth/login_screen.dart';
import 'features/client/client_shell.dart';
import 'features/driver/driver_shell.dart';
import 'features/intro/onboarding_screen.dart';
import 'features/intro/splash_screen.dart';
import 'features/vendor/vendor_shell.dart';
import 'state/app_state.dart';

/// Permet à la bannière de notification d'ouvrir le centre de notifications.
final _navigatorKey = GlobalKey<NavigatorState>();

class BlueEnergyApp extends StatefulWidget {
  const BlueEnergyApp({super.key});

  @override
  State<BlueEnergyApp> createState() => _BlueEnergyAppState();
}

class _BlueEnergyAppState extends State<BlueEnergyApp> {
  @override
  void initState() {
    super.initState();
    appLanguage.addListener(_onLanguage);
  }

  @override
  void dispose() {
    appLanguage.removeListener(_onLanguage);
    super.dispose();
  }

  /// Redessine tous les écrans, y compris les widgets `const`, sans perdre la navigation.
  void _onLanguage() {
    void rebuild(Element e) {
      e.markNeedsBuild();
      e.visitChildren(rebuild);
    }

    setState(() {});
    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'blue energy',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: Locale(appLanguage.value),
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      navigatorKey: _navigatorKey,
      // Par défaut : icônes sombres (fond clair). Les écrans à fond bleu en haut
      // posent leur propre style clair.
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.dark,
          statusBarBrightness: Brightness.light,
        ),
        child: NotificationOverlay(
          navigatorKey: _navigatorKey,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: const RootGate(),
    );
  }
}

/// Enchaînement au lancement :
///  1. écran de départ blue energy (à chaque ouverture)
///  2. présentation (uniquement la première fois)
///  3. connexion, ou directement l'espace du compte déjà connecté.
///
/// Une seule application : l'espace affiché dépend du rôle du compte,
/// décidé par le serveur à la connexion.
class RootGate extends StatefulWidget {
  const RootGate({super.key});

  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  bool _splashDone = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.session;

    final Widget screen;
    if (!_splashDone) {
      screen = SplashScreen(
        key: const ValueKey('splash'),
        onDone: () {
          if (mounted) setState(() => _splashDone = true);
        },
      );
    } else if (s == null && !app.onboardingDone) {
      screen = OnboardingScreen(
        key: const ValueKey('onboarding'),
        onFinish: app.completeOnboarding,
      );
    } else if (s == null) {
      screen = const LoginScreen(key: ValueKey('login'));
    } else {
      screen = switch (s.role) {
        Role.client => const ClientShell(key: ValueKey('client')),
        Role.driver => const DriverShell(key: ValueKey('driver')),
        Role.vendor => const VendorShell(key: ValueKey('vendor')),
      };
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 450),
      child: screen,
    );
  }
}
