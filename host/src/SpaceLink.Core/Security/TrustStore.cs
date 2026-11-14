using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace SpaceLink.Core.Security;

/// <summary>A client this host has paired with.</summary>
public sealed record TrustedClient(
    string ClientId,
    string Name,
    string Platform,
    string TokenHash,
    DateTimeOffset PairedAt,
    DateTimeOffset LastSeen,
    bool AllowInput = true);

/// <summary>
/// The host's identity and the clients it trusts. Tokens are never stored,
/// only their SHA-256, so the file alone does not let anyone connect.
/// </summary>
public interface ITrustStore
{
    /// <summary>Stable random identifier of this host; clients key their tokens by it.</summary>
    string HostId { get; }

    IReadOnlyList<TrustedClient> Clients { get; }

    /// <summary>Raised after <see cref="Clients"/> changed.</summary>
    event Action? Changed;

    /// <summary>True when <paramref name="token"/> is the one issued to <paramref name="clientId"/>.</summary>
    bool Verify(string clientId, string token);

    /// <summary>Trusts a client (replacing any earlier pairing) and returns its new token.</summary>
    string Pair(string clientId, string name, string platform);

    /// <summary>Records that a trusted client connected, updating its name.</summary>
    void Touch(string clientId, string name, string platform);

    /// <summary>Stops trusting a client. Returns false when it was not trusted.</summary>
    bool Forget(string clientId);

    /// <summary>Lets a trusted client control this PC (mouse, keyboard, touch, pen), or not. False when it is not trusted.</summary>
    bool SetAllowInput(string clientId, bool allow);
}

/// <summary>
/// <see cref="ITrustStore"/> kept in one JSON file. Writes go to a temporary
/// file first, so a crash mid-write cannot corrupt the store.
/// </summary>
public sealed class JsonFileTrustStore : ITrustStore
{
    private const int TokenBytes = 32;
    private static readonly JsonSerializerOptions JsonOptions = new() { WriteIndented = true };

    private readonly string _path;
    private readonly Lock _gate = new();
    private readonly List<TrustedClient> _clients;

    public JsonFileTrustStore(string path)
    {
        _path = path;
        var data = Load(path);
        HostId = data.HostId;
        _clients = data.Clients;
        if (data.IsNew)
        {
            Save();
        }
    }

    public event Action? Changed;

    public string HostId { get; }

    public IReadOnlyList<TrustedClient> Clients
    {
        get
        {
            lock (_gate)
            {
                return _clients.ToArray();
            }
        }
    }

    public bool Verify(string clientId, string token)
    {
        if (string.IsNullOrEmpty(token))
        {
            return false;
        }

        string? expected;
        lock (_gate)
        {
            expected = _clients.Find(c => c.ClientId == clientId)?.TokenHash;
        }

        return expected is not null && CryptographicOperations.FixedTimeEquals(
            Encoding.ASCII.GetBytes(expected),
            Encoding.ASCII.GetBytes(Hash(token)));
    }

    public string Pair(string clientId, string name, string platform)
    {
        var token = Base64Url(RandomNumberGenerator.GetBytes(TokenBytes));
        var now = DateTimeOffset.Now;
        lock (_gate)
        {
            _clients.RemoveAll(c => c.ClientId == clientId);
            _clients.Add(new TrustedClient(clientId, name, platform, Hash(token), now, now));
            Save();
        }

        Changed?.Invoke();
        return token;
    }

    public void Touch(string clientId, string name, string platform)
    {
        lock (_gate)
        {
            var index = _clients.FindIndex(c => c.ClientId == clientId);
            if (index < 0)
            {
                return;
            }

            _clients[index] = _clients[index] with { Name = name, Platform = platform, LastSeen = DateTimeOffset.Now };
            Save();
        }

        Changed?.Invoke();
    }

    public bool Forget(string clientId)
    {
        lock (_gate)
        {
            if (_clients.RemoveAll(c => c.ClientId == clientId) == 0)
            {
                return false;
            }

            Save();
        }

        Changed?.Invoke();
        return true;
    }

    public bool SetAllowInput(string clientId, bool allow)
    {
        lock (_gate)
        {
            var index = _clients.FindIndex(c => c.ClientId == clientId);
            if (index < 0)
            {
                return false;
            }

            if (_clients[index].AllowInput == allow)
            {
                return true;
            }

            _clients[index] = _clients[index] with { AllowInput = allow };
            Save();
        }

        Changed?.Invoke();
        return true;
    }

    private static string Hash(string token) => Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(token)));

    private static string Base64Url(byte[] bytes) =>
        Convert.ToBase64String(bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_');

    /// <summary>Must be called with the lock held (or from the constructor).</summary>
    private void Save()
    {
        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(_path))!);
        var temporary = _path + ".tmp";
        File.WriteAllText(temporary, JsonSerializer.Serialize(new StoreFile(HostId, _clients), JsonOptions));
        File.Move(temporary, _path, overwrite: true);
    }

    private static (string HostId, List<TrustedClient> Clients, bool IsNew) Load(string path)
    {
        if (File.Exists(path))
        {
            try
            {
                var file = JsonSerializer.Deserialize<StoreFile>(File.ReadAllText(path), JsonOptions);
                if (file is { HostId.Length: > 0 })
                {
                    return (file.HostId, [.. file.Clients ?? []], false);
                }
            }
            catch (JsonException)
            {
                // Unreadable store: start over. Clients will have to pair again.
            }
        }

        return (Convert.ToHexStringLower(RandomNumberGenerator.GetBytes(16)), [], true);
    }

    private sealed record StoreFile(string HostId, List<TrustedClient>? Clients);
}
