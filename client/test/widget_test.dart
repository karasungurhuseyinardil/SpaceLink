import 'package:flutter_test/flutter_test.dart';
import 'package:spacelink_client/app.dart';
import 'package:spacelink_client/core/protocol_info.dart';

void main() {
  testWidgets('app shows placeholder connection screen', (tester) async {
    await tester.pumpWidget(const SpaceLinkApp());

    expect(find.text('SpaceLink'), findsOneWidget);
    expect(find.textContaining('Protocol v1'), findsOneWidget);
  });

  test('protocol constants match docs/PROTOCOL.md', () {
    expect(ProtocolInfo.version, 1);
    expect(ProtocolInfo.defaultPort, 47800);
    expect(ProtocolInfo.mdnsServiceType, '_spacelink._tcp');
  });

  test('message type wire values are stable', () {
    expect({for (final t in MessageType.values) t.name: t.wireValue}, {
      'hello': 1,
      'helloAck': 2,
      'displayConfig': 3,
      'videoFrame': 4,
      'inputEvent': 5,
      'ping': 6,
      'pong': 7,
      'goodbye': 8,
    });
  });
}
