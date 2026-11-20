import 'package:flutter/material.dart';

import 'app.dart';
import 'core/settings/client_settings.dart';
import 'platform/prefs_credential_store.dart';
import 'platform/system_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final credentials = await PrefsCredentialStore.load();
  final settings = ClientSettings(PrefsClientSettingsStore());
  await settings.load();
  final name = await SystemInfo.deviceName();
  runApp(SpaceLinkApp(credentials: credentials, settings: settings, clientName: name));
}
