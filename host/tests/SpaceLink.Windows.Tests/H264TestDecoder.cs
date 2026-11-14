using System.Runtime.InteropServices;
using SharpGen.Runtime;
using Vortice.MediaFoundation;

namespace SpaceLink.Windows.Tests;

/// <summary>
/// Decodes H.264 with Windows' own decoder (Microsoft H264 Video Decoder MFT)
/// to prove that the encoder's output is a valid stream. Test-only.
/// </summary>
internal sealed class H264TestDecoder : IDisposable
{
    private const uint EnumSyncMft = 0x01;
    private const uint EnumSortAndFilter = 0x40;
    private const int NeedMoreInput = unchecked((int)0xC00D6D72);
    private const int StreamChange = unchecked((int)0xC00D6D61);

    private readonly IMFTransform _transform;

    public H264TestDecoder(int width, int height)
    {
        MediaFactory.MFStartup(useLightVersion: true);
        using var activates = MediaFactory.MFTEnumEx(
            TransformCategoryGuids.VideoDecoder,
            EnumSyncMft | EnumSortAndFilter,
            new RegisterTypeInfo { GuidMajorType = MediaTypeGuids.Video, GuidSubtype = VideoFormatGuids.H264 },
            null);
        _transform = activates.First().ActivateObject<IMFTransform>();

        using var input = MediaFactory.MFCreateMediaType();
        input.Set(MediaTypeAttributeKeys.MajorType, MediaTypeGuids.Video);
        input.Set(MediaTypeAttributeKeys.Subtype, VideoFormatGuids.H264);
        MediaFactory.MFSetAttributeSize(input, MediaTypeAttributeKeys.FrameSize, (uint)width, (uint)height);
        _transform.SetInputType(0, input, 0);
        SelectNv12Output();
    }

    /// <summary>Size of the decoded pictures, from the decoder's output type.</summary>
    public (int Width, int Height) OutputSize { get; private set; }

    /// <summary>Feeds Annex B access units, drains, and returns the number of pictures decoded.</summary>
    public int Decode(IEnumerable<ReadOnlyMemory<byte>> accessUnits)
    {
        var pictures = 0;
        long time = 0;
        foreach (var unit in accessUnits)
        {
            using var sample = MediaFactory.MFCreateSample();
            using (var buffer = MediaFactory.MFCreateMemoryBuffer(unit.Length))
            {
                buffer.Lock(out var pointer, out _, out _);
                Marshal.Copy(unit.ToArray(), 0, pointer, unit.Length);
                buffer.Unlock();
                buffer.CurrentLength = unit.Length;
                sample.AddBuffer(buffer);
            }

            sample.SampleTime = time;
            time += 333_333;
            _transform.ProcessInput(0, sample, 0);
            pictures += Drain();
        }

        _transform.ProcessMessage(TMessageType.MessageCommandDrain, UIntPtr.Zero);
        return pictures + Drain();
    }

    public void Dispose() => _transform.Dispose();

    private int Drain()
    {
        var pictures = 0;
        while (true)
        {
            var (width, height) = OutputSize;
            using var sample = MediaFactory.MFCreateSample();
            using (var buffer = MediaFactory.MFCreateMemoryBuffer(Math.Max(width, 16) * (Math.Max(height, 16) + 32) * 3 / 2))
            {
                sample.AddBuffer(buffer);
            }

            var data = new OutputDataBuffer { StreamID = 0, Sample = sample };
            var result = _transform.ProcessOutput(0, 1, ref data, out _);
            data.Events?.Dispose();
            if (result.Code == NeedMoreInput)
            {
                return pictures;
            }

            if (result.Code == StreamChange)
            {
                SelectNv12Output();
                continue;
            }

            result.CheckError();
            pictures++;
        }
    }

    private void SelectNv12Output()
    {
        for (var i = 0; ; i++)
        {
            IMFMediaType type;
            try
            {
                type = _transform.GetOutputAvailableType(0, i);
            }
            catch (SharpGenException)
            {
                throw new InvalidOperationException("The decoder offers no NV12 output.");
            }

            using (type)
            {
                if (type.GetGUID(MediaTypeAttributeKeys.Subtype) != VideoFormatGuids.NV12)
                {
                    continue;
                }

                _transform.SetOutputType(0, type, 0);
                var size = type.GetUInt64(MediaTypeAttributeKeys.FrameSize);
                OutputSize = ((int)(size >> 32), (int)(size & 0xFFFFFFFF));
                return;
            }
        }
    }
}

/// <summary>Helpers for inspecting Annex B byte streams.</summary>
internal static class AnnexB
{
    /// <summary>NAL unit types in order of appearance (7 = SPS, 8 = PPS, 5 = IDR slice, 1 = slice, 9 = AUD).</summary>
    public static List<int> NalTypes(ReadOnlySpan<byte> stream)
    {
        var types = new List<int>();
        for (var i = 0; i + 3 < stream.Length; i++)
        {
            if (stream[i] == 0 && stream[i + 1] == 0 && stream[i + 2] == 1)
            {
                types.Add(stream[i + 3] & 0x1F);
                i += 3;
            }
        }

        return types;
    }
}
