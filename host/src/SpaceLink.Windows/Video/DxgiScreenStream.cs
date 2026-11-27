using System.Diagnostics;
using System.Runtime.CompilerServices;
using System.Threading.Channels;
using SpaceLink.Core;
using Vortice.DXGI;

namespace SpaceLink.Windows.Video;

/// <summary>Displays of this PC, streamed with Desktop Duplication and Media Foundation.</summary>
public sealed class DxgiScreenStreamSource : IScreenStreamSource
{
    public IReadOnlyList<DisplayInfo> GetDisplays()
    {
        var displays = new List<DisplayInfo>();
        var virtualDevices = SpaceLink.Windows.Display.WindowsVirtualDisplay.FindDevices();
        ForEachOutput((adapter, output, description) =>
        {
            var bounds = description.DesktopCoordinates;
            displays.Add(new DisplayInfo(
                Id: description.DeviceName,
                Name: $"{description.DeviceName.TrimStart('\\', '.')} ({adapter.Description1.Description})",
                Width: bounds.Right - bounds.Left,
                Height: bounds.Bottom - bounds.Top,
                RefreshRateHz: 0,
                IsPrimary: bounds.Left == 0 && bounds.Top == 0,
                IsVirtual: virtualDevices.Contains(description.DeviceName),
                Left: bounds.Left,
                Top: bounds.Top));
            return false;
        });
        return displays;
    }

    public IScreenStream Open(DisplayInfo display, StreamSettings settings) => new DxgiScreenStream(display.Id, settings);

    /// <summary>Calls <paramref name="visit"/> for every output attached to the desktop until it returns true.</summary>
    internal static void ForEachOutput(Func<IDXGIAdapter1, IDXGIOutput, OutputDescription, bool> visit)
    {
        using var factory = DXGI.CreateDXGIFactory1<IDXGIFactory1>();
        for (uint a = 0; factory.EnumAdapters1(a, out var adapter).Success; a++)
        {
            using (adapter)
            {
                for (uint o = 0; adapter.EnumOutputs(o, out var output).Success; o++)
                {
                    using (output)
                    {
                        var description = output.Description;
                        if (description.AttachedToDesktop && visit(adapter, output, description))
                        {
                            return;
                        }
                    }
                }
            }
        }
    }
}

/// <summary>
/// Capture-and-encode loop for one display on a dedicated thread: Desktop
/// Duplication → GPU scale and NV12 conversion → H.264. All DirectX and
/// Media Foundation objects are created and used on that thread only.
/// </summary>
internal sealed class DxgiScreenStream : IScreenStream
{
    private const int IdleWaitMs = 100;

    private readonly Channel<EncodedFrame> _frames = Channel.CreateBounded<EncodedFrame>(
        new BoundedChannelOptions(8) { SingleReader = true, SingleWriter = true, FullMode = BoundedChannelFullMode.Wait });

    private readonly CancellationTokenSource _stop = new();
    private readonly Thread _thread;
    private volatile bool _keyFrameRequested = true;
    private volatile int _requestedKbps;
    private TaskCompletionSource<ScreenStill?>? _stillRequest;

    public DxgiScreenStream(string displayId, StreamSettings settings)
    {
        var ready = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        _thread = new Thread(() => Run(displayId, settings, ready)) { IsBackground = true, Name = "SpaceLink capture" };
        _thread.Start();

        // Surface setup errors (no display, no encoder) to the caller.
        ready.Task.GetAwaiter().GetResult();
    }

    public VideoStreamFormat Format { get; private set; } = null!;

    public string EncoderName { get; private set; } = string.Empty;

    public event Action<CursorPosition, CursorShape?>? CursorChanged;

    public void RequestKeyFrame() => _keyFrameRequested = true;

    public void SetBitrate(int kbps) => _requestedKbps = kbps;

    /// <summary>Read on the capture thread at its next turn (within about 100 ms).</summary>
    public Task<ScreenStill?> CaptureStillAsync(CancellationToken cancellationToken)
    {
        var request = new TaskCompletionSource<ScreenStill?>(TaskCreationOptions.RunContinuationsAsynchronously);
        var current = Interlocked.CompareExchange(ref _stillRequest, request, null) ?? request;
        return current.Task.WaitAsync(cancellationToken);
    }

    public async IAsyncEnumerable<EncodedFrame> ReadFramesAsync([EnumeratorCancellation] CancellationToken cancellationToken)
    {
        await foreach (var frame in _frames.Reader.ReadAllAsync(cancellationToken).ConfigureAwait(false))
        {
            yield return frame;
        }
    }

    public ValueTask DisposeAsync()
    {
        _stop.Cancel();
        _thread.Join();
        _stop.Dispose();
        return ValueTask.CompletedTask;
    }

    /// <summary>
    /// Largest even size within the limits that keeps the display's aspect ratio.
    /// The limits are for the long and the short side, so a portrait display
    /// (a virtual one for a phone held upright) is not shrunk to fit a landscape box.
    /// </summary>
    internal static (int Width, int Height) FitWithin(int width, int height, int maxWidth, int maxHeight)
    {
        if ((height > width) != (maxHeight > maxWidth))
        {
            (maxWidth, maxHeight) = (maxHeight, maxWidth);
        }

        var scale = Math.Min(1.0, Math.Min((double)maxWidth / width, (double)maxHeight / height));
        return ((int)(width * scale) & ~1, (int)(height * scale) & ~1);
    }

