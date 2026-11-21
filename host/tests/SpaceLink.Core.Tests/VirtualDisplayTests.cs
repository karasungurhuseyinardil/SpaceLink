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
    public void DriverSettings_ListOneMonitorAndEveryMode()
    {
        var xml = XDocument.Parse(VirtualDisplayModes.BuildDriverSettings());
        Assert.Equal("1", xml.Root!.Element("monitors")!.Element("count")!.Value);
        var modes = xml.Root.Element("resolutions")!.Elements("resolution")
            .Select(r => (int.Parse(r.Element("width")!.Value), int.Parse(r.Element("height")!.Value)))
            .ToList();
        Assert.Equal(VirtualDisplayModes.All, modes);
    }
}

public sealed class VirtualDisplayPolicyTests
{
    [Fact]
    public async Task Extend_ShowsTheMonitorForTheFirstViewer_StreamsIt_AndHidesItWhenTheLastLeaves()
    {
        var (policy, display, hub, _) = Create(HostDisplayMode.Extend);
        var first = Guid.NewGuid();
        var second = Guid.NewGuid();

        await policy.ViewerJoiningAsync(first, 1080, 2400, CancellationToken.None);
        await policy.ViewerJoiningAsync(second, 2560, 1600, CancellationToken.None);

        Assert.Equal([(1080, 2400, false)], display.Shown);
        Assert.Equal("second", hub.DisplayId);
        Assert.Equal((1080, 2400), policy.ShownSize);

        await policy.ViewerLeftAsync(first);
        Assert.Equal((2560, 1600, false), display.Shown[^1]); // the remaining viewer's shape

        await policy.ViewerLeftAsync(second);
        Assert.Equal(1, display.Hidden);
        Assert.Null(policy.ShownSize);
        Assert.Equal("fake", hub.DisplayId);
    }

    [Fact]
    public async Task RotatingTheDevice_ChangesTheMonitorToTheOtherOrientation()
    {
        var (policy, display, _, _) = Create(HostDisplayMode.Extend);
        var viewer = Guid.NewGuid();
        await policy.ViewerJoiningAsync(viewer, 2400, 1080, CancellationToken.None);

        await policy.ViewerResizedAsync(viewer, 1080, 2400, CancellationToken.None);
        await policy.ViewerResizedAsync(viewer, 1080, 2400, CancellationToken.None); // unchanged: nothing to do

        Assert.Equal([(2400, 1080, false), (1080, 2400, false)], display.Shown);
    }

    [Fact]
    public async Task SecondScreenOnly_AsksForTheMonitorAsTheOnlyScreen()
    {
        var (policy, display, _, _) = Create(HostDisplayMode.SecondScreenOnly);
        await policy.ViewerJoiningAsync(Guid.NewGuid(), 1920, 1080, CancellationToken.None);
        Assert.Equal([(1920, 1080, true)], display.Shown);
    }

    [Fact]
    public async Task Mirror_OrNoDriver_LeavesViewersOnThePcDisplay()
    {
        var (mirror, mirrorDisplay, mirrorHub, _) = Create(HostDisplayMode.Mirror);
        await mirror.ViewerJoiningAsync(Guid.NewGuid(), 1080, 2400, CancellationToken.None);
        Assert.Empty(mirrorDisplay.Shown);
        Assert.Equal("fake", mirrorHub.DisplayId);

        var (noDriver, missing, _, _) = Create(HostDisplayMode.Extend, available: false);
        await noDriver.ViewerJoiningAsync(Guid.NewGuid(), 1080, 2400, CancellationToken.None);
        Assert.Empty(missing.Shown);
    }

    [Fact]
    public async Task SwitchingToMirror_WhileConnected_HidesTheMonitor()
    {
        var mode = HostDisplayMode.Extend;
        var display = new FakeVirtualDisplay();
        var hub = new StreamHub(new FakeScreenSource(), StreamSettings.Default, "fake");
        var policy = new VirtualDisplayPolicy(display, hub, () => mode, () => "fake", () => StreamSettings.Default);
        await policy.ViewerJoiningAsync(Guid.NewGuid(), 1920, 1080, CancellationToken.None);

        mode = HostDisplayMode.Mirror;
        await policy.RefreshAsync();

        Assert.Equal(1, display.Hidden);
        Assert.Equal("fake", hub.DisplayId);
    }

