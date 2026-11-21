using System.Runtime.InteropServices;
using SharpGen.Runtime;
using SpaceLink.Core;
using Vortice.MediaFoundation;

namespace SpaceLink.Windows.Video;

/// <summary>
/// H.264 encoder on a Media Foundation transform. Prefers a hardware encoder
/// (Intel Quick Sync, NVIDIA NVENC, AMD AMF, as Windows exposes them) and
/// falls back to the Microsoft software encoder. Input is NV12 in memory;
/// output is Annex B with SPS/PPS in every key frame.
/// </summary>
internal sealed class H264Encoder : IDisposable
{
    private const uint EnumSyncMft = 0x01;
    private const uint EnumHardware = 0x04;
    private const uint EnumSortAndFilter = 0x40;
    private const int NeedMoreInput = unchecked((int)0xC00D6D72); // MF_E_TRANSFORM_NEED_MORE_INPUT
    private const int StreamChange = unchecked((int)0xC00D6D61); // MF_E_TRANSFORM_STREAM_CHANGE
    private const int NoEventsAvailable = unchecked((int)0xC00D3E80); // MF_E_NO_EVENTS_AVAILABLE
    private const int ProvidesSamples = 0x100 | 0x200; // MFT_OUTPUT_STREAM_(CAN_)PROVIDE(S)_SAMPLES
    private const uint ProfileBaseline = 66; // eAVEncH264VProfile_Base: decodable everywhere, no B-frames

    private static readonly Guid LowLatency = new("9c27891a-ed7a-40e1-88e8-b22727a024ee"); // MF_LOW_LATENCY / CODECAPI_AVLowLatencyMode
    private static readonly Guid ForceKeyFrame = new("398c1b98-8353-475a-9ef2-8f265d260345");
    private static readonly Guid RateControlMode = new("1c0608e9-370c-4710-8a58-cb6181c42423");
    private static readonly Guid MeanBitRate = new("f7222374-2144-4815-b550-a37f8e12ee52");
    private static readonly Guid GopSize = new("95f31b26-95a4-41aa-9303-246a7fc6eef1");
    private static readonly Guid BPictureCount = new("8d390aac-dc5c-4200-b57f-814d04babab2");
    private static readonly Lazy<bool> Started = new(() => MediaFactory.MFStartup(useLightVersion: true).Success);

    private readonly IMFTransform _transform;
    private readonly IMFMediaEventGenerator? _events;
    private readonly int _frameSize;
    private readonly bool _providesSamples;
    private readonly int _outputBufferSize;
    private readonly long _frameDuration;
    private int _inputRequests;

