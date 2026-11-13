using System.Collections.Concurrent;
using System.Diagnostics;
using SpaceLink.Protocol;

namespace SpaceLink.Core.Session;

public sealed record HostServerOptions(string HostName)
{
    public int Port { get; init; } = ProtocolInfo.DefaultPort;

    /// <summary>Protocol version this host speaks. Overridable for tests only.</summary>
    public int ProtocolVersion { get; init; } = ProtocolInfo.Version;

    public TimeSpan PingInterval { get; init; } = TimeSpan.FromSeconds(2);

    /// <summary>How long a new connection may take to send Hello.</summary>
    public TimeSpan HandshakeTimeout { get; init; } = TimeSpan.FromSeconds(5);
}

/// <summary>Snapshot of one connected client.</summary>
public sealed record ClientSessionInfo(
    Guid Id,
    string ClientName,
    string Platform,
    string RemoteEndpoint,
    int ScreenWidth,
    int ScreenHeight,
    DateTimeOffset ConnectedAt,
    TimeSpan? Latency);

public enum HostActivityKind
{
    /// <summary>Server started. <see cref="HostActivity.Port"/> is set.</summary>
    Listening,

    /// <summary>mDNS registration succeeded. <see cref="HostActivity.Detail"/> is the advertised name.</summary>
    Advertising,

    /// <summary>mDNS registration failed. <see cref="HostActivity.Detail"/> is the reason.</summary>
    DiscoveryUnavailable,

    ClientConnected,
    ClientDisconnected,

    /// <summary>Hello carried another protocol version. Client and host versions are set.</summary>
    ClientRejectedVersion,

    /// <summary>A connection sent no Hello in time.</summary>
    HandshakeTimeout,

    /// <summary>The peer broke the protocol. <see cref="HostActivity.Detail"/> says how.</summary>
    ProtocolError,

    /// <summary>The connection failed. <see cref="HostActivity.Detail"/> is the reason.</summary>
    ConnectionError,
}

/// <summary>
/// Something that happened on the host, as data rather than text so the UI
/// can present it in the user's language.
/// </summary>
public sealed record HostActivity(HostActivityKind Kind, DateTimeOffset Time)
{
    public string? ClientName { get; init; }

    public string? Platform { get; init; }

    public string? Endpoint { get; init; }

    public string? Detail { get; init; }

    public int? Port { get; init; }

    public int? ClientProtocolVersion { get; init; }

    public int? HostProtocolVersion { get; init; }
}

/// <summary>
/// Accepts client connections, runs the Hello/HelloAck handshake, and keeps
/// each session alive with Ping/Pong. Platform-neutral: transport and
/// discovery are injected.
/// </summary>
public sealed class HostServer(ITransport transport, IDiscoveryService? discovery, HostServerOptions options) : IAsyncDisposable
{
    private readonly ConcurrentDictionary<Guid, ClientSessionInfo> _sessions = new();
    private readonly ConcurrentDictionary<Guid, (ITransportConnection Connection, CancellationTokenSource End)> _live = new();
    private readonly CancellationTokenSource _shutdown = new();
    private Task? _acceptLoop;

    /// <summary>Raised (on a thread-pool thread) whenever <see cref="Sessions"/> changes.</summary>
    public event Action? SessionsChanged;

    /// <summary>Raised (on a thread-pool thread) for each notable event.</summary>
    public event Action<HostActivity>? Activity;

    public IReadOnlyCollection<ClientSessionInfo> Sessions => _sessions.Values.ToArray();

    public string HostName => options.HostName;

    /// <summary>Port being listened on. Valid after <see cref="StartAsync"/>.</summary>
    public int Port => transport.Port;

    /// <summary>True once the host is being advertised over mDNS.</summary>
    public bool IsAdvertising { get; private set; }

    /// <summary>Why the host is not advertised; null when it is, or before start.</summary>
    public string? DiscoveryError { get; private set; }

    public async Task StartAsync(CancellationToken cancellationToken)
    {
        await transport.StartAsync(options.Port, cancellationToken).ConfigureAwait(false);
        Report(HostActivityKind.Listening, a => a with { Port = transport.Port });

        if (discovery is null)
        {
            DiscoveryError = "Discovery is not available.";
        }
        else
        {
            // Clients can still connect by address, so a discovery failure is not fatal.
            try
            {
                await discovery.AdvertiseAsync(options.HostName, transport.Port, cancellationToken).ConfigureAwait(false);
                IsAdvertising = true;
                Report(HostActivityKind.Advertising, a => a with { Detail = options.HostName });
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                DiscoveryError = e.Message;
                Report(HostActivityKind.DiscoveryUnavailable, a => a with { Detail = e.Message });
            }
        }

        _acceptLoop = Task.Run(() => AcceptLoopAsync(_shutdown.Token), CancellationToken.None);
    }

