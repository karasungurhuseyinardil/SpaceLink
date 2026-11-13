using System.Text.Json;
using SpaceLink.Protocol;

namespace SpaceLink.Core.Tests;

/// <summary>
/// Round-trips every message in protocol-fixtures/messages.json. The Dart
/// client runs the same fixtures (client/test/protocol_codec_test.dart).
/// </summary>
public class MessageCodecTests
{
    private const string MismatchText = "Host uses protocol v1, client uses v2. Update SpaceLink on both devices to the same version.";

    private static readonly Dictionary<string, byte[]> Fixtures = LoadFixtures();

    private static readonly HelloMessage HelloAndroid = new(1, "Pixel 8", "android", 2400, 1080, ["h264"]);
    private static readonly HelloMessage HelloUnicode = new(1, "Ardıl'ın \"Tablet\" ✓ 🚀", "ios", 2732, 2048, ["h264"]);
    private static readonly HelloAckMessage AckAccepted = new(true, 1, "DESKTOP-ARDIL", "", "");
    private static readonly HelloAckMessage AckMismatch = new(false, 1, "DESKTOP-ARDIL", RejectReasons.VersionMismatch, MismatchText);
    private static readonly byte[] PingPayload = [1, 0, 0, 0, 0, 0, 0, 0];

    [Fact]
    public void EveryFixtureIsCoveredByATest()
    {
        string[] covered = ["hello_android", "hello_unicode_name", "hello_ack_accepted", "hello_ack_version_mismatch", "ping", "pong", "goodbye"];
        Assert.Equal(covered.Order(), Fixtures.Keys.Order());
    }

    [Theory]
    [InlineData("hello_android")]
    [InlineData("hello_unicode_name")]
    public void Hello_RoundTrips(string fixture)
    {
        var expected = fixture == "hello_android" ? HelloAndroid : HelloUnicode;

        var (type, payload) = MessageCodec.DecodeFrame(Fixtures[fixture]);
        var decoded = MessageCodec.DecodeHello(payload.Span);

        Assert.Equal(MessageType.Hello, type);
        Assert.Equal(expected with { Codecs = [] }, decoded with { Codecs = [] });
        Assert.Equal(expected.Codecs, decoded.Codecs);
        Assert.Equal(Fixtures[fixture], MessageCodec.EncodeFrame(MessageType.Hello, MessageCodec.EncodeHello(expected)));
    }

    [Theory]
    [InlineData("hello_ack_accepted")]
    [InlineData("hello_ack_version_mismatch")]
    public void HelloAck_RoundTrips(string fixture)
    {
        var expected = fixture == "hello_ack_accepted" ? AckAccepted : AckMismatch;

        var (type, payload) = MessageCodec.DecodeFrame(Fixtures[fixture]);

        Assert.Equal(MessageType.HelloAck, type);
        Assert.Equal(expected, MessageCodec.DecodeHelloAck(payload.Span));
        Assert.Equal(Fixtures[fixture], MessageCodec.EncodeFrame(MessageType.HelloAck, MessageCodec.EncodeHelloAck(expected)));
    }

    [Theory]
    [InlineData("ping", MessageType.Ping)]
    [InlineData("pong", MessageType.Pong)]
    public void PingPong_RoundTrips(string fixture, MessageType expectedType)
    {
        var (type, payload) = MessageCodec.DecodeFrame(Fixtures[fixture]);

        Assert.Equal(expectedType, type);
        MessageCodec.ValidatePingPayload(payload.Span);
        Assert.Equal(PingPayload, payload.ToArray());
        Assert.Equal(Fixtures[fixture], MessageCodec.EncodeFrame(expectedType, PingPayload));
    }

    [Fact]
    public void Goodbye_RoundTrips()
    {
        var expected = new GoodbyeMessage("user_disconnect");

        var (type, payload) = MessageCodec.DecodeFrame(Fixtures["goodbye"]);

        Assert.Equal(MessageType.Goodbye, type);
        Assert.Equal(expected, MessageCodec.DecodeGoodbye(payload.Span));
        Assert.Equal(Fixtures["goodbye"], MessageCodec.EncodeFrame(MessageType.Goodbye, MessageCodec.EncodeGoodbye(expected)));
    }

    [Fact]
    public void DecodeFrame_RejectsEmptyMessage()
    {
        Assert.Throws<ProtocolException>(() => MessageCodec.DecodeFrame(ReadOnlyMemory<byte>.Empty));
    }

    [Fact]
    public void DecodeFrame_ReturnsUnknownTypesForReceiverToIgnore()
    {
        var (type, payload) = MessageCodec.DecodeFrame(new byte[] { 200, 1, 2 });

        Assert.Equal((MessageType)200, type);
        Assert.Equal(2, payload.Length);
    }

    [Fact]
    public void DecodeHello_IgnoresUnknownFields()
    {
        var payload = """{"protocolVersion":1,"clientName":"x","platform":"web","screenWidth":1,"screenHeight":2,"codecs":[],"future":true}"""u8;

        Assert.Equal("x", MessageCodec.DecodeHello(payload).ClientName);
    }

    [Theory]
    [InlineData("not json")]
    [InlineData("null")]
    [InlineData("""{"protocolVersion":1}""")]
    [InlineData("""{"protocolVersion":1,"clientName":null,"platform":"web","screenWidth":1,"screenHeight":2,"codecs":[]}""")]
    [InlineData("""{"protocolVersion":"1","clientName":"x","platform":"web","screenWidth":1,"screenHeight":2,"codecs":[]}""")]
    public void DecodeHello_RejectsMalformedPayload(string json)
    {
        var payload = System.Text.Encoding.UTF8.GetBytes(json);

        Assert.Throws<ProtocolException>(() => MessageCodec.DecodeHello(payload));
    }

    [Theory]
    [InlineData(0)]
    [InlineData(7)]
    [InlineData(9)]
    public void ValidatePingPayload_RejectsWrongSize(int size)
    {
        Assert.Throws<ProtocolException>(() => MessageCodec.ValidatePingPayload(new byte[size]));
    }

    private static Dictionary<string, byte[]> LoadFixtures()
    {
        var directory = new DirectoryInfo(AppContext.BaseDirectory);
        while (directory is not null && !File.Exists(Path.Combine(directory.FullName, "protocol-fixtures", "messages.json")))
        {
            directory = directory.Parent;
        }

        Assert.True(directory is not null, "protocol-fixtures/messages.json not found above the test output directory.");

        using var document = JsonDocument.Parse(File.ReadAllText(Path.Combine(directory!.FullName, "protocol-fixtures", "messages.json")));
        return document.RootElement.GetProperty("messages").EnumerateArray().ToDictionary(
            m => m.GetProperty("name").GetString()!,
            m => Convert.FromHexString(m.GetProperty("hex").GetString()!));
    }
}
