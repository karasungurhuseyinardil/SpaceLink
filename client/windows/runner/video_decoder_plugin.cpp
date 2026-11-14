#include "video_decoder_plugin.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <flutter/texture_registrar.h>
#include <mfapi.h>
#include <mferror.h>
#include <mfidl.h>
#include <mftransform.h>
#include <wrl/client.h>

#include <algorithm>
#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <memory>
#include <mutex>
#include <thread>
#include <vector>

using Microsoft::WRL::ComPtr;

namespace {

constexpr size_t kMaxQueuedFrames = 8;

struct EncodedFrame {
  std::vector<uint8_t> data;
  bool key = false;
  int64_t time_us = 0;
};

// Converts one NV12 picture (Y plane, then interleaved UV) to RGBA with the
// BT.709 limited-range matrix, which is what the host encodes with.
void Nv12ToRgba(const uint8_t* y_plane, const uint8_t* uv_plane, int pitch,
                int width, int height, uint8_t* rgba) {
  for (int row = 0; row < height; ++row) {
    const uint8_t* y = y_plane + static_cast<size_t>(row) * pitch;
    const uint8_t* uv = uv_plane + static_cast<size_t>(row / 2) * pitch;
    uint8_t* out = rgba + static_cast<size_t>(row) * width * 4;
    for (int col = 0; col < width; ++col) {
      const int c = 298 * (std::max(0, y[col] - 16));
      const int u = uv[col & ~1] - 128;
      const int v = uv[(col & ~1) + 1] - 128;
      const int r = (c + 459 * v + 128) >> 8;
      const int g = (c - 55 * u - 136 * v + 128) >> 8;
      const int b = (c + 541 * u + 128) >> 8;
      out[0] = static_cast<uint8_t>(std::clamp(r, 0, 255));
      out[1] = static_cast<uint8_t>(std::clamp(g, 0, 255));
      out[2] = static_cast<uint8_t>(std::clamp(b, 0, 255));
      out[3] = 255;
      out += 4;
    }
  }
}

// Decodes on its own thread and keeps the latest picture as RGBA.
class Decoder {
 public:
  Decoder(flutter::TextureRegistrar* textures, int width, int height)
      : textures_(textures), width_(width), height_(height) {
    front_.resize(static_cast<size_t>(width) * height * 4);
    back_.resize(front_.size());
    pixel_buffer_.width = width;
    pixel_buffer_.height = height;
    pixel_buffer_.buffer = front_.data();

    texture_ = std::make_unique<flutter::TextureVariant>(
        flutter::PixelBufferTexture([this](size_t, size_t) -> const FlutterDesktopPixelBuffer* {
          // Called on the raster thread; the buffer stays valid until the next swap.
          std::lock_guard<std::mutex> lock(picture_mutex_);
          pixel_buffer_.buffer = front_.data();
          return &pixel_buffer_;
        }));
    texture_id_ = textures_->RegisterTexture(texture_.get());
    thread_ = std::thread([this] { Run(); });
  }

  ~Decoder() {
    {
      std::lock_guard<std::mutex> lock(queue_mutex_);
      stopping_ = true;
    }
    queue_ready_.notify_all();
    thread_.join();
    textures_->UnregisterTexture(texture_id_);
  }

  int64_t texture_id() const { return texture_id_; }

  // False when the frame cannot be used (queue full, or the decoder failed
  // since the last call); the caller then asks the host for a key frame.
  bool Enqueue(EncodedFrame frame) {
    if (failed_.exchange(false)) {
      waiting_for_key_ = true;
      return false;
    }
    std::lock_guard<std::mutex> lock(queue_mutex_);
    if (waiting_for_key_ && !frame.key) {
      return true;  // Skip until a decoder can start; the key frame is already asked for.
    }
    if (queue_.size() >= kMaxQueuedFrames) {
      waiting_for_key_ = true;
      return false;
    }
    waiting_for_key_ = false;
    queue_.push_back(std::move(frame));
    queue_ready_.notify_one();
    return true;
  }

 private:
  void Run() {
    CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    MFStartup(MF_VERSION, MFSTARTUP_LITE);
    if (FAILED(CreateTransform())) {
      failed_ = true;
    }

    while (true) {
      EncodedFrame frame;
      {
        std::unique_lock<std::mutex> lock(queue_mutex_);
        queue_ready_.wait(lock, [this] { return stopping_ || !queue_.empty(); });
        if (stopping_) {
          break;
        }
        frame = std::move(queue_.front());
        queue_.pop_front();
      }
      if (transform_ && FAILED(DecodeOne(frame))) {
        // Flush so the next key frame starts from a clean state.
        transform_->ProcessMessage(MFT_MESSAGE_COMMAND_FLUSH, 0);
        failed_ = true;
      }
    }

    transform_.Reset();
    MFShutdown();
    CoUninitialize();
  }

