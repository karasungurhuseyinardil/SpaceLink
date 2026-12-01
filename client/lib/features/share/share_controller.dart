import 'package:flutter/foundation.dart';

import '../../core/protocol/pairing_link.dart';
import '../../host/host_trust.dart';

enum ShareState { idle, starting, sharing }

/// Why sharing could not start or stopped by itself.
enum ShareProblem {
  /// The user refused Android's screen capture prompt.
  denied,

  /// Another app (or SpaceLink already) uses the port.
  portInUse,

  /// Capture or encoding failed on this device.
  captureFailed,

  /// Sharing was ended from the system (the status bar, the lock screen).
  stoppedBySystem,
}

/// This device as a SpaceLink host (Android: MediaProjection and an
/// accessibility service). The implementation is in
/// lib/platform/android_share.dart; platforms without it have none.
abstract class ShareController extends ChangeNotifier {
  ShareState get state;

  ShareProblem? get problem;

  /// Error detail for [problem], in English, for the log line under it.
  String? get problemDetail;

  String get hostName;

  /// Addresses other devices can type, most likely first.
  List<String> get addresses;

  int get port;

  /// The link the QR code holds (null until sharing).
  PairingLink? get pairingLink;

  /// SHA-256 of this host's TLS certificate (lowercase hex).
  String? get certificate;

  String? get pin;

  List<ViewerInfo> get viewers;

  List<PendingRequest> get pending;

  List<TrustedDevice> get devices;

  /// The accessibility service is switched on, so viewers can control this device.
  bool get controlAvailable;

  bool get allowControl;
  set allowControl(bool value);

  bool get askBeforeConnecting;
  set askBeforeConnecting(bool value);

  Future<void> start();

  Future<void> stop();

  void approve(int requestId);

  void reject(int requestId);

  void disconnect(int viewerId);

  void forget(String clientId);

  /// Opens Android's accessibility settings to switch control on.
  Future<void> openControlSettings();

  /// Checks [controlAvailable] again (after returning from Settings).
  Future<void> refreshControl();
}
