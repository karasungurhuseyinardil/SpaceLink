using Vortice.Direct3D11;
using Vortice.DXGI;

namespace SpaceLink.Windows.Video;

/// <summary>
/// Scales a BGRA texture and converts it to NV12 on the GPU with the D3D11
/// video processor, then reads the NV12 picture back into memory for the
/// encoder. Reading back NV12 moves 1.5 bytes per pixel instead of 4.
/// </summary>
internal sealed class Nv12Converter : IDisposable
{
    private readonly ID3D11DeviceContext _context;
    private readonly ID3D11VideoDevice _videoDevice;
    private readonly ID3D11VideoContext _videoContext;
    private readonly ID3D11VideoProcessorEnumerator _enumerator;
    private readonly ID3D11VideoProcessor _processor;
    private readonly ID3D11Texture2D _nv12;
    private readonly ID3D11Texture2D _staging;
    private readonly ID3D11VideoProcessorOutputView _outputView;
    private readonly ID3D11VideoProcessorInputView _inputView;

    public Nv12Converter(ID3D11Device device, ID3D11DeviceContext context, ID3D11Texture2D input, int inputWidth, int inputHeight, int width, int height)
    {
        _context = context;
        Width = width;
        Height = height;
        _videoDevice = device.QueryInterface<ID3D11VideoDevice>();
        _videoContext = context.QueryInterface<ID3D11VideoContext>();

        _enumerator = _videoDevice.CreateVideoProcessorEnumerator(new VideoProcessorContentDescription
        {
            InputFrameFormat = VideoFrameFormat.Progressive,
            InputWidth = (uint)inputWidth,
            InputHeight = (uint)inputHeight,
            InputFrameRate = new Rational(60, 1),
            OutputWidth = (uint)width,
            OutputHeight = (uint)height,
            OutputFrameRate = new Rational(60, 1),
            Usage = VideoUsage.PlaybackNormal,
        });
        _processor = _videoDevice.CreateVideoProcessor(_enumerator, 0);

        _nv12 = device.CreateTexture2D(new Texture2DDescription
        {
            Width = (uint)width,
            Height = (uint)height,
            MipLevels = 1,
            ArraySize = 1,
            Format = Format.NV12,
            SampleDescription = new SampleDescription(1, 0),
            Usage = ResourceUsage.Default,
            BindFlags = BindFlags.RenderTarget,
        });
        _staging = device.CreateTexture2D(new Texture2DDescription
        {
            Width = (uint)width,
            Height = (uint)height,
            MipLevels = 1,
            ArraySize = 1,
            Format = Format.NV12,
            SampleDescription = new SampleDescription(1, 0),
            Usage = ResourceUsage.Staging,
            CPUAccessFlags = CpuAccessFlags.Read,
        });

        _outputView = _videoDevice.CreateVideoProcessorOutputView(_nv12, _enumerator, new VideoProcessorOutputViewDescription
        {
            ViewDimension = VideoProcessorOutputViewDimension.Texture2D,
        });
        _inputView = _videoDevice.CreateVideoProcessorInputView(input, _enumerator, new VideoProcessorInputViewDescription
        {
            ViewDimension = VideoProcessorInputViewDimension.Texture2D,
        });

        // Desktop pictures are all key content; no frame-rate conversion or auto-processing.
        _videoContext.VideoProcessorSetStreamFrameFormat(_processor, 0, VideoFrameFormat.Progressive);
        _videoContext.VideoProcessorSetStreamAutoProcessingMode(_processor, 0, false);
    }

    public int Width { get; }

    public int Height { get; }

    /// <summary>Bytes of one tightly packed NV12 picture.</summary>
    public int FrameSize => Width * Height * 3 / 2;

    /// <summary>Converts the input texture and writes the NV12 picture (Y plane, then interleaved UV) to <paramref name="destination"/>.</summary>
    public void Convert(Span<byte> destination)
    {
        var streams = new VideoProcessorStream[]
        {
            new() { Enable = true, InputSurface = _inputView },
        };
        _videoContext.VideoProcessorBlt(_processor, _outputView, 0, 1, streams).CheckError();
        _context.CopyResource(_staging, _nv12);

        var mapped = _context.Map(_staging, 0, MapMode.Read, Vortice.Direct3D11.MapFlags.None);
        try
        {
            var pitch = (int)mapped.RowPitch;
            // Y rows, then the UV rows (half height), each Width bytes wide.
            for (var row = 0; row < Height * 3 / 2; row++)
            {
                var source = mapped.DataPointer + (row * pitch);
                unsafe
                {
                    new ReadOnlySpan<byte>((void*)source, Width).CopyTo(destination.Slice(row * Width, Width));
                }
            }
        }
        finally
        {
            _context.Unmap(_staging, 0);
        }
    }

    public void Dispose()
    {
        _inputView.Dispose();
        _outputView.Dispose();
        _staging.Dispose();
        _nv12.Dispose();
        _processor.Dispose();
        _enumerator.Dispose();
        _videoContext.Dispose();
        _videoDevice.Dispose();
    }
}
