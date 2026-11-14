using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Globalization;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Reflection;
using System.Windows.Input;
using System.Windows.Threading;
using SpaceLink.Core;
using SpaceLink.Core.Security;
using SpaceLink.Core.Session;
using SpaceLink.Core.Transport;
using SpaceLink.Protocol;
using SpaceLink.Windows.Discovery;
using SpaceLink.Windows.Video;

namespace SpaceLink.Host.App;

/// <summary>One connected client, as shown in lists.</summary>
public sealed record ClientRow(
    Guid Id,
    string ClientId,
    string Name,
    string Platform,
    string Icon,
    string Address,
    string Screen,
    string Latency,
    string ConnectedAt);

/// <summary>One client waiting to pair.</summary>
public sealed record PendingRow(Guid Id, string Name, string Platform, string Icon, string Detail, string RequestedAt);

/// <summary>One paired client, online or not.</summary>
public sealed record TrustedRow(string ClientId, string Name, string Platform, string Icon, string Detail, bool IsOnline);

/// <summary>One line of the activity feed.</summary>
public sealed record ActivityRow(string Title, string Detail, string Time, bool IsProblem, bool HasDetail);

/// <summary>
/// Everything the host UI shows: server status, pairing, connected and paired
/// clients, activity. Owns the <see cref="HostServer"/> and marshals its
/// events to the UI thread.
/// </summary>
public sealed class HostState : INotifyPropertyChanged, IAsyncDisposable
{
    private const int MaxActivities = 50;
    private const string Placeholder = "—";

