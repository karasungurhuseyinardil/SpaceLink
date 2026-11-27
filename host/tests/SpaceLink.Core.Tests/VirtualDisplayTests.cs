using System.Xml.Linq;
using SpaceLink.Core.Display;
using SpaceLink.Core.Session;
using SpaceLink.Protocol;

namespace SpaceLink.Core.Tests;

public sealed class VirtualDisplayModesTests
{
    [Theory]
    [InlineData(2400, 1080, 2400, 1080)] // 20:9 phone, landscape
    [InlineData(1080, 2400, 1080, 2400)] // the same phone held upright
    [InlineData(1440, 2898, 1080, 2160)] // Galaxy S10+ upright (about 18.1:9): nearest shape, not larger than the screen
    [InlineData(2560, 1600, 2560, 1600)] // 16:10 tablet
    [InlineData(2732, 2048, 2048, 1536)] // 4:3 iPad Pro
    [InlineData(800, 360, 1600, 720)]    // smaller than every 20:9 mode: the smallest of that shape
    public void Pick_GivesTheNearestShapeInTheSameOrientation(int width, int height, int expectedWidth, int expectedHeight)
    {
        Assert.Equal((expectedWidth, expectedHeight), VirtualDisplayModes.Pick(width, height));
    }

    [Fact]
    public void EveryLandscapeModeIsAlsoOfferedUpright()
    {
        var all = VirtualDisplayModes.All.ToHashSet();
        Assert.All(all, m => Assert.Contains((m.Height, m.Width), all));
        Assert.Equal(all.Count, VirtualDisplayModes.All.Count); // no duplicates
    }

    [Fact]
    public void DriverSettings_ListAMonitorPerDeviceAndEveryMode()
    {
        var xml = XDocument.Parse(VirtualDisplayModes.BuildDriverSettings());
        Assert.Equal(VirtualDisplayModes.MonitorCount.ToString(System.Globalization.CultureInfo.InvariantCulture), xml.Root!.Element("monitors")!.Element("count")!.Value);
        var modes = xml.Root.Element("resolutions")!.Elements("resolution")
            .Select(r => (int.Parse(r.Element("width")!.Value), int.Parse(r.Element("height")!.Value)))
            .ToList();
        Assert.Equal(VirtualDisplayModes.All, modes);
    }
}

public sealed class VirtualDisplayPolicyTests
{
    /// <summary>A policy over a fake driver with <paramref name="monitors"/> monitors; the shared stream mirrors "fake".</summary>
    private sealed class Rig
    {
        public Rig(HostDisplayMode mode, int monitors = 4)
        {
            Mode = mode;
            Display = new FakeVirtualDisplay { MonitorCount = monitors };
            Shared = new StreamHub(Source, StreamSettings.Default, "fake");
            Policy = new VirtualDisplayPolicy(
                Display,
                Shared,
                (id, settings) =>
                {
                    var hub = new StreamHub(Source, settings, id);
                    Created.Add(hub);
                    return hub;
                },
                () => Mode,
                () => "fake",
                () => StreamSettings.Default)
            {
                MoveViewer = id =>
                {
                    lock (Moves)
                    {
                        Moves.Add(id);
                    }

                    return Task.CompletedTask;
                },
            };
        }

        public HostDisplayMode Mode { get; set; }

        public FakeScreenSource Source { get; } = new FakeScreenSource().WithVirtualMonitors(4);

        public FakeVirtualDisplay Display { get; }

        public StreamHub Shared { get; }

        public VirtualDisplayPolicy Policy { get; }

        public List<StreamHub> Created { get; } = [];

        public List<Guid> Moves { get; } = [];

        public StreamHub HubOf(Guid viewer) => Policy.HubFor(viewer) ?? Shared;
    }

    [Fact]
    public void Pick_IsUsedForEveryViewer_SoTwoDevicesGetTwoShapes()
    {
        Assert.Equal((1080, 2400), VirtualDisplayModes.Pick(1080, 2400));
        Assert.Equal((2560, 1600), VirtualDisplayModes.Pick(2560, 1600));
    }