    private H264Encoder(IMFTransform transform, string name, bool isHardware, int width, int height, int fps, int bitrateKbps)
    {
        _transform = transform;
        Name = name;
        IsHardware = isHardware;
        _frameSize = width * height * 3 / 2;
        _frameDuration = 10_000_000L / fps;

        var attributes = transform.Attributes;
        if (attributes is not null && TryGetUInt32(attributes, TransformAttributeKeys.TransformAsync) == 1)
        {
            // Asynchronous (hardware) transforms must be unlocked and are driven by events.
            attributes.Set(TransformAttributeKeys.TransformAsyncUnlock, 1u);
            _events = transform.QueryInterface<IMFMediaEventGenerator>();
        }

        attributes?.Set(LowLatency, 1u);

        // Encoders take the output type first.
        using (var output = MediaFactory.MFCreateMediaType())
        {
            output.Set(MediaTypeAttributeKeys.MajorType, MediaTypeGuids.Video);
            output.Set(MediaTypeAttributeKeys.Subtype, VideoFormatGuids.H264);
            output.Set(MediaTypeAttributeKeys.AvgBitrate, (uint)bitrateKbps * 1000);
            MediaFactory.MFSetAttributeSize(output, MediaTypeAttributeKeys.FrameSize, (uint)width, (uint)height);
            MediaFactory.MFSetAttributeRatio(output, MediaTypeAttributeKeys.FrameRate, (uint)fps, 1);
            MediaFactory.MFSetAttributeRatio(output, MediaTypeAttributeKeys.PixelAspectRatio, 1, 1);
            output.Set(MediaTypeAttributeKeys.InterlaceMode, (uint)VideoInterlaceMode.Progressive);
            output.Set(MediaTypeAttributeKeys.Mpeg2Profile, ProfileBaseline);
            transform.SetOutputType(0, output, 0);
        }

        using (var input = MediaFactory.MFCreateMediaType())
        {
            input.Set(MediaTypeAttributeKeys.MajorType, MediaTypeGuids.Video);
            input.Set(MediaTypeAttributeKeys.Subtype, VideoFormatGuids.NV12);
            MediaFactory.MFSetAttributeSize(input, MediaTypeAttributeKeys.FrameSize, (uint)width, (uint)height);
            MediaFactory.MFSetAttributeRatio(input, MediaTypeAttributeKeys.FrameRate, (uint)fps, 1);
            MediaFactory.MFSetAttributeRatio(input, MediaTypeAttributeKeys.PixelAspectRatio, 1, 1);
            input.Set(MediaTypeAttributeKeys.InterlaceMode, (uint)VideoInterlaceMode.Progressive);
            transform.SetInputType(0, input, 0);
        }

        // Best effort: not every encoder supports every setting.
        CodecApi.TrySet(transform, LowLatency, 1);
        CodecApi.TrySet(transform, RateControlMode, 0); // CBR
        CodecApi.TrySet(transform, MeanBitRate, (uint)bitrateKbps * 1000);
        CodecApi.TrySet(transform, BPictureCount, 0);
        CodecApi.TrySet(transform, GopSize, (uint)fps * 4); // a key frame at least every 4 s

        var info = transform.GetOutputStreamInfo(0);
        _providesSamples = (info.Flags & ProvidesSamples) != 0;
        _outputBufferSize = Math.Max(info.Size, width * height);

        transform.ProcessMessage(TMessageType.MessageNotifyBeginStreaming, UIntPtr.Zero);
        transform.ProcessMessage(TMessageType.MessageNotifyStartOfStream, UIntPtr.Zero);
    }

    public string Name { get; }

    public bool IsHardware { get; }

    /// <summary>Diagnostics: event-driven (asynchronous) transform.</summary>
    internal bool IsAsync => _events is not null;

    /// <summary>Diagnostics: the transform allocates its own output samples.</summary>
    internal bool AllocatesOutput => _providesSamples;

    /// <summary>Opens the best encoder that accepts these settings.</summary>
    public static H264Encoder Create(int width, int height, int fps, int bitrateKbps, bool allowHardware = true)
    {
        if (!Started.Value)
        {
            throw new InvalidOperationException("Media Foundation could not be started.");
        }

        var errors = new List<string>();
        var passes = allowHardware ? new[] { (EnumHardware | EnumSortAndFilter, true), (EnumSyncMft | EnumSortAndFilter, false) } : [(EnumSyncMft | EnumSortAndFilter, false)];
        foreach (var (flags, hardware) in passes)
        {
            using var activates = MediaFactory.MFTEnumEx(
                TransformCategoryGuids.VideoEncoder,
                flags,
                new RegisterTypeInfo { GuidMajorType = MediaTypeGuids.Video, GuidSubtype = VideoFormatGuids.NV12 },
                new RegisterTypeInfo { GuidMajorType = MediaTypeGuids.Video, GuidSubtype = VideoFormatGuids.H264 });

            foreach (var activate in activates)
            {
                var name = RepairMojibake(TryGetString(activate, TransformAttributeKeys.MftFriendlyNameAttribute))
                    ?? (hardware ? "Hardware H.264 encoder" : "H.264 encoder");
                IMFTransform? transform = null;
                try
                {
                    transform = activate.ActivateObject<IMFTransform>();
                    return new H264Encoder(transform, name, hardware, width, height, fps, bitrateKbps);
                }
                catch (SharpGenException e)
                {
                    errors.Add($"{name}: {e.Message}");
                    transform?.Dispose();
                    activate.ShutdownObject();
                }
            }
        }

        throw new InvalidOperationException("No H.264 encoder accepted the stream settings. " + string.Join(" ", errors));
    }