    private void Run(string displayId, StreamSettings settings, TaskCompletionSource ready)
    {
        DesktopDuplicator? duplicator = null;
        Nv12Converter? converter = null;
        H264Encoder? encoder = null;
        try
        {
            DxgiScreenStreamSource.ForEachOutput((adapter, output, description) =>
            {
                if (description.DeviceName != displayId)
                {
                    return false;
                }

                duplicator = new DesktopDuplicator(adapter, output);
                return true;
            });
            if (duplicator is null)
            {
                throw new InvalidOperationException($"Display {displayId} is not attached to the desktop.");
            }

            duplicator.CursorChanged = (position, shape) => CursorChanged?.Invoke(position, shape);
            var (width, height) = FitWithin(duplicator.Width, duplicator.Height, settings.MaxWidth, settings.MaxHeight);
            converter = new Nv12Converter(duplicator.Device, duplicator.Context, duplicator.Frame, duplicator.Width, duplicator.Height, width, height);
            encoder = H264Encoder.Create(width, height, settings.FramesPerSecond, settings.BitrateKbps);
            Format = new VideoStreamFormat("h264", width, height, settings.FramesPerSecond, settings.BitrateKbps);
            EncoderName = encoder.Name;
        }
        catch (Exception e)
        {
            encoder?.Dispose();
            converter?.Dispose();
            duplicator?.Dispose();
            ready.SetException(e);
            return;
        }

        ready.SetResult();
        try
        {
            Loop(duplicator, converter, encoder, settings.FramesPerSecond);
        }
        catch (OperationCanceledException)
        {
            // Stopped.
        }
        catch (Exception e)
        {
            _frames.Writer.TryComplete(e);
        }
        finally
        {
            _frames.Writer.TryComplete();
            encoder.Dispose();
            converter.Dispose();
            duplicator.Dispose();
        }
    }

    /// <summary>Copies the latest desktop image back from the GPU (capture thread only).</summary>
    private static ScreenStill ReadStill(DesktopDuplicator duplicator)
    {
        using var staging = duplicator.Device.CreateTexture2D(new Vortice.Direct3D11.Texture2DDescription
        {
            Width = (uint)duplicator.Width,
            Height = (uint)duplicator.Height,
            MipLevels = 1,
            ArraySize = 1,
            Format = Vortice.DXGI.Format.B8G8R8A8_UNorm,
            SampleDescription = new Vortice.DXGI.SampleDescription(1, 0),
            Usage = Vortice.Direct3D11.ResourceUsage.Staging,
            CPUAccessFlags = Vortice.Direct3D11.CpuAccessFlags.Read,
        });
        duplicator.Context.CopyResource(staging, duplicator.Frame);
        var mapped = duplicator.Context.Map(staging, 0, Vortice.Direct3D11.MapMode.Read, Vortice.Direct3D11.MapFlags.None);
        try
        {
            var stride = duplicator.Width * 4;
            var pixels = new byte[stride * duplicator.Height];
            for (var row = 0; row < duplicator.Height; row++)
            {
                unsafe
                {
                    new ReadOnlySpan<byte>((void*)(mapped.DataPointer + (row * (int)mapped.RowPitch)), stride)
                        .CopyTo(pixels.AsSpan(row * stride, stride));
                }
            }

            return new ScreenStill(duplicator.Width, duplicator.Height, stride, pixels);
        }
        finally
        {
            duplicator.Context.Unmap(staging, 0);
        }
    }

    private void Loop(DesktopDuplicator duplicator, Nv12Converter converter, H264Encoder encoder, int fps)
    {
        var clock = Stopwatch.StartNew();
        var interval = TimeSpan.FromSeconds(1.0 / fps);
        var nextDue = TimeSpan.Zero;
        var picture = new byte[converter.FrameSize];
        var havePicture = false;
        var dirty = false;
        var stop = _stop.Token;
        var appliedKbps = 0;

        while (!stop.IsCancellationRequested)
        {
            // Wait no longer than until the next frame is due, so a change
            // that arrived early is not held back.
            var untilDue = nextDue - clock.Elapsed;
            var wait = dirty ? Math.Clamp((int)untilDue.TotalMilliseconds, 0, IdleWaitMs) : IdleWaitMs;
            if (duplicator.TryAcquire(wait))
            {
                dirty = true;
            }

            if (Interlocked.Exchange(ref _stillRequest, null) is { } still)
            {
                still.TrySetResult(havePicture || dirty ? ReadStill(duplicator) : null);
            }

            var requested = _requestedKbps;
            if (requested > 0 && requested != appliedKbps)
            {
                encoder.SetBitrate(requested);
                appliedKbps = requested;
            }

            var now = clock.Elapsed;
            var keyFrame = _keyFrameRequested;
            var encodeNew = dirty && now >= nextDue;
            List<EncodedFrame> encoded;

            if (encodeNew)
            {
                converter.Convert(picture);
                havePicture = true;
            }

            if (encodeNew || (keyFrame && havePicture))
            {
                _keyFrameRequested = false;
                encoded = encoder.Encode(picture, now, keyFrame);
                dirty = false;
                nextDue = now + interval;
            }
            else
            {
                encoded = encoder.Poll();
            }

            foreach (var frame in encoded)
            {
                _frames.Writer.WriteAsync(frame, stop).AsTask().GetAwaiter().GetResult();
            }
        }
    }
}
