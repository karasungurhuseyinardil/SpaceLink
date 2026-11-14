import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spacelink_client/app.dart';
import 'package:spacelink_client/core/diagnosis/network_diagnosis.dart';
import 'package:spacelink_client/core/discovery/host_discovery.dart';
import 'package:spacelink_client/core/protocol/messages.dart';
import 'package:spacelink_client/core/protocol_info.dart';
import 'package:spacelink_client/core/session/host_connection.dart';
import 'package:spacelink_client/core/settings/client_settings.dart';
import 'package:spacelink_client/core/video/video_decoder.dart';
import 'package:spacelink_client/features/connection/connection_controller.dart';
import 'package:spacelink_client/features/connection/diagnosis_sheet.dart';
import 'package:spacelink_client/l10n/app_localizations.dart';

void main() {
  late _FakeDiscovery discovery;
  late _FakeSession session;
  late List<(Uri, HelloMessage)> attempts;
  late ClientSettings settings;

  ConnectionController controllerWith(HostConnector connector) => ConnectionController(
    discovery: discovery,
    connector: (uri, hello, onPairing) {
      attempts.add((uri, hello));
      return connector(uri, hello, onPairing);
    },
    clientId: 'client-1',
    clientName: 'Test client',
    platform: 'windows',
    onConnected: settings.rememberHost,
  );

  /// Pumps the app in Turkish on a phone-sized (or given) surface.
  Future<void> pumpApp(
    WidgetTester tester,
    HostConnector connector, {
    Size size = const Size(420, 1800),
    Locale locale = const Locale('tr'),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(SpaceLinkApp(controller: controllerWith(connector), settings: settings, locale: locale));
    await tester.pump();
  }

  /// Lets route and sheet transitions finish. pumpAndSettle cannot be used:
  /// the "searching" spinner on the home screen animates forever.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> connectByAddress(WidgetTester tester, String host, {String? port}) async {
    await tester.tap(find.byKey(const Key('manual-card')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('manual-host')), host);
    if (port != null) {
      await tester.enterText(find.byKey(const Key('manual-port')), port);
    }
    await tester.tap(find.byKey(const Key('manual-connect')));
    await settle(tester);
  }

  setUp(() {
    discovery = _FakeDiscovery();
    session = _FakeSession();
    attempts = [];
    settings = ClientSettings(MemoryClientSettingsStore());
  });

  Finder navTab(String label) => find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

  testWidgets('home shows brand, scan state and starts discovery', (tester) async {
    await pumpApp(tester, (_, _, _) async => session);

    expect(find.text('SpaceLink'), findsOneWidget);
    expect(find.text('Ağ Taranıyor…'), findsOneWidget);
    expect(find.text('SpaceLink Host çalışan bilgisayarlar aranıyor…'), findsOneWidget);
    expect(discovery.started, isTrue);
  });

  testWidgets('lists discovered hosts and connects on tap', (tester) async {
    await pumpApp(tester, (_, _, _) async => session);
    discovery.emit(const [DiscoveredHost(name: 'DESKTOP-ARDIL', address: '192.168.1.20', port: 47800)]);
    await tester.pump();

    expect(find.text('DESKTOP-ARDIL'), findsOneWidget);
    expect(find.text('192.168.1.20:47800'), findsOneWidget);
    expect(find.text('1 Hazır'), findsOneWidget);

    await tester.tap(find.text('Bağlan'));
    await settle(tester);

    final (uri, hello) = attempts.single;
    expect(uri.toString(), 'ws://192.168.1.20:47800/');
    expect(hello.protocolVersion, ProtocolInfo.version);
    expect(hello.clientId, 'client-1');
    expect(hello.clientName, 'Test client');
    expect(hello.screenWidth, 420);
    expect(find.text('Test Host bilgisayarına bağlı'), findsOneWidget);
    expect(find.text('Gecikme ölçülüyor…'), findsOneWidget);
  });

  testWidgets('connects by typed address, shows latency, and disconnects', (tester) async {
    await pumpApp(tester, (_, _, _) async => session);

    await connectByAddress(tester, '10.0.0.5', port: '5000');
    expect(attempts.single.$1.toString(), 'ws://10.0.0.5:5000/');

    session.latencyController.add(const Duration(microseconds: 3400));
    await settle(tester);
    expect(find.text('3.4 ms Gecikme'), findsOneWidget);

    await tester.tap(find.byKey(const Key('disconnect')));
    await settle(tester);

    expect(session.closeCalled, isTrue);
    expect(find.byKey(const Key('manual-card')), findsOneWidget);
  });

  testWidgets('a full address in the host field overrides the port field', (tester) async {
    await pumpApp(tester, (_, _, _) async => session);

    await connectByAddress(tester, '10.0.0.5:6000');

    expect(attempts.single.$1.toString(), 'ws://10.0.0.5:6000/');
  });

  testWidgets('rejects an unusable typed address without connecting', (tester) async {
    await pumpApp(tester, (_, _, _) async => session);

    await connectByAddress(tester, '');

    expect(find.text('192.168.1.20 gibi bir adres girin'), findsOneWidget);
    expect(attempts, isEmpty);
  });

  testWidgets('explains a version mismatch in the user language, without retry', (tester) async {
    await pumpApp(
      tester,
      (_, _, _) async => throw const ConnectionRejectedException(
        reason: RejectReasons.versionMismatch,
        message: 'Host uses protocol v3, client uses v2.',
        hostProtocolVersion: 3,
      ),
    );

    await connectByAddress(tester, '10.0.0.5');

    expect(find.text('İzin Reddedildi'), findsOneWidget);
    expect(
      find.text("Host protokol v3, bu uygulama v2 kullanıyor. İki cihazda da SpaceLink'i aynı sürüme güncelleyin."),
      findsOneWidget,
    );
    expect(find.text('HATA_KODU: VERSION_MISMATCH'), findsOneWidget);
    expect(find.byKey(const Key('retry')), findsNothing);

    await tester.tap(find.byKey(const Key('choose-other')));
    await settle(tester);
    expect(find.byKey(const Key('manual-card')), findsOneWidget);
  });

  testWidgets('shows the host message for a rejection reason it does not know', (tester) async {
    await pumpApp(
      tester,
      (_, _, _) async => throw const ConnectionRejectedException(
        reason: 'too_many_clients',
        message: 'The host already has four clients.',
        hostProtocolVersion: 1,
      ),
    );

    await connectByAddress(tester, '10.0.0.5');

    expect(find.text('The host already has four clients.'), findsOneWidget);
    expect(find.text('HATA_KODU: TOO_MANY_CLIENTS'), findsOneWidget);
  });

  testWidgets('offers retry when the host is unreachable', (tester) async {
    var fail = true;
    await pumpApp(tester, (_, _, _) async {
      if (fail) {
        throw const ConnectionFailedException(ConnectionFailure.unreachable, 'refused');
      }
      return session;
    });

    await connectByAddress(tester, '10.0.0.5');

    expect(find.text('Bağlantı Kurulamadı / Host Çevrimdışı'), findsOneWidget);
    expect(find.textContaining('10.0.0.5:47800 adresine ulaşılamıyor'), findsOneWidget);
    expect(find.text('HATA_KODU: HOST_UNREACHABLE'), findsOneWidget);
    expect(find.byKey(const Key('diagnose')), findsOneWidget);

    fail = false;
    await tester.tap(find.byKey(const Key('retry')));
    await settle(tester);

    expect(attempts, hasLength(2));
    expect(attempts.last.$1.toString(), 'ws://10.0.0.5:47800/');
    expect(find.text('Test Host bilgisayarına bağlı'), findsOneWidget);
  });

  testWidgets('shows the connecting steps and can cancel', (tester) async {
    final pending = Completer<HostSession>();
    await pumpApp(tester, (_, _, _) => pending.future);

    await tester.tap(find.byKey(const Key('manual-card')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('manual-host')), '10.0.0.5');
    await tester.tap(find.byKey(const Key('manual-connect')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('10.0.0.5 Bilgisayarına Bağlanılıyor…'), findsOneWidget);
    expect(find.text('1. Bağlantı ve el sıkışma'), findsOneWidget);
    expect(find.text('İşleniyor'), findsOneWidget);
    expect(find.text('2. Kimlik ve eşleşme'), findsOneWidget);
    expect(find.text('3. Görüntü akışı'), findsOneWidget);
    expect(find.text('Sırada'), findsNWidgets(2));
    expect(find.text('Yakında'), findsNothing);

    await tester.tap(find.byKey(const Key('cancel-connect')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('manual-card')), findsOneWidget);

    // A handshake that completes after cancelling is closed, not shown.
    pending.complete(session);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(session.closeCalled, isTrue);
    expect(find.byKey(const Key('manual-card')), findsOneWidget);
  });

  testWidgets('shows why the session ended when the host goes away', (tester) async {
    await pumpApp(tester, (_, _, _) async => session);
    await connectByAddress(tester, '10.0.0.5');

    session.closedCompleter.complete(SessionEnd.hostClosed);
    await settle(tester);

    expect(find.text('Bağlantı Kesildi'), findsOneWidget);
    expect(find.text('HATA_KODU: CONNECTION_LOST'), findsOneWidget);
    expect(find.byKey(const Key('retry')), findsOneWidget);
  });

  testWidgets('explains manual entry where discovery is unsupported', (tester) async {
    discovery.supported = false;
    await pumpApp(tester, (_, _, _) async => session);

    expect(find.textContaining('Tarayıcıda otomatik arama kullanılamaz'), findsOneWidget);
    expect(find.text('Otomatik arama yok'), findsOneWidget);
    expect(discovery.started, isFalse);
  });

  testWidgets('pairing screen is reachable, marked as coming, and leads to manual entry', (tester) async {
    await pumpApp(tester, (_, _, _) async => session);

    await tester.tap(find.byKey(const Key('qr-card')));
    await settle(tester);

    expect(find.text('Cihaz Eşleştirme'), findsOneWidget);
    expect(find.textContaining('henüz kullanılamıyor'), findsOneWidget);

    await tester.tap(find.byKey(const Key('pairing-manual')));
    await settle(tester);

    expect(find.byKey(const Key('manual-host')), findsOneWidget);
  });

  testWidgets('language can be switched in settings', (tester) async {
    await pumpApp(tester, (_, _, _) async => session);

    await tester.tap(find.text('Ayarlar'));
    await settle(tester);
    expect(find.text('Arayüz Dili'), findsOneWidget);
    expect(find.text('Test client'), findsOneWidget);

    await tester.tap(find.text('English'));
    await settle(tester);

    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Discover'), findsOneWidget);
    expect(find.text('Arayüz Dili'), findsNothing);
    expect(settings.languageCode, 'en');
  });

  testWidgets('wide screens use the two-column layout with an inline address form', (tester) async {
    await pumpApp(tester, (_, _, _) async => session, size: const Size(1400, 1200), locale: const Locale('en'));

    expect(find.text('Connect to Your Windows Computer'), findsOneWidget);
    expect(find.byKey(const Key('manual-card')), findsNothing);

    await tester.enterText(find.byKey(const Key('manual-host')), 'desktop.local');
    await tester.tap(find.byKey(const Key('manual-connect')));
    await settle(tester);

    expect(attempts.single.$1.toString(), 'ws://desktop.local:47800/');
    expect(find.text('Connected to Test Host'), findsOneWidget);
  });

  group('pairing', () {
    /// A connector that asks to pair, then completes with whatever [prompt] decides.
    HostConnector pairingConnector(_FakePrompt prompt) => (_, _, onPairing) {
      onPairing(prompt);
      return prompt.outcome.future;
    };

    testWidgets('asks for the PIN and connects when it is right', (tester) async {
      final prompt = _FakePrompt(correctPin: '424242', session: session);
      await pumpApp(tester, pairingConnector(prompt));
      await connectByAddress(tester, '10.0.0.5');

      expect(find.text('Cihaz Eşleştirme'), findsOneWidget);
      expect(find.textContaining('Test Host üzerindeki SpaceLink Host'), findsOneWidget);
      expect(find.textContaining('Bağlantılar sayfasından onaylayın'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('pin-input')), '000000');
      await settle(tester);
      expect(prompt.received, ['000000']);
      expect(find.text('Kod yanlış. Kalan deneme: 4.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('pin-input')), '424242');
      await settle(tester);

      expect(prompt.received, ['000000', '424242']);
      expect(find.text('Test Host bilgisayarına bağlı'), findsOneWidget);
    });

    testWidgets('connects when the host approves, without a PIN', (tester) async {
      final prompt = _FakePrompt(correctPin: '424242', session: session);
      await pumpApp(tester, pairingConnector(prompt));
      await connectByAddress(tester, '10.0.0.5');
      expect(find.text('Cihaz Eşleştirme'), findsOneWidget);

      prompt.outcome.complete(session);
      await settle(tester);

      expect(prompt.received, isEmpty);
      expect(find.text('Test Host bilgisayarına bağlı'), findsOneWidget);
    });

    testWidgets('explains when the host turns the request down', (tester) async {
      final prompt = _FakePrompt(correctPin: '424242', session: session);
      await pumpApp(tester, pairingConnector(prompt));
      await connectByAddress(tester, '10.0.0.5');

      prompt.outcome.completeError(
        const ConnectionRejectedException(
          reason: PairingRejectReasons.tooManyAttempts,
          message: 'too many',
          hostProtocolVersion: 2,
        ),
      );
      await settle(tester);

      expect(find.textContaining('Çok fazla yanlış kod girildi'), findsOneWidget);
      expect(find.text('HATA_KODU: TOO_MANY_ATTEMPTS'), findsOneWidget);
      expect(find.byKey(const Key('retry')), findsOneWidget);
    });

    testWidgets('cancelling returns home without an error', (tester) async {
      final prompt = _FakePrompt(correctPin: '424242', session: session);
      await pumpApp(tester, pairingConnector(prompt));
      await connectByAddress(tester, '10.0.0.5');

      await tester.tap(find.byKey(const Key('pairing-cancel')));
      await settle(tester);

      expect(prompt.cancelled, isTrue);
      expect(find.byKey(const Key('manual-card')), findsOneWidget);
    });
  });

  group('video', () {
    const config = DisplayConfigMessage(
      codec: 'h264',
      width: 1280,
      height: 720,
      framesPerSecond: 30,
      bitrateKbps: 6000,
      displayName: 'DISPLAY1',
    );
    VideoFrameMessage frame({bool key = false}) =>
        VideoFrameMessage(isKeyFrame: key, timestampMicroseconds: 0, data: Uint8List.fromList([0, 0, 0, 1, 0x65]));

    Future<ConnectionController> connected(_FakeDecoder decoder) async {
      final controller = ConnectionController(
        discovery: discovery,
        connector: (_, _, _) async => session,
        clientId: 'client-1',
        clientName: 'Test client',
        platform: 'windows',
        videoDecoder: decoder,
      );
      await controller.connect(Uri.parse('ws://10.0.0.5:47800/'), screenWidth: 1, screenHeight: 1);
      return controller;
    }

    test('starts the decoder from DisplayConfig, asks for a key frame, and feeds frames', () async {
      final decoder = _FakeDecoder();
      session.displayConfig = config;
      final controller = await connected(decoder);
      await pumpEventQueue();

      expect(decoder.started.single.width, 1280);
      expect(controller.textureId, 42);
      expect(controller.video!.height, 720);
      expect(session.keyFrameRequests, 1);

      session.videoFrameController.add(frame(key: true));
      session.videoFrameController.add(frame());
      await pumpEventQueue();
      expect(decoder.decoded, 2);

      await controller.disconnect();
      expect(decoder.stopped, isTrue);
      expect(controller.textureId, isNull);
    });

    test('restarts the decoder when the format changes', () async {
      final decoder = _FakeDecoder();
      final controller = await connected(decoder);
      session.displayConfigController.add(config);
      await pumpEventQueue();
      session.displayConfigController.add(
        const DisplayConfigMessage(
          codec: 'h264',
          width: 1920,
          height: 1080,
          framesPerSecond: 30,
          bitrateKbps: 12000,
          displayName: 'DISPLAY1',
        ),
      );
      await pumpEventQueue();

      expect(decoder.started.map((c) => c.width), [1280, 1920]);
      expect(controller.video!.width, 1920);
      await controller.disconnect();
    });

    test('a frame the decoder refuses asks for a key frame, at most once a second', () async {
      final decoder = _FakeDecoder()..accept = false;
      session.displayConfig = config;
      final controller = await connected(decoder);
      await pumpEventQueue();
      final before = session.keyFrameRequests;

      session.videoFrameController.add(frame());
      session.videoFrameController.add(frame());
      await pumpEventQueue();

      expect(session.keyFrameRequests, before + 1);
      await controller.disconnect();
    });

    test('nothing is decoded where the platform has no decoder', () async {
      session.displayConfig = config;
      final controller = ConnectionController(
        discovery: discovery,
        connector: (_, _, _) async => session,
        clientId: 'client-1',
        clientName: 'Test client',
        platform: 'web',
      );
      await controller.connect(Uri.parse('ws://10.0.0.5:47800/'), screenWidth: 1, screenHeight: 1);
      await pumpEventQueue();

      expect(controller.videoUnsupported, isTrue);
      expect(controller.textureId, isNull);
      expect(session.keyFrameRequests, 0);
      await controller.disconnect();
    });
  });

  test('protocol constants match docs/PROTOCOL.md', () {
    expect(ProtocolInfo.version, 2);
    expect(ProtocolInfo.defaultPort, 47800);
    expect(ProtocolInfo.mdnsServiceType, '_spacelink._tcp');
  });

  testWidgets('remembers connected computers and reconnects from History', (tester) async {
    await pumpApp(tester, (_, _, _) async => session);
    await connectByAddress(tester, '10.0.0.5');
    await tester.tap(find.byKey(const Key('disconnect')));
    await settle(tester);

    await tester.tap(navTab('Geçmiş'));
    await settle(tester);
    final card = find.byKey(const Key('recent-10.0.0.5:47800'));
    expect(card, findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Test Host')), findsOneWidget);

    await tester.tap(find.descendant(of: card, matching: find.text('Bağlan')));
    await settle(tester);
    expect(attempts, hasLength(2));
    expect(attempts.last.$1.toString(), 'ws://10.0.0.5:47800/');
  });

  testWidgets('History can remove a computer and starts empty', (tester) async {
    await settings.rememberHost('Office PC', Uri.parse('ws://10.0.0.9:47800/'));
    await pumpApp(tester, (_, _, _) async => session);
    await tester.tap(navTab('Geçmiş'));
    await settle(tester);

    expect(find.byKey(const Key('recent-10.0.0.9:47800')), findsOneWidget);
    await tester.tap(find.byTooltip('Geçmişten kaldır'));
    await settle(tester);
    expect(find.byKey(const Key('recent-10.0.0.9:47800')), findsNothing);
    expect(find.byKey(const Key('history-empty')), findsWidgets);
    expect(settings.recentHosts, isEmpty);
  });

  testWidgets('Performance shows the idle state, then the last session', (tester) async {
    await pumpApp(tester, (_, _, _) async => session);
    await tester.tap(navTab('Performans'));
    await settle(tester);
    expect(find.byKey(const Key('perf-idle')), findsOneWidget);
    await tester.tap(navTab('Keşfet'));
    await settle(tester);

    await connectByAddress(tester, '10.0.0.5');
    session.latencyController.add(const Duration(microseconds: 2500));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    // Live, from the dock.
    await tester.tap(find.byKey(const Key('dock-stats')));
    await settle(tester);
    expect(find.text('Canlı'), findsOneWidget);
    expect(find.text('2.5 ms'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle(tester);

    await tester.tap(find.byKey(const Key('disconnect')));
    await settle(tester);
    await tester.tap(navTab('Performans'));
    await settle(tester);
    expect(find.byKey(const Key('perf-idle')), findsNothing);
    expect(find.text('Son oturum'), findsOneWidget);
    expect(find.byKey(const Key('perf-latency')), findsOneWidget);
  });

  testWidgets('USB guide opens from home and connects through adb forwarding', (tester) async {
    await pumpApp(tester, (_, _, _) async => session);

    await tester.tap(find.byKey(const Key('usb-card')));
    await settle(tester);
    expect(find.text('USB ile Bağlantı'), findsOneWidget);
    expect(find.text('adb reverse tcp:47800 tcp:47800'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('usb-loopback')));
    await tester.tap(find.byKey(const Key('usb-loopback')));
    await settle(tester);
    expect(attempts.single.$1.toString(), 'ws://127.0.0.1:47800/');
    expect(find.text('Test Host bilgisayarına bağlı'), findsOneWidget);
  });

  testWidgets('picture fit and keep-screen-on are set from the dock', (tester) async {
    await pumpApp(tester, (_, _, _) async => session);
    await connectByAddress(tester, '10.0.0.5');

    await tester.tap(find.byKey(const Key('dock-picture')));
    await settle(tester);
    await tester.tap(find.text('Doldur'));
    await settle(tester);
    expect(settings.pictureFit, PictureFit.cover);

    expect(settings.keepScreenOn, isTrue);
    await tester.tap(find.byKey(const Key('keep-screen-on')));
    await settle(tester);
    expect(settings.keepScreenOn, isFalse);
  });

  testWidgets('no part of the home, history, performance or settings tabs is marked as coming', (tester) async {
    await pumpApp(tester, (_, _, _) async => session);
    for (final tab in ['Geçmiş', 'Performans', 'Ayarlar']) {
      await tester.tap(navTab(tab));
      await settle(tester);
      expect(find.text('Yakında'), findsNothing, reason: tab);
    }
  });

  testWidgets('network diagnosis lists each check and advises on the first failure', (tester) async {
    Future<List<DiagnosisResult>> fake(Uri host) async => const [
      DiagnosisResult(DiagnosisCheck.sameNetwork, ok: true, detail: '10.0.0.7'),
      DiagnosisResult(DiagnosisCheck.resolve, ok: true, detail: '10.0.0.5'),
      DiagnosisResult(DiagnosisCheck.port, ok: false, detail: 'Connection refused'),
      DiagnosisResult(DiagnosisCheck.webSocket, ok: false),
    ];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: DiagnosisSheet(host: Uri.parse('ws://10.0.0.5:47800/'), diagnose: fake),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Same local network'), findsOneWidget);
    expect(find.text('Connection refused'), findsOneWidget);
    expect(find.text('FAIL'), findsNWidgets(2));
    expect(find.textContaining('Nothing accepts connections on this port'), findsOneWidget);
  });

  group('client settings', () {
    test('persist and load again', () async {
      final store = MemoryClientSettingsStore();
      final first = ClientSettings(store);
      await first.setPictureFit(PictureFit.cover);
      await first.setKeepScreenOn(false);
      await first.rememberHost('A', Uri.parse('ws://10.0.0.1:47800/'));

      final second = ClientSettings(store);
      await second.load();
      expect(second.pictureFit, PictureFit.cover);
      expect(second.keepScreenOn, isFalse);
      expect(second.recentHosts.single.name, 'A');
      expect(second.recentHosts.single.uri.toString(), 'ws://10.0.0.1:47800/');
    });

    test('keep one entry per address, newest first, at most ten', () async {
      final s = ClientSettings(MemoryClientSettingsStore());
      for (var i = 0; i < 12; i++) {
        await s.rememberHost('PC $i', Uri.parse('ws://10.0.0.$i:47800/'));
      }
      await s.rememberHost('PC 5 renamed', Uri.parse('ws://10.0.0.5:47800/'));
      expect(s.recentHosts, hasLength(ClientSettings.maxRecent));
      expect(s.recentHosts.first.name, 'PC 5 renamed');
      expect(s.recentHosts.where((h) => h.address == '10.0.0.5'), hasLength(1));
    });

    test('language is remembered; empty means follow the system', () async {
      final store = MemoryClientSettingsStore();
      await ClientSettings(store).setLanguage('tr');
      final loaded = ClientSettings(store);
      await loaded.load();
      expect(loaded.languageCode, 'tr');
      await loaded.setLanguage(null);
      await loaded.load();
      expect(loaded.languageCode, isNull);
    });

    test('unreadable stored history is ignored', () async {
      final store = MemoryClientSettingsStore()..values['spacelink.recentHosts'] = 'not json';
      final s = ClientSettings(store);
      await s.load();
      expect(s.recentHosts, isEmpty);
      expect(s.keepScreenOn, isTrue);
    });
  });

  test('message type wire values are stable', () {
    expect(
      {for (final t in MessageType.values) t.name: t.wireValue},
      {
        'hello': 1,
        'helloAck': 2,
        'displayConfig': 3,
        'videoFrame': 4,
        'inputEvent': 5,
        'ping': 6,
        'pong': 7,
        'goodbye': 8,
        'auth': 9,
        'authResult': 10,
        'pairPin': 11,
        'keyFrameRequest': 12,
      },
    );
  });
}

class _FakeDiscovery implements HostDiscovery {
  final _hosts = StreamController<List<DiscoveredHost>>.broadcast();
  bool supported = true;
  bool started = false;

  void emit(List<DiscoveredHost> hosts) => _hosts.add(hosts);

  @override
  bool get isSupported => supported;

  @override
  Stream<List<DiscoveredHost>> get hosts => _hosts.stream;

  @override
  Future<void> start() async => started = true;

  @override
  Future<void> stop() async {}
}

class _FakeSession implements HostSession {
  final latencyController = StreamController<Duration>.broadcast();

  // Lazy so the future is created inside the test's zone; one created in
  // setUp would deliver its completion outside the widget test's fake clock.
  late final closedCompleter = Completer<SessionEnd>();
  bool closeCalled = false;

  @override
  String get hostName => 'Test Host';

  @override
  Stream<Duration> get latency => latencyController.stream;

  @override
  Future<SessionEnd> get closed => closedCompleter.future;

  @override
  Future<void> close() async => closeCalled = true;

  @override
  DisplayConfigMessage? displayConfig;

  final displayConfigController = StreamController<DisplayConfigMessage>.broadcast();
  final videoFrameController = StreamController<VideoFrameMessage>.broadcast();
  int keyFrameRequests = 0;

  @override
  Stream<DisplayConfigMessage> get displayConfigs => displayConfigController.stream;

  @override
  Stream<VideoFrameMessage> get videoFrames => videoFrameController.stream;

  @override
  void requestKeyFrame() => keyFrameRequests++;
}

class _FakePrompt implements PairingPrompt {
  _FakePrompt({required this.correctPin, required this.session});

  final String correctPin;
  final HostSession session;
  final received = <String>[];

  // Lazy so the future is created inside the test's zone.
  late final outcome = Completer<HostSession>();
  bool cancelled = false;

  @override
  String get hostName => 'Test Host';

  @override
  int attemptsLeft = 5;

  @override
  Future<int?> submitPin(String pin) async {
    received.add(pin);
    if (pin == correctPin) {
      outcome.complete(session);
      return null;
    }
    return --attemptsLeft;
  }

  @override
  void cancel() {
    cancelled = true;
    if (!outcome.isCompleted) {
      outcome.completeError(const ConnectionFailedException(ConnectionFailure.cancelled, 'cancelled'));
    }
  }
}

class _FakeDecoder implements VideoDecoder {
  final started = <DisplayConfigMessage>[];
  int decoded = 0;
  bool stopped = false;
  bool accept = true;

  @override
  bool get isSupported => true;

  @override
  Future<int> start(DisplayConfigMessage config) async {
    started.add(config);
    return 42;
  }

  @override
  Future<bool> decode(VideoFrameMessage frame) async {
    if (accept) {
      decoded++;
    }
    return accept;
  }

  @override
  Future<void> stop() async => stopped = true;
}
