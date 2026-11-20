using System.Text.Json;
using SpaceLink.Protocol;

namespace SpaceLink.Core.Tests;

/// <summary>
/// Round-trips every message in protocol-fixtures/messages.json. The Dart
/// client runs the same fixtures (client/test/protocol_codec_test.dart).
/// </summary>
public class MessageCodecTests
{
    private const string ClientId = "3f2a9c1e5b7d4a608e1f2c3b4d5e6f70";
    private const string HostId = "9d8c7b6a5f4e3d2c1b0a998877665544";
    private const string Token = "q1w2e3r4t5y6u7i8o9p0a1s2d3f4g5h6j7k8l9z0x1c";
    private const string MismatchText = "Host uses protocol v3, client uses v4. Update SpaceLink on both devices to the same version.";

    private static readonly Dictionary<string, byte[]> Fixtures = LoadFixtures();

    private static readonly Dictionary<string, HelloMessage> Hellos = new()
    {
        ["hello_android"] = new(3, ClientId, "Pixel 8", "android", 2400, 1080, ["h264"]),
        ["hello_unicode_name"] = new(3, ClientId, "Ardıl'ın \"Tablet\" ✓ 🚀", "ios", 2732, 2048, ["h264"]),
    };

    private static readonly Dictionary<string, HelloAckMessage> Acks = new()
    {
        ["hello_ack_accepted"] = new(true, 3, HostId, "DESKTOP-ARDIL", "", ""),
        ["hello_ack_version_mismatch"] = new(false, 3, HostId, "DESKTOP-ARDIL", RejectReasons.VersionMismatch, MismatchText),
    };

    private static readonly Dictionary<string, AuthMessage> Auths = new()
    {
        ["auth_with_token"] = new(Token),
        ["auth_without_token"] = new(""),
    };

    private static readonly Dictionary<string, AuthResultMessage> AuthResults = new()
    {
        ["auth_result_ok"] = new(AuthStatus.Ok, "", 0, ""),
        ["auth_result_paired"] = new(AuthStatus.Ok, Token, 0, ""),
        ["auth_result_pairing_required"] = new(AuthStatus.PairingRequired, "", 5, ""),
        ["auth_result_wrong_pin"] = new(AuthStatus.WrongPin, "", 3, ""),
        ["auth_result_rejected"] = new(AuthStatus.Rejected, "", 0, PairingRejectReasons.TooManyAttempts),
    };

    private static readonly Dictionary<string, InputEventMessage> Inputs = new()
    {
        ["input_pointer_touch_down"] = new(InputKinds.Pointer, InputDevices.Touch, InputActions.Down, 1, 32768, 16384, 0, 512, 0, 0, "", ""),
        ["input_pointer_mouse_move"] = new(InputKinds.Pointer, InputDevices.Mouse, InputActions.Move, 0, 65535, 0, InputButtons.Left, 0, 0, 0, "", ""),
        ["input_wheel"] = new(InputKinds.Wheel, "", "", 0, 0, 0, 0, 0, 0, -120, "", ""),
        ["input_key"] = new(InputKinds.Key, "", InputActions.Down, 0, 0, 0, 0, 0, 0, 0, "KeyA", ""),
        ["input_text_unicode"] = new(InputKinds.Text, "", "", 0, 0, 0, 0, 0, 0, 0, "", "ğ✓🚀"),
    };

    private static readonly byte[] PingPayload = [1, 0, 0, 0, 0, 0, 0, 0];

    public static TheoryData<string> InputNames => [.. Inputs.Keys];

    public static TheoryData<string> HelloNames => [.. Hellos.Keys];

    public static TheoryData<string> AckNames => [.. Acks.Keys];

    public static TheoryData<string> AuthNames => [.. Auths.Keys];

    public static TheoryData<string> AuthResultNames => [.. AuthResults.Keys];

    [Fact]
    public void EveryFixtureIsCoveredByATest()
    {
        var covered = Hellos.Keys.Concat(Acks.Keys).Concat(Auths.Keys).Concat(AuthResults.Keys)
            .Concat(Inputs.Keys)
            .Concat(["input_permission", "cursor_position", "cursor_shape"])
            .Concat(["pair_pin", "ping", "pong", "goodbye", "display_config", "video_frame_key", "video_frame_delta", "key_frame_request"]);
        Assert.Equal(covered.Order(), Fixtures.Keys.Order());
    }

