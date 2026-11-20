import 'package:flutter_test/flutter_test.dart';
import 'package:spacelink_client/core/video/h264.dart';

void main() {
  test('codec string comes from the SPS profile, constraints and level', () {
    // AUD, then SPS: Baseline (0x42), constraint flags 0xc0, level 3.1 (0x1f).
    final unit = [0, 0, 0, 1, 0x09, 0xf0, 0, 0, 0, 1, 0x67, 0x42, 0xc0, 0x1f, 0xda, 0, 0, 1, 0x68, 0xce];
    expect(codecFromAnnexB(unit), 'avc1.42c01f');
  });

  test('no SPS, no codec string', () {
    expect(codecFromAnnexB([0, 0, 0, 1, 0x41, 0x9a, 0x02, 0, 0, 0]), isNull);
  });
}
