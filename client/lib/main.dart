import 'package:flutter/material.dart';

import 'app.dart';
import 'platform/prefs_credential_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final credentials = await PrefsCredentialStore.load();
  runApp(SpaceLinkApp(credentials: credentials));
}