    [Theory]
    [MemberData(nameof(HelloNames))]
    public void Hello_RoundTrips(string fixture)
    {
        var expected = Hellos[fixture];

        var (type, payload) = MessageCodec.DecodeFrame(Fixtures[fixture]);
        var decoded = MessageCodec.DecodeHello(payload.Span);

        Assert.Equal(MessageType.Hello, type);
        Assert.Equal(expected with { Codecs = [] }, decoded with { Codecs = [] });
        Assert.Equal(expected.Codecs, decoded.Codecs);
        Assert.Equal(Fixtures[fixture], MessageCodec.EncodeFrame(MessageType.Hello, MessageCodec.EncodeHello(expected)));
    }

    [Theory]
    [MemberData(nameof(AckNames))]
    public void HelloAck_RoundTrips(string fixture)
    {
        var expected = Acks[fixture];

        var (type, payload) = MessageCodec.DecodeFrame(Fixtures[fixture]);

        Assert.Equal(MessageType.HelloAck, type);
        Assert.Equal(expected, MessageCodec.DecodeHelloAck(payload.Span));
        Assert.Equal(Fixtures[fixture], MessageCodec.EncodeFrame(MessageType.HelloAck, MessageCodec.EncodeHelloAck(expected)));
    }

    [Theory]
    [MemberData(nameof(AuthNames))]
    public void Auth_RoundTrips(string fixture)
    {
        var expected = Auths[fixture];

        var (type, payload) = MessageCodec.DecodeFrame(Fixtures[fixture]);

        Assert.Equal(MessageType.Auth, type);
        Assert.Equal(expected, MessageCodec.DecodeAuth(payload.Span));
        Assert.Equal(Fixtures[fixture], MessageCodec.EncodeFrame(MessageType.Auth, MessageCodec.EncodeAuth(expected)));
    }

    [Theory]
    [MemberData(nameof(AuthResultNames))]
    public void AuthResult_RoundTrips(string fixture)
    {
        var expected = AuthResults[fixture];

        var (type, payload) = MessageCodec.DecodeFrame(Fixtures[fixture]);

        Assert.Equal(MessageType.AuthResult, type);
        Assert.Equal(expected, MessageCodec.DecodeAuthResult(payload.Span));
        Assert.Equal(Fixtures[fixture], MessageCodec.EncodeFrame(MessageType.AuthResult, MessageCodec.EncodeAuthResult(expected)));
    }

