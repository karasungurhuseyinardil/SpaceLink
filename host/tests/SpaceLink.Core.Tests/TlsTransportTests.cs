using System.Net.Http;
using System.Net.Security;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using SpaceLink.Core.Security;
using SpaceLink.Core.Transport;
using SpaceLink.Protocol;

namespace SpaceLink.Core.Tests;

public sealed class TlsTransportTests : IAsyncLifetime
{
    private static readonly TimeSpan Timeout = TimeSpan.FromSeconds(10);
    private readonly X509Certificate2 _certificate = TlsCertificates.CreateSelfSigned("host-1");
    private WebSocketTransport _transport = null!;

    public async Task InitializeAsync()
    {
        _transport = new WebSocketTransport(_certificate);
        await _transport.StartAsync(0, CancellationToken.None);
    }

    public async Task DisposeAsync()
    {
        await _transport.DisposeAsync();
        _certificate.Dispose();
    }

    [Fact]
    public void Certificate_IsP256_ForTheHost_WithAStableFingerprint()
    {
        Assert.Equal("CN=SpaceLink Host host-1", _certificate.Subject);
        Assert.NotNull(_certificate.GetECDsaPrivateKey());
        var fingerprint = TlsCertificates.Fingerprint(_certificate);
        Assert.Matches("^[0-9a-f]{64}$", fingerprint);
        Assert.Equal(fingerprint, TlsCertificates.Fingerprint(X509CertificateLoader.LoadCertificate(_certificate.RawData)));
        Assert.Equal(16, TlsCertificates.FormatForPeople(fingerprint).Split(' ').Length);
    }

    [Fact]
    public async Task Wss_CarriesMessages_AndShowsThePinnedCertificate()
    {
        string? seen = null;
        using var client = new ClientWebSocket();
        client.Options.RemoteCertificateValidationCallback = (_, certificate, _, _) =>
        {
            seen = TlsCertificates.Fingerprint(new X509Certificate2(certificate!));
            return true;
        };

        var accepted = AcceptOneAsync();
        await client.ConnectAsync(new Uri($"wss://127.0.0.1:{_transport.Port}/"), CancellationToken.None).WaitAsync(Timeout);
        await using var server = await accepted;

        await client.SendAsync(MessageCodec.EncodeFrame(MessageType.Ping, new byte[8]), WebSocketMessageType.Binary, true, CancellationToken.None);
        await using var reader = server.ReceiveAsync(CancellationToken.None).GetAsyncEnumerator();
        Assert.True(await reader.MoveNextAsync().AsTask().WaitAsync(Timeout));
        Assert.Equal(MessageType.Ping, reader.Current.Type);
        Assert.Equal(TlsCertificates.Fingerprint(_certificate), seen);
    }

    [Fact]
    public async Task PlainConnection_IsTurnedAway_With426()
    {
        using var tcp = new TcpClient();
        await tcp.ConnectAsync("127.0.0.1", _transport.Port);
        var stream = tcp.GetStream();
        await stream.WriteAsync("GET / HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\r\n"u8.ToArray());

        var buffer = new byte[256];
        var read = await stream.ReadAsync(buffer).AsTask().WaitAsync(Timeout);
        Assert.StartsWith("HTTP/1.1 426", Encoding.ASCII.GetString(buffer, 0, read));
    }

    [Fact]
    public async Task BrowserVisit_GetsTheTrustPage()
    {
        using var handler = new HttpClientHandler { ServerCertificateCustomValidationCallback = (_, _, _, _) => true };
        using var http = new HttpClient(handler) { Timeout = Timeout };

        var page = await http.GetStringAsync($"https://127.0.0.1:{_transport.Port}/");

        Assert.Contains("This browser now trusts this computer", page);
    }

    [Fact]
    public async Task ClientThatRejectsTheCertificate_CannotConnect()
    {
        using var client = new ClientWebSocket();
        client.Options.RemoteCertificateValidationCallback = (_, _, _, errors) => errors == SslPolicyErrors.None;

        await Assert.ThrowsAnyAsync<WebSocketException>(() =>
            client.ConnectAsync(new Uri($"wss://127.0.0.1:{_transport.Port}/"), CancellationToken.None).WaitAsync(Timeout));
    }

    [Fact]
    public async Task WebRoot_ServesTheWebClient_AndNeverLeavesTheFolder()
    {
        var root = Directory.CreateTempSubdirectory("spacelink-web-").FullName;
        await File.WriteAllTextAsync(Path.Combine(root, "index.html"), "<html>client</html>");
        await File.WriteAllTextAsync(Path.Combine(root, "main.dart.js"), "console.log(1)");
        await File.WriteAllTextAsync(Path.Combine(Path.GetDirectoryName(root)!, "secret.txt"), "secret");
        await using var transport = new WebSocketTransport(_certificate, root);
        await transport.StartAsync(0, CancellationToken.None);
        using var handler = new HttpClientHandler { ServerCertificateCustomValidationCallback = (_, _, _, _) => true };
        using var http = new HttpClient(handler) { Timeout = Timeout };
        var origin = $"https://127.0.0.1:{transport.Port}";

        var script = await http.GetAsync($"{origin}/main.dart.js");
        Assert.Equal("text/javascript", script.Content.Headers.ContentType!.MediaType);
        Assert.Equal("console.log(1)", await script.Content.ReadAsStringAsync());
        Assert.Equal("<html>client</html>", await http.GetStringAsync($"{origin}/"));
        Assert.Equal("<html>client</html>", await http.GetStringAsync($"{origin}/no/such/page"));
        Assert.Equal("<html>client</html>", await http.GetStringAsync($"{origin}/..%2Fsecret.txt"));
    }

    private async Task<ITransportConnection> AcceptOneAsync()
    {
        await foreach (var connection in _transport.AcceptAsync(CancellationToken.None))
        {
            return connection;
        }

        throw new InvalidOperationException("Transport stopped.");
    }
}
