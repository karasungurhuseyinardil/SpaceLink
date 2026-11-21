import 'dart:async';

import 'package:flutter/services.dart';

import '../core/protocol/messages.dart';
import '../core/video/video_decoder.dart';

/// [VideoDecoder] implemented natively behind the `spacelink/video` method
/// channel: MediaCodec on Android (android/app/src/main/kotlin/.../VideoDecoderPlugin.kt),
/// Media Foundation on Windows (windows/runner/video_decoder_plugin.cpp).
class ChannelVideoDecoder implements VideoDecoder {
  ChannelVideoDecoder({this.isSupported = true}) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'pictureLost') {
        _pictureLost.add(null);
      }
    });
  }

  static const _channel = MethodChannel('spacelink/video');

  final _pictureLost = StreamController<void>.broadcast();

  @override
  Stream<void> get pictureLost => _pictureLost.stream;

  @override
  final bool isSupported;

  @override
  Future<int> start(DisplayConfigMessage config) async {
    final id = await _channel.invokeMethod<int>('start', {'width': config.width, 'height': config.height});
    if (id == null) {
      throw PlatformException(code: 'no_texture', message: 'The decoder returned no texture.');
    }
    return id;
  }

  @override
  Future<bool> decode(VideoFrameMessage frame) async {
    final accepted = await _channel.invokeMethod<bool>('decode', {
      'data': frame.data,
      'key': frame.isKeyFrame,
      'timeUs': frame.timestampMicroseconds,
    });
    return accepted ?? false;
  }

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');
}