    [Fact]
    public async Task Extend_GivesEachViewerAMonitorAndAStreamOfItsOwn()
    {
        var rig = new Rig(HostDisplayMode.Extend);
        var phone = Guid.NewGuid();
        var tablet = Guid.NewGuid();

        await rig.Policy.ViewerJoiningAsync(phone, 1080, 2400, CancellationToken.None);
        await rig.Policy.ViewerJoiningAsync(tablet, 2560, 1600, CancellationToken.None);

        Assert.Equal([(0, 1080, 2400, false), (1, 2560, 1600, false)], rig.Display.Shown);
        Assert.Equal("virtual0", rig.HubOf(phone).DisplayId);
        Assert.Equal("virtual1", rig.HubOf(tablet).DisplayId);
        Assert.NotSame(rig.HubOf(phone), rig.HubOf(tablet));
        Assert.Equal([(1080, 2400), (2560, 1600)], rig.Policy.ShownSizes);

        await rig.Policy.ViewerLeftAsync(phone);
        Assert.Equal([0], rig.Display.Hidden);
        Assert.Equal("virtual1", rig.HubOf(tablet).DisplayId); // the other keeps its monitor

        await rig.Policy.ViewerLeftAsync(tablet);
        Assert.Equal([0, 1], rig.Display.Hidden);
        Assert.False(rig.Policy.AnyShown);
    }

    [Fact]
    public async Task MoreViewersThanMonitors_ShareTheHostsStream_UntilAMonitorIsFree()
    {
        var rig = new Rig(HostDisplayMode.Extend, monitors: 1);
        var first = Guid.NewGuid();
        var second = Guid.NewGuid();
        await rig.Policy.ViewerJoiningAsync(first, 1920, 1080, CancellationToken.None);
        await rig.Policy.ViewerJoiningAsync(second, 1080, 2400, CancellationToken.None);

        Assert.Equal("virtual0", rig.HubOf(first).DisplayId);
        Assert.Same(rig.Shared, rig.HubOf(second));

        await rig.Policy.ViewerLeftAsync(first);

        // The freed monitor goes to the waiting viewer, in its shape, and it is moved onto it.
        Assert.Equal((0, 1080, 2400, false), rig.Display.Shown[^1]);
        Assert.Equal("virtual0", rig.HubOf(second).DisplayId);
        Assert.Contains(second, rig.Moves);
    }

    [Fact]
    public async Task RotatingOneDevice_ResizesOnlyItsMonitor_OnTheSameStream()
    {
        var rig = new Rig(HostDisplayMode.Extend);
        var phone = Guid.NewGuid();
        var tablet = Guid.NewGuid();
        await rig.Policy.ViewerJoiningAsync(phone, 2400, 1080, CancellationToken.None);
        await rig.Policy.ViewerJoiningAsync(tablet, 2560, 1600, CancellationToken.None);
        var stream = rig.HubOf(phone);

        await rig.Policy.ViewerResizedAsync(phone, 1080, 2400, CancellationToken.None);

        Assert.Equal((0, 1080, 2400, false), rig.Display.Shown[^1]);
        Assert.Equal(3, rig.Display.Shown.Count); // the tablet's monitor was left alone
        Assert.Same(stream, rig.HubOf(phone)); // no move: the stream announces the new size
    }

    [Fact]
    public async Task SwitchingToMirror_MovesViewersToTheSharedStream_BeforeTheirOwnCloses()
    {
        var rig = new Rig(HostDisplayMode.Extend);
        var viewer = Guid.NewGuid();
        await rig.Policy.ViewerJoiningAsync(viewer, 1920, 1080, CancellationToken.None);
        var own = rig.HubOf(viewer);

        rig.Mode = HostDisplayMode.Mirror;
        await rig.Policy.RefreshAsync();

        Assert.Same(rig.Shared, rig.HubOf(viewer));
        Assert.Contains(viewer, rig.Moves);
        Assert.Equal([0], rig.Display.Hidden);
        Assert.Equal("fake", rig.Shared.DisplayId);
        Assert.NotSame(own, rig.HubOf(viewer));
    }

