import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/i18n.dart';
import 'data/api_client.dart';
import 'data/backend.dart';
import 'data/local_store.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final store = await LocalStore.open();
  // Langue choisie dans l'application, sinon celle du téléphone (français à défaut).
  final phone = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
  appLanguage.value = store.language ?? (phone == 'en' ? 'en' : 'fr');
  final state = AppState(store, ApiClient(backend: await SupabaseBackend.fromEnvironment()));
  await state.push.init();
  await state.init();
  runApp(AppScope(state: state, child: const BlueEnergyApp()));
}
