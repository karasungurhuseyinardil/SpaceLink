namespace SpaceLink.Protocol;

/// <summary>
/// What the host's QR code holds: where to reach it and the PIN shown next to
/// it, so a client can connect and pair in one step. See docs/PROTOCOL.md
/// "Pairing link". The Dart counterpart is client/lib/core/protocol/pairing_link.dart.
/// </summary>
/// <param name="Addresses">IPv4 addresses to try, most likely first.</param>
/// <param name="Certificate">SHA-256 of the host's TLS certificate (lowercase hex); empty when unknown.</param>
public sealed record PairingLink(IReadOnlyList<string> Addresses, int Port, string HostId, string HostName, string Pin, string Certificate = "")
{
    public const string Scheme = "spacelink";
    public const int FormatVersion = 1;

    /// <summary>The link as text, parameters in a fixed order.</summary>
    public override string ToString() =>
        $"{Scheme}://pair?v={FormatVersion}&id={Uri.EscapeDataString(HostId)}&n={Uri.EscapeDataString(HostName)}" +
        $"&a={string.Join(',', Addresses.Select(Uri.EscapeDataString))}&p={Port}&pin={Uri.EscapeDataString(Pin)}" +
        (Certificate.Length > 0 ? $"&f={Uri.EscapeDataString(Certificate)}" : string.Empty);

    /// <summary>Reads a link; null when it is not a SpaceLink pairing link this version understands.</summary>
    public static PairingLink? TryParse(string text)
    {
        if (!Uri.TryCreate(text.Trim(), UriKind.Absolute, out var uri)
            || uri.Scheme != Scheme
            || uri.Host != "pair")
        {
            return null;
        }

        var query = new Dictionary<string, string>(StringComparer.Ordinal);
        foreach (var part in uri.Query.TrimStart('?').Split('&', StringSplitOptions.RemoveEmptyEntries))
        {
            var equals = part.IndexOf('=');
            if (equals > 0)
            {
                query[part[..equals]] = part[(equals + 1)..];
            }
        }

        if (!query.TryGetValue("v", out var version) || version != FormatVersion.ToString(System.Globalization.CultureInfo.InvariantCulture)
            || !query.TryGetValue("a", out var addresses)
            || !query.TryGetValue("p", out var portText) || !int.TryParse(portText, out var port) || port is < 1 or > 65535)
        {
            return null;
        }

        var list = addresses.Split(',', StringSplitOptions.RemoveEmptyEntries).Select(Uri.UnescapeDataString).ToList();
        if (list.Count == 0)
        {
            return null;
        }

        string Get(string key) => query.TryGetValue(key, out var value) ? Uri.UnescapeDataString(value) : string.Empty;
        return new PairingLink(list, port, Get("id"), Get("n"), Get("pin"), Get("f").ToLowerInvariant());
    }
}