    /// <summary>Says Goodbye to one client and ends its session. Returns false when it is already gone.</summary>
    public async Task<bool> DisconnectAsync(Guid sessionId)
    {
        if (!_live.TryGetValue(sessionId, out var live))
        {
            return false;
        }

        try
        {
            // Goodbye first: cancelling a receive aborts the socket, after
            // which nothing more can be sent.
            using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(1));
            var goodbye = MessageCodec.EncodeGoodbye(new GoodbyeMessage("host_disconnect"));
            await live.Connection.SendAsync(MessageType.Goodbye, goodbye, timeout.Token).ConfigureAwait(false);
        }
        catch (Exception e) when (e is OperationCanceledException or IOException or System.Net.WebSockets.WebSocketException or ObjectDisposedException)
        {
            // The client is unreachable; ending the session is still right.
        }

        try
        {
            await live.End.CancelAsync().ConfigureAwait(false);
            return true;
        }
        catch (ObjectDisposedException)
        {
            return false; // The session ended on its own in the meantime.
        }
    }

    public async ValueTask DisposeAsync()
    {
        if (_shutdown.IsCancellationRequested)
        {
            return;
        }

        await _shutdown.CancelAsync().ConfigureAwait(false);
        if (_acceptLoop is not null)
        {
            await _acceptLoop.ConfigureAwait(false);
        }

        if (discovery is not null)
        {
            await discovery.DisposeAsync().ConfigureAwait(false);
        }

        await transport.DisposeAsync().ConfigureAwait(false);
        _shutdown.Dispose();
    }

    private void Report(HostActivityKind kind, Func<HostActivity, HostActivity>? fill = null)
    {
        var activity = new HostActivity(kind, DateTimeOffset.Now);
        Activity?.Invoke(fill is null ? activity : fill(activity));
    }

    private async Task AcceptLoopAsync(CancellationToken shutdown)
    {
        var sessions = new ConcurrentDictionary<Task, bool>();
        try
        {
            await foreach (var connection in transport.AcceptAsync(shutdown).ConfigureAwait(false))
            {
                var task = Task.Run(() => RunSessionAsync(connection, shutdown), CancellationToken.None);
                sessions[task] = true;
                _ = task.ContinueWith(t => sessions.TryRemove(t, out _), TaskScheduler.Default);
            }
        }
        catch (OperationCanceledException)
        {
            // Shutting down.
        }

        await Task.WhenAll(sessions.Keys).ConfigureAwait(false);
    }

    private async Task RunSessionAsync(ITransportConnection connection, CancellationToken shutdown)
    {
        ClientSessionInfo? session = null;

        // Cancelling this token aborts a receive in progress. The handshake
        // timeout and DisconnectAsync both end a connection that way.
        using var connectionEnd = CancellationTokenSource.CreateLinkedTokenSource(shutdown);
        try
        {
            await using (connection.ConfigureAwait(false))
            {
                var messages = connection.ReceiveAsync(connectionEnd.Token).GetAsyncEnumerator(connectionEnd.Token);
                await using (messages.ConfigureAwait(false))
                {
                    session = await HandshakeAsync(connection, messages, connectionEnd, shutdown).ConfigureAwait(false);
                    if (session is null)
                    {
                        return;
                    }

                    var connected = session;
                    _sessions[connected.Id] = connected;
                    _live[connected.Id] = (connection, connectionEnd);
                    SessionsChanged?.Invoke();
                    Report(HostActivityKind.ClientConnected, a => a with
                    {
                        ClientName = connected.ClientName,
                        Platform = connected.Platform,
                        Endpoint = connected.RemoteEndpoint,
                    });

                    await RunConnectedAsync(connection, messages, connected, shutdown).ConfigureAwait(false);
                }
            }
        }
        catch (OperationCanceledException)
        {
            // Shutting down, or DisconnectAsync ended this session.
        }
        catch (ProtocolException e)
        {
            Report(HostActivityKind.ProtocolError, a => a with { Endpoint = connection.RemoteEndpoint, Detail = e.Message });
        }
        catch (Exception e) when (e is IOException or System.Net.WebSockets.WebSocketException or ObjectDisposedException)
        {
            Report(HostActivityKind.ConnectionError, a => a with { Endpoint = connection.RemoteEndpoint, Detail = e.Message });
        }
        finally
        {
            if (session is not null)
            {
                _live.TryRemove(session.Id, out _);
                if (_sessions.TryRemove(session.Id, out _))
                {
                    SessionsChanged?.Invoke();
                    Report(HostActivityKind.ClientDisconnected, a => a with
                    {
                        ClientName = session.ClientName,
                        Platform = session.Platform,
                        Endpoint = session.RemoteEndpoint,
                    });
                }
            }
        }
    }

    /// <summary>Returns the new session, or null when the client was rejected or never said Hello.</summary>
    private async Task<ClientSessionInfo?> HandshakeAsync(
        ITransportConnection connection,
        IAsyncEnumerator<(MessageType Type, ReadOnlyMemory<byte> Payload)> messages,
        CancellationTokenSource connectionEnd,
        CancellationToken shutdown)
    {
        connectionEnd.CancelAfter(options.HandshakeTimeout);

        bool received;
        try
        {
            received = await messages.MoveNextAsync().ConfigureAwait(false);
            connectionEnd.CancelAfter(Timeout.InfiniteTimeSpan);
        }
        catch (OperationCanceledException) when (!shutdown.IsCancellationRequested)
        {
            Report(HostActivityKind.HandshakeTimeout, a => a with { Endpoint = connection.RemoteEndpoint });
            return null;
        }

        if (!received)
        {
            return null;
        }

        var (type, payload) = messages.Current;
        if (type != MessageType.Hello)
        {
            throw new ProtocolException($"Expected Hello as first message, got type {(byte)type}.");
        }

        var hello = MessageCodec.DecodeHello(payload.Span);
        if (hello.ProtocolVersion != options.ProtocolVersion)
        {
            var text = $"Host uses protocol v{options.ProtocolVersion}, client uses v{hello.ProtocolVersion}. Update SpaceLink on both devices to the same version.";
            var reject = new HelloAckMessage(false, options.ProtocolVersion, options.HostName, RejectReasons.VersionMismatch, text);
            await connection.SendAsync(MessageType.HelloAck, MessageCodec.EncodeHelloAck(reject), shutdown).ConfigureAwait(false);
            Report(HostActivityKind.ClientRejectedVersion, a => a with
            {
                ClientName = hello.ClientName,
                Platform = hello.Platform,
                Endpoint = connection.RemoteEndpoint,
                ClientProtocolVersion = hello.ProtocolVersion,
                HostProtocolVersion = options.ProtocolVersion,
            });
            return null;
        }

        var accept = new HelloAckMessage(true, options.ProtocolVersion, options.HostName, RejectReasons.None, "");
        await connection.SendAsync(MessageType.HelloAck, MessageCodec.EncodeHelloAck(accept), shutdown).ConfigureAwait(false);

        return new ClientSessionInfo(
            Guid.NewGuid(),
            hello.ClientName,
            hello.Platform,
            connection.RemoteEndpoint,
            hello.ScreenWidth,
            hello.ScreenHeight,
            DateTimeOffset.Now,
            Latency: null);
    }

    private async Task RunConnectedAsync(
        ITransportConnection connection,
        IAsyncEnumerator<(MessageType Type, ReadOnlyMemory<byte> Payload)> messages,
        ClientSessionInfo session,
        CancellationToken shutdown)
    {
        using var sessionEnd = CancellationTokenSource.CreateLinkedTokenSource(shutdown);
        var pending = new PendingPing();
        var pingLoop = PingLoopAsync(connection, pending, sessionEnd.Token);

        try
        {
            while (await messages.MoveNextAsync().ConfigureAwait(false))
            {
                var (type, payload) = messages.Current;
                switch (type)
                {
                    case MessageType.Ping:
                        MessageCodec.ValidatePingPayload(payload.Span);
                        await connection.SendAsync(MessageType.Pong, payload, shutdown).ConfigureAwait(false);
                        break;

                    case MessageType.Pong:
                        MessageCodec.ValidatePingPayload(payload.Span);
                        if (pending.TryComplete(BitConverter.ToUInt64(payload.Span), out var latency))
                        {
                            session = session with { Latency = latency };
                            _sessions[session.Id] = session;
                            SessionsChanged?.Invoke();
                        }

                        break;

                    case MessageType.Goodbye:
                        return;

                    default:
                        // Unknown or not-yet-handled types are ignored (forward compatibility).
                        break;
                }
            }
        }
        finally
        {
            await sessionEnd.CancelAsync().ConfigureAwait(false);
            await pingLoop.ConfigureAwait(false);
        }
    }

    private async Task PingLoopAsync(ITransportConnection connection, PendingPing pending, CancellationToken sessionEnd)
    {
        try
        {
            using var timer = new PeriodicTimer(options.PingInterval);
            var payload = new byte[MessageCodec.PingPayloadSize];
            do
            {
                BitConverter.TryWriteBytes(payload, pending.Start());
                await connection.SendAsync(MessageType.Ping, payload, sessionEnd).ConfigureAwait(false);
            }
            while (await timer.WaitForNextTickAsync(sessionEnd).ConfigureAwait(false));
        }
        catch (Exception e) when (e is OperationCanceledException or IOException or System.Net.WebSockets.WebSocketException or ObjectDisposedException)
        {
            // Session ended; the receive loop reports it.
        }
    }

    /// <summary>Tracks the most recent unanswered Ping.</summary>
    private sealed class PendingPing
    {
        private readonly Lock _gate = new();
        private ulong _id;
        private long _sentAt;

        public ulong Start()
        {
            lock (_gate)
            {
                _sentAt = Stopwatch.GetTimestamp();
                return ++_id;
            }
        }

        public bool TryComplete(ulong id, out TimeSpan latency)
        {
            lock (_gate)
            {
                if (id != _id || _sentAt == 0)
                {
                    latency = default;
                    return false;
                }

                latency = Stopwatch.GetElapsedTime(_sentAt);
                _sentAt = 0;
                return true;
            }
        }
    }
}
