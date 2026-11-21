import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spacelink_client/core/protocol/pairing_link.dart';

/// Runs protocol-fixtures/pairing-links.json. The C# host runs the same file
/// (host/tests/SpaceLink.Core.Tests/PairingLinkTests.cs).
void main() {
  final fixtures =
      jsonDecode(File('../protocol-fixtures/pairing-links.json').readAsStringSync()) as Map<String, Object?>;

  for (final f in (fixtures['links']! as List).cast<Map<String, Object?>>()) {
    test('${f['name']} formats and parses exactly', () {
      final link = PairingLink(
        addresses: (f['addresses']! as List).cast<String>(),
        port: f['port']! as int,
        hostId: f['hostId']! as String,
        hostName: f['hostName']! as String,
        pin: f['pin']! as String,
        certificate: (f['certificate'] as String?) ?? '',
      );
      expect(link.toString(), f['text']);
      final parsed = PairingLink.tryParse(f['text']! as String)!;
      expect(parsed.toString(), f['text']);
      expect(parsed.addresses, link.addresses);
      expect(parsed.hostName, link.hostName);
      expect(parsed.pin, link.pin);
      expect(parsed.certificate, link.certificate);
      expect(parsed.uris.first.toString(), 'wss://${link.addresses.first}:${link.port}/');
    });
  }

  for (final text in (fixtures['invalid']! as List).cast<String>()) {
    test('"$text" is not a pairing link', () => expect(PairingLink.tryParse(text), isNull));
  }
}
