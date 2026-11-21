using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace SpaceLink.Protocol;

/// <summary>Thrown when received bytes do not follow docs/PROTOCOL.md.</summary>
public sealed class ProtocolException(string message, Exception? inner = null) : Exception(message, inner);

/// <summary>
/// Encodes and decodes the message envelope and control payloads described in
/// docs/PROTOCOL.md. The Dart counterpart is client/lib/core/protocol/codec.dart.
/// </summary>
public static class MessageCodec
{
    /// <summary>Largest accepted message (envelope included).</summary>
    public const int MaxMessageSize = 16 * 1024 * 1024;

    /// <summary>Exact payload size of Ping and Pong.</summary>
    public const int PingPayloadSize = 8;

    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        Converters = { new CanonicalStringConverter() },
        RespectRequiredConstructorParameters = true,
        RespectNullableAnnotations = true,
    };

    /// <summary>Builds one wire message: type byte followed by the payload.</summary>
    public static byte[] EncodeFrame(MessageType type, ReadOnlySpan<byte> payload)
    {
        if (payload.Length + 1 > MaxMessageSize)
        {
            throw new ProtocolException($"Message of {payload.Length + 1} bytes exceeds the {MaxMessageSize} byte limit.");
        }

        var frame = new byte[payload.Length + 1];
        frame[0] = (byte)type;
        payload.CopyTo(frame.AsSpan(1));
        return frame;
    }

    /// <summary>
    /// Splits one wire message into type and payload. The type is returned even
    /// when it is not a known <see cref="MessageType"/>; receivers ignore those.
    /// </summary>
    public static (MessageType Type, ReadOnlyMemory<byte> Payload) DecodeFrame(ReadOnlyMemory<byte> frame)
    {
        if (frame.IsEmpty)
        {
            throw new ProtocolException("Empty message: the type byte is missing.");
        }

        if (frame.Length > MaxMessageSize)
        {
            throw new ProtocolException($"Message of {frame.Length} bytes exceeds the {MaxMessageSize} byte limit.");
        }

        return ((MessageType)frame.Span[0], frame[1..]);
    }

    public static byte[] EncodeHello(HelloMessage message) => EncodeJson(message);

    public static HelloMessage DecodeHello(ReadOnlySpan<byte> payload) => DecodeJson<HelloMessage>(payload, "Hello");

    public static byte[] EncodeHelloAck(HelloAckMessage message) => EncodeJson(message);

    public static HelloAckMessage DecodeHelloAck(ReadOnlySpan<byte> payload) => DecodeJson<HelloAckMessage>(payload, "HelloAck");

    public static byte[] EncodeAuth(AuthMessage message) => EncodeJson(message);

    public static AuthMessage DecodeAuth(ReadOnlySpan<byte> payload) => DecodeJson<AuthMessage>(payload, "Auth");

    public static byte[] EncodeAuthResult(AuthResultMessage message) => EncodeJson(message);

    public static AuthResultMessage DecodeAuthResult(ReadOnlySpan<byte> payload) => DecodeJson<AuthResultMessage>(payload, "AuthResult");

    public static byte[] EncodePairPin(PairPinMessage message) => EncodeJson(message);

    public static PairPinMessage DecodePairPin(ReadOnlySpan<byte> payload) => DecodeJson<PairPinMessage>(payload, "PairPin");

    public static byte[] EncodeDisplayConfig(DisplayConfigMessage message) => EncodeJson(message);

    public static DisplayConfigMessage DecodeDisplayConfig(ReadOnlySpan<byte> payload) => DecodeJson<DisplayConfigMessage>(payload, "DisplayConfig");

    /// <summary>Size of the VideoFrame header before the access unit.</summary>
    public const int VideoFrameHeaderSize = 9;

    /// <summary>Builds a complete VideoFrame wire message (type byte included) in one allocation.</summary>
    public static byte[] EncodeVideoFrameMessage(bool isKeyFrame, long timestampMicroseconds, ReadOnlySpan<byte> accessUnit)
    {
        var size = 1 + VideoFrameHeaderSize + accessUnit.Length;
        if (size > MaxMessageSize)
        {
            throw new ProtocolException($"Video frame of {size} bytes exceeds the {MaxMessageSize} byte limit.");
        }

        var message = new byte[size];
        message[0] = (byte)MessageType.VideoFrame;
        message[1] = (byte)(isKeyFrame ? 1 : 0);
        System.Buffers.Binary.BinaryPrimitives.WriteInt64LittleEndian(message.AsSpan(2), timestampMicroseconds);
        accessUnit.CopyTo(message.AsSpan(1 + VideoFrameHeaderSize));
        return message;
    }

    public static VideoFrameMessage DecodeVideoFrame(ReadOnlyMemory<byte> payload)
    {
        if (payload.Length <= VideoFrameHeaderSize)
        {
            throw new ProtocolException($"VideoFrame payload must be longer than its {VideoFrameHeaderSize}-byte header, got {payload.Length}.");
        }

        var span = payload.Span;
        return new VideoFrameMessage(
            (span[0] & 1) != 0,
            System.Buffers.Binary.BinaryPrimitives.ReadInt64LittleEndian(span[1..]),
            payload[VideoFrameHeaderSize..]);
    }

    public static byte[] EncodeInputEvent(InputEventMessage message) => EncodeJson(message);

    public static InputEventMessage DecodeInputEvent(ReadOnlySpan<byte> payload) => DecodeJson<InputEventMessage>(payload, "InputEvent");

    public static byte[] EncodeInputPermission(InputPermissionMessage message) => EncodeJson(message);

    public static InputPermissionMessage DecodeInputPermission(ReadOnlySpan<byte> payload) => DecodeJson<InputPermissionMessage>(payload, "InputPermission");

    public static byte[] EncodeCursorPosition(CursorPositionMessage message) => EncodeJson(message);

    public static CursorPositionMessage DecodeCursorPosition(ReadOnlySpan<byte> payload) => DecodeJson<CursorPositionMessage>(payload, "CursorPosition");

    public static byte[] EncodeClientDisplay(ClientDisplayMessage message) => EncodeJson(message);

    /// <summary>Throws <see cref="ProtocolException"/> unless both sides are 1 to 16384 pixels.</summary>
    public static ClientDisplayMessage DecodeClientDisplay(ReadOnlySpan<byte> payload)
    {
        var message = DecodeJson<ClientDisplayMessage>(payload, "ClientDisplay");
        if (message.Width is < 1 or > 16384 || message.Height is < 1 or > 16384)
        {
            throw new ProtocolException("ClientDisplay size out of range.");
        }

        return message;
    }

    /// <summary>Size of the CursorShape header before the pixels.</summary>
    public const int CursorShapeHeaderSize = 10;

    /// <summary>Largest cursor side accepted.</summary>
    public const int MaxCursorSize = 256;

    public static byte[] EncodeCursorShape(CursorShapeMessage message)
    {
        if (message.Width is < 1 or > MaxCursorSize || message.Height is < 1 or > MaxCursorSize)
        {
            throw new ProtocolException($"Cursor of {message.Width}x{message.Height} is outside 1..{MaxCursorSize}.");
        }

        if (message.Rgba.Length != message.Width * message.Height * 4)
        {
            throw new ProtocolException("Cursor pixels do not match its size.");
        }

        var payload = new byte[CursorShapeHeaderSize + message.Rgba.Length];
        var span = payload.AsSpan();
        System.Buffers.Binary.BinaryPrimitives.WriteUInt16LittleEndian(span, (ushort)message.Width);
        System.Buffers.Binary.BinaryPrimitives.WriteUInt16LittleEndian(span[2..], (ushort)message.Height);
        System.Buffers.Binary.BinaryPrimitives.WriteUInt16LittleEndian(span[4..], (ushort)message.HotspotX);
        System.Buffers.Binary.BinaryPrimitives.WriteUInt16LittleEndian(span[6..], (ushort)message.HotspotY);
        System.Buffers.Binary.BinaryPrimitives.WriteUInt16LittleEndian(span[8..], (ushort)message.DisplayWidth);
        message.Rgba.Span.CopyTo(span[CursorShapeHeaderSize..]);
        return payload;
    }

    public static CursorShapeMessage DecodeCursorShape(ReadOnlyMemory<byte> payload)
    {
        if (payload.Length < CursorShapeHeaderSize)
        {
            throw new ProtocolException($"CursorShape payload is shorter than its {CursorShapeHeaderSize}-byte header.");
        }

        var span = payload.Span;
        int width = System.Buffers.Binary.BinaryPrimitives.ReadUInt16LittleEndian(span);
        int height = System.Buffers.Binary.BinaryPrimitives.ReadUInt16LittleEndian(span[2..]);
        if (width is < 1 or > MaxCursorSize || height is < 1 or > MaxCursorSize
            || payload.Length != CursorShapeHeaderSize + width * height * 4)
        {
            throw new ProtocolException($"CursorShape of {width}x{height} does not match its {payload.Length}-byte payload.");
        }

        return new CursorShapeMessage(
            width,
            height,
            System.Buffers.Binary.BinaryPrimitives.ReadUInt16LittleEndian(span[4..]),
            System.Buffers.Binary.BinaryPrimitives.ReadUInt16LittleEndian(span[6..]),
            System.Buffers.Binary.BinaryPrimitives.ReadUInt16LittleEndian(span[8..]),
            payload[CursorShapeHeaderSize..]);
    }

    public static byte[] EncodeGoodbye(GoodbyeMessage message) => EncodeJson(message);

    public static GoodbyeMessage DecodeGoodbye(ReadOnlySpan<byte> payload) => DecodeJson<GoodbyeMessage>(payload, "Goodbye");

    /// <summary>Checks a Ping or Pong payload: exactly 8 opaque bytes.</summary>
    public static void ValidatePingPayload(ReadOnlySpan<byte> payload)
    {
        if (payload.Length != PingPayloadSize)
        {
            throw new ProtocolException($"Ping/Pong payload must be {PingPayloadSize} bytes, got {payload.Length}.");
        }
    }

    /// <summary>
    /// Writes strings in the canonical form of docs/PROTOCOL.md: raw UTF-8 with
    /// only quote, backslash and control characters escaped. System.Text.Json
    /// would otherwise escape characters outside the BMP, and the bytes would
    /// differ from the Dart client's.
    /// </summary>
    private sealed class CanonicalStringConverter : JsonConverter<string>
    {
        public override string? Read(ref Utf8JsonReader reader, Type typeToConvert, JsonSerializerOptions options) => reader.GetString();

        public override void Write(Utf8JsonWriter writer, string value, JsonSerializerOptions options)
        {
            var json = new StringBuilder(value.Length + 2).Append('"');
            foreach (var c in value)
            {
                switch (c)
                {
                    case '"': json.Append("\\\""); break;
                    case '\\': json.Append("\\\\"); break;
                    case '\b': json.Append("\\b"); break;
                    case '\f': json.Append("\\f"); break;
                    case '\n': json.Append("\\n"); break;
                    case '\r': json.Append("\\r"); break;
                    case '\t': json.Append("\\t"); break;
                    case < ' ': json.Append("\\u00").Append(((int)c).ToString("x2", System.Globalization.CultureInfo.InvariantCulture)); break;
                    default: json.Append(c); break;
                }
            }

            writer.WriteRawValue(json.Append('"').ToString(), skipInputValidation: true);
        }
    }

    private static byte[] EncodeJson<T>(T message) => JsonSerializer.SerializeToUtf8Bytes(message, JsonOptions);

    private static T DecodeJson<T>(ReadOnlySpan<byte> payload, string name)
    {
        try
        {
            return JsonSerializer.Deserialize<T>(payload, JsonOptions)
                ?? throw new ProtocolException($"{name} payload is JSON null.");
        }
        catch (JsonException e)
        {
            throw new ProtocolException($"Malformed {name} payload: {e.Message}", e);
        }
    }
}
