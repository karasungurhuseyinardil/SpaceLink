import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// A device allowed to view (and control) this phone. The token itself is
/// never stored, only its SHA-256, as in SpaceLink Host (TrustStore.cs).
@immutable
class TrustedDevice {
  const TrustedDevice({
    required this.clientId,
    required this.name,
    required this.platform,
    required this.tokenHash,
    required this.pairedAt,
    required this.lastSeen,
  });

  factory TrustedDevice.fromJson(Map<String, Object?> json) => TrustedDevice(
    clientId: json['clientId'] as String,
    name: json['name'] as String? ?? '',
    platform: json['platform'] as String? ?? '',
    tokenHash: json['tokenHash'] as String,
    pairedAt: DateTime.tryParse(json['pairedAt'] as String? ?? '') ?? DateTime.now(),
    lastSeen: DateTime.tryParse(json['lastSeen'] as String? ?? '') ?? DateTime.now(),
  );

  final String clientId;
  final String name;
  final String platform;
  final String tokenHash;
  final DateTime pairedAt;
  final DateTime lastSeen;

  TrustedDevice copyWith({String? name, String? platform, DateTime? lastSeen}) => TrustedDevice(
    clientId: clientId,
    name: name ?? this.name,
    platform: platform ?? this.platform,
    tokenHash: tokenHash,
    pairedAt: pairedAt,
    lastSeen: lastSeen ?? this.lastSeen,
  );

  Map<String, Object?> toJson() => {
    'clientId': clientId,
    'name': name,
    'platform': platform,
    'tokenHash': tokenHash,
    'pairedAt': pairedAt.toIso8601String(),
    'lastSeen': lastSeen.toIso8601String(),
  };
}

/// This phone's identity as a host and the devices paired with it, kept as
/// one JSON text by [save] (SharedPreferences in the app, memory in tests).
class HostTrustStore extends ChangeNotifier {
  HostTrustStore._(this.hostId, this._devices, this._save);

  /// Reads [json] (null or unreadable: a new identity, devices must pair again).
  factory HostTrustStore.load(String? json, Future<void> Function(String json) save) {
    try {
      if (json != null) {
        final data = jsonDecode(json) as Map<String, Object?>;
        final hostId = data['hostId'] as String? ?? '';
        if (hostId.isNotEmpty) {
          final devices = [
            for (final d in data['devices'] as List<Object?>? ?? const [])
              TrustedDevice.fromJson(d! as Map<String, Object?>),
          ];
          return HostTrustStore._(hostId, devices, save);
        }
      }
    } on Object {
      // Unreadable: start over.
    }
    final store = HostTrustStore._(_hex(_random(16)), [], save);
    unawaited(store._persist());
    return store;
  }

  /// Stable random identifier of this host (32 hex digits).
  final String hostId;
  final List<TrustedDevice> _devices;
  final Future<void> Function(String json) _save;

  List<TrustedDevice> get devices => List.unmodifiable(_devices);

  /// Whether [token] is the one issued to [clientId].
  bool verify(String clientId, String token) {
    if (token.isEmpty) {
      return false;
    }
    final expected = _find(clientId)?.tokenHash;
    return expected != null && _fixedTimeEquals(expected, _hash(token));
  }

  /// Trusts [clientId] and returns its new token.
  String pair(String clientId, String name, String platform) {
    final token = base64Url.encode(_random(32)).replaceAll('=', '');
    final now = DateTime.now();
    _devices
      ..removeWhere((d) => d.clientId == clientId)
      ..add(
        TrustedDevice(
          clientId: clientId,
          name: name,
          platform: platform,
          tokenHash: _hash(token),
          pairedAt: now,
          lastSeen: now,
        ),
      );
    _changed();
    return token;
  }

  /// Notes a connection of a trusted device under its current name.
  void touch(String clientId, String name, String platform) {
    final index = _devices.indexWhere((d) => d.clientId == clientId);
    if (index >= 0) {
      _devices[index] = _devices[index].copyWith(name: name, platform: platform, lastSeen: DateTime.now());
      _changed();
    }
  }

  bool forget(String clientId) {
    final before = _devices.length;
    _devices.removeWhere((d) => d.clientId == clientId);
    if (_devices.length == before) {
      return false;
    }
    _changed();
    return true;
  }

