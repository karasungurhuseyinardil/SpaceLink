using System.Diagnostics;
using System.Net.WebSockets;
using SpaceLink.Core;
using SpaceLink.Core.Security;
using SpaceLink.Core.Session;
using SpaceLink.Core.Transport;
using SpaceLink.Protocol;
using SpaceLink.Windows.Video;
using Xunit.Abstractions;

namespace SpaceLink.Windows.Tests;

/// <summary>
/// The whole host path on this PC: real screen capture and encoder, real
/// HostServer and WebSocket transport, a client on loopback that pairs,
/// receives the stream, and decodes it with Windows' H.264 decoder.
/// </summary>
public sealed class EndToEndStreamTests(ITestOutputHelper log) : IAsyncLifetime
{
    private readonly string _directory = Path.Combine(Path.GetTempPath(), "spacelink-e2e", Guid.NewGuid().ToString("N"));
    private HostServer _server = null!;

    public async Task InitializeAsync()
    {
        var trust = new JsonFileTrustStore(Path.Combine(_directory, "trust.json"));
        var video = new StreamHub(new DxgiScreenStreamSource(), new StreamSettings(1280, 720, 30, 6000));
        _server = new HostServer(new WebSocketTransport(), discovery: null, trust, new HostServerOptions("E2E Host") { Port = 0 }, video);
        await _server.StartAsync(CancellationToken.None);
    }

    public async Task DisposeAsync()
    {
        await _server.DisposeAsync();
        Directory.Delete(_directory, recursive: true);
    }

    [Fact]
    public async Task PairedClient_ReceivesDecodableScreenStream()
    {
        using var socket = new ClientWebSocket();
        await socket.ConnectAsync(new Uri($"ws://127.0.0.1:{_server.Port}/"), CancellationToken.None);
        await SendAsync(socket, MessageType.Hello, MessageCodec.EncodeHello(new HelloMessage(ProtocolInfo.Version, "e2e-client", "E2E", "windows", 1920, 1080, ["h264"])));
        Assert.True(MessageCodec.DecodeHelloAck((await ReceiveAsync(socket, MessageType.HelloAck)).Span).Accepted);
        await SendAsync(socket, MessageType.Auth, MessageCodec.EncodeAuth(new AuthMessage("")));
        Assert.Equal(AuthStatus.PairingRequired, MessageCodec.DecodeAuthResult((await ReceiveAsync(socket, MessageType.AuthResult)).Span).Status);
        await SendAsync(socket, MessageType.PairPin, MessageCodec.EncodePairPin(new PairPinMessage(_server.Pairing.CurrentPin)));
        Assert.Equal(AuthStatus.Ok, MessageCodec.DecodeAuthResult((await ReceiveAsync(socket, MessageType.AuthResult)).Span).Status);

        var config = MessageCodec.DecodeDisplayConfig((await ReceiveAsync(socket, MessageType.DisplayConfig)).Span);
        log.WriteLine($"DisplayConfig: {config.Width}x{config.Height} {config.FramesPerSecond} fps, {config.Codec}, {config.DisplayName}, encoder {_server.Video!.EncoderName}");
        Assert.Equal("h264", config.Codec);

        var frames = new List<VideoFrameMessage>();
        var clock = Stopwatch.StartNew();
        while (clock.Elapsed < TimeSpan.FromSeconds(3))
        {
            frames.Add(MessageCodec.DecodeVideoFrame(await ReceiveAsync(socket, MessageType.VideoFrame)));
            // Also after the first frame: a still screen sends too few frames to reach 20.
            if (frames.Count == 1 || frames.Count % 20 == 0)
            {
                await SendAsync(socket, MessageType.KeyFrameRequest, []);
            }
        }

        log.WriteLine($"{frames.Count} frames in {clock.Elapsed.TotalSeconds:0.0} s, {frames.Count(f => f.IsKeyFrame)} key frames, {frames.Sum(f => f.Data.Length) / 1024} KiB");
        Assert.True(frames[0].IsKeyFrame);
        Assert.True(frames.Count(f => f.IsKeyFrame) >= 2, "Key frame requests from the client should produce key frames.");

        using var decoder = new H264TestDecoder(config.Width, config.Height);
        Assert.Equal(frames.Count, decoder.Decode(frames.Select(f => f.Data)));
    }

    private static Task SendAsync(ClientWebSocket socket, MessageType type, byte[] payload) =>
        socket.SendAsync(MessageCodec.EncodeFrame(type, payload), WebSocketMessageType.Binary, true, CancellationToken.None);

    /// <summary>Next message of the wanted type; other messages (Ping) are skipped.</summary>
    private static async Task<ReadOnlyMemory<byte>> ReceiveAsync(ClientWebSocket socket, MessageType wanted)
    {
        var buffer = new byte[1024 * 1024];
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(10));
        while (true)
        {
            var length = 0;
            ValueWebSocketReceiveResult result;
            do
            {
                result = await socket.ReceiveAsync(buffer.AsMemory(length), timeout.Token);
                length += result.Count;
            }
            while (!result.EndOfMessage);

            Assert.NotEqual(WebSocketMessageType.Close, result.MessageType);
            var (type, payload) = MessageCodec.DecodeFrame(buffer.AsMemory(0, length).ToArray());
            if (type == MessageType.Ping)
            {
                await SendAsync(socket, MessageType.Pong, payload.ToArray());
            }
            else if (type == wanted)
            {
                return payload;
            }
        }
    }
}