    [Fact]
    public async Task SecondScreenOnly_AsksForOnlyScreenMonitors_AndViewersWithoutOneShareTheFirst()
    {
        var rig = new Rig(HostDisplayMode.SecondScreenOnly, monitors: 1);
        var first = Guid.NewGuid();
        var second = Guid.NewGuid();
        await rig.Policy.ViewerJoiningAsync(first, 1920, 1080, CancellationToken.None);
        await rig.Policy.ViewerJoiningAsync(second, 1920, 1080, CancellationToken.None);

        Assert.Equal([(0, 1920, 1080, true)], rig.Display.Shown);
        Assert.Same(rig.HubOf(first), rig.HubOf(second)); // the PC's displays are off: nothing else to show
    }

    [Fact]
    public async Task Mirror_OrNoDriver_LeavesViewersOnTheSharedStream()
    {
        var mirror = new Rig(HostDisplayMode.Mirror);
        var viewer = Guid.NewGuid();
        await mirror.Policy.ViewerJoiningAsync(viewer, 1080, 2400, CancellationToken.None);
        Assert.Empty(mirror.Display.Shown);
        Assert.Same(mirror.Shared, mirror.HubOf(viewer));

        var noDriver = new Rig(HostDisplayMode.Extend, monitors: 0);
        await noDriver.Policy.ViewerJoiningAsync(viewer, 1080, 2400, CancellationToken.None);
        Assert.Empty(noDriver.Display.Shown);
        Assert.Same(noDriver.Shared, noDriver.HubOf(viewer));
    }

    [Fact]
    public async Task AMonitorThatCannotBeShown_IsReported_AndTheViewerKeepsTheSharedStream()
    {
        var rig = new Rig(HostDisplayMode.Extend);
        rig.Display.Fail = true;

        var viewer = Guid.NewGuid();
        await rig.Policy.ViewerJoiningAsync(viewer, 1920, 1080, CancellationToken.None);

        Assert.Equal("boom", rig.Policy.LastError);
        Assert.Same(rig.Shared, rig.HubOf(viewer));
        Assert.Equal([0], rig.Display.Hidden); // a half set-up monitor is taken away
        Assert.False(rig.Policy.AnyShown);
    }

    [Fact]
    public async Task HostServer_GivesTwoClientsTheirOwnMonitors_AndFollowsARotation()
    {
        var source = new FakeScreenSource().WithVirtualMonitors(4);
        var display = new FakeVirtualDisplay { MonitorCount = 4 };
        var shared = new StreamHub(source, StreamSettings.Default, "fake");
        var policy = new VirtualDisplayPolicy(
            display, shared, (id, settings) => new StreamHub(source, settings, id),
            () => HostDisplayMode.Extend, () => "fake", () => StreamSettings.Default);
        await using var host = await HostServerTests.TestHost.StartAsync(video: shared);
        host.Server.DisplayPolicy = policy;
        var phoneToken = host.Trust("Pixel 8", "phone");
        var tabletToken = host.Trust("Tab S9", "tablet");

        var phone = await HostServerTests.TestClient.ConnectAsync(host.Server.Port);
        Assert.Equal(AuthStatus.Ok, (await phone.HandshakeAsync("Pixel 8", phoneToken, "phone")).Status);
        Assert.Equal("virtual0", MessageCodec.DecodeDisplayConfig((await phone.ReceiveAsync(MessageType.DisplayConfig))!.Value.Span).DisplayName);

        var tablet = await HostServerTests.TestClient.ConnectAsync(host.Server.Port);
        Assert.Equal(AuthStatus.Ok, (await tablet.HandshakeAsync("Tab S9", tabletToken, "tablet")).Status);
        Assert.Equal("virtual1", MessageCodec.DecodeDisplayConfig((await tablet.ReceiveAsync(MessageType.DisplayConfig))!.Value.Span).DisplayName);

        // Hello said 2400 x 1080 for both; the phone turns upright.
        await phone.SendAsync(MessageType.ClientDisplay, MessageCodec.EncodeClientDisplay(new ClientDisplayMessage(1080, 2400)));
        await host.WaitForAsync(() => display.Shown.Contains((0, 1080, 2400, false)));
        await host.WaitForSessionsAsync(2, s => s.ClientId != "phone" || s.ScreenHeight == 2400);

        await phone.SendAsync(MessageType.Goodbye, MessageCodec.EncodeGoodbye(new GoodbyeMessage("user_disconnect")));
        await phone.DisposeAsync();
        await host.WaitForAsync(() => display.Hidden.Contains(0));
        Assert.DoesNotContain(1, display.Hidden);

        await tablet.SendAsync(MessageType.Goodbye, MessageCodec.EncodeGoodbye(new GoodbyeMessage("user_disconnect")));
        await tablet.DisposeAsync();
        await host.WaitForAsync(() => display.Hidden.Contains(1));
    }

