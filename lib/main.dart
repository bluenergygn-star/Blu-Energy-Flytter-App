import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'data/api_client.dart';
import 'data/local_store.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final store = await LocalStore.open();
  final state = AppState(store, ApiClient());
  await state.push.init();
  await state.init();
  runApp(AppScope(state: state, child: const BlueEnergyApp()));
}
