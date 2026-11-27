using System.Collections.Concurrent;
using System.Diagnostics;
using SpaceLink.Core.Input;
using SpaceLink.Core.Security;
using SpaceLink.Protocol;

namespace SpaceLink.Core.Session;

public sealed record HostServerOptions(string HostName)
{
    public int Port { get; init; } = ProtocolInfo.DefaultPort;

    /// <summary>Protocol version this host speaks. Overridable for tests only.</summary>
    public int ProtocolVersion { get; init; } = ProtocolInfo.Version;

    public TimeSpan PingInterval { get; init; } = TimeSpan.FromSeconds(2);

    /// <summary>How long a new connection may take to send Hello and then Auth.</summary>
    public TimeSpan HandshakeTimeout { get; init; } = TimeSpan.FromSeconds(5);

    /// <summary>How long an untrusted client may wait for a PIN or the host user's decision.</summary>
    public TimeSpan PairingTimeout { get; init; } = TimeSpan.FromMinutes(2);

    /// <summary>Wrong PINs a client may send before its request is dropped.</summary>
    public int MaxPinAttempts { get; init; } = 5;

    /// <summary>How long a PIN is valid before it is replaced.</summary>
    public TimeSpan PinLifetime { get; init; } = TimeSpan.FromMinutes(5);

    /// <summary>No pairing at all for this long after a client used up its attempts.</summary>
    public TimeSpan PairingLockout { get; init; } = TimeSpan.FromMinutes(1);
}

