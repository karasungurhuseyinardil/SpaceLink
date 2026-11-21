using System.Buffers.Binary;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Text;
using SpaceLink.Core.Input;
using SpaceLink.Core.Security;
using SpaceLink.Core.Session;
using SpaceLink.Core.Transport;
using SpaceLink.Protocol;

namespace SpaceLink.Core.Tests;

/// <summary>
/// Runs the real <see cref="HostServer"/>, <see cref="WebSocketTransport"/> and
/// <see cref="JsonFileTrustStore"/> over loopback against .NET's own WebSocket client.
/// </summary>
public class HostServerTests
{
    private static readonly TimeSpan TestTimeout = TimeSpan.FromSeconds(10);

    // Handshake and session

    [Fact]
    public async Task Handshake_AnswersWithHostIdentity()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);

        await client.SendHelloAsync(ProtocolInfo.Version, "Pixel 8");
        var ack = await client.ReceiveHelloAckAsync();

        Assert.True(ack.Accepted);
        Assert.Equal(ProtocolInfo.Version, ack.ProtocolVersion);
        Assert.Equal("Test Host", ack.HostName);
        Assert.Equal(host.Server.Trust.HostId, ack.HostId);
    }

    [Fact]
    public async Task Handshake_RejectsVersionMismatch_WithClearMessageOnBothSides()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);

        await client.SendHelloAsync(ProtocolInfo.Version + 1, "Old Tablet");
        var ack = await client.ReceiveHelloAckAsync();

        Assert.False(ack.Accepted);
        Assert.Equal(RejectReasons.VersionMismatch, ack.Reason);
        Assert.Contains($"v{ProtocolInfo.Version}", ack.Message);
        Assert.Contains($"v{ProtocolInfo.Version + 1}", ack.Message);

        Assert.Null(await client.ReceiveAsync(MessageType.Ping));
        Assert.Empty(host.Server.Sessions);
        await host.WaitForActivityAsync(a =>
            a.Kind == HostActivityKind.ClientRejectedVersion &&
            a.ClientName == "Old Tablet" &&
            a.ClientProtocolVersion == ProtocolInfo.Version + 1 &&
            a.HostProtocolVersion == ProtocolInfo.Version);
    }

    [Fact]
    public async Task TrustedClient_IsListedAsSession()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await host.ConnectTrustedAsync("Pixel 8");

        var session = Assert.Single(await host.WaitForSessionsAsync(1));
        Assert.Equal("Pixel 8", session.ClientName);
        Assert.Equal("android", session.Platform);
        Assert.Equal(TestClient.DefaultClientId, session.ClientId);
        Assert.Equal(2400, session.ScreenWidth);
    }

    [Fact]
    public async Task ClientPing_IsAnsweredWithSamePayload()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await host.ConnectTrustedAsync("Pixel 8");

        byte[] payload = [9, 8, 7, 6, 5, 4, 3, 2];
        await client.SendAsync(MessageType.Ping, payload);
        var pong = await client.ReceiveAsync(MessageType.Pong);

        Assert.Equal(payload, pong!.Value.ToArray());
    }

    [Fact]
    public async Task HostPing_AnsweredByClient_ProducesLatency()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await host.ConnectTrustedAsync("Pixel 8");

        var ping = await client.ReceiveAsync(MessageType.Ping);
        await client.SendAsync(MessageType.Pong, ping!.Value.ToArray());

        var sessions = await host.WaitForSessionsAsync(1, s => s.Latency is not null);
        Assert.InRange(Assert.Single(sessions).Latency!.Value, TimeSpan.Zero, TimeSpan.FromSeconds(5));
    }

    [Fact]
    public async Task Goodbye_RemovesSession()
    {
        await using var host = await TestHost.StartAsync();
        var client = await host.ConnectTrustedAsync("Pixel 8");
        await host.WaitForSessionsAsync(1);

        await client.SendAsync(MessageType.Goodbye, MessageCodec.EncodeGoodbye(new GoodbyeMessage("user_disconnect")));
        await client.DisposeAsync();

        await host.WaitForSessionsAsync(0);
    }

    [Fact]
    public async Task DisconnectAsync_SaysGoodbye_AndRemovesSession()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await host.ConnectTrustedAsync("Pixel 8");
        var session = Assert.Single(await host.WaitForSessionsAsync(1));

        Assert.True(await host.Server.DisconnectAsync(session.Id));

        var goodbye = await client.ReceiveAsync(MessageType.Goodbye);
        Assert.Equal("host_disconnect", MessageCodec.DecodeGoodbye(goodbye!.Value.Span).Reason);
        await host.WaitForSessionsAsync(0);
        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.ClientDisconnected && a.ClientName == "Pixel 8");
        Assert.False(await host.Server.DisconnectAsync(session.Id));
    }

    [Fact]
    public async Task SilentConnection_IsClosedAfterHandshakeTimeout()
    {
        await using var host = await TestHost.StartAsync(o => o with { HandshakeTimeout = TimeSpan.FromMilliseconds(200) });
        await using var client = await TestClient.ConnectAsync(host.Server.Port);

        Assert.Null(await client.ReceiveAsync(MessageType.HelloAck));
        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.HandshakeTimeout);
    }

    [Fact]
    public async Task ClientThatNeverSendsAuth_IsClosedAfterHandshakeTimeout()
    {
        await using var host = await TestHost.StartAsync(o => o with { HandshakeTimeout = TimeSpan.FromMilliseconds(300) });
        await using var client = await TestClient.ConnectAsync(host.Server.Port);

        await client.SendHelloAsync(ProtocolInfo.Version, "Pixel 8");
        await client.ReceiveHelloAckAsync();

        Assert.Null(await client.ReceiveAsync(MessageType.AuthResult));
        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.HandshakeTimeout);
    }

    [Fact]
    public async Task FirstMessageOtherThanHello_ClosesConnection()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);

        await client.SendAsync(MessageType.Ping, new byte[8]);

        Assert.Null(await client.ReceiveAsync(MessageType.Pong));
        Assert.Empty(host.Server.Sessions);
    }

    [Fact]
    public async Task MessageOtherThanAuth_AfterHelloAck_ClosesConnection()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.SendHelloAsync(ProtocolInfo.Version, "Pixel 8");
        await client.ReceiveHelloAckAsync();

        await client.SendAsync(MessageType.Ping, new byte[8]);

        Assert.Null(await client.ReceiveAsync(MessageType.Pong));
        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.ProtocolError);
    }

    [Fact]
    public async Task UnknownMessageType_IsIgnored()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await host.ConnectTrustedAsync("Pixel 8");

        await client.SendAsync((MessageType)200, new byte[] { 1, 2, 3 });
        await client.SendAsync(MessageType.Ping, new byte[8]);

        Assert.NotNull(await client.ReceiveAsync(MessageType.Pong));
    }

    [Fact]
    public async Task PlainHttpRequest_GetsBadRequest()
    {
        await using var host = await TestHost.StartAsync();
        using var tcp = new TcpClient();
        await tcp.ConnectAsync("127.0.0.1", host.Server.Port);
        var stream = tcp.GetStream();

        await stream.WriteAsync("GET / HTTP/1.1\r\nHost: localhost\r\n\r\n"u8.ToArray());
        using var reader = new StreamReader(stream, Encoding.ASCII);
        var statusLine = await reader.ReadLineAsync().WaitAsync(TestTimeout);

        Assert.Equal("HTTP/1.1 400 Bad Request", statusLine);
    }

    [Fact]
    public async Task DiscoveryFailure_DoesNotStopTheServer()
    {
        await using var host = await TestHost.StartAsync(discovery: new FailingDiscovery());
        await using var client = await TestClient.ConnectAsync(host.Server.Port);

        await client.SendHelloAsync(ProtocolInfo.Version, "Pixel 8");

        Assert.True((await client.ReceiveHelloAckAsync()).Accepted);
        Assert.Equal("mDNS is switched off", host.Server.DiscoveryError);
        Assert.False(host.Server.IsAdvertising);
        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.DiscoveryUnavailable && a.Detail == "mDNS is switched off");
    }

    [Fact]
    public async Task Start_ReportsListeningAndAdvertising()
    {
        await using var host = await TestHost.StartAsync(discovery: new WorkingDiscovery());

        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.Listening && a.Port == host.Server.Port);
        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.Advertising && a.Detail == "Test Host");
        Assert.True(host.Server.IsAdvertising);
        Assert.Null(host.Server.DiscoveryError);
    }

    // Pairing

    [Fact]
    public async Task UnknownClient_MustPair_AndIsListedAsPending()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);

        var result = await client.HandshakeAsync("New Tablet", token: "");

        Assert.Equal(AuthStatus.PairingRequired, result.Status);
        Assert.Equal(5, result.AttemptsLeft);
        var pending = Assert.Single(await host.WaitForPendingAsync(1));
        Assert.Equal("New Tablet", pending.ClientName);
        Assert.Empty(host.Server.Sessions);
        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.PairingRequested && a.ClientName == "New Tablet");
    }

    [Fact]
    public async Task CorrectPin_PairsClient_IssuesToken_AndChangesPin()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.HandshakeAsync("New Tablet", token: "");
        var pin = host.Server.Pairing.CurrentPin;

        await client.SendPinAsync(pin);
        var result = await client.ReceiveAuthResultAsync();

        Assert.Equal(AuthStatus.Ok, result.Status);
        Assert.NotEmpty(result.Token);
        Assert.NotEqual(pin, host.Server.Pairing.CurrentPin);
        Assert.Single(await host.WaitForSessionsAsync(1));
        await host.WaitForPendingAsync(0);
        Assert.Single(host.Server.Trust.Clients);
        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.Paired && a.Detail == "pin");
    }

    [Fact]
    public async Task IssuedToken_AuthenticatesLaterConnections_WithoutPairing()
    {
        await using var host = await TestHost.StartAsync();
        var token = await host.PairAsync("New Tablet");

        await using var again = await TestClient.ConnectAsync(host.Server.Port);
        var result = await again.HandshakeAsync("New Tablet", token);

        Assert.Equal(AuthStatus.Ok, result.Status);
        Assert.Empty(result.Token);
        Assert.Empty(host.Server.Pairing.Pending);
    }

    [Fact]
    public async Task Token_IsBoundToItsClientId()
    {
        await using var host = await TestHost.StartAsync();
        var token = await host.PairAsync("New Tablet");

        await using var other = await TestClient.ConnectAsync(host.Server.Port);
        var result = await other.HandshakeAsync("Impostor", token, clientId: "someone-else");

        Assert.Equal(AuthStatus.PairingRequired, result.Status);
    }

    [Fact]
    public async Task WrongPins_CountDown_ThenLockOutPairingForEveryone()
    {
        await using var host = await TestHost.StartAsync(o => o with { MaxPinAttempts = 2 });
        await using var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.HandshakeAsync("Guesser", token: "");
        var pin = host.Server.Pairing.CurrentPin;
        var wrong = pin == "000000" ? "111111" : "000000";

        await client.SendPinAsync(wrong);
        var first = await client.ReceiveAuthResultAsync();
        await client.SendPinAsync(wrong);
        var second = await client.ReceiveAuthResultAsync();

        Assert.Equal((AuthStatus.WrongPin, 1), (first.Status, first.AttemptsLeft));
        Assert.Equal((AuthStatus.Rejected, PairingRejectReasons.TooManyAttempts), (second.Status, second.Reason));
        Assert.NotEqual(pin, host.Server.Pairing.CurrentPin);
        Assert.True(host.Server.Pairing.IsLockedOut);

        await using var next = await TestClient.ConnectAsync(host.Server.Port);
        var locked = await next.HandshakeAsync("Next", token: "", clientId: "next");
        Assert.Equal((AuthStatus.Rejected, PairingRejectReasons.Cooldown), (locked.Status, locked.Reason));
    }

    [Fact]
    public async Task HostApproval_PairsClient()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.HandshakeAsync("New Tablet", token: "");
        var pending = Assert.Single(await host.WaitForPendingAsync(1));

        Assert.True(host.Server.Pairing.Approve(pending.Id));
        var result = await client.ReceiveAuthResultAsync();

        Assert.Equal(AuthStatus.Ok, result.Status);
        Assert.NotEmpty(result.Token);
        Assert.Single(await host.WaitForSessionsAsync(1));
        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.Paired && a.Detail == "host");
    }

    [Fact]
    public async Task HostRejection_TurnsClientAway()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.HandshakeAsync("New Tablet", token: "");
        var pending = Assert.Single(await host.WaitForPendingAsync(1));

        Assert.True(host.Server.Pairing.Reject(pending.Id));
        var result = await client.ReceiveAuthResultAsync();

        Assert.Equal((AuthStatus.Rejected, PairingRejectReasons.HostRejected), (result.Status, result.Reason));
        Assert.Null(await client.ReceiveAsync(MessageType.Ping));
        await host.WaitForPendingAsync(0);
        Assert.Empty(host.Server.Trust.Clients);
    }

    [Fact]
    public async Task PairingRequest_TimesOut()
    {
        await using var host = await TestHost.StartAsync(o => o with { PairingTimeout = TimeSpan.FromMilliseconds(300) });
        await using var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.HandshakeAsync("Slow", token: "");

        var result = await client.ReceiveAuthResultAsync();

        Assert.Equal((AuthStatus.Rejected, PairingRejectReasons.Timeout), (result.Status, result.Reason));
        await host.WaitForPendingAsync(0);
    }

    [Fact]
    public async Task ClientLeavingWhilePairing_RemovesRequest()
    {
        await using var host = await TestHost.StartAsync();
        var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.HandshakeAsync("Leaver", token: "");
        await host.WaitForPendingAsync(1);

        await client.DisposeAsync();

        await host.WaitForPendingAsync(0);
    }

    [Fact]
    public async Task ForgetAsync_EndsSession_AndRequiresPairingAgain()
    {
        await using var host = await TestHost.StartAsync();
        var token = await host.PairAsync("New Tablet");
        await using var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.HandshakeAsync("New Tablet", token);
        await host.WaitForSessionsAsync(1);

        Assert.True(await host.Server.ForgetAsync(TestClient.DefaultClientId));

        Assert.NotNull(await client.ReceiveAsync(MessageType.Goodbye));
        await host.WaitForSessionsAsync(0);
        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.ClientForgotten && a.ClientName == "New Tablet");
        await using var again = await TestClient.ConnectAsync(host.Server.Port);
        Assert.Equal(AuthStatus.PairingRequired, (await again.HandshakeAsync("New Tablet", token)).Status);
    }

    // Video

    [Fact]
    public async Task Session_ReceivesDisplayConfig_ThenFramesStartingWithAKeyFrame()
    {
        var source = new FakeScreenSource();
        await using var host = await TestHost.StartAsync(video: new StreamHub(source, StreamSettings.Default));
        await using var client = await host.ConnectTrustedAsync("Pixel 8");

        var config = MessageCodec.DecodeDisplayConfig((await client.ReceiveAsync(MessageType.DisplayConfig))!.Value.Span);
        Assert.Equal(new DisplayConfigMessage("h264", 1280, 720, 30, 6000, "Fake display"), config);

        // The pairing connection in ConnectTrustedAsync opened a stream too; use the one still running.
        await host.WaitForAsync(() => source.Opened.Count(s => !s.Disposed) == 1);
        var stream = source.Opened.Single(s => !s.Disposed);
        stream.Push(isKey: true);
        stream.Push(isKey: false);
        var first = MessageCodec.DecodeVideoFrame((await client.ReceiveAsync(MessageType.VideoFrame))!.Value);
        var second = MessageCodec.DecodeVideoFrame((await client.ReceiveAsync(MessageType.VideoFrame))!.Value);

        Assert.True(first.IsKeyFrame);
        Assert.False(second.IsKeyFrame);
        Assert.Equal(new byte[] { 0, 0, 0, 1, 0x65, 0x88 }, first.Data.ToArray());
        Assert.True(second.TimestampMicroseconds > first.TimestampMicroseconds);
        // Counted after the send completes, so possibly just after the client has the frame.
        await host.WaitForAsync(() => host.Server.FramesSent >= 2);
    }

    [Fact]
    public async Task Reconfiguring_SendsANewDisplayConfig_BeforeTheNewFrames()
    {
        var source = new FakeScreenSource();
        var hub = new StreamHub(source, StreamSettings.Default);
        await using var host = await TestHost.StartAsync(video: hub);
        await using var client = await host.ConnectTrustedAsync("Pixel 8");
        await client.ReceiveAsync(MessageType.DisplayConfig);

        await hub.ReconfigureAsync(new StreamSettings(640, 360, 60, 4000), "second");
        source.Opened.Last().Push(isKey: true);

        var config = MessageCodec.DecodeDisplayConfig((await client.ReceiveAsync(MessageType.DisplayConfig))!.Value.Span);
        Assert.Equal(new DisplayConfigMessage("h264", 640, 360, 60, 6000, "Second display"), config);
        Assert.True(MessageCodec.DecodeVideoFrame((await client.ReceiveAsync(MessageType.VideoFrame))!.Value).IsKeyFrame);
    }

    [Fact]
    public async Task ClientKeyFrameRequest_ReachesTheEncoder()
    {
        var source = new FakeScreenSource();
        await using var host = await TestHost.StartAsync(video: new StreamHub(source, StreamSettings.Default));
        await using var client = await host.ConnectTrustedAsync("Pixel 8");
        await client.ReceiveAsync(MessageType.DisplayConfig);
        var stream = source.Opened.Last();
        var before = stream.KeyFrameRequests;

        await client.SendAsync(MessageType.KeyFrameRequest, []);

        await host.WaitForAsync(() => stream.KeyFrameRequests > before);
    }

    [Fact]
    public async Task ScreenshotRequest_IsAnsweredWithAPngOfTheStreamedDisplay()
    {
        var source = new FakeScreenSource();
        await using var host = await TestHost.StartAsync(video: new StreamHub(source, StreamSettings.Default));
        await using var client = await host.ConnectTrustedAsync("Pixel 8");
        await client.ReceiveAsync(MessageType.DisplayConfig);

        await client.SendAsync(MessageType.ScreenshotRequest, []);
        var png = (await client.ReceiveAsync(MessageType.Screenshot))!.Value.ToArray();

        Assert.Equal([0x89, (byte)'P', (byte)'N', (byte)'G'], png[..4]);
        Assert.Equal(2, BinaryPrimitives.ReadInt32BigEndian(png.AsSpan(16)));
        Assert.Equal(1, BinaryPrimitives.ReadInt32BigEndian(png.AsSpan(20)));
    }

    [Fact]
    public async Task ScreenshotRequest_WithoutAPicture_GetsAnEmptyAnswer()
    {
        var source = new FakeScreenSource();
        await using var host = await TestHost.StartAsync(video: new StreamHub(source, StreamSettings.Default));
        await using var client = await host.ConnectTrustedAsync("Pixel 8");
        await client.ReceiveAsync(MessageType.DisplayConfig);
        source.Opened.Last().Still = null;

        await client.SendAsync(MessageType.ScreenshotRequest, []);

        Assert.Equal(0, (await client.ReceiveAsync(MessageType.Screenshot))!.Value.Length);
    }

    [Fact]
    public async Task StreamStops_WhenTheLastClientLeaves()
    {
        var source = new FakeScreenSource();
        await using var host = await TestHost.StartAsync(video: new StreamHub(source, StreamSettings.Default));
        var client = await host.ConnectTrustedAsync("Pixel 8");
        await client.ReceiveAsync(MessageType.DisplayConfig);

        await client.SendAsync(MessageType.Goodbye, MessageCodec.EncodeGoodbye(new GoodbyeMessage("user_disconnect")));
        await client.DisposeAsync();

        await host.WaitForAsync(() => source.Opened.All(s => s.Disposed));
    }

    [Fact]
    public async Task VideoFailure_IsReported_AndTheSessionStaysUp()
    {
        await using var host = await TestHost.StartAsync(video: new StreamHub(new FakeScreenSource { Fail = true }, StreamSettings.Default));
        await using var client = await host.ConnectTrustedAsync("Pixel 8");

        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.VideoUnavailable && a.Detail == "No GPU");
        await client.SendAsync(MessageType.Ping, new byte[8]);
        Assert.NotNull(await client.ReceiveAsync(MessageType.Pong));
    }

    private sealed class FailingDiscovery : IDiscoveryService
    {
        public Task AdvertiseAsync(string hostName, int port, CancellationToken cancellationToken) =>
            throw new InvalidOperationException("mDNS is switched off");

        public ValueTask DisposeAsync() => ValueTask.CompletedTask;
    }

    private sealed class WorkingDiscovery : IDiscoveryService
    {
        public Task AdvertiseAsync(string hostName, int port, CancellationToken cancellationToken) => Task.CompletedTask;

        public ValueTask DisposeAsync() => ValueTask.CompletedTask;
    }

    [Fact]
    public async Task WithoutAnInjector_TheClientIsToldInputIsOff()
    {
        await using var host = await TestHost.StartAsync(video: new StreamHub(new FakeScreenSource(), StreamSettings.Default));
        await using var client = await host.ConnectTrustedAsync("Pixel 8");

        var permission = MessageCodec.DecodeInputPermission((await client.ReceiveAsync(MessageType.InputPermission))!.Value.Span);
        Assert.False(permission.Allowed);
    }

    [Fact]
    public async Task AllowedClient_ControlsTheStreamedDisplay()
    {
        var injector = new RecordingInjector();
        await using var host = await TestHost.StartAsync(video: new StreamHub(new FakeScreenSource(), StreamSettings.Default), input: injector);
        await using var client = await host.ConnectTrustedAsync("Pixel 8");
        Assert.True(MessageCodec.DecodeInputPermission((await client.ReceiveAsync(MessageType.InputPermission))!.Value.Span).Allowed);

        await client.SendInputAsync(new(InputKinds.Pointer, InputDevices.Mouse, InputActions.Down, 0, 32768, 0, InputButtons.Left, 0, 0, 0, "", ""));

        await host.WaitForAsync(() => injector.Snapshot().Length == 2);
        Assert.Equal(["moveTo fake 32768,0", "button 1 down"], injector.Snapshot());
        Assert.Equal(1, host.Server.GetInputCount(host.Server.Sessions.Single().Id));
    }

    [Fact]
    public async Task RevokingInput_TellsTheClient_ReleasesHeldButtons_AndIgnoresFurtherInput()
    {
        var injector = new RecordingInjector();
        await using var host = await TestHost.StartAsync(video: new StreamHub(new FakeScreenSource(), StreamSettings.Default), input: injector);
        await using var client = await host.ConnectTrustedAsync("Pixel 8");
        await client.ReceiveAsync(MessageType.InputPermission);
        await client.SendInputAsync(new(InputKinds.Button, "", InputActions.Down, 0, 0, 0, InputButtons.Left, 0, 0, 0, "", ""));
        await host.WaitForAsync(() => injector.Snapshot().Length == 1);

        Assert.True(host.Server.Trust.SetAllowInput(TestClient.DefaultClientId, false));

        Assert.False(MessageCodec.DecodeInputPermission((await client.ReceiveAsync(MessageType.InputPermission))!.Value.Span).Allowed);
        Assert.Equal(["button 1 down", "button 1 up"], injector.Snapshot());
        await client.SendInputAsync(new(InputKinds.Text, "", "", 0, 0, 0, 0, 0, 0, 0, "", "x"));
        await client.SendAsync(MessageType.Ping, new byte[8]);
        await client.ReceiveAsync(MessageType.Pong);
        Assert.Equal(2, injector.Snapshot().Length);
    }

    [Fact]
    public async Task Disconnecting_ReleasesHeldKeys()
    {
        var injector = new RecordingInjector();
        await using var host = await TestHost.StartAsync(video: new StreamHub(new FakeScreenSource(), StreamSettings.Default), input: injector);
        var client = await host.ConnectTrustedAsync("Pixel 8");
        await client.ReceiveAsync(MessageType.InputPermission);
        await client.SendInputAsync(new(InputKinds.Key, "", InputActions.Down, 0, 0, 0, 0, 0, 0, 0, "ControlLeft", ""));
        await host.WaitForAsync(() => injector.Snapshot().Length == 1);

        await client.DisposeAsync();

        await host.WaitForAsync(() => injector.Snapshot().Length == 2);
        Assert.Equal("key ControlLeft up", injector.Snapshot()[1]);
    }

    [Fact]
    public async Task PointerShapeAndPosition_ReachTheClient()
    {
        var source = new FakeScreenSource();
        await using var host = await TestHost.StartAsync(video: new StreamHub(source, StreamSettings.Default));
        await using var client = await host.ConnectTrustedAsync("Pixel 8");
        await client.ReceiveAsync(MessageType.DisplayConfig);

        source.Opened.Last().MoveCursor(100, 200, new CursorShape(1, 1, 0, 0, 1920, new byte[] { 1, 2, 3, 255 }));

        var shape = MessageCodec.DecodeCursorShape((await client.ReceiveAsync(MessageType.CursorShape))!.Value);
        Assert.Equal((1, 1, 1920), (shape.Width, shape.Height, shape.DisplayWidth));
        CursorPositionMessage position;
        do
        {
            position = MessageCodec.DecodeCursorPosition((await client.ReceiveAsync(MessageType.CursorPosition))!.Value.Span);
        }
        while (!position.Visible);

        Assert.Equal(new CursorPositionMessage(100, 200, true), position);
    }

    [Fact]
    public async Task AskBeforeConnecting_APairedDeviceWaits_UntilTheHostUserAccepts()
    {
        await using var host = await TestHost.StartAsync();
        var token = await host.PairAsync("Pixel 8");
        host.Server.AskBeforeConnecting = true;
        await using var client = await TestClient.ConnectAsync(host.Server.Port);

        var first = await client.HandshakeAsync("Pixel 8", token);
        Assert.Equal(AuthStatus.ApprovalRequired, first.Status);
        var pending = (await host.WaitForPendingAsync(1)).Single();
        Assert.True(pending.IsKnownDevice);
        Assert.Empty(host.Server.Sessions);

        host.Server.Pairing.Approve(pending.Id);

        var result = await client.ReceiveAuthResultAsync();
        Assert.Equal(AuthStatus.Ok, result.Status);
        Assert.Equal("", result.Token);
        await host.WaitForSessionsAsync(1);
    }

    [Fact]
    public async Task AskBeforeConnecting_ARejectedDeviceStaysPaired()
    {
        await using var host = await TestHost.StartAsync();
        var token = await host.PairAsync("Pixel 8");
        host.Server.AskBeforeConnecting = true;
        await using var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.HandshakeAsync("Pixel 8", token);

        host.Server.Pairing.Reject((await host.WaitForPendingAsync(1)).Single().Id);

        var result = await client.ReceiveAuthResultAsync();
        Assert.Equal((AuthStatus.Rejected, PairingRejectReasons.HostRejected), (result.Status, result.Reason));
        Assert.Single(host.Server.Trust.Clients);
        Assert.Empty(host.Server.Sessions);
    }

    internal sealed class TestHost : IAsyncDisposable
    {
        private readonly List<HostActivity> _log = [];
        private readonly string _directory;

        private TestHost(HostServer server, string directory, JsonFileTrustStore trust)
        {
            Server = server;
            _trust = trust;
            _directory = directory;
            server.Activity += activity =>
            {
                lock (_log)
                {
                    _log.Add(activity);
                }
            };
        }

        public HostServer Server { get; }

        private readonly JsonFileTrustStore _trust;

        /// <summary>Trusts a client without a pairing connection (which would be a viewer of its own); returns its token.</summary>
        public string Trust(string name, string clientId = TestClient.DefaultClientId) => _trust.Pair(clientId, name, "android");

        public static async Task<TestHost> StartAsync(
            Func<HostServerOptions, HostServerOptions>? configure = null,
            IDiscoveryService? discovery = null,
            StreamHub? video = null,
            IInputInjector? input = null)
        {
            var directory = Path.Combine(Path.GetTempPath(), "spacelink-tests", Guid.NewGuid().ToString("N"));
            var trust = new JsonFileTrustStore(Path.Combine(directory, "trust.json"));
            var options = new HostServerOptions("Test Host") { Port = 0, PingInterval = TimeSpan.FromMilliseconds(50) };
            var host = new TestHost(new HostServer(new WebSocketTransport(), discovery, trust, configure?.Invoke(options) ?? options, video, input), directory, trust);
            await host.Server.StartAsync(CancellationToken.None);
            return host;
        }

        /// <summary>Pairs a client by PIN and returns its token; that connection is closed again.</summary>
        public async Task<string> PairAsync(string name, string clientId = TestClient.DefaultClientId)
        {
            await using var client = await TestClient.ConnectAsync(Server.Port);
            await client.HandshakeAsync(name, token: "", clientId);
            await client.SendPinAsync(Server.Pairing.CurrentPin);
            var result = await client.ReceiveAuthResultAsync();
            Assert.Equal(AuthStatus.Ok, result.Status);
            await client.SendAsync(MessageType.Goodbye, MessageCodec.EncodeGoodbye(new GoodbyeMessage("user_disconnect")));
            await WaitForSessionsAsync(0);
            return result.Token;
        }

        /// <summary>A connected client with an open session.</summary>
        /// <remarks>
        /// Trusted directly, not by a pairing connection: that connection would be a
        /// session (and a viewer) of its own, still ending while the test runs.
        /// </remarks>
        public async Task<TestClient> ConnectTrustedAsync(string name)
        {
            var token = Trust(name);
            var client = await TestClient.ConnectAsync(Server.Port);
            Assert.Equal(AuthStatus.Ok, (await client.HandshakeAsync(name, token)).Status);
            return client;
        }

        public async Task<IReadOnlyCollection<ClientSessionInfo>> WaitForSessionsAsync(int count, Func<ClientSessionInfo, bool>? all = null)
        {
            IReadOnlyCollection<ClientSessionInfo> sessions = [];
            await WaitUntilAsync(() =>
            {
                sessions = Server.Sessions;
                return sessions.Count == count && (all is null || sessions.All(all));
            });
            return sessions;
        }

        public async Task<IReadOnlyList<PendingPairing>> WaitForPendingAsync(int count)
        {
            IReadOnlyList<PendingPairing> pending = [];
            await WaitUntilAsync(() =>
            {
                pending = Server.Pairing.Pending;
                return pending.Count == count;
            });
            return pending;
        }

        public Task WaitForAsync(Func<bool> condition) => WaitUntilAsync(condition);

        public Task WaitForActivityAsync(Func<HostActivity, bool> match) => WaitUntilAsync(() =>
        {
            lock (_log)
            {
                return _log.Any(match);
            }
        });

        public async ValueTask DisposeAsync()
        {
            await Server.DisposeAsync();
            try
            {
                Directory.Delete(_directory, recursive: true);
            }
            catch (IOException)
            {
                // Leftover temp files are harmless.
            }
        }

        private static async Task WaitUntilAsync(Func<bool> condition)
        {
            var deadline = DateTime.UtcNow + TestTimeout;
            while (!condition())
            {
                Assert.True(DateTime.UtcNow < deadline, "Condition not reached in time.");
                await Task.Delay(10);
            }
        }
    }

    internal sealed class TestClient(ClientWebSocket socket) : IAsyncDisposable
    {
        public const string DefaultClientId = "client-1";

        public static async Task<TestClient> ConnectAsync(int port)
        {
            var socket = new ClientWebSocket();
            await socket.ConnectAsync(new Uri($"ws://127.0.0.1:{port}/"), CancellationToken.None).WaitAsync(TestTimeout);
            return new TestClient(socket);
        }

        public Task SendHelloAsync(int version, string name, string clientId = DefaultClientId) =>
            SendAsync(MessageType.Hello, MessageCodec.EncodeHello(new HelloMessage(version, clientId, name, "android", 2400, 1080, ["h264"])));

        public async Task<HelloAckMessage> ReceiveHelloAckAsync()
        {
            var payload = await ReceiveAsync(MessageType.HelloAck);
            Assert.True(payload is not null, "Connection closed before HelloAck.");
            return MessageCodec.DecodeHelloAck(payload.Value.Span);
        }

        /// <summary>Hello, HelloAck, Auth, first AuthResult.</summary>
        public async Task<AuthResultMessage> HandshakeAsync(string name, string token, string clientId = DefaultClientId)
        {
            await SendHelloAsync(ProtocolInfo.Version, name, clientId);
            Assert.True((await ReceiveHelloAckAsync()).Accepted);
            await SendAsync(MessageType.Auth, MessageCodec.EncodeAuth(new AuthMessage(token)));
            return await ReceiveAuthResultAsync();
        }

        public Task SendInputAsync(InputEventMessage message) =>
            SendAsync(MessageType.InputEvent, MessageCodec.EncodeInputEvent(message));

        public Task SendPinAsync(string pin) =>
            SendAsync(MessageType.PairPin, MessageCodec.EncodePairPin(new PairPinMessage(pin)));

        public async Task<AuthResultMessage> ReceiveAuthResultAsync()
        {
            var payload = await ReceiveAsync(MessageType.AuthResult);
            Assert.True(payload is not null, "Connection closed before AuthResult.");
            return MessageCodec.DecodeAuthResult(payload.Value.Span);
        }

        public Task SendAsync(MessageType type, byte[] payload) =>
            socket.SendAsync(MessageCodec.EncodeFrame(type, payload), WebSocketMessageType.Binary, true, CancellationToken.None).WaitAsync(TestTimeout);

        /// <summary>Next message of the wanted type, skipping others. Null when the host closes first.</summary>
        public async Task<ReadOnlyMemory<byte>?> ReceiveAsync(MessageType wanted)
        {
            var buffer = new byte[64 * 1024];
            while (true)
            {
                WebSocketReceiveResult result;
                try
                {
                    result = await socket.ReceiveAsync(buffer, CancellationToken.None).WaitAsync(TestTimeout);
                }
                catch (WebSocketException)
                {
                    return null;
                }

                if (result.MessageType == WebSocketMessageType.Close)
                {
                    return null;
                }

                var (type, payload) = MessageCodec.DecodeFrame(buffer.AsMemory(0, result.Count).ToArray());
                if (type == wanted)
                {
                    return payload;
                }
            }
        }

        public ValueTask DisposeAsync()
        {
            socket.Dispose();
            return ValueTask.CompletedTask;
        }
    }
}
