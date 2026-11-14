import '../protocol/messages.dart';

/// Decodes the host's H.264 stream into a texture the UI shows with a
/// Texture widget. Implementations live in lib/platform/ (Android
/// MediaCodec, Windows Media Foundation); web gets [UnsupportedVideoDecoder]
/// until milestone 4.
abstract interface class VideoDecoder {
  /// False where this platform cannot decode the stream yet.
  bool get isSupported;

  /// Starts, or restarts with a new format, and returns the texture id.
  Future<int> start(DisplayConfigMessage config);

  /// Queues one encoded picture. False when the decoder could not take it;
  /// the caller should then ask the host for a key frame.
  Future<bool> decode(VideoFrameMessage frame);

  /// Stops decoding and releases the texture.
  Future<void> stop();
}

class UnsupportedVideoDecoder implements VideoDecoder {
  const UnsupportedVideoDecoder();

  @override
  bool get isSupported => false;

  @override
  Future<int> start(DisplayConfigMessage config) => throw UnsupportedError('Video decoding is not available here.');

  @override
  Future<bool> decode(VideoFrameMessage frame) async => false;

  @override
  Future<void> stop() async {}
}
