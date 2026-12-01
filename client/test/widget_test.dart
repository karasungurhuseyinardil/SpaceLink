import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:spacelink_client/features/input/picture_geometry.dart';
import 'package:spacelink_client/features/input/remote_input.dart';
import 'package:spacelink_client/l10n/app_localizations.dart';

void main() {
  late _FakeDiscovery discovery;
  late _FakeSession session;
  late List<(Uri, HelloMessage)> attempts;
  late ClientSettings settings;

  ConnectionController controllerWith(
    HostConnector connector, {
    Future<String?> Function(Uint8List png, String name)? saveImage,
  }) => ConnectionController(
    discovery: discovery,
    connector: (uri, hello, onPairing, _) {
      attempts.add((uri, hello));
      return connector(uri, hello, onPairing, null);
    },
    clientId: 'client-1',
    clientName: 'Test client',
    platform: 'windows',
    onConnected: settings.rememberHost,
    shouldReconnect: () => settings.autoReconnect,
    saveImage: saveImage,
  );

  /// Pumps the app in Turkish on a phone-sized (or given) surface.
  Future<void> pumpApp(
    WidgetTester tester,
    HostConnector connector, {
    Size size = const Size(420, 1800),
    Locale locale = const Locale('tr'),
    Future<String?> Function(Uint8List png, String name)? saveImage,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      SpaceLinkApp(
        controller: controllerWith(connector, saveImage: saveImage),
        settings: settings,
        locale: locale,
      ),
    );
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
    await pumpApp(tester, (_, _, _, _) async => session);

    expect(find.text('SpaceLink'), findsOneWidget);
    expect(find.text('Ağ Taranıyor…'), findsOneWidget);
    expect(find.text('SpaceLink Host çalışan bilgisayarlar ve ekranını paylaşan telefonlar aranıyor…'), findsOneWidget);
    expect(discovery.started, isTrue);
  });

  testWidgets('lists discovered hosts and connects on tap', (tester) async {
    await pumpApp(tester, (_, _, _, _) async => session);
    discovery.emit(const [DiscoveredHost(name: 'DESKTOP-ARDIL', address: '192.168.1.20', port: 47800)]);
    await tester.pump();

    expect(find.text('DESKTOP-ARDIL'), findsOneWidget);
    expect(find.text('192.168.1.20:47800'), findsOneWidget);
    expect(find.text('1 Hazır'), findsOneWidget);

    await tester.tap(find.text('Bağlan'));
    await settle(tester);

    final (uri, hello) = attempts.single;
    expect(uri.toString(), 'wss://192.168.1.20:47800/');
    expect(hello.protocolVersion, ProtocolInfo.version);
    expect(hello.clientId, 'client-1');
    expect(hello.clientName, 'Test client');
    expect(hello.screenWidth, 420);
    expect(find.text('Test Host bilgisayarına bağlı'), findsOneWidget);
    expect(find.text('Gecikme ölçülüyor…'), findsOneWidget);
  });

  testWidgets('connects by typed address, shows latency, and disconnects', (tester) async {
    await pumpApp(tester, (_, _, _, _) async => session);

    await connectByAddress(tester, '10.0.0.5', port: '5000');
    expect(attempts.single.$1.toString(), 'wss://10.0.0.5:5000/');

    session.latencyController.add(const Duration(microseconds: 3400));
    await settle(tester);
    expect(find.text('3.4 ms Gecikme'), findsOneWidget);

    await tester.tap(find.byKey(const Key('disconnect')));
    await settle(tester);

    expect(session.closeCalled, isTrue);
    expect(find.byKey(const Key('manual-card')), findsOneWidget);
  });

  testWidgets('a full address in the host field overrides the port field', (tester) async {
    await pumpApp(tester, (_, _, _, _) async => session);

    await connectByAddress(tester, '10.0.0.5:6000');

    expect(attempts.single.$1.toString(), 'wss://10.0.0.5:6000/');
  });

  testWidgets('rejects an unusable typed address without connecting', (tester) async {
    await pumpApp(tester, (_, _, _, _) async => session);

    await connectByAddress(tester, '');

    expect(find.text('192.168.1.20 gibi bir adres girin'), findsOneWidget);
    expect(attempts, isEmpty);
  });

  testWidgets('explains a version mismatch in the user language, without retry', (tester) async {
    await pumpApp(
      tester,
      (_, _, _, _) async => throw const ConnectionRejectedException(
        reason: RejectReasons.versionMismatch,
        message: 'Host uses protocol v4, client uses v3.',
        hostProtocolVersion: 4,
      ),
    );

    await connectByAddress(tester, '10.0.0.5');

    expect(find.text('İzin Reddedildi'), findsOneWidget);
    expect(
      find.text("Host protokol v4, bu uygulama v3 kullanıyor. İki cihazda da SpaceLink'i aynı sürüme güncelleyin."),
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
      (_, _, _, _) async => throw const ConnectionRejectedException(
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
    await pumpApp(tester, (_, _, _, _) async {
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
    expect(attempts.last.$1.toString(), 'wss://10.0.0.5:47800/');
    expect(find.text('Test Host bilgisayarına bağlı'), findsOneWidget);
  });

  testWidgets('shows the connecting steps and can cancel', (tester) async {
    final pending = Completer<HostSession>();
    await pumpApp(tester, (_, _, _, _) => pending.future);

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

  testWidgets('shows why the session ended when the host sends this device away', (tester) async {
    await pumpApp(tester, (_, _, _, _) async => session);
    await connectByAddress(tester, '10.0.0.5');

    session.closedCompleter.complete(SessionEnd.hostEnded);
    await settle(tester);

    expect(find.text('Bağlantı Kesildi'), findsOneWidget);
    expect(find.text('HATA_KODU: HOST_DISCONNECT'), findsOneWidget);
    expect(attempts, hasLength(1), reason: 'sent away on purpose: no reconnect');
  });

  testWidgets('a dropped session reconnects by itself, waiting longer after each failure', (tester) async {
    final second = _FakeSession();
    var calls = 0;
    await pumpApp(tester, (_, _, _, _) async {
      calls++;
      return switch (calls) {
        1 => session,
        2 || 3 => throw const ConnectionFailedException(ConnectionFailure.unreachable, 'down'),
        _ => second,
      };
    });
    await connectByAddress(tester, '10.0.0.5');
    session.closedCompleter.complete(SessionEnd.connectionLost);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('10.0.0.5 Bilgisayarına Yeniden Bağlanılıyor…'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1)); // attempt 1 fails
    await tester.pump();
    expect(attempts, hasLength(2));
    expect(find.textContaining('Deneme 1'), findsOneWidget);
    // Attempt 1 ran at 1 s; the next waits 2 s (at 3 s), then 4 s (at 7 s).
    await tester.pump(const Duration(milliseconds: 1300)); // 2.8 s
    expect(attempts, hasLength(2));
    await tester.pump(const Duration(milliseconds: 300)); // 3.1 s: attempt 2 fails
    await tester.pump();
    expect(attempts, hasLength(3));
    await tester.pump(const Duration(seconds: 4)); // 7.1 s: attempt 3 connects
    await settle(tester);

    expect(attempts, hasLength(4));
    expect(find.text('Test Host bilgisayarına bağlı'), findsOneWidget);
  });

  testWidgets('reconnecting can be cancelled, and gives up after five minutes', (tester) async {
    var calls = 0;
    await pumpApp(tester, (_, _, _, _) async {
      calls++;
      if (calls == 1) {
        return session;
      }
      throw const ConnectionFailedException(ConnectionFailure.timeout, 'no answer');
    });
    await connectByAddress(tester, '10.0.0.5');
    session.closedCompleter.complete(SessionEnd.hostClosed);
    await settle(tester);

    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(seconds: 15));
    }
    await settle(tester);
    expect(find.text('Bağlantı Kesildi'), findsOneWidget, reason: 'gave up');
    final tries = attempts.length;
    expect(tries, greaterThan(15));
    await tester.pump(const Duration(seconds: 30));
    expect(attempts, hasLength(tries), reason: 'no more attempts after giving up');
  });

  testWidgets('with automatic reconnect off, a dropped session shows the problem', (tester) async {
    await settings.setAutoReconnect(false);
    await pumpApp(tester, (_, _, _, _) async => session);
    await connectByAddress(tester, '10.0.0.5');

    session.closedCompleter.complete(SessionEnd.hostClosed);
    await settle(tester);

    expect(find.text('HATA_KODU: CONNECTION_LOST'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(attempts, hasLength(1));
  });

  testWidgets('cancelling a reconnect returns home', (tester) async {
    var calls = 0;
    await pumpApp(tester, (_, _, _, _) async {
      calls++;
      if (calls == 1) {
        return session;
      }
      throw const ConnectionFailedException(ConnectionFailure.unreachable, 'down');
    });
    await connectByAddress(tester, '10.0.0.5');
    session.closedCompleter.complete(SessionEnd.connectionLost);
    await settle(tester);

    await tester.tap(find.byKey(const Key('cancel-connect')));
    await settle(tester);
    expect(find.byKey(const Key('manual-card')), findsOneWidget);
    await tester.pump(const Duration(seconds: 20));
    expect(attempts, hasLength(1));
  });

  testWidgets('explains manual entry where discovery is unsupported', (tester) async {
    discovery.supported = false;
    await pumpApp(tester, (_, _, _, _) async => session);

    expect(find.textContaining('Tarayıcıda otomatik arama kullanılamaz'), findsOneWidget);
    expect(find.text('Otomatik arama yok'), findsOneWidget);
    expect(discovery.started, isFalse);
  });

  testWidgets('pairing screen leads to manual entry', (tester) async {
    await pumpApp(tester, (_, _, _, _) async => session);

    await tester.tap(find.byKey(const Key('qr-card')));
    await settle(tester);

    expect(find.text('Cihaz Eşleştirme'), findsOneWidget);
    expect(find.byKey(const Key('pairing-link')), findsOneWidget);

    await tester.tap(find.byKey(const Key('pairing-manual')));
    await settle(tester);

    expect(find.byKey(const Key('manual-host')), findsOneWidget);
  });

  testWidgets('a pasted pairing link connects, tries the next address, and enters the PIN', (tester) async {
    final prompt = _FakePrompt(correctPin: '635416', session: session);
    await pumpApp(tester, (uri, _, onPairing, _) async {
      if (uri.host == '192.168.20.21') {
        throw const ConnectionFailedException(ConnectionFailure.unreachable, 'refused');
      }
      onPairing(prompt);
      return prompt.outcome.future;
    });

    await tester.tap(find.byKey(const Key('qr-card')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('pairing-link')), 'not a link');
    await tester.tap(find.byKey(const Key('pairing-link-connect')));
    await settle(tester);
    expect(find.text('Bu bir SpaceLink eşleştirme bağlantısı değil.'), findsOneWidget);
    expect(attempts, isEmpty);

    await tester.enterText(
      find.byKey(const Key('pairing-link')),
      'spacelink://pair?v=1&id=abc&n=REPZONE-ARDIL&a=192.168.20.21,192.168.1.140&p=47800&pin=635416',
    );
    await tester.tap(find.byKey(const Key('pairing-link-connect')));
    await settle(tester);

    expect(attempts.map((a) => a.$1.host), ['192.168.20.21', '192.168.1.140']);
    expect(prompt.received, ['635416']);
    expect(find.text('Test Host bilgisayarına bağlı'), findsOneWidget);
  });

  testWidgets('language can be switched in settings', (tester) async {
    await pumpApp(tester, (_, _, _, _) async => session);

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
    await pumpApp(tester, (_, _, _, _) async => session, size: const Size(1400, 1200), locale: const Locale('en'));

    expect(find.text('Connect to Your Windows Computer'), findsOneWidget);
    expect(find.byKey(const Key('manual-card')), findsNothing);

    await tester.enterText(find.byKey(const Key('manual-host')), 'desktop.local');
    await tester.tap(find.byKey(const Key('manual-connect')));
    await settle(tester);

    expect(attempts.single.$1.toString(), 'wss://desktop.local:47800/');
    expect(find.text('Connected to Test Host'), findsOneWidget);
  });

  group('pairing', () {
    /// A connector that asks to pair, then completes with whatever [prompt] decides.
    HostConnector pairingConnector(_FakePrompt prompt) => (_, _, onPairing, _) {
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

    testWidgets('a paired device waits for approval on the computer, without PIN boxes', (tester) async {
      final prompt = _FakePrompt(correctPin: '424242', session: session, approvalOnly: true);
      await pumpApp(tester, pairingConnector(prompt));
      await connectByAddress(tester, '10.0.0.5');

      expect(find.byKey(const Key('approval-waiting')), findsOneWidget);
      expect(find.text('Bilgisayarda onay bekleniyor'), findsOneWidget);
      expect(find.byKey(const Key('pin-input')), findsNothing);
      expect(find.text('Bağlantı Onayı'), findsOneWidget);
      expect(find.text('Cihaz Eşleştirme'), findsNothing);

      prompt.outcome.complete(session);
      await settle(tester);
      expect(prompt.received, isEmpty);
      expect(find.text('Test Host bilgisayarına bağlı'), findsOneWidget);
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
        connector: (_, _, _, _) async => session,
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

    test('a frame the decoder refuses asks for a key frame, at most once a second', () {
      fakeAsync((async) {
        final decoder = _FakeDecoder()..accept = false;
        session.displayConfig = config;
        late ConnectionController controller;
        connected(decoder).then((c) => controller = c);
        async.elapse(const Duration(seconds: 2));
        final before = session.keyFrameRequests;

        session.videoFrameController.add(frame());
        session.videoFrameController.add(frame());
        async.flushMicrotasks();
        expect(session.keyFrameRequests, before + 1);

        session.videoFrameController.add(frame());
        async.flushMicrotasks();
        expect(session.keyFrameRequests, before + 1);
        async.elapse(const Duration(seconds: 1));
        expect(session.keyFrameRequests, before + 2, reason: 'the held-back request goes out once the second ends');
        controller.disconnect();
        async.flushMicrotasks();
      });
    });

    test('a lost picture asks for a key frame, also within a second of the last request', () {
      fakeAsync((async) {
        final decoder = _FakeDecoder();
        session.displayConfig = config;
        late ConnectionController controller;
        connected(decoder).then((c) => controller = c);
        async.flushMicrotasks();
        expect(session.keyFrameRequests, 1); // decoder started

        decoder.pictureLostController.add(null);
        async.flushMicrotasks();
        expect(session.keyFrameRequests, 1, reason: 'held back until a second has passed');
        async.elapse(const Duration(seconds: 1));
        expect(session.keyFrameRequests, 2);

        async.elapse(const Duration(seconds: 3));
        decoder.pictureLostController.add(null);
        async.flushMicrotasks();
        expect(session.keyFrameRequests, 3);
        controller.disconnect();
        async.flushMicrotasks();
      });
    });

    test('nothing is decoded where the platform has no decoder', () async {
      session.displayConfig = config;
      final controller = ConnectionController(
        discovery: discovery,
        connector: (_, _, _, _) async => session,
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
    expect(ProtocolInfo.version, 3);
    expect(ProtocolInfo.defaultPort, 47800);
    expect(ProtocolInfo.mdnsServiceType, '_spacelink._tcp');
  });

  testWidgets('remembers connected computers and reconnects from History', (tester) async {
    await pumpApp(tester, (_, _, _, _) async => session);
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
    expect(attempts.last.$1.toString(), 'wss://10.0.0.5:47800/');
  });

  testWidgets('History can remove a computer and starts empty', (tester) async {
    await settings.rememberHost('Office PC', Uri.parse('ws://10.0.0.9:47800/'));
    await pumpApp(tester, (_, _, _, _) async => session);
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
    await pumpApp(tester, (_, _, _, _) async => session);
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
    await pumpApp(tester, (_, _, _, _) async => session);

    await tester.tap(find.byKey(const Key('usb-card')));
    await settle(tester);
    expect(find.text('USB ile Bağlantı'), findsOneWidget);
    expect(find.text('adb reverse tcp:47800 tcp:47800'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('usb-loopback')));
    await tester.tap(find.byKey(const Key('usb-loopback')));
    await settle(tester);
    expect(attempts.single.$1.toString(), 'wss://127.0.0.1:47800/');
    expect(find.text('Test Host bilgisayarına bağlı'), findsOneWidget);
  });

  testWidgets('picture fit and keep-screen-on are set from the dock', (tester) async {
    await pumpApp(tester, (_, _, _, _) async => session);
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

  testWidgets('turning the device tells the host the new screen size', (tester) async {
    await pumpApp(tester, (_, _, _, _) async => session, size: const Size(400, 900));
    await connectByAddress(tester, '10.0.0.5');
    expect(attempts.single.$2.screenWidth, 400);
    expect(session.clientDisplays, isEmpty, reason: 'Hello already said 400 x 900');

    tester.view.physicalSize = const Size(900, 400);
    await settle(tester);
    expect(session.clientDisplays, [(900, 400)]);

    await tester.pump();
    expect(session.clientDisplays, [(900, 400)], reason: 'sent once per change');
  });

  testWidgets('the dock takes a screenshot and says where it was saved', (tester) async {
    final saved = <(int, String)>[];
    await pumpApp(
      tester,
      (_, _, _, _) async => session,
      saveImage: (png, name) async {
        saved.add((png.length, name));
        return 'Pictures/SpaceLink/$name';
      },
    );
    await connectByAddress(tester, '10.0.0.5');

    session.screenshot = null;
    await tester.tap(find.byKey(const Key('dock-screenshot')));
    await settle(tester);
    expect(find.text('Bilgisayar ekran görüntüsü göndermedi.'), findsOneWidget);
    expect(saved, isEmpty);
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).hideCurrentSnackBar();
    await settle(tester);

    session.screenshot = Uint8List.fromList([137, 80, 78, 71]);
    await tester.tap(find.byKey(const Key('dock-screenshot')));
    await settle(tester);
    expect(session.screenshotRequests, 2);
    expect(saved.single.$1, 4);
    expect(saved.single.$2, matches(RegExp(r'^SpaceLink \d{4}-\d{2}-\d{2} \d{2}-\d{2}-\d{2}\.png$')));
    expect(find.textContaining('Ekran görüntüsü kaydedildi: Pictures/SpaceLink/SpaceLink '), findsOneWidget);
  });

  testWidgets('no part of the home, history, performance or settings tabs is marked as coming', (tester) async {
    await pumpApp(tester, (_, _, _, _) async => session);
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

  group('input', () {
    const config = DisplayConfigMessage(
      codec: 'h264',
      width: 1000,
      height: 500,
      framesPerSecond: 30,
      bitrateKbps: 6000,
      displayName: 'DISPLAY1',
    );

    /// Connected, with a picture showing, on a 1000 x 1200 surface.
    Future<void> pumpConnected(WidgetTester tester, {required bool allowed, _FakeDecoder? decoder}) async {
      session.displayConfig = config;
      session.inputAllowed = allowed;
      tester.view.physicalSize = const Size(1000, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final controller = ConnectionController(
        discovery: discovery,
        connector: (_, _, _, _) async => session,
        clientId: 'client-1',
        clientName: 'Test client',
        platform: 'android',
        videoDecoder: decoder ?? _FakeDecoder(),
      );
      await tester.pumpWidget(SpaceLinkApp(controller: controller, settings: settings, locale: const Locale('tr')));
      await controller.connect(Uri.parse('ws://10.0.0.5:47800/'), screenWidth: 1000, screenHeight: 1200);
      await tester.pump();
      await tester.pump();
    }

    testWidgets('the picture keeps the whole viewport while the host pointer is on another display', (tester) async {
      session.cursorShape = CursorShapeMessage(
        width: 2,
        height: 2,
        hotspotX: 0,
        hotspotY: 0,
        displayWidth: 1000,
        rgba: Uint8List(16),
      );
      session.cursorPosition = const CursorPositionMessage(x: 0, y: 0, visible: false);
      await pumpConnected(tester, allowed: true);

      final stack = tester.renderObject<RenderBox>(
        find.ancestor(of: find.byKey(const Key('hud-picture')), matching: find.byType(Stack)).first,
      );
      final picture = tester.getRect(find.byKey(const Key('hud-picture')));
      expect(picture.width, greaterThan(500));
      // The picture lies inside its stack, which clips: a zero-width stack hid it.
      expect(stack.size.width, greaterThanOrEqualTo(picture.width));
    });

    testWidgets('a decoder buffer padded beyond the picture is enlarged so the padding is clipped off', (tester) async {
      final decoder = _FakeDecoder();
      await pumpConnected(tester, allowed: false, decoder: decoder);
      final picture = tester.getRect(find.byKey(const Key('hud-picture')));
      Rect texture() =>
          tester.getRect(find.descendant(of: find.byKey(const Key('hud-picture')), matching: find.byType(Texture)));
      expect(texture(), picture);

      // The picture is 1000 x 500; the decoder pads it to 1008 x 512.
      decoder.bufferController.add(
        const DecodedBuffer(width: 1008, height: 512, visibleWidth: 1000, visibleHeight: 500),
      );
      await tester.pump();
      await tester.pump();
      expect(texture().topLeft, picture.topLeft);
      expect(texture().width, closeTo(picture.width * 1008 / 999, 0.01));
      expect(texture().height, closeTo(picture.height * 512 / 499, 0.01));
      expect(find.ancestor(of: find.byType(Texture), matching: find.byType(ClipRect)), findsWidgets);
    });

    testWidgets('a phone held sideways in a browser shows every dock button whole', (tester) async {
      await pumpConnected(tester, allowed: true);
      tester.view.physicalSize = const Size(868, 330); // Samsung Internet, landscape, with its bars
      await tester.pump();
      await tester.pump();

      final dock = tester.getRect(find.byKey(const Key('side-dock')));
      final disconnect = tester.getRect(find.byKey(const Key('disconnect')));
      for (final key in ['dock-touch-mode', 'dock-keyboard', 'dock-screenshot', 'dock-picture', 'dock-stats']) {
        final item = tester.getRect(find.byKey(Key(key)));
        expect(
          dock.contains(item.topLeft) && dock.contains(item.bottomRight - const Offset(1, 1)),
          isTrue,
          reason: '$key inside the dock',
        );
        expect(item.bottom <= disconnect.top, isTrue, reason: '$key clear of the disconnect button');
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('a view-only device sends nothing and says so', (tester) async {
      await pumpConnected(tester, allowed: false);

      expect(find.byKey(const Key('view-only')), findsOneWidget);
      expect(find.byKey(const Key('dock-keyboard')), findsNothing);
      await tester.tap(find.byKey(const Key('hud-picture')));
      expect(session.sentInput, isEmpty);
    });

    testWidgets('a tap on the picture is a direct touch where it landed', (tester) async {
      await pumpConnected(tester, allowed: true);

      final picture = tester.getRect(find.byKey(const Key('hud-picture')));
      await tester.tapAt(picture.topLeft + Offset(picture.width / 4, picture.height / 2));
      await tester.pump();

      expect(session.sentInput.map((e) => e.action), [InputActions.down, InputActions.up]);
      final down = session.sentInput.first;
      expect(down.device, InputDevices.touch);
      expect(down.pointerId, 0);
      expect(down.x, closeTo(16384, 70));
      expect(down.y, closeTo(32768, 140));
    });

    testWidgets('the host can take control away during a session', (tester) async {
      await pumpConnected(tester, allowed: true);
      expect(find.byKey(const Key('dock-keyboard')), findsOneWidget);

      session.inputPermissionController.add(false);
      await tester.pump();
      await tester.pump();

      expect(find.byKey(const Key('view-only')), findsOneWidget);
      await tester.tap(find.byKey(const Key('hud-picture')));
      expect(session.sentInput, isEmpty);
    });

    testWidgets('the on-screen keyboard types text, deletes, and applies Ctrl to the next letter', (tester) async {
      await pumpConnected(tester, allowed: true);
      await tester.tap(find.byKey(const Key('dock-keyboard')));
      await tester.pump();

      final field = find.byKey(const Key('soft-keyboard-field'));
      final sentinel = tester.widget<TextField>(field).controller!.text;
      tester.testTextInput.enterText('$sentinelğ');
      await tester.pump();
      tester.testTextInput.enterText(sentinel.substring(1));
      await tester.pump();
      await tester.tap(find.byKey(const Key('soft-ControlLeft')));
      await tester.pump();
      tester.testTextInput.enterText('${sentinel}c');
      await tester.pump();

      String describe(InputEventMessage e) => e.kind == InputKinds.text ? 'text ${e.text}' : '${e.code} ${e.action}';
      expect(session.sentInput.map(describe), [
        'text ğ',
        'Backspace down',
        'Backspace up',
        'ControlLeft down',
        'KeyC down',
        'KeyC up',
        'ControlLeft up',
      ]);
    });

    testWidgets('a hardware key goes to the host by its physical position', (tester) async {
      await pumpConnected(tester, allowed: true);
      await tester.tap(find.byKey(const Key('hud-picture')));
      session.sentInput.clear();

      await tester.sendKeyEvent(LogicalKeyboardKey.keyQ, physicalKey: PhysicalKeyboardKey.keyQ);

      expect(session.sentInput.map((e) => '${e.code} ${e.action}'), ['KeyQ down', 'KeyQ up']);
    });
  });

  group('remote input', () {
    late List<InputEventMessage> sent;
    late RemoteInput input;
    final geometry = PictureGeometry(
      viewport: const Size(200, 100),
      width: 2000,
      height: 1000,
      fit: PictureFit.contain,
    );

    setUp(() {
      sent = [];
      input = RemoteInput(sent.add);
    });

    PointerEvent down(int pointer, Offset at, {PointerDeviceKind kind = PointerDeviceKind.touch, int buttons = 1}) =>
        PointerDownEvent(pointer: pointer, position: at, kind: kind, buttons: buttons);
    PointerEvent move(int pointer, Offset at, Offset delta, {PointerDeviceKind kind = PointerDeviceKind.touch}) =>
        PointerMoveEvent(pointer: pointer, position: at, delta: delta, kind: kind, buttons: 1);
    PointerEvent up(int pointer, Offset at, {PointerDeviceKind kind = PointerDeviceKind.touch}) =>
        PointerUpEvent(pointer: pointer, position: at, kind: kind);

    test('geometry maps the picture corners and keeps the aspect ratio', () {
      final g = PictureGeometry(viewport: const Size(400, 400), width: 1920, height: 1080, fit: PictureFit.contain);
      expect(g.rect.width, 400);
      expect(g.rect.height, closeTo(225, 0.01));
      expect(g.toPicture(g.rect.topLeft), (0, 0));
      expect(g.toPicture(g.rect.bottomRight), (65535, 65535));
      expect(g.toPicture(const Offset(-50, -50)), (0, 0));
      final cover = PictureGeometry(viewport: const Size(400, 400), width: 1920, height: 1080, fit: PictureFit.cover);
      expect(cover.rect.height, 400);
      expect(cover.rect.width, closeTo(711.1, 0.1));
    });

    test('mouse sends absolute positions with the held buttons', () {
      input.handle(
        const PointerHoverEvent(position: Offset(100, 50), kind: PointerDeviceKind.mouse),
        geometry,
        TouchMode.direct,
      );
      input.handle(
        down(1, const Offset(100, 50), kind: PointerDeviceKind.mouse, buttons: 2),
        geometry,
        TouchMode.direct,
      );

      expect(sent.map((e) => (e.device, e.action, e.x, e.y, e.buttons)), [
        (InputDevices.mouse, InputActions.move, 32768, 32768, 0),
        (InputDevices.mouse, InputActions.down, 32768, 32768, InputButtons.right),
      ]);
    });

    test('wheel scrolling collects fractions until a whole unit', () {
      input.handle(
        const PointerScrollEvent(position: Offset(10, 10), scrollDelta: Offset(0, 0.5), kind: PointerDeviceKind.mouse),
        geometry,
        TouchMode.direct,
      );
      expect(sent, isEmpty);
      input.handle(
        const PointerScrollEvent(position: Offset(10, 10), scrollDelta: Offset(0, 100), kind: PointerDeviceKind.mouse),
        geometry,
        TouchMode.direct,
      );
      expect(sent.single.deltaY, 120);
    });

    test('pen pressure is scaled to 0-1024 and the eraser is flagged', () {
      input.handle(
        const PointerDownEvent(
          position: Offset(10, 10),
          kind: PointerDeviceKind.invertedStylus,
          pressure: 0.5,
          pressureMin: 0,
          pressureMax: 1,
        ),
        geometry,
        TouchMode.direct,
      );
      expect(
        (sent.single.device, sent.single.pressure, sent.single.buttons),
        (InputDevices.pen, 512, InputButtons.eraser),
      );
    });

    test('direct touch gives each finger the lowest free contact id', () {
      input.handle(down(7, const Offset(10, 10)), geometry, TouchMode.direct);
      input.handle(down(8, const Offset(20, 10)), geometry, TouchMode.direct);
      input.handle(up(7, const Offset(10, 10)), geometry, TouchMode.direct);
      input.handle(down(9, const Offset(30, 10)), geometry, TouchMode.direct);
      expect(sent.map((e) => (e.action, e.pointerId)), [
        (InputActions.down, 0),
        (InputActions.down, 1),
        (InputActions.up, 0),
        (InputActions.down, 0),
      ]);
    });

    test('trackpad: one finger moves relatively, a tap clicks, two fingers right-click', () {
      input.handle(down(1, const Offset(50, 50)), geometry, TouchMode.trackpad);
      input.handle(move(1, const Offset(70, 50), const Offset(20, 0)), geometry, TouchMode.trackpad);
      input.handle(up(1, const Offset(70, 50)), geometry, TouchMode.trackpad);
      expect(sent.single.kind, InputKinds.move);
      expect(sent.single.deltaX, (20 * geometry.streamPerLogical * RemoteInput.trackpadSpeed).truncate());

      sent.clear();
      input.handle(down(2, const Offset(50, 50)), geometry, TouchMode.trackpad);
      input.handle(up(2, const Offset(50, 50)), geometry, TouchMode.trackpad);
      expect(sent.map((e) => (e.kind, e.action, e.buttons)), [
        (InputKinds.button, InputActions.down, InputButtons.left),
        (InputKinds.button, InputActions.up, InputButtons.left),
      ]);

      sent.clear();
      input.handle(down(3, const Offset(50, 50)), geometry, TouchMode.trackpad);
      input.handle(down(4, const Offset(60, 50)), geometry, TouchMode.trackpad);
      input.handle(up(3, const Offset(50, 50)), geometry, TouchMode.trackpad);
      input.handle(up(4, const Offset(60, 50)), geometry, TouchMode.trackpad);
      expect(sent.map((e) => e.buttons), [InputButtons.right, InputButtons.right]);
    });

    test('trackpad: tap then touch-and-drag holds the left button', () {
      input.handle(down(1, const Offset(50, 50)), geometry, TouchMode.trackpad);
      input.handle(up(1, const Offset(50, 50)), geometry, TouchMode.trackpad);
      sent.clear();

      input.handle(down(2, const Offset(50, 50)), geometry, TouchMode.trackpad);
      input.handle(move(2, const Offset(80, 50), const Offset(30, 0)), geometry, TouchMode.trackpad);
      input.handle(up(2, const Offset(80, 50)), geometry, TouchMode.trackpad);

      expect(sent.map((e) => '${e.kind} ${e.action}'), ['button down', 'move ', 'button up']);
    });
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
      expect(second.recentHosts.single.uri.toString(), 'wss://10.0.0.1:47800/');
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
        'inputPermission': 13,
        'cursorShape': 14,
        'cursorPosition': 15,
        'screenshotRequest': 16,
        'screenshot': 17,
        'clientDisplay': 18,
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

  @override
  bool inputAllowed = false;

  late final inputPermissionController = StreamController<bool>.broadcast();
  final sentInput = <InputEventMessage>[];

  @override
  Stream<bool> get inputPermission => inputPermissionController.stream;

  @override
  void sendInput(InputEventMessage event) => sentInput.add(event);

  @override
  CursorShapeMessage? cursorShape;

  @override
  Stream<CursorShapeMessage> get cursorShapes => const Stream.empty();

  @override
  CursorPositionMessage? cursorPosition;

  @override
  Stream<CursorPositionMessage> get cursorPositions => const Stream.empty();

  final clientDisplays = <(int, int)>[];

  @override
  void sendClientDisplay(int width, int height) => clientDisplays.add((width, height));

  /// What [requestScreenshot] answers.
  Uint8List? screenshot;
  int screenshotRequests = 0;

  @override
  Future<Uint8List?> requestScreenshot() async {
    screenshotRequests++;
    return screenshot;
  }
}

class _FakePrompt implements PairingPrompt {
  _FakePrompt({required this.correctPin, required this.session, this.approvalOnly = false});

  @override
  final bool approvalOnly;

  final String correctPin;
  final HostSession session;
  final received = <String>[];

  @override
  String? get certificate => '3f9a' * 16;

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

  final pictureLostController = StreamController<void>.broadcast();

  @override
  Stream<void> get pictureLost => pictureLostController.stream;

  final bufferController = StreamController<DecodedBuffer>.broadcast();

  @override
  Stream<DecodedBuffer> get bufferSizes => bufferController.stream;
}
