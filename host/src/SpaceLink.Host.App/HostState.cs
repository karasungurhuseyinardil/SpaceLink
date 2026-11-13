using System.Collections.ObjectModel;
using System.ComponentModel;
using System.Globalization;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Reflection;
using System.Runtime.CompilerServices;
using System.Windows.Input;
using System.Windows.Threading;
using SpaceLink.Core.Session;
using SpaceLink.Core.Transport;
using SpaceLink.Protocol;
using SpaceLink.Windows.Discovery;

namespace SpaceLink.Host.App;

/// <summary>One connected client, as shown in lists.</summary>
public sealed record ClientRow(
    Guid Id,
    string Name,
    string Platform,
    string Icon,
    string Address,
    string Screen,
    string Latency,
    string ConnectedAt);

/// <summary>One line of the activity feed.</summary>
public sealed record ActivityRow(string Title, string Detail, string Time, bool IsProblem, bool HasDetail);

/// <summary>
/// Everything the host UI shows: server status, connected clients, activity.
/// Owns the <see cref="HostServer"/> and marshals its events to the UI thread.
/// </summary>
public sealed class HostState : INotifyPropertyChanged, IAsyncDisposable
{
    private const int MaxActivities = 50;
    private const string Placeholder = "—";

    private readonly Dispatcher _dispatcher = Dispatcher.CurrentDispatcher;
    private readonly List<HostActivity> _activityLog = [];
    private HostServer? _server;
    private string? _startError;
    private bool _started;
    private Guid? _selectedId;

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
        Loc.Changed += RefreshAll;
    }

    public event PropertyChangedEventHandler? PropertyChanged;

    public ObservableCollection<ClientRow> Clients { get; } = [];

    public ObservableCollection<ActivityRow> Activities { get; } = [];

    public ICommand DisconnectCommand { get; }

    public ICommand SelectCommand { get; }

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

    public async Task StartAsync()
    {
        var server = new HostServer(new WebSocketTransport(), new DnsSdDiscoveryService(), new HostServerOptions(HostName));
        server.Activity += activity => _dispatcher.BeginInvoke(() => AddActivity(activity));
        server.SessionsChanged += () => _dispatcher.BeginInvoke(RefreshClients);

        try
        {
            await server.StartAsync(CancellationToken.None);
            _server = server;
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
