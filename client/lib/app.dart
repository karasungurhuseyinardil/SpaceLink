import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'core/app_info.dart';
import 'core/session/credentials.dart';
import 'core/session/host_connection.dart';
import 'core/settings/client_settings.dart';
import 'features/connection/connection_controller.dart';
import 'features/share/share_controller.dart';
import 'features/shell/app_shell.dart';
import 'l10n/app_localizations.dart';
import 'platform/platform_services.dart';
import 'ui/sl_theme.dart';

class SpaceLinkApp extends StatefulWidget {
  const SpaceLinkApp({
    super.key,
    this.controller,
    this.credentials,
    this.settings,
    this.locale,
    this.clientName,
    this.share,
  });

  /// Supplied by tests; the app builds its own otherwise. Either way the app
  /// disposes it when it goes away.
  final ConnectionController? controller;

  /// This client's identity and pairing tokens. Required unless [controller] is given.
  final CredentialStore? credentials;

  /// Loaded client preferences; tests get an in-memory set when omitted.
  final ClientSettings? settings;

  /// Initial language override; null follows the system language.
  final Locale? locale;

  /// Name announced to hosts; the platform's host name or a generic name when null.
  final String? clientName;

  /// This device as a host; created on Android when null. Tests pass their own or none.
  final ShareController? share;

  @override
  State<SpaceLinkApp> createState() => _SpaceLinkAppState();
}

class _SpaceLinkAppState extends State<SpaceLinkApp> {
  late final ClientSettings _settings = widget.settings ?? ClientSettings(MemoryClientSettingsStore());
  late final ConnectionController _controller =
      widget.controller ?? _createController(widget.credentials!, _settings, widget.clientName);
  late final ShareController? _share = widget.share ?? (widget.controller == null ? createShareController() : null);
  late final ValueNotifier<Locale?> _locale = ValueNotifier(
    widget.locale ?? (_settings.languageCode == null ? null : Locale(_settings.languageCode!)),
  )..addListener(() => _settings.setLanguage(_locale.value?.languageCode));

  static ConnectionController _createController(CredentialStore credentials, ClientSettings settings, String? name) {
    final platform = kIsWeb ? 'web' : defaultTargetPlatform.name.toLowerCase();
    return ConnectionController(
      discovery: createHostDiscovery(),
      connector: (uri, hello, onPairing, certificate) => HostConnection.connect(
        uri,
        hello,
        credentials: credentials,
        onPairing: onPairing,
        open: openHostChannel,
        expectedCertificate: certificate,
      ),
      forgetHost: (hostId) async {
        await credentials.removeToken(hostId);
        await credentials.removeCertificate(hostId);
      },
      clientId: credentials.clientId,
      clientName: name ?? deviceName() ?? _fallbackName(platform),
      platform: platform,
      videoDecoder: createVideoDecoder(),
      onConnected: settings.rememberHost,
      shouldReconnect: () => settings.autoReconnect,
      saveImage: saveScreenshot,
    );
  }

  static String _fallbackName(String platform) => switch (platform) {
    'web' => 'Web browser',
    'android' => 'Android device',
    _ => 'SpaceLink client',
  };

  @override
  void dispose() {
    _controller.dispose();
    _share?.dispose();
    if (widget.settings == null) {
      _settings.dispose();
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
        home: AppShell(controller: _controller, settings: _settings, locale: _locale, share: _share),
      ),
    );
  }
}
