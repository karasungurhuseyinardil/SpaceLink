/// H.264 helpers that need no platform code.
library;

/// `avc1.PPCCLL` from the first SPS (NAL type 7) in an Annex B access unit,
/// or null when there is none.
String? codecFromAnnexB(List<int> data) {
  for (var i = 0; i + 7 < data.length; i++) {
    final threeByte = data[i] == 0 && data[i + 1] == 0 && data[i + 2] == 1;
    if (!threeByte) {
      continue;
    }
    final header = data[i + 3];
    if (header & 0x1f == 7) {
      String hex(int v) => v.toRadixString(16).padLeft(2, '0');
      return 'avc1.${hex(data[i + 4])}${hex(data[i + 5])}${hex(data[i + 6])}';
    }
  }
  return null;
}
