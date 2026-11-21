import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:web/web.dart' as web;

import '../core/protocol/messages.dart';
import '../core/video/h264.dart';
import '../core/video/video_decoder.dart';

/// Decodes the host's H.264 stream with the browser's WebCodecs and draws
/// each picture on a canvas shown through an HtmlElementView (see
/// [videoViewType]). WebCodecs exists only in secure contexts: the page must
/// come over https (SpaceLink Host serves it) or from localhost.
///
/// The stream is Annex B; WebCodecs takes Annex B when the configuration has
/// no `description`, so access units go in unchanged. The codec string
/// (avc1.PPCCLL) comes from the SPS of the first key frame.
class WebVideoDecoder implements VideoDecoder {
  static int _nextView = 1;

  /// The canvas keeps its last picture.
  @override
  Stream<void> get pictureLost => const Stream.empty();

  /// WebCodecs crops to the picture.
  @override
  Stream<DecodedBuffer> get bufferSizes => const Stream.empty();

  web.VideoDecoder? _decoder;
  web.HTMLCanvasElement? _canvas;
  web.CanvasRenderingContext2D? _context;
  String? _codec;

  /// Pictures waiting in the browser's decoder above which new delta
  /// frames are refused (and a key frame is asked for) instead of piling up.
  static const _maxQueue = 6;

  @override
  bool get isSupported => web.window.isSecureContext && globalContext.has('VideoDecoder');

  @override
  Future<int> start(DisplayConfigMessage config) async {
    await stop();
    final id = _nextView++;
    final canvas = web.HTMLCanvasElement()
      ..width = config.width
      ..height = config.height;
    canvas.style
      ..width = '100%'
      ..height = '100%'
      ..display = 'block'
      // Pointer events go to Flutter's input layer above, not to the canvas.
      ..pointerEvents = 'none';
    ui_web.platformViewRegistry.registerViewFactory(videoViewType(id), (int _) => canvas);
    _canvas = canvas;
    _context = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
    _decoder = _create();
    _codec = null;
    return id;
  }

  @override
  Future<bool> decode(VideoFrameMessage frame) async {
    var decoder = _decoder;
    if (decoder == null) {
      return false;
    }
    if (decoder.state == 'closed') {
      // An error closed it; start over at the next key frame.
      decoder = _decoder = _create();
      _codec = null;
    }
    if (_codec == null) {
      final codec = frame.isKeyFrame ? codecFromAnnexB(frame.data) : null;
      if (codec == null) {
        return false;
      }
      decoder.configure(
        web.VideoDecoderConfig(codec: codec, optimizeForLatency: true, hardwareAcceleration: 'prefer-hardware'),
      );
      _codec = codec;
    }
    if (!frame.isKeyFrame && decoder.decodeQueueSize > _maxQueue) {
      return false;
    }
    decoder.decode(
      web.EncodedVideoChunk(
        web.EncodedVideoChunkInit(
          type: frame.isKeyFrame ? 'key' : 'delta',
          timestamp: frame.timestampMicroseconds,
          data: frame.data.toJS,
        ),
      ),
    );
    return true;
  }

  @override
  Future<void> stop() async {
    final decoder = _decoder;
    _decoder = null;
    if (decoder != null && decoder.state != 'closed') {
      decoder.close();
    }
    _canvas = null;
    _context = null;
  }

  web.VideoDecoder _create() => web.VideoDecoder(
    web.VideoDecoderInit(
      output: ((web.VideoFrame frame) {
        final canvas = _canvas;
        if (canvas != null) {
          _context?.drawImage(frame, 0, 0, canvas.width, canvas.height);
        }
        frame.close();
      }).toJS,
      error: ((web.DOMException error) {
        // The decoder is now closed; decode() rebuilds it at the next key frame.
        _codec = null;
      }).toJS,
    ),
  );
}

/// The HtmlElementView type showing decoder [id]'s canvas.
String videoViewType(int id) => 'spacelink-video-$id';