    [Fact]
    public async Task AMonitorThatCannotBeShown_IsReported_AndViewersKeepThePcDisplay()
    {
        var (policy, display, hub, _) = Create(HostDisplayMode.Extend);
        display.Fail = true;

        await policy.ViewerJoiningAsync(Guid.NewGuid(), 1920, 1080, CancellationToken.None);

        Assert.Equal("boom", policy.LastError);
        Assert.Equal("fake", hub.DisplayId);
        Assert.Null(policy.ShownSize);
        Assert.Equal(1, display.Hidden); // a half set-up monitor is taken away
    }

    [Fact]
    public async Task HostServer_ToldOfARotation_ResizesTheMonitor_AndHidesItWhenTheClientLeaves()
    {
        var display = new FakeVirtualDisplay();
        var hub = new StreamHub(new FakeScreenSource(), StreamSettings.Default, "fake");
        var policy = new VirtualDisplayPolicy(display, hub, () => HostDisplayMode.Extend, () => "fake", () => StreamSettings.Default);
        await using var host = await HostServerTests.TestHost.StartAsync(video: hub);
        host.Server.DisplayPolicy = policy;
        // Trusted directly: a pairing connection would be another viewer, racing this one.
        var token = host.Trust("Pixel 8");

        var client = await HostServerTests.TestClient.ConnectAsync(host.Server.Port);
        Assert.Equal(AuthStatus.Ok, (await client.HandshakeAsync("Pixel 8", token)).Status);
        await client.ReceiveAsync(MessageType.DisplayConfig);
        Assert.Equal([(2400, 1080, false)], display.Shown); // Hello said 2400 x 1080

        await client.SendAsync(MessageType.ClientDisplay, MessageCodec.EncodeClientDisplay(new ClientDisplayMessage(1080, 2400)));
        await host.WaitForAsync(() => display.Shown.Count == 2);
        Assert.Equal((1080, 2400, false), display.Shown[^1]);
        await host.WaitForSessionsAsync(1, s => s.ScreenWidth == 1080 && s.ScreenHeight == 2400);

        await client.SendAsync(MessageType.Goodbye, MessageCodec.EncodeGoodbye(new GoodbyeMessage("user_disconnect")));
        await client.DisposeAsync();
        await host.WaitForAsync(() => display.Hidden == 1);
    }

    [Fact]
    public void ClientDisplay_OutOfRange_IsAProtocolError()
    {
        Assert.Throws<ProtocolException>(() => MessageCodec.DecodeClientDisplay(MessageCodec.EncodeClientDisplay(new ClientDisplayMessage(0, 100))));
        Assert.Equal(new ClientDisplayMessage(1080, 2400), MessageCodec.DecodeClientDisplay(MessageCodec.EncodeClientDisplay(new ClientDisplayMessage(1080, 2400))));
    }

    private static (VirtualDisplayPolicy Policy, FakeVirtualDisplay Display, StreamHub Hub, FakeScreenSource Source) Create(HostDisplayMode mode, bool available = true)
    {
        var source = new FakeScreenSource();
        var display = new FakeVirtualDisplay { IsAvailable = available };
        var hub = new StreamHub(source, StreamSettings.Default, "fake");
        return (new VirtualDisplayPolicy(display, hub, () => mode, () => "fake", () => StreamSettings.Default), display, hub, source);
    }
}

/// <summary>Records what it was asked to show; the stream source knows the monitor as "second".</summary>
internal sealed class FakeVirtualDisplay : IVirtualDisplay
{
    public List<(int Width, int Height, bool OnlyScreen)> Shown { get; } = [];

    public int Hidden { get; private set; }

    public bool Fail { get; set; }

    public bool IsAvailable { get; init; } = true;

    public Task<string> ShowAsync(int width, int height, bool onlyScreen, CancellationToken cancellationToken)
    {
        if (Fail)
        {
            throw new InvalidOperationException("boom");
        }

        lock (Shown)
        {
            Shown.Add((width, height, onlyScreen));
        }

        return Task.FromResult("second");
    }

    public Task HideAsync()
    {
        Hidden++;
        return Task.CompletedTask;
    }
}