  HRESULT CreateTransform() {
    MFT_REGISTER_TYPE_INFO input = {MFMediaType_Video, MFVideoFormat_H264};
    IMFActivate** activates = nullptr;
    UINT32 count = 0;
    HRESULT hr = MFTEnumEx(MFT_CATEGORY_VIDEO_DECODER,
                           MFT_ENUM_FLAG_SYNCMFT | MFT_ENUM_FLAG_SORTANDFILTER,
                           &input, nullptr, &activates, &count);
    if (FAILED(hr) || count == 0) {
      return FAILED(hr) ? hr : MF_E_TOPO_CODEC_NOT_FOUND;
    }
    hr = activates[0]->ActivateObject(IID_PPV_ARGS(&transform_));
    for (UINT32 i = 0; i < count; ++i) {
      activates[i]->Release();
    }
    CoTaskMemFree(activates);
    if (FAILED(hr)) {
      return hr;
    }

    ComPtr<IMFAttributes> attributes;
    if (SUCCEEDED(transform_->GetAttributes(&attributes))) {
      attributes->SetUINT32(MF_LOW_LATENCY, TRUE);
    }

    ComPtr<IMFMediaType> type;
    MFCreateMediaType(&type);
    type->SetGUID(MF_MT_MAJOR_TYPE, MFMediaType_Video);
    type->SetGUID(MF_MT_SUBTYPE, MFVideoFormat_H264);
    MFSetAttributeSize(type.Get(), MF_MT_FRAME_SIZE, width_, height_);
    hr = transform_->SetInputType(0, type.Get(), 0);
    if (FAILED(hr)) {
      return hr;
    }
    hr = SelectNv12Output();
    if (SUCCEEDED(hr)) {
      transform_->ProcessMessage(MFT_MESSAGE_NOTIFY_BEGIN_STREAMING, 0);
      transform_->ProcessMessage(MFT_MESSAGE_NOTIFY_START_OF_STREAM, 0);
    }
    return hr;
  }

  HRESULT SelectNv12Output() {
    for (DWORD i = 0;; ++i) {
      ComPtr<IMFMediaType> type;
      HRESULT hr = transform_->GetOutputAvailableType(0, i, &type);
      if (FAILED(hr)) {
        return hr;
      }
      GUID subtype{};
      if (SUCCEEDED(type->GetGUID(MF_MT_SUBTYPE, &subtype)) && subtype == MFVideoFormat_NV12) {
        hr = transform_->SetOutputType(0, type.Get(), 0);
        if (SUCCEEDED(hr)) {
          UINT32 coded_width = 0, coded_height = 0;
          MFGetAttributeSize(type.Get(), MF_MT_FRAME_SIZE, &coded_width, &coded_height);
          coded_width_ = static_cast<int>(coded_width);
          coded_height_ = static_cast<int>(coded_height);
        }
        return hr;
      }
    }
  }

  HRESULT DecodeOne(const EncodedFrame& frame) {
    ComPtr<IMFMediaBuffer> buffer;
    HRESULT hr = MFCreateMemoryBuffer(static_cast<DWORD>(frame.data.size()), &buffer);
    if (FAILED(hr)) return hr;
    BYTE* bytes = nullptr;
    buffer->Lock(&bytes, nullptr, nullptr);
    std::copy(frame.data.begin(), frame.data.end(), bytes);
    buffer->Unlock();
    buffer->SetCurrentLength(static_cast<DWORD>(frame.data.size()));

    ComPtr<IMFSample> sample;
    MFCreateSample(&sample);
    sample->AddBuffer(buffer.Get());
    sample->SetSampleTime(frame.time_us * 10);
    hr = transform_->ProcessInput(0, sample.Get(), 0);
    if (FAILED(hr)) return hr;
    return Drain();
  }

  HRESULT Drain() {
    while (true) {
      MFT_OUTPUT_STREAM_INFO info{};
      transform_->GetOutputStreamInfo(0, &info);
      const DWORD size = std::max<DWORD>(info.cbSize,
          static_cast<DWORD>(std::max(coded_width_, width_)) * (std::max(coded_height_, height_) + 32) * 3 / 2);

      ComPtr<IMFSample> sample;
      ComPtr<IMFMediaBuffer> buffer;
      MFCreateSample(&sample);
      MFCreateMemoryBuffer(size, &buffer);
      sample->AddBuffer(buffer.Get());

      MFT_OUTPUT_DATA_BUFFER output{};
      output.pSample = sample.Get();
      DWORD status = 0;
      HRESULT hr = transform_->ProcessOutput(0, 1, &output, &status);
      if (output.pEvents) output.pEvents->Release();

      if (hr == MF_E_TRANSFORM_NEED_MORE_INPUT) return S_OK;
      if (hr == MF_E_TRANSFORM_STREAM_CHANGE) {
        hr = SelectNv12Output();
        if (FAILED(hr)) return hr;
        continue;
      }
      if (FAILED(hr)) return hr;
      Present(sample.Get());
    }
  }

