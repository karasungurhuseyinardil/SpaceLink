using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Runtime.CompilerServices;
using System.Security.Authentication;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Threading.Channels;

namespace SpaceLink.Core.Transport;

/// <summary>
/// WebSocket server built on <see cref="TcpListener"/> and
/// <see cref="WebSocket.CreateFromStream(Stream, bool, string?, TimeSpan)"/>.
/// Platform-neutral; needs no administrator rights or URL reservation.
///
/// With a certificate it speaks only TLS (wss://): a connection that does not
/// start with a TLS handshake gets "426 Upgrade Required". A browser that
/// opens https:// on the port gets a short page, which is how a user lets the
/// browser trust the host's self-signed certificate for the web client.
/// Without a certificate (tests only) it speaks plain ws://.
///
/// With a <c>webRoot</c> folder, https:// requests that are not WebSocket
/// upgrades get files from it: the web client, served by the host itself,
/// so the browser accepts one certificate and the page runs in a secure
/// context (WebCodecs and the camera need one).
/// </summary>
public sealed class WebSocketTransport(X509Certificate2? certificate = null, string? webRoot = null) : ITransport
{
    private const byte TlsHandshakeRecord = 0x16;

    private const int MaxRequestHeaderBytes = 8 * 1024;
    private const string WebSocketGuid = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
    private static readonly TimeSpan UpgradeTimeout = TimeSpan.FromSeconds(5);

    private readonly Channel<ITransportConnection> _accepted = Channel.CreateUnbounded<ITransportConnection>();
    private readonly CancellationTokenSource _shutdown = new();
    private TcpListener? _listener;
    private Task? _acceptLoop;

    public int Port { get; private set; }

    public Task StartAsync(int port, CancellationToken cancellationToken)
    {
        if (_listener is not null)
        {
            throw new InvalidOperationException("Transport already started.");
        }

        // Dual-mode socket: accepts IPv4 and IPv6 on one port.
        var listener = new TcpListener(IPAddress.IPv6Any, port);
        listener.Server.DualMode = true;
        listener.Start();

        _listener = listener;
        Port = ((IPEndPoint)listener.LocalEndpoint).Port;
        _acceptLoop = Task.Run(() => AcceptLoopAsync(listener, _shutdown.Token), CancellationToken.None);
        return Task.CompletedTask;
    }

    public async IAsyncEnumerable<ITransportConnection> AcceptAsync([EnumeratorCancellation] CancellationToken cancellationToken)
    {
        await foreach (var connection in _accepted.Reader.ReadAllAsync(cancellationToken).ConfigureAwait(false))
        {
            yield return connection;
        }
    }

    public async ValueTask DisposeAsync()
    {
        if (_shutdown.IsCancellationRequested)
        {
            return;
        }

        await _shutdown.CancelAsync().ConfigureAwait(false);
        _listener?.Stop();
        if (_acceptLoop is not null)
        {
            await _acceptLoop.ConfigureAwait(false);
        }

        _accepted.Writer.TryComplete();
        while (_accepted.Reader.TryRead(out var pending))
        {
            await pending.DisposeAsync().ConfigureAwait(false);
        }

        _shutdown.Dispose();
    }

    private async Task AcceptLoopAsync(TcpListener listener, CancellationToken shutdown)
    {
        while (!shutdown.IsCancellationRequested)
        {
            TcpClient client;
            try
            {
                client = await listener.AcceptTcpClientAsync(shutdown).ConfigureAwait(false);
            }
            catch (Exception e) when (e is OperationCanceledException or SocketException or ObjectDisposedException)
            {
                break;
            }

            // Upgrade off the accept loop so one slow client cannot block others.
            _ = Task.Run(() => UpgradeAsync(client, shutdown), CancellationToken.None);
        }
    }

