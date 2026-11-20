using System.Text.Json;
using SpaceLink.Protocol;

namespace SpaceLink.Core.Tests;

/// <summary>
/// Runs protocol-fixtures/pairing-links.json. The Dart client runs the same
/// file (client/test/pairing_link_test.dart).
/// </summary>
public class PairingLinkTests
{
    private static readonly JsonElement Fixtures = Load();

    public static TheoryData<string> Valid => [.. Fixtures.GetProperty("links").EnumerateArray().Select(l => l.GetProperty("name").GetString()!)];

    public static TheoryData<string> Invalid => [.. Fixtures.GetProperty("invalid").EnumerateArray().Select(l => l.GetString()!)];

    [Theory]
    [MemberData(nameof(Valid))]
    public void Link_FormatsAndParsesExactly(string name)
    {
        var f = Fixtures.GetProperty("links").EnumerateArray().Single(l => l.GetProperty("name").GetString() == name);
        var link = new PairingLink(
            [.. f.GetProperty("addresses").EnumerateArray().Select(a => a.GetString()!)],
            f.GetProperty("port").GetInt32(),
            f.GetProperty("hostId").GetString()!,
            f.GetProperty("hostName").GetString()!,
            f.GetProperty("pin").GetString()!,
            f.TryGetProperty("certificate", out var certificate) ? certificate.GetString()! : "");
        var text = f.GetProperty("text").GetString()!;

        Assert.Equal(text, link.ToString());
        var parsed = PairingLink.TryParse(text);
        Assert.NotNull(parsed);
        Assert.Equal(link.Addresses, parsed.Addresses);
        Assert.Equal(link with { Addresses = parsed.Addresses }, parsed);
    }

    [Theory]
    [MemberData(nameof(Invalid))]
    public void NotALink_IsRejected(string text) => Assert.Null(PairingLink.TryParse(text));

    private static JsonElement Load()
    {
        var directory = new DirectoryInfo(AppContext.BaseDirectory);
        while (directory is not null && !File.Exists(Path.Combine(directory.FullName, "protocol-fixtures", "pairing-links.json")))
        {
            directory = directory.Parent;
        }

        return JsonDocument.Parse(File.ReadAllText(Path.Combine(directory!.FullName, "protocol-fixtures", "pairing-links.json"))).RootElement.Clone();
    }
}