    [Fact]
    public async Task HostServer_MovesAConnectedClient_WhenTheModeChanges()
    {
        var source = new FakeScreenSource().WithVirtualMonitors(4);
        var display = new FakeVirtualDisplay { MonitorCount = 4 };
        var shared = new StreamHub(source, StreamSettings.Default, "fake");
        var mode = HostDisplayMode.Extend;
        var policy = new VirtualDisplayPolicy(
            display, shared, (id, settings) => new StreamHub(source, settings, id),
            () => mode, () => "fake", () => StreamSettings.Default);
        await using var host = await HostServerTests.TestHost.StartAsync(video: shared);
        host.Server.DisplayPolicy = policy;
        var token = host.Trust("Pixel 8");

        var client = await HostServerTests.TestClient.ConnectAsync(host.Server.Port);
        Assert.Equal(AuthStatus.Ok, (await client.HandshakeAsync("Pixel 8", token)).Status);
        Assert.Equal("virtual0", MessageCodec.DecodeDisplayConfig((await client.ReceiveAsync(MessageType.DisplayConfig))!.Value.Span).DisplayName);

        mode = HostDisplayMode.Mirror;
        await policy.RefreshAsync();

        // Same connection, new picture: the shared stream of the PC's display.
        Assert.Equal("Fake display", MessageCodec.DecodeDisplayConfig((await client.ReceiveAsync(MessageType.DisplayConfig))!.Value.Span).DisplayName);
        Assert.Equal([0], display.Hidden);
        await host.WaitForSessionsAsync(1);
    }

    [Fact]
    public void ClientDisplay_OutOfRange_IsAProtocolError()
    {
        Assert.Throws<ProtocolException>(() => MessageCodec.DecodeClientDisplay(MessageCodec.EncodeClientDisplay(new ClientDisplayMessage(0, 100))));
        Assert.Equal(new ClientDisplayMessage(1080, 2400), MessageCodec.DecodeClientDisplay(MessageCodec.EncodeClientDisplay(new ClientDisplayMessage(1080, 2400))));
    }
}

/// <summary>Records what it was asked to show and hide; monitor n is known to the stream source as "virtual{n}".</summary>
internal sealed class FakeVirtualDisplay : IVirtualDisplay
{
    public List<(int Monitor, int Width, int Height, bool OnlyScreen)> Shown { get; } = [];

    public List<int> Hidden { get; } = [];

    public bool Fail { get; set; }

    public int MonitorCount { get; init; } = 1;

    public Task<string> ShowAsync(int monitor, int width, int height, bool onlyScreen, CancellationToken cancellationToken)
    {
        if (Fail)
        {
            throw new InvalidOperationException("boom");
        }

        lock (Shown)
        {
            Shown.Add((monitor, width, height, onlyScreen));
        }

        return Task.FromResult($"virtual{monitor}");
    }

    public Task HideAsync(int monitor)
    {
        lock (Hidden)
        {
            Hidden.Add(monitor);
        }

        return Task.CompletedTask;
    }
}