    private async Task UpgradeAsync(TcpClient client, CancellationToken shutdown)
    {
        try
        {
            client.NoDelay = true;

            // A small kernel send buffer: when the network is slower than the
            // stream, sends wait in the application, where StreamHub sees the
            // backlog and lowers the bitrate, instead of piling up seconds of
            // video in the socket.
            client.SendBufferSize = 64 * 1024;
            Stream stream = client.GetStream();

            using var timeout = CancellationTokenSource.CreateLinkedTokenSource(shutdown);
            timeout.CancelAfter(UpgradeTimeout);

            if (certificate is not null)
            {
                var first = new byte[1];
                var peeked = await client.Client.ReceiveAsync(first, SocketFlags.Peek, timeout.Token).ConfigureAwait(false);
                if (peeked == 0 || first[0] != TlsHandshakeRecord)
                {
                    var plain = "HTTP/1.1 426 Upgrade Required\r\nUpgrade: TLS/1.3, TLS/1.2\r\nConnection: close\r\nContent-Length: 0\r\n\r\n"u8.ToArray();
                    await stream.WriteAsync(plain, timeout.Token).ConfigureAwait(false);
                    client.Dispose();
                    return;
                }

                var tls = new SslStream(stream, leaveInnerStreamOpen: false);
                await tls.AuthenticateAsServerAsync(
                    new SslServerAuthenticationOptions
                    {
                        ServerCertificate = certificate,
                        EnabledSslProtocols = SslProtocols.Tls12 | SslProtocols.Tls13,
                        ClientCertificateRequired = false,
                    },
                    timeout.Token).ConfigureAwait(false);
                stream = tls;
            }

            var headers = await ReadRequestHeadersAsync(stream, timeout.Token).ConfigureAwait(false);
            var key = headers is null ? null : GetWebSocketKey(headers);
            if (key is null)
            {
                if (headers is not null && certificate is not null && headers.StartsWith("GET ", StringComparison.Ordinal))
                {
                    // A browser: the web client, or the trust page when there is none.
                    using var files = CancellationTokenSource.CreateLinkedTokenSource(shutdown);
                    files.CancelAfter(TimeSpan.FromSeconds(60));
                    await ServeAsync(stream, headers, files.Token).ConfigureAwait(false);
                }
                else
                {
                    await stream.WriteAsync("HTTP/1.1 400 Bad Request\r\nConnection: close\r\nContent-Length: 0\r\n\r\n"u8.ToArray(), timeout.Token).ConfigureAwait(false);
                }

                await stream.FlushAsync(shutdown).ConfigureAwait(false);
                client.Dispose();
                return;
            }

            var accept = Convert.ToBase64String(SHA1.HashData(Encoding.ASCII.GetBytes(key + WebSocketGuid)));
            var response = Encoding.ASCII.GetBytes(
                "HTTP/1.1 101 Switching Protocols\r\n" +
                "Upgrade: websocket\r\n" +
                "Connection: Upgrade\r\n" +
                $"Sec-WebSocket-Accept: {accept}\r\n\r\n");
            await stream.WriteAsync(response, timeout.Token).ConfigureAwait(false);

            var remote = FormatEndpoint(client.Client.RemoteEndPoint);
            var webSocket = WebSocket.CreateFromStream(stream, isServer: true, subProtocol: null, keepAliveInterval: Timeout.InfiniteTimeSpan);
            var connection = new WebSocketTransportConnection(webSocket, client, remote);

            if (!_accepted.Writer.TryWrite(connection))
            {
                await connection.DisposeAsync().ConfigureAwait(false);
            }
        }
        catch (Exception e) when (e is IOException or SocketException or OperationCanceledException or ObjectDisposedException or AuthenticationException)
        {
            client.Dispose();
        }
    }

    private static readonly Dictionary<string, string> ContentTypes = new(StringComparer.OrdinalIgnoreCase)
    {
        [".html"] = "text/html; charset=utf-8",
        [".js"] = "text/javascript; charset=utf-8",
        [".mjs"] = "text/javascript; charset=utf-8",
        [".css"] = "text/css; charset=utf-8",
        [".json"] = "application/json",
        [".wasm"] = "application/wasm",
        [".png"] = "image/png",
        [".ico"] = "image/x-icon",
        [".svg"] = "image/svg+xml",
        [".otf"] = "font/otf",
        [".ttf"] = "font/ttf",
        [".woff2"] = "font/woff2",
        [".txt"] = "text/plain; charset=utf-8",
        [".map"] = "application/json",
    };

    /// <summary>Answers a browser's GET: a file of the web client, its index for unknown paths, or the trust page.</summary>
    private async Task ServeAsync(Stream stream, string requestHead, CancellationToken cancellationToken)
    {
        var path = WebFilePath(requestHead);
        if (path is null)
        {
            await stream.WriteAsync(TrustPage(), cancellationToken).ConfigureAwait(false);
            return;
        }

        var type = ContentTypes.GetValueOrDefault(Path.GetExtension(path), "application/octet-stream");
        await using var file = File.OpenRead(path);
        var head = Encoding.ASCII.GetBytes(
            $"HTTP/1.1 200 OK\r\nContent-Type: {type}\r\nContent-Length: {file.Length}\r\n" +
            "Cache-Control: no-cache\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n");
        await stream.WriteAsync(head, cancellationToken).ConfigureAwait(false);
        await file.CopyToAsync(stream, cancellationToken).ConfigureAwait(false);
    }

