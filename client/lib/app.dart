import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'core/app_info.dart';
import 'core/session/credentials.dart';
import 'core/session/host_connection.dart';
import 'features/connection/connection_controller.dart';
import 'features/shell/app_shell.dart';
import 'l10n/app_localizations.dart';
import 'platform/platform_services.dart';
import 'ui/sl_theme.dart';

class SpaceLinkApp extends StatefulWidget {
  const SpaceLinkApp({super.key, this.controller, this.credentials, this.locale});

  /// Supplied by tests; the app builds its own otherwise.
  final ConnectionController? controller;

  /// This client's identity and pairing tokens. Required unless [controller] is given.
  final CredentialStore? credentials;

  /// Initial language override; null follows the system language.
  final Locale? locale;

  @override
  State<SpaceLinkApp> createState() => _SpaceLinkAppState();
}

class _SpaceLinkAppState extends State<SpaceLinkApp> {
  late final ConnectionController _controller = widget.controller ?? _createController(widget.credentials!);
  late final ValueNotifier<Locale?> _locale = ValueNotifier(widget.locale);

  static ConnectionController _createController(CredentialStore credentials) {
    final platform = kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase();
    return ConnectionController(
      discovery: createHostDiscovery(),
      connector: (uri, hello, onPairing) =>
          HostConnection.connect(uri, hello, credentials: credentials, onPairing: onPairing),
      clientId: credentials.clientId,
      clientName: deviceName() ?? _fallbackName(platform),
      platform: platform,
      videoDecoder: createVideoDecoder(),
    );
  }

  static String _fallbackName(String platform) => switch (platform) {
    'web' => 'Web browser',
    'android' => 'Android device',
    'ios' => 'iOS device',
    _ => 'SpaceLink client',
  };

  @override
  void dispose() {
    if (widget.controller == null) {
      _controller.dispose();
    }
    _locale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Locale?>(
      valueListenable: _locale,
      builder: (context, locale, _) => MaterialApp(
        title: AppInfo.name,
        debugShowCheckedModeBanner: false,
        theme: buildSlTheme(),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AppShell(controller: _controller, locale: _locale),
      ),
    );
  }
}