  void Present(IMFSample* sample) {
    ComPtr<IMFMediaBuffer> buffer;
    if (FAILED(sample->ConvertToContiguousBuffer(&buffer))) return;

    // Pitch: the decoder may pad rows; read it from the 2D buffer when available.
    ComPtr<IMF2DBuffer> buffer2d;
    BYTE* data = nullptr;
    LONG pitch = coded_width_ > 0 ? coded_width_ : width_;
    bool locked2d = false;
    if (SUCCEEDED(buffer.As(&buffer2d)) && SUCCEEDED(buffer2d->Lock2D(&data, &pitch))) {
      locked2d = true;
    } else if (FAILED(buffer->Lock(&data, nullptr, nullptr))) {
      return;
    }

    const int rows = coded_height_ > 0 ? coded_height_ : height_;
    const uint8_t* y = data;
    const uint8_t* uv = data + static_cast<size_t>(pitch) * rows;
    Nv12ToRgba(y, uv, pitch, width_, height_, back_.data());

    if (locked2d) buffer2d->Unlock2D(); else buffer->Unlock();

    {
      std::lock_guard<std::mutex> lock(picture_mutex_);
      front_.swap(back_);
    }
    textures_->MarkTextureFrameAvailable(texture_id_);
  }

  flutter::TextureRegistrar* textures_;
  const int width_;
  const int height_;
  int coded_width_ = 0;
  int coded_height_ = 0;

  std::unique_ptr<flutter::TextureVariant> texture_;
  int64_t texture_id_ = -1;
  FlutterDesktopPixelBuffer pixel_buffer_{};
  std::vector<uint8_t> front_;
  std::vector<uint8_t> back_;
  std::mutex picture_mutex_;

  std::thread thread_;
  std::mutex queue_mutex_;
  std::condition_variable queue_ready_;
  std::deque<EncodedFrame> queue_;
  bool stopping_ = false;
  bool waiting_for_key_ = true;
  std::atomic<bool> failed_{false};

  ComPtr<IMFTransform> transform_;
};

class VideoDecoderPlugin : public flutter::Plugin {
 public:
  explicit VideoDecoderPlugin(flutter::PluginRegistrarWindows* registrar)
      : textures_(registrar->texture_registrar()) {
    channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
        registrar->messenger(), "spacelink/video",
        &flutter::StandardMethodCodec::GetInstance());
    channel_->SetMethodCallHandler([this](const auto& call, auto result) {
      Handle(call, std::move(result));
    });
  }

 private:
  void Handle(const flutter::MethodCall<flutter::EncodableValue>& call,
              std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
    const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
    auto arg = [args](const char* key) -> const flutter::EncodableValue* {
      if (!args) return nullptr;
      auto it = args->find(flutter::EncodableValue(key));
      return it == args->end() ? nullptr : &it->second;
    };

    if (call.method_name() == "start") {
      const auto* width = arg("width");
      const auto* height = arg("height");
      if (!width || !height) {
        result->Error("bad_args", "start needs width and height");
        return;
      }
      decoder_.reset();
      decoder_ = std::make_unique<Decoder>(textures_, static_cast<int>(width->LongValue()), static_cast<int>(height->LongValue()));
      result->Success(flutter::EncodableValue(decoder_->texture_id()));
    } else if (call.method_name() == "decode") {
      const auto* data = arg("data");
      const auto* bytes = data ? std::get_if<std::vector<uint8_t>>(data) : nullptr;
      if (!decoder_ || !bytes) {
        result->Success(flutter::EncodableValue(false));
        return;
      }
      EncodedFrame frame;
      frame.data = *bytes;
      const auto* key = arg("key");
      frame.key = key && std::get<bool>(*key);
      const auto* time = arg("timeUs");
      frame.time_us = time ? time->LongValue() : 0;
      result->Success(flutter::EncodableValue(decoder_->Enqueue(std::move(frame))));
    } else if (call.method_name() == "stop") {
      decoder_.reset();
      result->Success();
    } else {
      result->NotImplemented();
    }
  }

  flutter::TextureRegistrar* textures_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::unique_ptr<Decoder> decoder_;
};

// `spacelink/system`: keepScreenOn({on}) keeps the display awake while a
// session is open (client/lib/platform/system_services.dart).
class SystemPlugin : public flutter::Plugin {
 public:
  explicit SystemPlugin(flutter::PluginRegistrarWindows* registrar) {
    channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
        registrar->messenger(), "spacelink/system",
        &flutter::StandardMethodCodec::GetInstance());
    channel_->SetMethodCallHandler([](const auto& call, auto result) {
      if (call.method_name() != "keepScreenOn") {
        result->NotImplemented();
        return;
      }
      bool on = false;
      if (const auto* args = std::get_if<flutter::EncodableMap>(call.arguments())) {
        auto it = args->find(flutter::EncodableValue("on"));
        if (it != args->end()) on = std::get<bool>(it->second);
      }
      // Per thread; this is the platform thread, which lives as long as the app.
      SetThreadExecutionState(on ? (ES_CONTINUOUS | ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED) : ES_CONTINUOUS);
      result->Success();
    });
  }

  ~SystemPlugin() override { SetThreadExecutionState(ES_CONTINUOUS); }

 private:
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

}  // namespace

void RegisterVideoDecoderPlugin(flutter::PluginRegistrarWindows* registrar) {
  registrar->AddPlugin(std::make_unique<VideoDecoderPlugin>(registrar));
  registrar->AddPlugin(std::make_unique<SystemPlugin>(registrar));
}