    /// <summary>%AppData%\SpaceLink\trust.json: host identity and paired clients.</summary>
    private static readonly string TrustStorePath = System.IO.Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "SpaceLink", "trust.json");

    private readonly Dispatcher _dispatcher = Dispatcher.CurrentDispatcher;
    private readonly DispatcherTimer _clock;
    private readonly List<HostActivity> _activityLog = [];
    private readonly JsonFileTrustStore _trust = new(TrustStorePath);
    private HostServer? _server;
    private string? _startError;
    private bool _started;
    private Guid? _selectedId;
    private long _lastFramesSent;
    private long _lastBytesSent;
    private DateTime _lastSample = DateTime.UtcNow;

    public HostState()
    {
        DisconnectCommand = new RelayCommand(parameter =>
        {
            if (parameter is Guid id)
            {
                _ = _server?.DisconnectAsync(id);
            }
        });
        SelectCommand = new RelayCommand(parameter =>
        {
            _selectedId = parameter as Guid?;
            Raise(nameof(SelectedClient), nameof(HasSelection));
        });
        ApproveCommand = new RelayCommand(parameter =>
        {
            if (parameter is Guid id)
            {
                _server?.Pairing.Approve(id);
            }
        });
        RejectCommand = new RelayCommand(parameter =>
        {
            if (parameter is Guid id)
            {
                _server?.Pairing.Reject(id);
            }
        });
        ForgetCommand = new RelayCommand(parameter =>
        {
            if (parameter is string clientId && _server is { } server)
            {
                _ = server.ForgetAsync(clientId);
            }
        });

        _trust.Changed += () => _dispatcher.BeginInvoke(RefreshTrusted);
        _clock = new DispatcherTimer(TimeSpan.FromSeconds(1), DispatcherPriority.Background, (_, _) =>
        {
            RefreshPin();
            RefreshVideoRates();
        }, _dispatcher);
        _clock.Stop();
        Loc.Changed += RefreshAll;
    }

    public event PropertyChangedEventHandler? PropertyChanged;

    /// <summary>Raised on the UI thread when a new client asks to pair.</summary>
    public event Action? PairingRequested;

    public ObservableCollection<ClientRow> Clients { get; } = [];

    public ObservableCollection<PendingRow> PendingRequests { get; } = [];

    public ObservableCollection<TrustedRow> TrustedDevices { get; } = [];

    public ObservableCollection<ActivityRow> Activities { get; } = [];

    public ICommand DisconnectCommand { get; }

    public ICommand SelectCommand { get; }

    public ICommand ApproveCommand { get; }

    public ICommand RejectCommand { get; }

    public ICommand ForgetCommand { get; }

    public string HostName { get; } = Environment.MachineName;

    public string AppVersion { get; } =
        "v" + (Assembly.GetExecutingAssembly().GetName().Version?.ToString(3) ?? "0.0.0");

    public string ProtocolVersion { get; } = "v" + ProtocolInfo.Version.ToString(CultureInfo.InvariantCulture);

    public bool IsRunning => _server is not null;

    public string Port => (_server?.Port ?? ProtocolInfo.DefaultPort).ToString(CultureInfo.InvariantCulture);

    /// <summary>First LAN address, the one a user would type into a client.</summary>
    public string PrimaryIp => LocalAddresses().FirstOrDefault() ?? Placeholder;

    public string PrimaryAddress => IsRunning && PrimaryIp != Placeholder ? $"{PrimaryIp}:{Port}" : Placeholder;

    public string AllAddresses
    {
        get
        {
            var addresses = LocalAddresses().Select(a => $"{a}:{Port}").ToList();
            return addresses.Count > 0 ? string.Join("   ", addresses) : Loc.Get("S.Status.NoNetwork");
        }
    }

    public string StatusTitle => !_started
        ? Loc.Get("S.Status.Starting")
        : Loc.Get(IsRunning ? "S.Status.Active" : "S.Status.Failed");

    public string StatusDetail
    {
        get
        {
            if (!_started)
            {
                return string.Empty;
            }

            if (_server is null)
            {
                return Loc.Format("S.Status.PortBusy", ProtocolInfo.DefaultPort, _startError);
            }

            return _server.IsAdvertising ? Loc.Format("S.Status.Visible", HostName) : Loc.Get("S.Status.NotVisible");
        }
    }

    public string OnlineText => Loc.Get(IsRunning ? "S.Online" : "S.Offline");

    public bool IsAdvertising => _server?.IsAdvertising ?? false;

    public string DiscoveryText => Loc.Get(IsAdvertising ? "S.Status.DiscoveryOn" : "S.Status.DiscoveryOff");

    public int ClientCount => Clients.Count;

    public bool HasClients => Clients.Count > 0;

    public string SessionsText => Loc.Format("S.Sessions", Clients.Count);

    public string ActiveCountText => Loc.Format("S.ActiveCount", Clients.Count);

    /// <summary>Mean of the clients' last ping round trips; a dash when none is known.</summary>
    public string AverageLatency { get; private set; } = Placeholder;

    public bool HasLatency => AverageLatency != Placeholder;

    public ClientRow? SelectedClient => Clients.FirstOrDefault(c => c.Id == _selectedId);

    public bool HasSelection => SelectedClient is not null;

    /// <summary>The six digits of the current PIN; dashes while the server is not running.</summary>
    public IReadOnlyList<string> PinDigits { get; private set; } = Enumerable.Repeat("–", 6).ToArray();

    public string PinRefreshText { get; private set; } = string.Empty;

    public bool IsPairingLockedOut { get; private set; }

    public bool HasPending => PendingRequests.Count > 0;

    public string PendingCountText => PendingRequests.Count.ToString(CultureInfo.CurrentCulture);

    public bool HasTrusted => TrustedDevices.Count > 0;

    /// <summary>Video frames per second sent to clients over the last second; a dash with no stream.</summary>
    public string StreamFps { get; private set; } = Placeholder + " FPS";

    /// <summary>Video bitrate sent to clients over the last second.</summary>
    public string StreamMbps { get; private set; } = Placeholder + " Mbps";

    public bool IsStreaming { get; private set; }

    /// <summary>Encoder of the running stream, or why there is none.</summary>
    public string EncoderText => _server?.Video?.EncoderName ?? Loc.Get("S.Dash.EncoderIdle");

    /// <summary>Picture size of the running stream.</summary>
    public string StreamFormatText => _server?.Video?.Format is { } f ? $"{f.Width}×{f.Height} · {f.FramesPerSecond} FPS" : Placeholder;

    public async Task StartAsync()
    {
        var video = new StreamHub(new DxgiScreenStreamSource(), StreamSettings.Default);
        var server = new HostServer(new WebSocketTransport(), new DnsSdDiscoveryService(), _trust, new HostServerOptions(HostName), video);
        server.Activity += activity => _dispatcher.BeginInvoke(() => AddActivity(activity));
        server.SessionsChanged += () => _dispatcher.BeginInvoke(RefreshClients);
        server.Pairing.PendingChanged += () => _dispatcher.BeginInvoke(RefreshPending);
        server.Pairing.PinChanged += () => _dispatcher.BeginInvoke(RefreshPin);

        try
        {
            await server.StartAsync(CancellationToken.None);
            _server = server;
            _clock.Start();
        }
        catch (SocketException e)
        {
            _startError = e.Message;
            await server.DisposeAsync();
        }

        _started = true;
        RefreshAll();
    }

    public async ValueTask DisposeAsync()
    {
        Loc.Changed -= RefreshAll;
        _clock.Stop();
        if (_server is { } server)
        {
            _server = null;
            await server.DisposeAsync();
        }
    }

    private void AddActivity(HostActivity activity)
    {
        _activityLog.Insert(0, activity);
        if (_activityLog.Count > MaxActivities)
        {
            _activityLog.RemoveAt(_activityLog.Count - 1);
        }

        Activities.Insert(0, ToRow(activity));
        if (Activities.Count > MaxActivities)
        {
            Activities.RemoveAt(Activities.Count - 1);
        }

        // Advertising state is only known once its activity has arrived.
        Raise(nameof(StatusDetail), nameof(IsAdvertising), nameof(DiscoveryText));
    }

    private void RefreshClients()
    {
        var sessions = (_server?.Sessions ?? [])
            .OrderBy(s => s.ConnectedAt)
            .ToList();

        Clients.Clear();
        foreach (var session in sessions)
        {
            Clients.Add(new ClientRow(
                session.Id,
                session.ClientId,
                session.ClientName,
                session.Platform,
                PlatformIcon(session.Platform),
                session.RemoteEndpoint,
                $"{session.ScreenWidth}×{session.ScreenHeight}",
                session.Latency is { } latency ? FormatLatency(latency) : Placeholder,
                session.ConnectedAt.ToString("T", CultureInfo.CurrentCulture)));
        }

        var known = sessions.Where(s => s.Latency is not null).Select(s => s.Latency!.Value.TotalMilliseconds).ToList();
        AverageLatency = known.Count > 0 ? FormatLatency(TimeSpan.FromMilliseconds(known.Average())) : Placeholder;

        Raise(
            nameof(ClientCount), nameof(HasClients), nameof(SessionsText), nameof(ActiveCountText),
            nameof(AverageLatency), nameof(HasLatency), nameof(SelectedClient), nameof(HasSelection));

        // Online flags of paired devices follow the sessions.
        RefreshTrusted();
    }

    private void RefreshPending()
    {
        var before = PendingRequests.Select(p => p.Id).ToHashSet();
        var pending = _server?.Pairing.Pending ?? [];

        PendingRequests.Clear();
        foreach (var request in pending)
        {
            PendingRequests.Add(new PendingRow(
                request.Id,
                request.ClientName,
                request.Platform,
                PlatformIcon(request.Platform),
                Loc.Format("S.Pair.RequestDetail", request.RemoteEndpoint, request.Platform, $"{request.ScreenWidth}×{request.ScreenHeight}"),
                request.RequestedAt.ToString("T", CultureInfo.CurrentCulture)));
        }

        Raise(nameof(HasPending), nameof(PendingCountText));
        if (pending.Any(p => !before.Contains(p.Id)))
        {
            PairingRequested?.Invoke();
        }
    }

    private void RefreshTrusted()
    {
        var online = Clients.Select(c => c.ClientId).ToHashSet();
        TrustedDevices.Clear();
        foreach (var client in _trust.Clients.OrderByDescending(c => c.LastSeen))
        {
            TrustedDevices.Add(new TrustedRow(
                client.ClientId,
                client.Name,
                client.Platform,
                PlatformIcon(client.Platform),
                Loc.Format(
                    "S.Dev.TrustedDetail",
                    client.Platform,
                    client.PairedAt.ToString("g", CultureInfo.CurrentCulture),
                    client.LastSeen.ToString("g", CultureInfo.CurrentCulture)),
                online.Contains(client.ClientId)));
        }

        Raise(nameof(HasTrusted));
    }

    private void RefreshPin()
    {
        if (_server is not { } server)
        {
            return;
        }

        var pairing = server.Pairing;
        PinDigits = pairing.CurrentPin.Select(c => c.ToString()).ToArray();
        var left = pairing.PinExpiresAt - DateTimeOffset.Now;
        if (left < TimeSpan.Zero)
        {
            left = TimeSpan.Zero;
        }

        PinRefreshText = Loc.Format("S.Pair.Refresh", left.ToString(@"m\:ss", CultureInfo.InvariantCulture));
        IsPairingLockedOut = pairing.IsLockedOut;
        Raise(nameof(PinDigits), nameof(PinRefreshText), nameof(IsPairingLockedOut));
    }

    private void RefreshVideoRates()
    {
        if (_server is not { } server)
        {
            return;
        }

        var now = DateTime.UtcNow;
        var seconds = Math.Max((now - _lastSample).TotalSeconds, 0.001);
        var frames = server.FramesSent;
        var bytes = server.VideoBytesSent;
        var clients = Math.Max(Clients.Count, 1);

        // Per client: frames are sent once to each viewer.
        var fps = (frames - _lastFramesSent) / seconds / clients;
        var mbps = (bytes - _lastBytesSent) * 8 / seconds / 1_000_000 / clients;
        (_lastFramesSent, _lastBytesSent, _lastSample) = (frames, bytes, now);

        IsStreaming = server.Video?.Format is not null;
        StreamFps = IsStreaming ? $"{fps:0} FPS" : Placeholder + " FPS";
        StreamMbps = IsStreaming ? $"{mbps.ToString("0.0", CultureInfo.CurrentCulture)} Mbps" : Placeholder + " Mbps";
        Raise(nameof(StreamFps), nameof(StreamMbps), nameof(IsStreaming), nameof(EncoderText), nameof(StreamFormatText));
    }

    /// <summary>Rebuilds every text built in code; called on start and on language change.</summary>
    private void RefreshAll()
    {
        Activities.Clear();
        foreach (var activity in _activityLog)
        {
            Activities.Add(ToRow(activity));
        }

        RefreshClients();
        RefreshPending();
        RefreshPin();
        Raise(
            nameof(IsRunning), nameof(Port), nameof(PrimaryIp), nameof(PrimaryAddress), nameof(AllAddresses),
            nameof(StatusTitle), nameof(StatusDetail), nameof(OnlineText), nameof(IsAdvertising), nameof(DiscoveryText));
    }

    private static ActivityRow ToRow(HostActivity a)
    {
        var client = a.ClientName ?? a.Endpoint ?? string.Empty;
        var (title, detail, problem) = a.Kind switch
        {
            HostActivityKind.Listening => (Loc.Get("S.Act.Listening"), Loc.Format("S.Act.ListeningDetail", a.Port), false),
            HostActivityKind.Advertising => (Loc.Get("S.Act.Advertising"), Loc.Format("S.Act.AdvertisingDetail", a.Detail), false),
            HostActivityKind.DiscoveryUnavailable => (Loc.Get("S.Act.DiscoveryUnavailable"), a.Detail ?? string.Empty, true),
            HostActivityKind.ClientConnected => (Loc.Format("S.Act.Connected", client), $"{a.Platform} · {a.Endpoint}", false),
            HostActivityKind.ClientDisconnected => (Loc.Format("S.Act.Disconnected", client), a.Endpoint ?? string.Empty, false),
            HostActivityKind.ClientRejectedVersion => (
                Loc.Format("S.Act.Rejected", client),
                Loc.Format("S.Act.RejectedDetail", a.ClientProtocolVersion, a.HostProtocolVersion),
                true),
            HostActivityKind.HandshakeTimeout => (
                Loc.Get("S.Act.HandshakeTimeout"),
                Loc.Format("S.Act.HandshakeTimeoutDetail", a.Endpoint),
                true),
            HostActivityKind.PairingRequested => (Loc.Format("S.Act.PairingRequested", client), $"{a.Platform} · {a.Endpoint}", false),
            HostActivityKind.Paired => (
                Loc.Format("S.Act.Paired", client),
                Loc.Get(a.Detail == "host" ? "S.Act.PairedByHost" : "S.Act.PairedByPin"),
                false),
            HostActivityKind.PairingRejected => (Loc.Format("S.Act.PairingFailed", client), Loc.Get("S.PairReason." + a.Detail), true),
            HostActivityKind.ClientForgotten => (Loc.Format("S.Act.Forgotten", client), string.Empty, false),
            HostActivityKind.VideoUnavailable => (Loc.Get("S.Act.VideoUnavailable"), a.Detail ?? string.Empty, true),
            HostActivityKind.ProtocolError => (Loc.Get("S.Act.ProtocolError"), $"{a.Endpoint}: {a.Detail}", true),
            _ => (Loc.Get("S.Act.ConnectionError"), $"{a.Endpoint}: {a.Detail}", true),
        };

        return new ActivityRow(title, detail, a.Time.ToString("HH:mm:ss", CultureInfo.InvariantCulture), problem, detail.Length > 0);
    }

    private static string FormatLatency(TimeSpan latency) =>
        latency.TotalMilliseconds.ToString("0.0", CultureInfo.CurrentCulture) + " ms";

    /// <summary>Segoe Fluent Icons glyph for a client platform.</summary>
    private static string PlatformIcon(string platform) => platform switch
    {
        "android" or "ios" => "", // tablet
        "web" => "", // globe
        _ => "", // laptop
    };

    private static IEnumerable<string> LocalAddresses() =>
        NetworkInterface.GetAllNetworkInterfaces()
            .Where(n => n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback)
            .SelectMany(n => n.GetIPProperties().UnicastAddresses)
            .Where(a => a.Address.AddressFamily == AddressFamily.InterNetwork)
            .Select(a => a.Address.ToString())
            .Distinct();

    private void Raise(params string[] properties)
    {
        foreach (var property in properties)
        {
            PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(property));
        }
    }
}

/// <summary>Minimal <see cref="ICommand"/> that is always enabled.</summary>
public sealed class RelayCommand(Action<object?> execute) : ICommand
{
    public event EventHandler? CanExecuteChanged
    {
        add { }
        remove { }
    }

    public bool CanExecute(object? parameter) => true;

    public void Execute(object? parameter) => execute(parameter);
}