    /// <summary>
    /// Encodes one NV12 picture. Returns the frames the encoder finished,
    /// which may be none (a hardware encoder can deliver a frame late; it is
    /// returned by a later call or by <see cref="Poll"/>).
    /// </summary>
    public List<EncodedFrame> Encode(ReadOnlySpan<byte> nv12, TimeSpan timestamp, bool keyFrame)
    {
        if (nv12.Length != _frameSize)
        {
            throw new ArgumentException($"Expected {_frameSize} bytes of NV12, got {nv12.Length}.", nameof(nv12));
        }

        var output = new List<EncodedFrame>();
        if (keyFrame)
        {
            CodecApi.TrySet(_transform, ForceKeyFrame, 1);
        }

        using var sample = CreateInputSample(nv12, timestamp);
        if (_events is null)
        {
            _transform.ProcessInput(0, sample, 0);
            DrainOutput(output);
            return output;
        }

        // Asynchronous: input only when the encoder asked for it.
        while (_inputRequests == 0)
        {
            HandleEvent(_events.GetEvent(0), output);
        }

        _inputRequests--;
        _transform.ProcessInput(0, sample, 0);

        // Wait for this frame's output, but give up as soon as the encoder
        // asks for more input instead (it is then pipelining).
        while (true)
        {
            var type = HandleEvent(_events.GetEvent(0), output);
            if (type == MediaEventTypes.TransformHaveOutput || type == MediaEventTypes.TransformNeedInput)
            {
                break;
            }
        }

        return output;
    }

    /// <summary>Collects frames an asynchronous encoder finished since the last call, without waiting.</summary>
    /// <summary>Changes the mean bitrate while encoding. False when the encoder refuses.</summary>
    public bool SetBitrate(int kbps) => CodecApi.TrySet(_transform, MeanBitRate, (uint)kbps * 1000);

    public List<EncodedFrame> Poll()
    {
        var output = new List<EncodedFrame>();
        if (_events is null)
        {
            return output;
        }

        while (true)
        {
            IMFMediaEvent mediaEvent;
            try
            {
                mediaEvent = _events.GetEvent(1); // MF_EVENT_FLAG_NO_WAIT
            }
            catch (SharpGenException e) when (e.HResult == NoEventsAvailable)
            {
                return output;
            }

            HandleEvent(mediaEvent, output);
        }
    }

    public void Dispose()
    {
        try
        {
            _transform.ProcessMessage(TMessageType.MessageNotifyEndOfStream, UIntPtr.Zero);
            _transform.ProcessMessage(TMessageType.MessageNotifyEndStreaming, UIntPtr.Zero);
        }
        catch (SharpGenException)
        {
            // Shutting down regardless.
        }

        _events?.Dispose();
        _transform.Dispose();
    }

    private MediaEventTypes HandleEvent(IMFMediaEvent mediaEvent, List<EncodedFrame> output)
    {
        using (mediaEvent)
        {
            var type = mediaEvent.EventType;
            if (type == MediaEventTypes.TransformNeedInput)
            {
                _inputRequests++;
            }
            else if (type == MediaEventTypes.TransformHaveOutput)
            {
                DrainOutput(output);
            }

            return type;
        }
    }

    private IMFSample CreateInputSample(ReadOnlySpan<byte> nv12, TimeSpan timestamp)
    {
        var buffer = MediaFactory.MFCreateMemoryBuffer(nv12.Length);
        buffer.Lock(out var pointer, out _, out _);
        try
        {
            unsafe
            {
                nv12.CopyTo(new Span<byte>((void*)pointer, nv12.Length));
            }
        }
        finally
        {
            buffer.Unlock();
        }

        buffer.CurrentLength = nv12.Length;
        var sample = MediaFactory.MFCreateSample();
        sample.AddBuffer(buffer);
        buffer.Dispose();
        sample.SampleTime = timestamp.Ticks; // 100 ns units, as TimeSpan ticks
        sample.SampleDuration = _frameDuration;
        return sample;
    }

