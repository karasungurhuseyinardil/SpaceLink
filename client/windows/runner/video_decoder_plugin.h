#ifndef RUNNER_VIDEO_DECODER_PLUGIN_H_
#define RUNNER_VIDEO_DECODER_PLUGIN_H_

#include <flutter/plugin_registrar_windows.h>

// The `spacelink/video` method channel on Windows: decodes the host's H.264
// stream with Media Foundation and shows it in a Flutter pixel-buffer
// texture. Methods: start({width, height}) -> textureId,
// decode({data, key, timeUs}) -> accepted, stop().
// The Dart side is client/lib/platform/channel_video_decoder.dart.
void RegisterVideoDecoderPlugin(flutter::PluginRegistrarWindows* registrar);

#endif  // RUNNER_VIDEO_DECODER_PLUGIN_H_
