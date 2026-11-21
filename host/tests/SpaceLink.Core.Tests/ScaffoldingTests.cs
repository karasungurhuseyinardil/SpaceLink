using SpaceLink.Core;
using SpaceLink.Protocol;

namespace SpaceLink.Core.Tests;

public class ScaffoldingTests
{
    [Fact]
    public void ProtocolConstants_MatchSpec()
    {
        // Values documented in docs/PROTOCOL.md and mirrored in the Dart client.
        Assert.Equal(3, ProtocolInfo.Version);
        Assert.Equal(47800, ProtocolInfo.DefaultPort);
        Assert.Equal("_spacelink._tcp", ProtocolInfo.MdnsServiceType);
    }

    [Theory]
    [InlineData(MessageType.Hello, 1)]
    [InlineData(MessageType.HelloAck, 2)]
    [InlineData(MessageType.DisplayConfig, 3)]
    [InlineData(MessageType.VideoFrame, 4)]
    [InlineData(MessageType.InputEvent, 5)]
    [InlineData(MessageType.Ping, 6)]
    [InlineData(MessageType.Pong, 7)]
    [InlineData(MessageType.Goodbye, 8)]
    [InlineData(MessageType.Auth, 9)]
    [InlineData(MessageType.AuthResult, 10)]
    [InlineData(MessageType.PairPin, 11)]
    [InlineData(MessageType.KeyFrameRequest, 12)]
    public void MessageType_WireValuesAreStable(MessageType type, byte expected)
    {
        Assert.Equal(expected, (byte)type);
    }

    [Fact]
    public void MessageType_HasNoUndocumentedMembers()
    {
        Assert.Equal(17, Enum.GetValues<MessageType>().Length);
    }

    [Theory]
    [InlineData(typeof(IScreenStreamSource))]
    [InlineData(typeof(ProtocolInfo))]
    public void PlatformNeutralAssemblies_DoNotReferencePlatformCode(Type marker)
    {
        var forbidden = new[] { "SpaceLink.Windows", "SpaceLink.Host.App", "PresentationFramework", "PresentationCore", "WindowsBase", "Microsoft.Windows.SDK.NET" };

        var references = marker.Assembly.GetReferencedAssemblies().Select(a => a.Name);

        Assert.DoesNotContain(references, name => forbidden.Contains(name));
    }
}
