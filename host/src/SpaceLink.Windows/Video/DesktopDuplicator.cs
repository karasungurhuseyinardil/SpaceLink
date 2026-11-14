using Vortice.Direct3D;
using Vortice.Direct3D11;
using Vortice.DXGI;

namespace SpaceLink.Windows.Video;

/// <summary>
/// Copies a display's desktop image into a GPU texture with DXGI Desktop
/// Duplication. Runs on the adapter that drives the display, which is a
/// requirement of the API (it matters on laptops with two GPUs).
/// </summary>
internal sealed class DesktopDuplicator : IDisposable
{
    private const int WaitTimeout = unchecked((int)0x887A0027); // DXGI_ERROR_WAIT_TIMEOUT
    private const int AccessLost = unchecked((int)0x887A0026); // DXGI_ERROR_ACCESS_LOST

    private readonly IDXGIOutput1 _output;
    private IDXGIOutputDuplication? _duplication;

    public DesktopDuplicator(IDXGIAdapter1 adapter, IDXGIOutput output)
    {
        D3D11.D3D11CreateDevice(
            adapter,
            DriverType.Unknown,
            DeviceCreationFlags.BgraSupport | DeviceCreationFlags.VideoSupport,
            [FeatureLevel.Level_11_1, FeatureLevel.Level_11_0],
            out ID3D11Device device,
            out ID3D11DeviceContext context).CheckError();
        Device = device!;
        Context = context!;

        _output = output.QueryInterface<IDXGIOutput1>();
        _duplication = _output.DuplicateOutput(Device);

        // The mode size, in real pixels. Desktop coordinates would be scaled
        // down for a process that is not DPI-aware.
        var mode = _duplication.Description.ModeDescription;
        Width = (int)mode.Width;
        Height = (int)mode.Height;

        Frame = Device.CreateTexture2D(new Texture2DDescription
        {
            Width = (uint)Width,
            Height = (uint)Height,
            MipLevels = 1,
            ArraySize = 1,
            Format = Format.B8G8R8A8_UNorm,
            SampleDescription = new SampleDescription(1, 0),
            Usage = ResourceUsage.Default,
            BindFlags = BindFlags.ShaderResource | BindFlags.RenderTarget,
        });
    }

    public ID3D11Device Device { get; }

    public ID3D11DeviceContext Context { get; }

    public int Width { get; }

    public int Height { get; }

    /// <summary>The latest desktop image (BGRA). Valid once <see cref="TryAcquire"/> returned true.</summary>
    public ID3D11Texture2D Frame { get; }

    /// <summary>
    /// Waits up to <paramref name="timeoutMs"/> for the desktop image to change
    /// and copies it into <see cref="Frame"/>. False when nothing new arrived.
    /// </summary>
    public bool TryAcquire(int timeoutMs)
    {
        // Lost after a mode change, a secure desktop (UAC) or a full-screen
        // app: duplicate again once Windows allows it.
        _duplication ??= TryDuplicate();
        if (_duplication is null)
        {
            Thread.Sleep(timeoutMs);
            return false;
        }

        var result = _duplication.AcquireNextFrame((uint)timeoutMs, out var info, out var resource);
        if (result.Code == WaitTimeout)
        {
            return false;
        }

        if (result.Code == AccessLost)
        {
            _duplication.Dispose();
            _duplication = null;
            return false;
        }

        result.CheckError();
        try
        {
            // Zero means only the mouse moved; the image is unchanged.
            if (info.LastPresentTime == 0)
            {
                return false;
            }

            using var texture = resource!.QueryInterface<ID3D11Texture2D>();
            Context.CopyResource(Frame, texture);
            return true;
        }
        finally
        {
            resource?.Dispose();
            _duplication.ReleaseFrame();
        }
    }

    public void Dispose()
    {
        _duplication?.Dispose();
        Frame.Dispose();
        _output.Dispose();
        Context.Dispose();
        Device.Dispose();
    }

    private IDXGIOutputDuplication? TryDuplicate()
    {
        try
        {
            return _output.DuplicateOutput(Device);
        }
        catch (SharpGen.Runtime.SharpGenException)
        {
            return null;
        }
    }
}