    /// <summary>
    /// The file a GET asks for inside the web root; index.html for "/" and for
    /// paths that name no file; null without a web root. Never outside the root.
    /// </summary>
    internal string? WebFilePath(string requestHead)
    {
        if (webRoot is null || !File.Exists(Path.Combine(webRoot, "index.html")))
        {
            return null;
        }

        var root = Path.GetFullPath(webRoot).TrimEnd(Path.DirectorySeparatorChar);
        var target = requestHead.Split(' ', 3) is [_, var t, ..] ? t : "/";
        target = Uri.UnescapeDataString(target.Split('?', '#')[0]).TrimStart('/');
        var candidate = Path.GetFullPath(Path.Combine(root, target.Replace('/', Path.DirectorySeparatorChar)));
        var inside = candidate.StartsWith(root + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase);
        return inside && File.Exists(candidate) ? candidate : Path.Combine(root, "index.html");
    }

    /// <summary>What a browser sees on https://host:port: proof that it now trusts this host.</summary>
    private static byte[] TrustPage()
    {
        const string html = """
            <!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">
            <title>SpaceLink Host</title></head>
            <body style="font-family:system-ui,sans-serif;background:#10131b;color:#e0e2ed;padding:32px;line-height:1.5">
            <h1 style="color:#c0c1ff">SpaceLink Host</h1>
            <p>This browser now trusts this computer. Go back to SpaceLink and connect again.</p>
            <p lang="tr">Bu tarayıcı artık bu bilgisayara güveniyor. SpaceLink'e dönüp yeniden bağlanın.</p>
            </body></html>
            """;
        var body = Encoding.UTF8.GetBytes(html);
        var head = Encoding.ASCII.GetBytes(
            "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nCache-Control: no-store\r\n" +
            $"Content-Length: {body.Length}\r\nConnection: close\r\n\r\n");
        return [.. head, .. body];
    }

    /// <summary>Shows IPv4 clients as IPv4 although the dual-mode socket reports them as IPv6-mapped.</summary>
    private static string FormatEndpoint(EndPoint? endpoint) => endpoint switch
    {
        IPEndPoint { Address.IsIPv4MappedToIPv6: true } ip => new IPEndPoint(ip.Address.MapToIPv4(), ip.Port).ToString(),
        null => "unknown",
        _ => endpoint.ToString() ?? "unknown",
    };

    /// <summary>Reads up to the blank line ending the HTTP request head. Null when malformed or too long.</summary>
    private static async Task<string?> ReadRequestHeadersAsync(Stream stream, CancellationToken cancellationToken)
    {
        // One byte at a time so nothing after the blank line is consumed;
        // those bytes belong to the WebSocket.
        var buffer = new byte[MaxRequestHeaderBytes];
        var length = 0;
        while (length < buffer.Length)
        {
            var read = await stream.ReadAsync(buffer.AsMemory(length, 1), cancellationToken).ConfigureAwait(false);
            if (read == 0)
            {
                return null;
            }

            length++;
            if (length >= 4 && buffer.AsSpan(length - 4, 4).SequenceEqual("\r\n\r\n"u8))
            {
                return Encoding.ASCII.GetString(buffer, 0, length);
            }
        }

        return null;
    }

    /// <summary>Returns Sec-WebSocket-Key when the request is a valid version 13 upgrade, else null.</summary>
    private static string? GetWebSocketKey(string requestHead)
    {
        var lines = requestHead.Split("\r\n", StringSplitOptions.RemoveEmptyEntries);
        if (lines.Length == 0 || !lines[0].StartsWith("GET ", StringComparison.Ordinal))
        {
            return null;
        }

        var headers = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var line in lines.Skip(1))
        {
            var colon = line.IndexOf(':');
            if (colon > 0)
            {
                headers[line[..colon].Trim()] = line[(colon + 1)..].Trim();
            }
        }

        var isUpgrade =
            headers.TryGetValue("Upgrade", out var upgrade) && upgrade.Equals("websocket", StringComparison.OrdinalIgnoreCase) &&
            headers.TryGetValue("Connection", out var connection) && connection.Contains("upgrade", StringComparison.OrdinalIgnoreCase) &&
            headers.TryGetValue("Sec-WebSocket-Version", out var version) && version == "13";

        return isUpgrade && headers.TryGetValue("Sec-WebSocket-Key", out var key) && key.Length > 0 ? key : null;
    }
}