    [Fact]
    public void PairPin_RoundTrips()
    {
        var expected = new PairPinMessage("042917");

        var (type, payload) = MessageCodec.DecodeFrame(Fixtures["pair_pin"]);

        Assert.Equal(MessageType.PairPin, type);
        Assert.Equal(expected, MessageCodec.DecodePairPin(payload.Span));
        Assert.Equal(Fixtures["pair_pin"], MessageCodec.EncodeFrame(MessageType.PairPin, MessageCodec.EncodePairPin(expected)));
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
    public void DisplayConfig_RoundTrips()
    {
        var expected = new DisplayConfigMessage("h264", 1280, 720, 30, 6000, "DISPLAY1");

        var (type, payload) = MessageCodec.DecodeFrame(Fixtures["display_config"]);

        Assert.Equal(MessageType.DisplayConfig, type);
        Assert.Equal(expected, MessageCodec.DecodeDisplayConfig(payload.Span));
        Assert.Equal(Fixtures["display_config"], MessageCodec.EncodeFrame(MessageType.DisplayConfig, MessageCodec.EncodeDisplayConfig(expected)));
    }

    [Theory]
    [InlineData("video_frame_key", true, 1_234_567L, "0000000167 42c01f 0000000168ce3c80 000000016588 84")]
    [InlineData("video_frame_delta", false, 1_267_900L, "00000001419a02")]
    public void VideoFrame_RoundTrips(string fixture, bool isKey, long timestamp, string accessUnitHex)
    {
        var accessUnit = Convert.FromHexString(accessUnitHex.Replace(" ", ""));

        var (type, payload) = MessageCodec.DecodeFrame(Fixtures[fixture]);
        var decoded = MessageCodec.DecodeVideoFrame(payload);

        Assert.Equal(MessageType.VideoFrame, type);
        Assert.Equal(isKey, decoded.IsKeyFrame);
        Assert.Equal(timestamp, decoded.TimestampMicroseconds);
        Assert.Equal(accessUnit, decoded.Data.ToArray());
        Assert.Equal(Fixtures[fixture], MessageCodec.EncodeVideoFrameMessage(isKey, timestamp, accessUnit));
    }

    [Theory]
    [MemberData(nameof(InputNames))]
    public void InputEvent_RoundTrips(string fixture)
    {
        var expected = Inputs[fixture];
        var (type, payload) = MessageCodec.DecodeFrame(Fixtures[fixture]);
        Assert.Equal(MessageType.InputEvent, type);
        Assert.Equal(expected, MessageCodec.DecodeInputEvent(payload.Span));
        Assert.Equal(Fixtures[fixture], MessageCodec.EncodeFrame(MessageType.InputEvent, MessageCodec.EncodeInputEvent(expected)));
    }

    [Fact]
    public void InputPermission_RoundTrips()
    {
        var (type, payload) = MessageCodec.DecodeFrame(Fixtures["input_permission"]);
        Assert.Equal(MessageType.InputPermission, type);
        Assert.Equal(new InputPermissionMessage(true), MessageCodec.DecodeInputPermission(payload.Span));
        Assert.Equal(Fixtures["input_permission"], MessageCodec.EncodeFrame(type, MessageCodec.EncodeInputPermission(new(true))));
    }

    [Fact]
    public void CursorPosition_RoundTrips()
    {
        var expected = new CursorPositionMessage(1000, 65535, false);
        var (type, payload) = MessageCodec.DecodeFrame(Fixtures["cursor_position"]);
        Assert.Equal(MessageType.CursorPosition, type);
        Assert.Equal(expected, MessageCodec.DecodeCursorPosition(payload.Span));
        Assert.Equal(Fixtures["cursor_position"], MessageCodec.EncodeFrame(type, MessageCodec.EncodeCursorPosition(expected)));
    }

    [Fact]
    public void CursorShape_RoundTrips()
    {
        var (type, payload) = MessageCodec.DecodeFrame(Fixtures["cursor_shape"]);
        Assert.Equal(MessageType.CursorShape, type);
        var shape = MessageCodec.DecodeCursorShape(payload);
        Assert.Equal((2, 1, 1, 0, 1920), (shape.Width, shape.Height, shape.HotspotX, shape.HotspotY, shape.DisplayWidth));
        Assert.Equal(new byte[] { 255, 0, 0, 255, 0, 0, 0, 0 }, shape.Rgba.ToArray());
        Assert.Equal(Fixtures["cursor_shape"], MessageCodec.EncodeFrame(type, MessageCodec.EncodeCursorShape(shape)));
    }

    [Theory]
    [InlineData(0)]
    [InlineData(9)]
    [InlineData(17)]
    public void DecodeCursorShape_RejectsWrongSize(int size)
    {
        var payload = new byte[size];
        if (size >= 4)
        {
            payload[0] = 1;
            payload[2] = 1;
        }

        Assert.Throws<ProtocolException>(() => MessageCodec.DecodeCursorShape(payload));
    }

    [Fact]
    public void KeyFrameRequest_IsAnEmptyMessage()
    {
        var (type, payload) = MessageCodec.DecodeFrame(Fixtures["key_frame_request"]);

        Assert.Equal(MessageType.KeyFrameRequest, type);
        Assert.Equal(0, payload.Length);
        Assert.Equal(Fixtures["key_frame_request"], MessageCodec.EncodeFrame(MessageType.KeyFrameRequest, []));
    }

    [Theory]
    [InlineData(0)]
    [InlineData(9)]
    public void DecodeVideoFrame_RejectsPayloadWithoutData(int size)
    {
        Assert.Throws<ProtocolException>(() => MessageCodec.DecodeVideoFrame(new byte[size]));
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
        var payload = """{"protocolVersion":2,"clientId":"c","clientName":"x","platform":"web","screenWidth":1,"screenHeight":2,"codecs":[],"future":true}"""u8;

        Assert.Equal("x", MessageCodec.DecodeHello(payload).ClientName);
    }

    [Theory]
    [InlineData("not json")]
    [InlineData("null")]
    [InlineData("""{"protocolVersion":2}""")]
    [InlineData("""{"protocolVersion":2,"clientId":"c","clientName":null,"platform":"web","screenWidth":1,"screenHeight":2,"codecs":[]}""")]
    [InlineData("""{"protocolVersion":"2","clientId":"c","clientName":"x","platform":"web","screenWidth":1,"screenHeight":2,"codecs":[]}""")]
    [InlineData("""{"protocolVersion":2,"clientName":"x","platform":"web","screenWidth":1,"screenHeight":2,"codecs":[]}""")]
    public void DecodeHello_RejectsMalformedPayload(string json)
    {
        var payload = System.Text.Encoding.UTF8.GetBytes(json);

        Assert.Throws<ProtocolException>(() => MessageCodec.DecodeHello(payload));
    }

    [Theory]
    [InlineData("""{"status":"ok"}""")]
    [InlineData("""{"status":"ok","token":"","attemptsLeft":"0","reason":""}""")]
    public void DecodeAuthResult_RejectsMalformedPayload(string json)
    {
        Assert.Throws<ProtocolException>(() => MessageCodec.DecodeAuthResult(System.Text.Encoding.UTF8.GetBytes(json)));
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
