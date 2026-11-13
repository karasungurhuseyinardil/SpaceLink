using System.Net;
using System.Net.Sockets;
using System.Net.WebSockets;
using System.Runtime.CompilerServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading.Channels;

namespace SpaceLink.Core.Transport;

/// <summary>
/// WebSocket server built on <see cref="TcpListener"/> and
/// <see cref="WebSocket.CreateFromStream(Stream, bool, string?, TimeSpan)"/>.
/// Platform-neutral; needs no administrator rights or URL reservation.
/// </summary>
public sealed class WebSocketTransport : ITransport
{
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
            var stream = client.GetStream();

            using var timeout = CancellationTokenSource.CreateLinkedTokenSource(shutdown);
            timeout.CancelAfter(UpgradeTimeout);

            var headers = await ReadRequestHeadersAsync(stream, timeout.Token).ConfigureAwait(false);
            var key = headers is null ? null : GetWebSocketKey(headers);
            if (key is null)
            {
                var reject = "HTTP/1.1 400 Bad Request\r\nConnection: close\r\nContent-Length: 0\r\n\r\n"u8.ToArray();
                await stream.WriteAsync(reject, timeout.Token).ConfigureAwait(false);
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
        catch (Exception e) when (e is IOException or SocketException or OperationCanceledException or ObjectDisposedException)
        {
            client.Dispose();
        }
    }

    /// <summary>Shows IPv4 clients as IPv4 although the dual-mode socket reports them as IPv6-mapped.</summary>
    private static string FormatEndpoint(EndPoint? endpoint) => endpoint switch
    {
        IPEndPoint { Address.IsIPv4MappedToIPv6: true } ip => new IPEndPoint(ip.Address.MapToIPv4(), ip.Port).ToString(),
        null => "unknown",
        _ => endpoint.ToString() ?? "unknown",
    };

    /// <summary>Reads up to the blank line ending the HTTP request head. Null when malformed or too long.</summary>
    private static async Task<string?> ReadRequestHeadersAsync(NetworkStream stream, CancellationToken cancellationToken)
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
