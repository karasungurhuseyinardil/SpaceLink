using System.Net.Sockets;
using System.Net.WebSockets;
using System.Text;
using SpaceLink.Core.Session;
using SpaceLink.Core.Transport;
using SpaceLink.Protocol;

namespace SpaceLink.Core.Tests;

/// <summary>
/// Runs the real <see cref="HostServer"/> and <see cref="WebSocketTransport"/>
/// over loopback against .NET's own WebSocket client.
/// </summary>
public class HostServerTests
{
    private static readonly TimeSpan TestTimeout = TimeSpan.FromSeconds(10);

    [Fact]
    public async Task Handshake_AcceptsMatchingVersion_AndListsSession()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);

        await client.SendHelloAsync(ProtocolInfo.Version, "Pixel 8");
        var ack = MessageCodec.DecodeHelloAck((await client.ReceiveAsync(MessageType.HelloAck))!.Value.Span);

        Assert.True(ack.Accepted);
        Assert.Equal(ProtocolInfo.Version, ack.ProtocolVersion);
        Assert.Equal("Test Host", ack.HostName);

        var session = Assert.Single(await host.WaitForSessionsAsync(1));
        Assert.Equal("Pixel 8", session.ClientName);
        Assert.Equal("android", session.Platform);
        Assert.Equal(2400, session.ScreenWidth);
    }

    [Fact]
    public async Task Handshake_RejectsVersionMismatch_WithClearMessageOnBothSides()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);

        await client.SendHelloAsync(ProtocolInfo.Version + 1, "Old Tablet");
        var ack = MessageCodec.DecodeHelloAck((await client.ReceiveAsync(MessageType.HelloAck))!.Value.Span);

        Assert.False(ack.Accepted);
        Assert.Equal(RejectReasons.VersionMismatch, ack.Reason);
        Assert.Contains($"v{ProtocolInfo.Version}", ack.Message);
        Assert.Contains($"v{ProtocolInfo.Version + 1}", ack.Message);

        // Host closes the connection after rejecting and never lists a session.
        Assert.Null(await client.ReceiveAsync(MessageType.Ping));
        Assert.Empty(host.Server.Sessions);
        await host.WaitForActivityAsync(a =>
            a.Kind == HostActivityKind.ClientRejectedVersion &&
            a.ClientName == "Old Tablet" &&
            a.ClientProtocolVersion == ProtocolInfo.Version + 1 &&
            a.HostProtocolVersion == ProtocolInfo.Version);
    }

    [Fact]
    public async Task ClientPing_IsAnsweredWithSamePayload()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.SendHelloAsync(ProtocolInfo.Version, "Pixel 8");
        await client.ReceiveAsync(MessageType.HelloAck);

        byte[] payload = [9, 8, 7, 6, 5, 4, 3, 2];
        await client.SendAsync(MessageType.Ping, payload);
        var pong = await client.ReceiveAsync(MessageType.Pong);

        Assert.Equal(payload, pong!.Value.ToArray());
    }

    [Fact]
    public async Task HostPing_AnsweredByClient_ProducesLatency()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.SendHelloAsync(ProtocolInfo.Version, "Pixel 8");
        await client.ReceiveAsync(MessageType.HelloAck);

        var ping = await client.ReceiveAsync(MessageType.Ping);
        await client.SendAsync(MessageType.Pong, ping!.Value.ToArray());

        var sessions = await host.WaitForSessionsAsync(1, s => s.Latency is not null);
        var latency = Assert.Single(sessions).Latency!.Value;
        Assert.InRange(latency, TimeSpan.Zero, TimeSpan.FromSeconds(5));
    }

    [Fact]
    public async Task Disconnect_RemovesSession()
    {
        await using var host = await TestHost.StartAsync();
        var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.SendHelloAsync(ProtocolInfo.Version, "Pixel 8");
        await client.ReceiveAsync(MessageType.HelloAck);
        await host.WaitForSessionsAsync(1);

        await client.SendAsync(MessageType.Goodbye, MessageCodec.EncodeGoodbye(new GoodbyeMessage("user_disconnect")));
        await client.DisposeAsync();

        await host.WaitForSessionsAsync(0);
    }

    [Fact]
    public async Task DisconnectAsync_SaysGoodbye_AndRemovesSession()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.SendHelloAsync(ProtocolInfo.Version, "Pixel 8");
        await client.ReceiveAsync(MessageType.HelloAck);
        var session = Assert.Single(await host.WaitForSessionsAsync(1));

        Assert.True(await host.Server.DisconnectAsync(session.Id));

        var goodbye = await client.ReceiveAsync(MessageType.Goodbye);
        Assert.Equal("host_disconnect", MessageCodec.DecodeGoodbye(goodbye!.Value.Span).Reason);
        await host.WaitForSessionsAsync(0);
        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.ClientDisconnected && a.ClientName == "Pixel 8");
        Assert.False(await host.Server.DisconnectAsync(session.Id));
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

    [Fact]
    public async Task SilentConnection_IsClosedAfterHandshakeTimeout()
    {
        await using var host = await TestHost.StartAsync(o => o with { HandshakeTimeout = TimeSpan.FromMilliseconds(200) });
        await using var client = await TestClient.ConnectAsync(host.Server.Port);

        Assert.Null(await client.ReceiveAsync(MessageType.HelloAck));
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
    public async Task UnknownMessageType_IsIgnored()
    {
        await using var host = await TestHost.StartAsync();
        await using var client = await TestClient.ConnectAsync(host.Server.Port);
        await client.SendHelloAsync(ProtocolInfo.Version, "Pixel 8");
        await client.ReceiveAsync(MessageType.HelloAck);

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

        Assert.NotNull(await client.ReceiveAsync(MessageType.HelloAck));
        Assert.Equal("mDNS is switched off", host.Server.DiscoveryError);
        Assert.False(host.Server.IsAdvertising);
        await host.WaitForActivityAsync(a => a.Kind == HostActivityKind.DiscoveryUnavailable && a.Detail == "mDNS is switched off");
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

    private sealed class TestHost : IAsyncDisposable
    {
        private readonly List<HostActivity> _log = [];

        private TestHost(HostServer server)
        {
            Server = server;
            server.Activity += activity =>
            {
                lock (_log)
                {
                    _log.Add(activity);
                }
            };
        }

        public HostServer Server { get; }

        public static async Task<TestHost> StartAsync(Func<HostServerOptions, HostServerOptions>? configure = null, IDiscoveryService? discovery = null)
        {
            var options = new HostServerOptions("Test Host") { Port = 0, PingInterval = TimeSpan.FromMilliseconds(50) };
            var host = new TestHost(new HostServer(new WebSocketTransport(), discovery, configure?.Invoke(options) ?? options));
            await host.Server.StartAsync(CancellationToken.None);
            return host;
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

        public Task WaitForActivityAsync(Func<HostActivity, bool> match) => WaitUntilAsync(() =>
        {
            lock (_log)
            {
                return _log.Any(match);
            }
        });

        public ValueTask DisposeAsync() => Server.DisposeAsync();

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

    private sealed class TestClient(ClientWebSocket socket) : IAsyncDisposable
    {
        public static async Task<TestClient> ConnectAsync(int port)
        {
            var socket = new ClientWebSocket();
            await socket.ConnectAsync(new Uri($"ws://127.0.0.1:{port}/"), CancellationToken.None).WaitAsync(TestTimeout);
            return new TestClient(socket);
        }

        public Task SendHelloAsync(int version, string name) =>
            SendAsync(MessageType.Hello, MessageCodec.EncodeHello(new HelloMessage(version, name, "android", 2400, 1080, ["h264"])));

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