    private void DrainOutput(List<EncodedFrame> output)
    {
        while (true)
        {
            IMFSample? allocated = null;
            if (!_providesSamples)
            {
                allocated = MediaFactory.MFCreateSample();
                using var buffer = MediaFactory.MFCreateMemoryBuffer(_outputBufferSize);
                allocated.AddBuffer(buffer);
            }

            var data = new OutputDataBuffer { StreamID = 0, Sample = allocated! };
            var result = _transform.ProcessOutput(0, 1, ref data, out _);
            data.Events?.Dispose();

            if (result.Code == NeedMoreInput)
            {
                allocated?.Dispose();
                return;
            }

            if (result.Code == StreamChange)
            {
                // The encoder revised its output type (some hardware encoders
                // do this once at start); accept its first offer and continue.
                allocated?.Dispose();
                using var revised = _transform.GetOutputAvailableType(0, 0);
                _transform.SetOutputType(0, revised, 0);
                if (_events is not null)
                {
                    return; // An asynchronous encoder announces the frame again with HaveOutput.
                }

                continue;
            }

            result.CheckError();
            var sample = data.Sample;
            try
            {
                output.Add(ToFrame(sample));
            }
            finally
            {
                sample.Dispose();
            }

            if (_events is not null)
            {
                return; // One output per HaveOutput event.
            }
        }
    }

    private static EncodedFrame ToFrame(IMFSample sample)
    {
        using var buffer = sample.ConvertToContiguousBuffer();
        buffer.Lock(out var pointer, out _, out var length);
        byte[] bytes;
        try
        {
            bytes = new byte[length];
            Marshal.Copy(pointer, bytes, 0, length);
        }
        finally
        {
            buffer.Unlock();
        }

        var isKey = TryGetUInt32(sample, SampleAttributeKeys.CleanPoint) == 1;
        return new EncodedFrame(bytes, isKey, TimeSpan.FromTicks(sample.SampleTime));
    }

    private static uint? TryGetUInt32(IMFAttributes attributes, Guid key) =>
        attributes.GetUInt32(key, out var value).Success ? value : null;

    /// <summary>
    /// Some drivers register their name as UTF-8 bytes read as Latin-1
    /// ("IntelÂ® Quick Sync"). Such text is decoded again; anything else is
    /// returned unchanged.
    /// </summary>
    internal static string? RepairMojibake(string? text)
    {
        if (text is null || !text.Any(c => c is >= '' and <= 'ÿ') || text.Any(c => c > 'ÿ'))
        {
            return text;
        }

        try
        {
            var strict = new System.Text.UTF8Encoding(encoderShouldEmitUTF8Identifier: false, throwOnInvalidBytes: true);
            return strict.GetString(System.Text.Encoding.Latin1.GetBytes(text));
        }
        catch (System.Text.DecoderFallbackException)
        {
            return text; // Real Latin-1 text, such as "Encodeur vidéo".
        }
    }

    private static string? TryGetString(IMFAttributes attributes, Guid key)
    {
        try
        {
            return attributes.GetString(key);
        }
        catch (SharpGenException)
        {
            return null;
        }
    }

    /// <summary>
    /// Minimal ICodecAPI access (strmif.h), which Vortice does not wrap: only
    /// SetValue with a VT_UI4 value. Vtable slot 9 = IUnknown (3) + six
    /// methods before SetValue.
    /// </summary>
    private static class CodecApi
    {
        private static readonly Guid Iid = new("901db4c7-31ce-41a2-85dc-8fa0bf41b8da");

        public static unsafe bool TrySet(ComObject transform, Guid api, uint value)
        {
            var iid = Iid;
            if (Marshal.QueryInterface(transform.NativePointer, in iid, out var codecApi) < 0)
            {
                return false;
            }

            try
            {
                var variant = stackalloc byte[24]; // VARIANT on 64-bit
                new Span<byte>(variant, 24).Clear();
                *(ushort*)variant = 19; // VT_UI4
                *(uint*)(variant + 8) = value;
                var setValue = (delegate* unmanaged[Stdcall]<nint, Guid*, void*, int>)(*(nint**)codecApi)[9];
                return setValue(codecApi, &api, variant) >= 0;
            }
            finally
            {
                Marshal.Release(codecApi);
            }
        }
    }
}