/// <summary>Snapshot of one connected client.</summary>
public sealed record ClientSessionInfo(
    Guid Id,
    string ClientId,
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

    /// <summary>A connection did not identify or authenticate itself in time.</summary>
    HandshakeTimeout,

    /// <summary>A paired device asks to connect and waits for the host user (AskBeforeConnecting).</summary>
    ConnectionRequested,

    /// <summary>An untrusted client asked to pair.</summary>
    PairingRequested,

    /// <summary>A client was paired. <see cref="HostActivity.Detail"/> is "pin" or "host".</summary>
    Paired,

    /// <summary>A pairing request failed. <see cref="HostActivity.Detail"/> is a <see cref="PairingRejectReasons"/> value.</summary>
    PairingRejected,

    /// <summary>A trusted client was removed. <see cref="HostActivity.ClientName"/> is set.</summary>
    ClientForgotten,

    /// <summary>The screen could not be streamed to a client. <see cref="HostActivity.Detail"/> is the reason.</summary>
    VideoUnavailable,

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
/// Accepts client connections, runs the Hello/HelloAck handshake, authenticates
/// or pairs the client, and keeps each session alive with Ping/Pong.
/// Platform-neutral: transport, discovery and the trust store are injected.
/// </summary>
public sealed class HostServer : IAsyncDisposable
{
    private readonly ITransport _transport;
    private readonly IDiscoveryService? _discovery;
    private readonly ITrustStore _trust;
    private readonly HostServerOptions _options;
    private readonly StreamHub? _video;
    private readonly IInputInjector? _input;
    private readonly ConcurrentDictionary<Guid, VideoCounter> _videoCounters = new();
    private readonly ConcurrentDictionary<Guid, InputSession> _inputSessions = new();
    private readonly ConcurrentDictionary<Guid, SessionVideo> _sessionVideos = new();
    private long _framesSent;
    private long _videoBytesSent;
    private readonly ConcurrentDictionary<Guid, ClientSessionInfo> _sessions = new();
    private readonly ConcurrentDictionary<Guid, (ITransportConnection Connection, CancellationTokenSource End)> _live = new();
    private readonly CancellationTokenSource _shutdown = new();
    private Task? _acceptLoop;

    /// <param name="video">Screen stream to send to every client; null for no video.</param>
    /// <param name="input">Injects clients' input on this PC; null to accept none.</param>
    public HostServer(
        ITransport transport,
        IDiscoveryService? discovery,
        ITrustStore trust,
        HostServerOptions options,
        StreamHub? video = null,
        IInputInjector? input = null)
    {
        _transport = transport;
        _discovery = discovery;
        _trust = trust;
        _options = options;
        _video = video;
        _input = input;
        Pairing = new PairingCoordinator(options.PinLifetime, options.PairingLockout);
        _trust.Changed += OnTrustChanged;
    }

    /// <summary>
    /// When true, even paired devices wait for the host user to accept each
    /// connection (listed with <see cref="PendingPairing.IsKnownDevice"/>).
    /// </summary>
    public bool AskBeforeConnecting { get; set; }

    /// <summary>Decides which display viewers get (virtual monitor or a PC display); null streams the hub's display.</summary>
    public SpaceLink.Core.Display.IViewerDisplayPolicy? DisplayPolicy
    {
        get => _displayPolicy;
        set
        {
            _displayPolicy = value;
            if (value is not null)
            {
                value.MoveViewer = MoveViewerAsync;
            }
        }
    }

    private SpaceLink.Core.Display.IViewerDisplayPolicy? _displayPolicy;

    /// <summary>The policy gave a viewer another stream: move its session there.</summary>
    private Task MoveViewerAsync(Guid sessionId) =>
        _sessionVideos.TryGetValue(sessionId, out var video) && _video is { } shared
            ? video.SwitchToAsync(DisplayPolicy?.HubFor(sessionId) ?? shared)
            : Task.CompletedTask;

    /// <summary>True when input from clients can be applied on this PC at all.</summary>
    public bool InputAvailable => _input is not null && _video is not null;

    /// <summary>Input events applied for one session so far.</summary>
    public int GetInputCount(Guid sessionId) =>
        _inputSessions.TryGetValue(sessionId, out var input) ? input.Router.Applied : 0;

    /// <summary>Raised (on a thread-pool thread) whenever <see cref="Sessions"/> changes.</summary>
    public event Action? SessionsChanged;

    /// <summary>Raised (on a thread-pool thread) for each notable event.</summary>
    public event Action<HostActivity>? Activity;

    public IReadOnlyCollection<ClientSessionInfo> Sessions => _sessions.Values.ToArray();

    /// <summary>Current PIN and waiting clients.</summary>
    public PairingCoordinator Pairing { get; }

    public ITrustStore Trust => _trust;

    /// <summary>The shared screen stream, when video is enabled.</summary>
    public StreamHub? Video => _video;

    /// <summary>Video frames sent to all clients since start. Sample it to compute a rate.</summary>
    public long FramesSent => Interlocked.Read(ref _framesSent);

    /// <summary>Video bytes sent to all clients since start. Sample it to compute a rate.</summary>
    public long VideoBytesSent => Interlocked.Read(ref _videoBytesSent);

    /// <summary>Video frames and bytes sent to one session so far; zeros when it has none.</summary>
    public (long Frames, long Bytes) GetVideoCounters(Guid sessionId) =>
        _videoCounters.TryGetValue(sessionId, out var counter) ? (counter.Frames, counter.Bytes) : (0, 0);

    public string HostName => _options.HostName;

    /// <summary>Port being listened on. Valid after <see cref="StartAsync"/>.</summary>
    public int Port => _transport.Port;

    /// <summary>True once the host is being advertised over mDNS.</summary>
    public bool IsAdvertising { get; private set; }

    /// <summary>Why the host is not advertised; null when it is, or before start.</summary>
    public string? DiscoveryError { get; private set; }

    public async Task StartAsync(CancellationToken cancellationToken)
    {
        await _transport.StartAsync(_options.Port, cancellationToken).ConfigureAwait(false);
        Report(HostActivityKind.Listening, a => a with { Port = _transport.Port });

        if (_discovery is null)
        {
            DiscoveryError = "Discovery is not available.";
        }
        else
        {
            // Clients can still connect by address, so a discovery failure is not fatal.
            try
            {
                await _discovery.AdvertiseAsync(_options.HostName, _transport.Port, cancellationToken).ConfigureAwait(false);
                IsAdvertising = true;
                Report(HostActivityKind.Advertising, a => a with { Detail = _options.HostName });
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

    /// <summary>
    /// Stops trusting a client and ends its open sessions; it must pair again
    /// to reconnect. Returns false when it was not trusted.
    /// </summary>
    public async Task<bool> ForgetAsync(string clientId)
    {
        var name = _trust.Clients.FirstOrDefault(c => c.ClientId == clientId)?.Name;
        if (!_trust.Forget(clientId))
        {
            return false;
        }

        Report(HostActivityKind.ClientForgotten, a => a with { ClientName = name });
        foreach (var session in _sessions.Values.Where(s => s.ClientId == clientId))
        {
            await DisconnectAsync(session.Id).ConfigureAwait(false);
        }

        return true;
    }

    public async ValueTask DisposeAsync()
    {
        if (_shutdown.IsCancellationRequested)
        {
            return;
        }

        _trust.Changed -= OnTrustChanged;
        await _shutdown.CancelAsync().ConfigureAwait(false);
        if (_acceptLoop is not null)
        {
            await _acceptLoop.ConfigureAwait(false);
        }

        if (_discovery is not null)
        {
            await _discovery.DisposeAsync().ConfigureAwait(false);
        }

        await _transport.DisposeAsync().ConfigureAwait(false);
        if (_video is not null)
        {
            await _video.DisposeAsync().ConfigureAwait(false);
        }

        Pairing.Dispose();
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
            await foreach (var connection in _transport.AcceptAsync(shutdown).ConfigureAwait(false))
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
                var enumerator = connection.ReceiveAsync(connectionEnd.Token).GetAsyncEnumerator(connectionEnd.Token);
                await using (enumerator.ConfigureAwait(false))
                {
                    var reader = new MessageReader(enumerator);
                    try
                    {
                        connectionEnd.CancelAfter(_options.HandshakeTimeout);

                        HelloMessage? hello;
                        bool trusted;
                        try
                        {
                            hello = await HandshakeAsync(connection, reader, shutdown).ConfigureAwait(false);
                            trusted = hello is not null && await AuthenticateAsync(connection, reader, hello, connectionEnd, shutdown).ConfigureAwait(false);
                        }
                        catch (OperationCanceledException) when (!shutdown.IsCancellationRequested)
                        {
                            Report(HostActivityKind.HandshakeTimeout, a => a with { Endpoint = connection.RemoteEndpoint });
                            return;
                        }

                        if (hello is null || !trusted)
                        {
                            return;
                        }

                        var connected = new ClientSessionInfo(
                            Guid.NewGuid(),
                            hello.ClientId,
                            hello.ClientName,
                            hello.Platform,
                            connection.RemoteEndpoint,
                            hello.ScreenWidth,
                            hello.ScreenHeight,
                            DateTimeOffset.Now,
                            Latency: null);
                        session = connected;
                        _sessions[connected.Id] = connected;
                        _live[connected.Id] = (connection, connectionEnd);
                        SessionsChanged?.Invoke();
                        Report(HostActivityKind.ClientConnected, a => a with
                        {
                            ClientName = connected.ClientName,
                            Platform = connected.Platform,
                            Endpoint = connected.RemoteEndpoint,
                        });

                        await RunConnectedAsync(connection, reader, connected, shutdown).ConfigureAwait(false);
                    }
                    finally
                    {
                        // A read may still be in flight (pairing ended while waiting
                        // for a message). Stop it before the enumerator is disposed,
                        // which an async iterator does not allow mid-read.
                        await connectionEnd.CancelAsync().ConfigureAwait(false);
                        await reader.AbandonAsync().ConfigureAwait(false);
                    }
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
                _videoCounters.TryRemove(session.Id, out _);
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

    /// <summary>Reads Hello and answers HelloAck. Returns null when the client was rejected or left.</summary>
    private async Task<HelloMessage?> HandshakeAsync(ITransportConnection connection, MessageReader reader, CancellationToken shutdown)
    {
        if (!await reader.NextAsync().ConfigureAwait(false))
        {
            return null;
        }

        var (type, payload) = reader.Take();
        if (type != MessageType.Hello)
        {
            throw new ProtocolException($"Expected Hello as first message, got type {(byte)type}.");
        }

        var hello = MessageCodec.DecodeHello(payload.Span);
        if (hello.ProtocolVersion != _options.ProtocolVersion)
        {
            var text = $"Host uses protocol v{_options.ProtocolVersion}, client uses v{hello.ProtocolVersion}. Update SpaceLink on both devices to the same version.";
            var reject = new HelloAckMessage(false, _options.ProtocolVersion, _trust.HostId, _options.HostName, RejectReasons.VersionMismatch, text);
            await connection.SendAsync(MessageType.HelloAck, MessageCodec.EncodeHelloAck(reject), shutdown).ConfigureAwait(false);
            Report(HostActivityKind.ClientRejectedVersion, a => a with
            {
                ClientName = hello.ClientName,
                Platform = hello.Platform,
                Endpoint = connection.RemoteEndpoint,
                ClientProtocolVersion = hello.ProtocolVersion,
                HostProtocolVersion = _options.ProtocolVersion,
            });
            return null;
        }

        if (hello.ClientId.Length is 0 or > 128)
        {
            throw new ProtocolException("Hello.clientId must be 1 to 128 characters.");
        }

        var accept = new HelloAckMessage(true, _options.ProtocolVersion, _trust.HostId, _options.HostName, RejectReasons.None, "");
        await connection.SendAsync(MessageType.HelloAck, MessageCodec.EncodeHelloAck(accept), shutdown).ConfigureAwait(false);
        return hello;
    }

    /// <summary>
    /// Reads Auth. A trusted client is let in at once; any other client is
    /// paired by PIN or by the host user, or turned away.
    /// </summary>
    private async Task<bool> AuthenticateAsync(
        ITransportConnection connection,
        MessageReader reader,
        HelloMessage hello,
        CancellationTokenSource connectionEnd,
        CancellationToken shutdown)
    {
        if (!await reader.NextAsync().ConfigureAwait(false))
        {
            return false;
        }

        var (type, payload) = reader.Take();
        if (type != MessageType.Auth)
        {
            throw new ProtocolException($"Expected Auth after HelloAck, got type {(byte)type}.");
        }

        // Identified: the handshake timeout no longer applies.
        connectionEnd.CancelAfter(Timeout.InfiniteTimeSpan);

        var auth = MessageCodec.DecodeAuth(payload.Span);
        if (_trust.Verify(hello.ClientId, auth.Token))
        {
            if (AskBeforeConnecting && !await ApproveConnectionAsync(connection, reader, hello, shutdown).ConfigureAwait(false))
            {
                return false;
            }

            _trust.Touch(hello.ClientId, hello.ClientName, hello.Platform);
            await SendAuthResultAsync(connection, AuthStatus.Ok, shutdown).ConfigureAwait(false);
            return true;
        }

        if (Pairing.IsLockedOut)
        {
            await RejectPairingAsync(connection, hello, PairingRejectReasons.Cooldown, shutdown).ConfigureAwait(false);
            return false;
        }

        await SendAuthResultAsync(connection, AuthStatus.PairingRequired, shutdown, attemptsLeft: _options.MaxPinAttempts).ConfigureAwait(false);
        var (requestId, decision) = Pairing.Add(hello.ClientName, hello.Platform, connection.RemoteEndpoint, hello.ScreenWidth, hello.ScreenHeight);
        Report(HostActivityKind.PairingRequested, a => a with
        {
            ClientName = hello.ClientName,
            Platform = hello.Platform,
            Endpoint = connection.RemoteEndpoint,
        });

        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(shutdown);
        var expired = Task.Delay(_options.PairingTimeout, timeout.Token);
        try
        {
            var attemptsLeft = _options.MaxPinAttempts;
            while (true)
            {
                var next = reader.NextAsync();
                var first = await Task.WhenAny(next, decision, expired).ConfigureAwait(false);

                if (first == expired)
                {
                    await expired.ConfigureAwait(false); // throws when shutting down
                    await RejectPairingAsync(connection, hello, PairingRejectReasons.Timeout, shutdown).ConfigureAwait(false);
                    return false;
                }

                if (first == decision)
                {
                    if (await decision.ConfigureAwait(false) == PairingDecision.Approved)
                    {
                        await CompletePairingAsync(connection, hello, "host", shutdown).ConfigureAwait(false);
                        return true;
                    }

                    await RejectPairingAsync(connection, hello, PairingRejectReasons.HostRejected, shutdown).ConfigureAwait(false);
                    return false;
                }

                if (!await next.ConfigureAwait(false))
                {
                    return false; // The client left.
                }

                var (messageType, messagePayload) = reader.Take();
                switch (messageType)
                {
                    case MessageType.PairPin:
                        var pin = MessageCodec.DecodePairPin(messagePayload.Span).Pin;
                        if (Pairing.IsLockedOut)
                        {
                            await RejectPairingAsync(connection, hello, PairingRejectReasons.Cooldown, shutdown).ConfigureAwait(false);
                            return false;
                        }

                        if (Pairing.Check(pin))
                        {
                            Pairing.Consumed();
                            await CompletePairingAsync(connection, hello, "pin", shutdown).ConfigureAwait(false);
                            return true;
                        }

                        if (--attemptsLeft == 0)
                        {
                            Pairing.LockOut();
                            await RejectPairingAsync(connection, hello, PairingRejectReasons.TooManyAttempts, shutdown).ConfigureAwait(false);
                            return false;
                        }

                        await SendAuthResultAsync(connection, AuthStatus.WrongPin, shutdown, attemptsLeft: attemptsLeft).ConfigureAwait(false);
                        break;

                    case MessageType.Goodbye:
                        return false;

                    default:
                        // Anything else waits until the session is open.
                        break;
                }
            }
        }
        finally
        {
            await timeout.CancelAsync().ConfigureAwait(false);
            Pairing.Remove(requestId);
        }
    }

    /// <summary>A paired device asks to connect; the host user accepts or rejects it. True when accepted.</summary>
    private async Task<bool> ApproveConnectionAsync(ITransportConnection connection, MessageReader reader, HelloMessage hello, CancellationToken shutdown)
    {
        await SendAuthResultAsync(connection, AuthStatus.ApprovalRequired, shutdown).ConfigureAwait(false);
        var (requestId, decision) = Pairing.Add(hello.ClientName, hello.Platform, connection.RemoteEndpoint, hello.ScreenWidth, hello.ScreenHeight, knownDevice: true);
        Report(HostActivityKind.ConnectionRequested, a => a with
        {
            ClientName = hello.ClientName,
            Platform = hello.Platform,
            Endpoint = connection.RemoteEndpoint,
        });

        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(shutdown);
        var expired = Task.Delay(_options.PairingTimeout, timeout.Token);
        try
        {
            while (true)
            {
                var next = reader.NextAsync();
                var first = await Task.WhenAny(next, decision, expired).ConfigureAwait(false);
                if (first == expired)
                {
                    await expired.ConfigureAwait(false); // throws when shutting down
                    await RejectPairingAsync(connection, hello, PairingRejectReasons.Timeout, shutdown).ConfigureAwait(false);
                    return false;
                }

                if (first == decision)
                {
                    if (await decision.ConfigureAwait(false) == PairingDecision.Approved)
                    {
                        return true;
                    }

                    await RejectPairingAsync(connection, hello, PairingRejectReasons.HostRejected, shutdown).ConfigureAwait(false);
                    return false;
                }

                if (!await next.ConfigureAwait(false) || reader.Take().Type == MessageType.Goodbye)
                {
                    return false; // The client left or gave up.
                }
            }
        }
        finally
        {
            await timeout.CancelAsync().ConfigureAwait(false);
            Pairing.Remove(requestId);
        }
    }

    private async Task CompletePairingAsync(ITransportConnection connection, HelloMessage hello, string how, CancellationToken shutdown)
    {
        var token = _trust.Pair(hello.ClientId, hello.ClientName, hello.Platform);
        await SendAuthResultAsync(connection, AuthStatus.Ok, shutdown, token: token).ConfigureAwait(false);
        Report(HostActivityKind.Paired, a => a with
        {
            ClientName = hello.ClientName,
            Platform = hello.Platform,
            Endpoint = connection.RemoteEndpoint,
            Detail = how,
        });
    }

    private async Task RejectPairingAsync(ITransportConnection connection, HelloMessage hello, string reason, CancellationToken shutdown)
    {
        await SendAuthResultAsync(connection, AuthStatus.Rejected, shutdown, reason: reason).ConfigureAwait(false);
        Report(HostActivityKind.PairingRejected, a => a with
        {
            ClientName = hello.ClientName,
            Platform = hello.Platform,
            Endpoint = connection.RemoteEndpoint,
            Detail = reason,
        });
    }

    private static Task SendAuthResultAsync(
        ITransportConnection connection,
        string status,
        CancellationToken shutdown,
        string token = "",
        int attemptsLeft = 0,
        string reason = "")
    {
        var message = new AuthResultMessage(status, token, attemptsLeft, reason);
        return connection.SendAsync(MessageType.AuthResult, MessageCodec.EncodeAuthResult(message), shutdown).AsTask();
    }

    private async Task RunConnectedAsync(
        ITransportConnection connection,
        MessageReader reader,
        ClientSessionInfo session,
        CancellationToken shutdown)
    {
        using var sessionEnd = CancellationTokenSource.CreateLinkedTokenSource(shutdown);
        var lastScreenshot = long.MinValue / 2;
        var pending = new PendingPing();
        var pingLoop = PingLoopAsync(connection, pending, sessionEnd.Token);
        var policy = _video is null ? null : DisplayPolicy;
        if (policy is not null)
        {
            await policy.ViewerJoiningAsync(session.Id, session.ScreenWidth, session.ScreenHeight, sessionEnd.Token).ConfigureAwait(false);
        }

        SessionVideo? video = null;
        if (_video is not null)
        {
            video = new SessionVideo(this, connection, session, sessionEnd.Token);
            _sessionVideos[session.Id] = video;
            await video.SwitchToAsync(policy?.HubFor(session.Id) ?? _video).ConfigureAwait(false);
        }

        InputSession? input = null;
        if (InputAvailable)
        {
            input = new InputSession(session.ClientId, connection, new InputRouter(_input!, () => InputTarget(video?.Hub)), sessionEnd.Token);
            _inputSessions[session.Id] = input;
            await input.UpdateAsync(_trust).ConfigureAwait(false);
        }
        else
        {
            await connection.SendAsync(
                MessageType.InputPermission,
                MessageCodec.EncodeInputPermission(new InputPermissionMessage(false)),
                sessionEnd.Token).ConfigureAwait(false);
        }

        try
        {
            while (await reader.NextAsync().ConfigureAwait(false))
            {
                var (type, payload) = reader.Take();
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

                    case MessageType.KeyFrameRequest:
                        video?.RequestKeyFrame();
                        break;

                    case MessageType.ScreenshotRequest:
                        // At most one a second per session; PNG encoding of a full display takes a while.
                        if (Environment.TickCount64 - lastScreenshot >= 1000)
                        {
                            lastScreenshot = Environment.TickCount64;
                            _ = SendScreenshotAsync(connection, video?.Hub, sessionEnd.Token);
                        }

                        break;

                    case MessageType.ClientDisplay:
                        var screen = MessageCodec.DecodeClientDisplay(payload.Span);
                        session = session with { ScreenWidth = screen.Width, ScreenHeight = screen.Height };
                        _sessions[session.Id] = session;
                        SessionsChanged?.Invoke();
                        if (policy is not null)
                        {
                            // Not awaited: resizing the monitor restarts the stream, whose frames this session must keep sending.
                            _ = ResizeViewerAsync(policy, session.Id, screen, sessionEnd.Token);
                        }

                        break;

                    case MessageType.InputEvent:
                        var inputEvent = MessageCodec.DecodeInputEvent(payload.Span);
                        if (input is { Allowed: true })
                        {
                            input.Router.Handle(inputEvent);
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
            if (input is not null)
            {
                _inputSessions.TryRemove(session.Id, out _);
                input.Router.ReleaseAll();
            }

            await sessionEnd.CancelAsync().ConfigureAwait(false);
            await pingLoop.ConfigureAwait(false);
            if (video is not null)
            {
                _sessionVideos.TryRemove(session.Id, out _);
                await video.DisposeAsync().ConfigureAwait(false);
            }

            if (policy is not null)
            {
                await policy.ViewerLeftAsync(session.Id).ConfigureAwait(false);
            }
        }
    }

    private async Task ResizeViewerAsync(SpaceLink.Core.Display.IViewerDisplayPolicy policy, Guid sessionId, ClientDisplayMessage screen, CancellationToken sessionEnd)
    {
        try
        {
            await policy.ViewerResizedAsync(sessionId, screen.Width, screen.Height, sessionEnd).ConfigureAwait(false);
        }
        catch (Exception e) when (e is not OutOfMemoryException)
        {
            Report(HostActivityKind.VideoUnavailable, a => a with { Detail = e.Message });
        }
    }

    private Task SendDisplayConfigAsync(ITransportConnection connection, StreamHub hub, VideoStreamFormat format, CancellationToken sessionEnd)
    {
        var config = new DisplayConfigMessage(format.Codec, format.Width, format.Height, format.FramesPerSecond, format.BitrateKbps, hub.DisplayName);
        return connection.SendAsync(MessageType.DisplayConfig, MessageCodec.EncodeDisplayConfig(config), sessionEnd).AsTask();
    }

    private async Task VideoLoopAsync(ITransportConnection connection, StreamHub hub, StreamHub.Subscription subscription, ClientSessionInfo session, int announcedVersion, CancellationToken sessionEnd)
    {
        try
        {
            await foreach (var frame in subscription.Frames.ReadAllAsync(sessionEnd).ConfigureAwait(false))
            {
                // The host switched display or settings: announce the new format before its frames.
                var version = subscription.FormatVersion;
                if (version != announcedVersion)
                {
                    announcedVersion = version;
                    await SendDisplayConfigAsync(connection, hub, subscription.Format, sessionEnd).ConfigureAwait(false);
                }

                var message = MessageCodec.EncodeVideoFrameMessage(frame.IsKeyFrame, frame.Timestamp.Ticks / 10, frame.Data.Span);
                await connection.SendAsync(MessageType.VideoFrame, message.AsMemory(1), sessionEnd).ConfigureAwait(false);
                Interlocked.Increment(ref _framesSent);
                Interlocked.Add(ref _videoBytesSent, message.Length);
                _videoCounters.GetOrAdd(session.Id, _ => new VideoCounter()).Add(message.Length);
            }
        }
        catch (Exception e) when (e is OperationCanceledException or IOException or System.Net.WebSockets.WebSocketException or ObjectDisposedException)
        {
            // Session ended; the receive loop reports it.
        }
        catch (Exception e)
        {
            // The capture stopped (display gone, encoder failure).
            Report(HostActivityKind.VideoUnavailable, a => a with { ClientName = session.ClientName, Detail = e.Message });
        }
    }

    private async Task PingLoopAsync(ITransportConnection connection, PendingPing pending, CancellationToken sessionEnd)
    {
        try
        {
            using var timer = new PeriodicTimer(_options.PingInterval);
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

    /// <summary>Per-session video totals, updated by the session's video loop.</summary>
    /// <summary>Answers ScreenshotRequest with a PNG of the streamed display, or an empty payload when there is none.</summary>
    private static async Task SendScreenshotAsync(ITransportConnection connection, StreamHub? hub, CancellationToken sessionEnd)
    {
        byte[] png = [];
        try
        {
            if (hub is not null && await hub.CaptureStillAsync(sessionEnd).ConfigureAwait(false) is { } still)
            {
                png = await Task.Run(() => SpaceLink.Core.Video.PngWriter.FromBgra(still.Bgra, still.Width, still.Height, still.Stride), sessionEnd)
                    .ConfigureAwait(false);
            }

            await connection.SendAsync(MessageType.Screenshot, png, sessionEnd).ConfigureAwait(false);
        }
        catch (Exception e) when (e is OperationCanceledException or IOException or System.Net.WebSockets.WebSocketException or ObjectDisposedException or ProtocolException)
        {
            // Session ended, or the picture is too large to send.
        }
    }

    /// <summary>Where a session's input lands: the display its stream shows.</summary>
    private static InputTarget? InputTarget(StreamHub? hub)
    {
        if (hub?.StreamedDisplay is not { } display || hub.Format is not { } format || format.Width == 0)
        {
            return null;
        }

        return new InputTarget(display.Id, (double)display.Width / format.Width);
    }

    private void OnTrustChanged()
    {
        foreach (var input in _inputSessions.Values)
        {
            _ = input.UpdateAsync(_trust);
        }
    }

    /// <summary>Sends the host's pointer: its image when it changes, its position at most every 8 ms.</summary>
    private static async Task CursorLoopAsync(ITransportConnection connection, StreamHub hub, CancellationToken sessionEnd)
    {
        var sentShape = -1;
        var sentPosition = -1;
        try
        {
            while (!sessionEnd.IsCancellationRequested)
            {
                var changed = hub.CursorChanged;
                var cursor = hub.Cursor;
                if (cursor.ShapeVersion != sentShape && cursor.Shape is { } shape)
                {
                    sentShape = cursor.ShapeVersion;
                    var message = new CursorShapeMessage(shape.Width, shape.Height, shape.HotspotX, shape.HotspotY, shape.DisplayWidth, shape.Rgba);
                    await connection.SendAsync(MessageType.CursorShape, MessageCodec.EncodeCursorShape(message), sessionEnd).ConfigureAwait(false);
                }

                if (cursor.PositionVersion != sentPosition)
                {
                    sentPosition = cursor.PositionVersion;
                    var p = cursor.Position;
                    var message = new CursorPositionMessage(p.X, p.Y, p.Visible && cursor.Shape is not null);
                    await connection.SendAsync(MessageType.CursorPosition, MessageCodec.EncodeCursorPosition(message), sessionEnd).ConfigureAwait(false);
                }

                await changed.WaitAsync(sessionEnd).ConfigureAwait(false);
                await Task.Delay(8, sessionEnd).ConfigureAwait(false);
            }
        }
        catch (Exception e) when (e is OperationCanceledException or IOException or System.Net.WebSockets.WebSocketException or ObjectDisposedException or ProtocolException)
        {
            // Session ended, or a shape that cannot be sent.
        }
    }

    /// <summary>
    /// One session's picture: the stream it watches, its subscription, and the
    /// loops sending frames and the pointer. Moving to another stream (the
    /// display mode changed) announces the new picture with a DisplayConfig;
    /// the client restarts its decoder and carries on.
    /// </summary>
    private sealed class SessionVideo(HostServer server, ITransportConnection connection, ClientSessionInfo session, CancellationToken sessionEnd) : IAsyncDisposable
    {
        private readonly SemaphoreSlim _gate = new(1, 1);
        private StreamHub.Subscription? _subscription;
        private CancellationTokenSource? _loops;
        private Task _videoLoop = Task.CompletedTask;
        private Task _cursorLoop = Task.CompletedTask;
        private bool _disposed;

        public StreamHub? Hub { get; private set; }

        public void RequestKeyFrame() => _subscription?.RequestKeyFrame();

        public async Task SwitchToAsync(StreamHub hub)
        {
            await _gate.WaitAsync(CancellationToken.None).ConfigureAwait(false);
            try
            {
                if (_disposed || (ReferenceEquals(hub, Hub) && _subscription is not null))
                {
                    return;
                }

                await StopAsync().ConfigureAwait(false);
                Hub = hub;
                try
                {
                    _subscription = await hub.SubscribeAsync(sessionEnd).ConfigureAwait(false);
                }
                catch (Exception e) when (e is not OperationCanceledException)
                {
                    server.Report(HostActivityKind.VideoUnavailable, a => a with { ClientName = session.ClientName, Detail = e.Message });
                    return;
                }

                _loops = CancellationTokenSource.CreateLinkedTokenSource(sessionEnd);
                var version = _subscription.FormatVersion;
                try
                {
                    await server.SendDisplayConfigAsync(connection, hub, _subscription.Format, _loops.Token).ConfigureAwait(false);
                }
                catch (Exception e) when (e is OperationCanceledException or IOException or System.Net.WebSockets.WebSocketException or ObjectDisposedException)
                {
                    return; // the session is ending
                }

                _videoLoop = server.VideoLoopAsync(connection, hub, _subscription, session, version, _loops.Token);
                _cursorLoop = CursorLoopAsync(connection, hub, _loops.Token);
            }
            catch (OperationCanceledException)
            {
                // The session ended while switching.
            }
            finally
            {
                _gate.Release();
            }
        }

        private async Task StopAsync()
        {
            if (_loops is not null)
            {
                await _loops.CancelAsync().ConfigureAwait(false);
            }

            await _videoLoop.ConfigureAwait(false);
            await _cursorLoop.ConfigureAwait(false);
            _loops?.Dispose();
            _loops = null;
            if (_subscription is not null)
            {
                await _subscription.DisposeAsync().ConfigureAwait(false);
                _subscription = null;
            }
        }

        public async ValueTask DisposeAsync()
        {
            await _gate.WaitAsync(CancellationToken.None).ConfigureAwait(false);
            try
            {
                _disposed = true;
                await StopAsync().ConfigureAwait(false);
            }
            finally
            {
                _gate.Release();
            }
        }
    }

    /// <summary>One session's input: its router, and whether its client may control this PC.</summary>
    private sealed class InputSession(string clientId, ITransportConnection connection, InputRouter router, CancellationToken sessionEnd)
    {
        private readonly SemaphoreSlim _sendGate = new(1, 1);
        private bool? _sent;

        public InputRouter Router => router;

        public bool Allowed { get; private set; }

        /// <summary>Re-reads the permission; tells the client when it changed and lets go of held input when revoked.</summary>
        public async Task UpdateAsync(ITrustStore trust)
        {
            var allowed = trust.Clients.FirstOrDefault(c => c.ClientId == clientId)?.AllowInput ?? false;
            Allowed = allowed;
            if (!allowed)
            {
                router.ReleaseAll();
            }

            try
            {
                await _sendGate.WaitAsync(sessionEnd).ConfigureAwait(false);
                try
                {
                    if (_sent == allowed)
                    {
                        return;
                    }

                    _sent = allowed;
                    await connection.SendAsync(
                        MessageType.InputPermission,
                        MessageCodec.EncodeInputPermission(new InputPermissionMessage(allowed)),
                        sessionEnd).ConfigureAwait(false);
                }
                finally
                {
                    _sendGate.Release();
                }
            }
            catch (Exception e) when (e is OperationCanceledException or IOException or System.Net.WebSockets.WebSocketException or ObjectDisposedException)
            {
                // Session ended.
            }
        }
    }

    private sealed class VideoCounter
    {
        private long _frames;
        private long _bytes;

        public long Frames => Interlocked.Read(ref _frames);

        public long Bytes => Interlocked.Read(ref _bytes);

        public void Add(int bytes)
        {
            Interlocked.Increment(ref _frames);
            Interlocked.Add(ref _bytes, bytes);
        }
    }

    /// <summary>
    /// Wraps the receive enumerator so a read can be awaited alongside other
    /// events (a pairing decision) and resumed later without starting a
    /// second concurrent read.
    /// </summary>
    private sealed class MessageReader(IAsyncEnumerator<(MessageType Type, ReadOnlyMemory<byte> Payload)> inner)
    {
        private Task<bool>? _pending;

        /// <summary>The read in progress, or a new one.</summary>
        public Task<bool> NextAsync() => _pending ??= inner.MoveNextAsync().AsTask();

        /// <summary>Waits for a read in flight to finish (the caller cancels it first) and discards its result.</summary>
        public async Task AbandonAsync()
        {
            if (_pending is { } pending)
            {
                _pending = null;
                try
                {
                    await pending.ConfigureAwait(false);
                }
                catch (Exception e) when (e is OperationCanceledException or IOException or System.Net.WebSockets.WebSocketException or ObjectDisposedException or ProtocolException)
                {
                    // The connection is closing either way.
                }
            }
        }

        /// <summary>The message the completed read produced; the next call to <see cref="NextAsync"/> reads again.</summary>
        public (MessageType Type, ReadOnlyMemory<byte> Payload) Take()
        {
            _pending = null;
            return inner.Current;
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