  TrustedDevice? _find(String clientId) {
    for (final d in _devices) {
      if (d.clientId == clientId) {
        return d;
      }
    }
    return null;
  }

  void _changed() {
    unawaited(_persist());
    notifyListeners();
  }

  Future<void> _persist() => _save(
    jsonEncode({
      'hostId': hostId,
      'devices': [for (final d in _devices) d.toJson()],
    }),
  );

  static String _hash(String token) => sha256.convert(utf8.encode(token)).toString();
}

/// A device viewing this phone.
@immutable
class ViewerInfo {
  const ViewerInfo({
    required this.id,
    required this.clientId,
    required this.name,
    required this.platform,
    required this.address,
    required this.connectedAt,
    this.latency,
  });

  final int id;
  final String clientId;
  final String name;
  final String platform;
  final String address;
  final DateTime connectedAt;
  final Duration? latency;

  ViewerInfo withLatency(Duration latency) => ViewerInfo(
    id: id,
    clientId: clientId,
    name: name,
    platform: platform,
    address: address,
    connectedAt: connectedAt,
    latency: latency,
  );
}

/// A device waiting for the user of this phone: a new device asking to pair,
/// or a paired one asking to connect (with "ask before every connection").
@immutable
class PendingRequest {
  const PendingRequest({
    required this.id,
    required this.clientName,
    required this.platform,
    required this.address,
    required this.knownDevice,
  });

  final int id;
  final String clientName;
  final String platform;
  final String address;
  final bool knownDevice;
}

/// The PIN shown on this phone and the requests waiting for a decision.
/// Mirrors host/src/SpaceLink.Core/Session/PairingCoordinator.cs.
class PairingCoordinator extends ChangeNotifier {
  PairingCoordinator({this.pinLifetime = const Duration(minutes: 5), this.lockout = const Duration(minutes: 1)}) {
    _rotate(notify: false);
  }

  final Duration pinLifetime;
  final Duration lockout;
  final Map<int, (PendingRequest, Completer<bool>)> _pending = {};
  Timer? _rotation;
  DateTime _lockedUntil = DateTime.fromMillisecondsSinceEpoch(0);
  int _nextId = 1;

  late String _pin;

  /// The 6-digit PIN a new device may pair with.
  String get pin => _pin;

  bool get isLockedOut => DateTime.now().isBefore(_lockedUntil);

  List<PendingRequest> get pending => [for (final p in _pending.values) p.$1];

  /// Registers a request; the future completes with true when approved.
  (int, Future<bool>) add(String clientName, String platform, String address, {bool knownDevice = false}) {
    final id = _nextId++;
    final decision = Completer<bool>();
    _pending[id] = (
      PendingRequest(id: id, clientName: clientName, platform: platform, address: address, knownDevice: knownDevice),
      decision,
    );
    notifyListeners();
    return (id, decision.future);
  }

  void remove(int id) {
    if (_pending.remove(id) != null) {
      notifyListeners();
    }
  }

  void approve(int id) => _decide(id, true);

  void reject(int id) => _decide(id, false);

  /// Compares [pin] with the current PIN in constant time.
  bool check(String pin) => _fixedTimeEquals(pin, _pin);

  /// The PIN was used: a new one replaces it.
  void consumed() => _rotate();

  /// A request used up its wrong PINs: nobody may pair for [lockout].
  void lockOut() {
    _lockedUntil = DateTime.now().add(lockout);
    _rotate();
  }

  @override
  void dispose() {
    _rotation?.cancel();
    for (final (_, decision) in _pending.values) {
      if (!decision.isCompleted) {
        decision.complete(false);
      }
    }
    super.dispose();
  }

  void _decide(int id, bool approved) {
    final decision = _pending[id]?.$2;
    if (decision != null && !decision.isCompleted) {
      decision.complete(approved);
    }
  }

  void _rotate({bool notify = true}) {
    _pin = (Random.secure().nextInt(1000000)).toString().padLeft(6, '0');
    _rotation?.cancel();
    _rotation = Timer(pinLifetime, _rotate);
    if (notify) {
      notifyListeners();
    }
  }
}

final _secure = Random.secure();

List<int> _random(int count) => [for (var i = 0; i < count; i++) _secure.nextInt(256)];

String _hex(List<int> bytes) => [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join();

bool _fixedTimeEquals(String a, String b) {
  if (a.length != b.length) {
    return false;
  }
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}
