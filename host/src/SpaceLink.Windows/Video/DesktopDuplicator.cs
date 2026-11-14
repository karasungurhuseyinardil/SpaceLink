using System.Runtime.InteropServices;
using SpaceLink.Core;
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
    private byte[] _shapeBuffer = new byte[64 * 64 * 4];
    private (int X, int Y) _hotspot;
    private bool _haveShape;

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

    /// <summary>Called from <see cref="TryAcquire"/> when the pointer moved or changed; the shape is null when unchanged.</summary>
    public Action<CursorPosition, CursorShape?>? CursorChanged { get; set; }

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
            if (info.LastMouseUpdateTime != 0)
            {
                ReportPointer(info);
            }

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

    private void ReportPointer(OutduplFrameInfo info)
    {
        CursorShape? shape = null;
        if (info.PointerShapeBufferSize > 0)
        {
            shape = ReadShape((int)info.PointerShapeBufferSize);
        }

        if (!_haveShape)
        {
            return; // Nothing to draw yet; the first update carries the shape.
        }

        var position = info.PointerPosition;
        var x = position.Position.X + _hotspot.X;
        var y = position.Position.Y + _hotspot.Y;
        var visible = position.Visible && x >= 0 && y >= 0 && x < Width && y < Height;
        CursorChanged?.Invoke(
            new CursorPosition(
                Math.Clamp((int)((long)x * 65535 / Math.Max(1, Width - 1)), 0, 65535),
                Math.Clamp((int)((long)y * 65535 / Math.Max(1, Height - 1)), 0, 65535),
                visible),
            shape);
    }

    private CursorShape? ReadShape(int size)
    {
        if (_shapeBuffer.Length < size)
        {
            _shapeBuffer = new byte[size];
        }

        var handle = GCHandle.Alloc(_shapeBuffer, GCHandleType.Pinned);
        OutduplPointerShapeInfo shapeInfo;
        try
        {
            if (_duplication!.GetFramePointerShape((uint)size, handle.AddrOfPinnedObject(), out _, out shapeInfo).Failure)
            {
                return null;
            }
        }
        finally
        {
            handle.Free();
        }

        try
        {
            var (width, height, rgba) = CursorConverter.ToRgba(
                (uint)shapeInfo.Type,
                (int)shapeInfo.Width,
                (int)shapeInfo.Height,
                (int)shapeInfo.Pitch,
                _shapeBuffer.AsSpan(0, size));
            if (width is < 1 or > 256 || height is < 1 or > 256)
            {
                return null;
            }

            _hotspot = (shapeInfo.HotSpot.X, shapeInfo.HotSpot.Y);
            _haveShape = true;
            return new CursorShape(width, height, _hotspot.X, _hotspot.Y, Width, rgba);
        }
        catch (NotSupportedException)
        {
            return null;
        }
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
