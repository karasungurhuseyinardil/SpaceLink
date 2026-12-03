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
using SpaceLink.Core.Display;
using SpaceLink.Core.Session;
using SpaceLink.Core.Transport;
using SpaceLink.Protocol;
using SpaceLink.Windows.Discovery;
using SpaceLink.Windows.Input;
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
    string ConnectedAt,
    string Fps,
    string Mbps)
{
    /// <summary>What screen readers say for the list item.</summary>
    public override string ToString() => Name;
}

/// <summary>One monitor, placed on the layout preview.</summary>
public sealed record DisplayRow(
    string Id,
    string Number,
    string Name,
    string Resolution,
    double X,
    double Y,
    double Width,
    double Height,
    bool IsPrimary,
    bool IsStreamed,
    bool IsVirtual = false)
{
    public override string ToString() => $"{Number}, {Resolution}";
}

/// <summary>One client waiting to pair.</summary>
public sealed record PendingRow(Guid Id, string Name, string Platform, string Icon, string Detail, string RequestedAt, bool IsKnownDevice = false)
{
    public override string ToString() => Name;
}

/// <summary>A question the window asks in its own dialog; <paramref name="Confirm"/> runs on yes.</summary>
public sealed record ConfirmRequest(string Title, string Message, string Detail, string ConfirmText, Action Confirm);

/// <summary>One paired client, online or not.</summary>
public sealed record TrustedRow(string ClientId, string Name, string Platform, string Icon, string Detail, bool IsOnline, bool AllowInput)
{
    public override string ToString() => Name;
}

/// <summary>One line of the activity feed.</summary>
public sealed record ActivityRow(string Title, string Detail, string Time, bool IsProblem, bool HasDetail)
{
    public override string ToString() => $"{Time} {Title}";
}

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
    private readonly Dictionary<Guid, (long Frames, long Bytes)> _lastCounters = [];
    private readonly Dictionary<Guid, (double Fps, double Mbps)> _rates = [];
    private (FirewallState State, bool PublicNetwork) _firewall = (FirewallState.Unknown, false);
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
            if (parameter is not string clientId)
            {
                return;
            }

            // The device has to pair again with a PIN afterwards: ask first.
            // Several devices can share a name ("Web browser"): say which one.
            var client = _trust.Clients.FirstOrDefault(c => c.ClientId == clientId);
            var which = client is null
                ? clientId
                : $"{client.Name} ({client.Platform} · {Loc.Get("S.Dev.PairedOn")} {client.PairedAt.ToLocalTime().ToString("g", CultureInfo.CurrentCulture)})";
            ConfirmRequested?.Invoke(new ConfirmRequest(
                Loc.Get("S.Dev.ForgetTitle"),
                Loc.Format("S.Dev.ForgetConfirm", which),
                Loc.Get("S.Dev.ForgetDetail"),
                Loc.Get("S.Dev.ForgetShort"),
                () =>
                {
                    if (_server is { } server)
                    {
                        _ = server.ForgetAsync(clientId); // also ends its open sessions
                    }
                    else
                    {
                        _trust.Forget(clientId); // not listening (start failed): nothing is connected
                    }
                }));
        });

        ToggleInputCommand = new RelayCommand(parameter =>
        {
            if (parameter is string clientId)
            {
                var allowed = _trust.Clients.FirstOrDefault(c => c.ClientId == clientId)?.AllowInput ?? false;
                _trust.SetAllowInput(clientId, !allowed);
            }
        });

        _trust.Changed += () => _dispatcher.BeginInvoke(RefreshTrusted);
        _clock = new DispatcherTimer(TimeSpan.FromSeconds(1), DispatcherPriority.Background, (_, _) =>
        {
            RefreshPin();
            RefreshVideoRates();
            Trace();
        }, _dispatcher);
        _clock.Stop();
        Loc.Changed += RefreshAll;
        Microsoft.Win32.SystemEvents.DisplaySettingsChanged += (_, _) =>
        {
            _dispatcher.BeginInvoke(RefreshDisplays);
            if (_policy is { AnyShown: false, Busy: false })
            {
                // Nobody needs the virtual monitor, but it is attached: it could not be
                // detached while it was the only display (laptop lid closed). Now that the
                // displays changed (lid opened), try again.
                _ = Task.Run(() =>
                {
                    try
                    {
                        SpaceLink.Windows.Display.WindowsVirtualDisplay.CleanUpAfterUnexpectedExit();
                    }
                    catch (Exception e) when (e is InvalidOperationException or SharpGen.Runtime.SharpGenException)
                    {
                        // Left for the next change or the next start.
                    }
                });
            }
        };

        AddFirewallRuleCommand = new RelayCommand(_ => AddFirewallRule());
        StreamDisplayCommand = new RelayCommand(parameter =>
        {
            if (parameter is string id)
            {
                Settings.DisplayId = id;
                ApplyStreamSettings();
            }
        });
        IdentifyCommand = new RelayCommand(_ => IdentifyRequested?.Invoke());
        InstallVirtualDisplayCommand = new RelayCommand(_ => RunDriverInstaller(install: true));
        UninstallVirtualDisplayCommand = new RelayCommand(_ => RunDriverInstaller(install: false));
        CheckFirewallCommand = new RelayCommand(_ => CheckFirewall());
    }

    public event PropertyChangedEventHandler? PropertyChanged;

    /// <summary>Asks the user to confirm something; the window shows its own dialog.</summary>
    public event Action<ConfirmRequest>? ConfirmRequested;

    /// <summary>Raised on the UI thread when a new client asks to pair.</summary>
    public event Action? PairingRequested;

    /// <summary>Raised when the user asks to show monitor numbers on the monitors.</summary>
    public event Action? IdentifyRequested;

    public ObservableCollection<ClientRow> Clients { get; } = [];

    public ObservableCollection<PendingRow> PendingRequests { get; } = [];

    public ObservableCollection<TrustedRow> TrustedDevices { get; } = [];

    public ObservableCollection<ActivityRow> Activities { get; } = [];

    public ICommand DisconnectCommand { get; }

    public ICommand SelectCommand { get; }

    public ICommand ApproveCommand { get; }

    public ICommand RejectCommand { get; }

    public ICommand ForgetCommand { get; }

    /// <summary>Lets a paired device control this PC, or stops it. Parameter: client id.</summary>
    public ICommand ToggleInputCommand { get; }

    public ICommand AddFirewallRuleCommand { get; }

    public ICommand CheckFirewallCommand { get; }

    public HostSettings Settings { get; } = HostSettings.Load();

    public ObservableCollection<DisplayRow> Displays { get; } = [];

    public int DisplayCount => Displays.Count;

    /// <summary>Monitor being streamed, or the one that will be when a client connects.</summary>
    public string StreamedDisplayText => Displays.FirstOrDefault(d => d.IsStreamed) is { } d ? $"{d.Number} · {d.Resolution}" : Placeholder;

    public bool StartWithWindows
    {
        get => Autostart.IsEnabled;
        set
        {
            Autostart.Set(value);
            Raise(nameof(StartWithWindows));
        }
    }

    private readonly SpaceLink.Windows.Display.WindowsVirtualDisplay _virtualDisplay = new();
    private VirtualDisplayPolicy? _policy;
    private bool _driverBusy;
    private string _driverError = string.Empty;

    private HostDisplayMode Mode => Settings.DisplayMode switch
    {
        "extend" => HostDisplayMode.Extend,
        "second" => HostDisplayMode.SecondScreenOnly,
        _ => HostDisplayMode.Mirror,
    };

    /// <summary>mirror, extend or second (Win+P): saved, and applied to connected clients at once.</summary>
    public string DisplayMode
    {
        get => Settings.DisplayMode;
        set
        {
            Settings.DisplayMode = value;
            Settings.Save();
            Raise(nameof(DisplayMode), nameof(VirtualDisplayStatusText));
            if (_policy is { } policy)
            {
                _ = policy.RefreshAsync();
            }
        }
    }

    /// <summary>Monitors the installed driver offers; 0 when it is not installed or not running.</summary>
    public int VirtualDisplayMonitors => SpaceLink.Windows.Display.WindowsVirtualDisplay.FindDevices().Count;

    /// <summary>The virtual display driver is installed and running.</summary>
    public bool VirtualDisplayInstalled => VirtualDisplayMonitors > 0;

    /// <summary>Installed with fewer monitors than SpaceLink now uses (one per device): an update rewrites its settings.</summary>
    public bool VirtualDisplayNeedsUpdate => VirtualDisplayMonitors is > 0 and < VirtualDisplayModes.MonitorCount;

    public bool VirtualDisplayBusy => _driverBusy;

    public string VirtualDisplayStatusText =>
        _driverBusy ? Loc.Get("S.Vd.Working")
        : !VirtualDisplayInstalled ? Loc.Get("S.Vd.NotInstalled")
        : _policy is { AnyShown: true } policy ? Loc.Format("S.Vd.Shown", string.Join(", ", policy.ShownSizes.Select(s => $"{s.Width}×{s.Height}")))
        : VirtualDisplayNeedsUpdate ? Loc.Format("S.Vd.NeedsUpdate", VirtualDisplayMonitors, VirtualDisplayModes.MonitorCount)
        : Loc.Format("S.Vd.Ready", VirtualDisplayMonitors);

    /// <summary>Why installing or showing the virtual display failed, or empty.</summary>
    public string VirtualDisplayError => _driverError.Length > 0 ? _driverError : _policy?.LastError ?? string.Empty;

    public RelayCommand? InstallVirtualDisplayCommand { get; private set; }

    public RelayCommand? UninstallVirtualDisplayCommand { get; private set; }

    private async void RunDriverInstaller(bool install)
    {
        if (_driverBusy)
        {
            return;
        }

        _driverBusy = true;
        _driverError = string.Empty;
        Raise(nameof(VirtualDisplayBusy), nameof(VirtualDisplayStatusText), nameof(VirtualDisplayError));
        if (!install && _policy is { } policy)
        {
            // Detach the monitor before its driver goes away.
            var mode = Settings.DisplayMode;
            Settings.DisplayMode = "mirror";
            await policy.RefreshAsync();
            Settings.DisplayMode = mode;
        }

        var failure = await VirtualDisplayInstaller.RunAsync(install);
        _driverBusy = false;
        _driverError = failure switch
        {
            null => string.Empty,
            "cancelled" => Loc.Get("S.Vd.Cancelled"),
            _ => Loc.Format("S.Vd.Failed", failure, VirtualDisplayInstaller.LogPath),
        };
        Raise(nameof(VirtualDisplayBusy), nameof(VirtualDisplayInstalled), nameof(VirtualDisplayNeedsUpdate), nameof(VirtualDisplayStatusText), nameof(VirtualDisplayError));
        RefreshDisplays();
        if (_policy is { } p)
        {
            await p.RefreshAsync();
        }
    }

    /// <summary>Ask before every connection, also from paired devices.</summary>
    public bool AskBeforeConnecting
    {
        get => Settings.AskBeforeConnecting;
        set
        {
            Settings.AskBeforeConnecting = value;
            Settings.Save();
            if (_server is { } server)
            {
                server.AskBeforeConnecting = value;
            }

            Raise(nameof(AskBeforeConnecting));
        }
    }

    public bool MinimizeToTray
    {
        get => Settings.MinimizeToTray;
        set
        {
            Settings.MinimizeToTray = value;
            Settings.Save();
            Raise(nameof(MinimizeToTray));
        }
    }

    public string FirewallText => _firewall.State switch
    {
        FirewallState.Allowed when _firewall.PublicNetwork => Loc.Get("S.Fw.AllowedPublic"),
        FirewallState.Allowed => Loc.Get("S.Fw.Allowed"),
        FirewallState.FirewallOff => Loc.Get("S.Fw.Off"),
        FirewallState.Blocked when _firewall.PublicNetwork => Loc.Get("S.Fw.BlockedPublic"),
        FirewallState.Blocked => Loc.Get("S.Fw.Blocked"),
        _ => Loc.Get("S.Fw.Unknown"),
    };

    public bool FirewallOk => _firewall.State is FirewallState.Allowed or FirewallState.FirewallOff;

    public bool FirewallNeedsRule => _firewall.State == FirewallState.Blocked;

    public ICommand StreamDisplayCommand { get; }

    public ICommand IdentifyCommand { get; }

    public string StreamQuality
    {
        get => Settings.Quality;
        set
        {
            Settings.Quality = value;
            ApplyStreamSettings();
        }
    }

    public string StreamResolution
    {
        get => Settings.Resolution;
        set
        {
            Settings.Resolution = value;
            ApplyStreamSettings();
        }
    }

    /// <summary>What the chosen settings ask for, e.g. "1920×1080 max · 30 FPS · 12 Mbps".</summary>
    public string StreamTargetText
    {
        get
        {
            var s = Settings.ToStreamSettings();
            return Loc.Format("S.Stream.Target", $"{s.MaxWidth}×{s.MaxHeight}", s.FramesPerSecond, (s.BitrateKbps / 1000.0).ToString("0.#", CultureInfo.CurrentCulture));
        }
    }

    /// <summary>Error from the last attempt to apply settings; empty when none.</summary>
    public string StreamApplyError { get; private set; } = string.Empty;

    public string HostName { get; } = Environment.MachineName;

    public string AppVersion { get; } =
        "v" + (Assembly.GetExecutingAssembly().GetName().Version?.ToString(3) ?? "0.0.0");

    public string ProtocolVersion { get; } = "v" + ProtocolInfo.Version.ToString(CultureInfo.InvariantCulture);

    public bool IsRunning => _server is not null;

    public string Port => (_server?.Port ?? ProtocolInfo.DefaultPort).ToString(CultureInfo.InvariantCulture);

    /// <summary>First LAN address, the one a user would type into a client.</summary>
    public string PrimaryIp => LocalAddresses().FirstOrDefault() ?? Placeholder;

    public string PrimaryAddress => IsRunning && PrimaryIp != Placeholder ? $"{PrimaryIp}:{Port}" : Placeholder;

    /// <summary>SHA-256 of this host's TLS certificate; clients pin it.</summary>
    public string CertificateFingerprint { get; private set; } = string.Empty;

    /// <summary>The fingerprint in groups of four, for comparing with a client.</summary>
    public string CertificateFingerprintText =>
        CertificateFingerprint.Length == 0 ? Placeholder : TlsCertificates.FormatForPeople(CertificateFingerprint);

    /// <summary>What the QR code holds: addresses, port and the current PIN. Empty while not running.</summary>
    public string PairingLinkText { get; private set; } = string.Empty;

    /// <summary>The pairing link as a QR code; null while not running.</summary>
    public System.Windows.Media.Imaging.BitmapSource? PairingQr { get; private set; }

    public bool HasPairingQr => PairingQr is not null;

    /// <summary>True when the browser client (the "web" folder next to the app) ships with this build.</summary>
    public bool HasWebClient => WebClientShipped;

    private static readonly bool WebClientShipped = System.IO.File.Exists(System.IO.Path.Combine(AppContext.BaseDirectory, "web", "index.html"));

    /// <summary>Address a phone, tablet or PC opens in Chrome or Edge to use SpaceLink without the app. Empty while not running.</summary>
    public string BrowserUrl { get; private set; } = string.Empty;

    /// <summary>The browser address as a QR code: a phone camera opens it directly. Null while not running.</summary>
    public System.Windows.Media.Imaging.BitmapSource? BrowserQr { get; private set; }

    public bool HasBrowserQr => BrowserQr is not null;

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
        try
        {
            SpaceLink.Windows.Display.WindowsVirtualDisplay.CleanUpAfterUnexpectedExit();
        }
        catch (Exception e) when (e is InvalidOperationException or SharpGen.Runtime.SharpGenException)
        {
            // Not fatal: the user can detach it in Windows' display settings.
        }

        var video = new StreamHub(new DxgiScreenStreamSource(), Settings.ToStreamSettings(), Settings.DisplayId);
        _policy = new VirtualDisplayPolicy(
            _virtualDisplay,
            video,
            (displayId, settings) => new StreamHub(new DxgiScreenStreamSource(), settings, displayId),
            () => Mode,
            () => Settings.DisplayId,
            Settings.ToStreamSettings);
        _policy.Changed += () => _dispatcher.BeginInvoke(() =>
        {
            RefreshDisplays();
            Raise(nameof(VirtualDisplayStatusText), nameof(VirtualDisplayError));
        });
        var certificate = HostCertificate.LoadOrCreate(_trust.HostId);
        CertificateFingerprint = TlsCertificates.Fingerprint(certificate);
        Raise(nameof(CertificateFingerprint), nameof(CertificateFingerprintText));
        var server = new HostServer(new WebSocketTransport(certificate, System.IO.Path.Combine(AppContext.BaseDirectory, "web")), new DnsSdDiscoveryService(), _trust, new HostServerOptions(HostName), video, new WindowsInputInjector());
        server.Activity += activity => _dispatcher.BeginInvoke(() => AddActivity(activity));
        server.SessionsChanged += () => _dispatcher.BeginInvoke(RefreshClients);
        server.Pairing.PendingChanged += () => _dispatcher.BeginInvoke(RefreshPending);
        server.Pairing.PinChanged += () => _dispatcher.BeginInvoke(RefreshPin);

        try
        {
            server.AskBeforeConnecting = Settings.AskBeforeConnecting;
            server.DisplayPolicy = _policy;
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
        RefreshDisplays();
        CheckFirewall();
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
                session.ConnectedAt.ToString("T", CultureInfo.CurrentCulture),
                _rates.TryGetValue(session.Id, out var rate) ? $"{rate.Fps:0} FPS" : Placeholder,
                _rates.TryGetValue(session.Id, out rate) ? $"{rate.Mbps.ToString("0.0", CultureInfo.CurrentCulture)} Mbps" : Placeholder));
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
                request.RequestedAt.ToString("T", CultureInfo.CurrentCulture),
                request.IsKnownDevice));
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
                online.Contains(client.ClientId),
                client.AllowInput));
        }

        Raise(nameof(HasTrusted));
    }

    // SPACELINK_TRACE=1: one CSV line per second in %TEMP%\spacelink-trace.csv, for
    // diagnosing streaming (bitrate, frames, key frames, per-viewer drops and backlog).
    private static readonly string? TracePath =
        Environment.GetEnvironmentVariable("SPACELINK_TRACE") == "1"
            ? System.IO.Path.Combine(System.IO.Path.GetTempPath(), "spacelink-trace.csv")
            : null;

    private (long Frames, long Keys) _traceLast;
    private readonly Dictionary<Guid, (long Frames, long Bytes)> _traceSessions = [];

    private void Trace()
    {
        if (TracePath is null || _server?.Video is not { } hub)
        {
            return;
        }

        var frames = hub.FramesEncoded;
        var keys = hub.KeyFramesEncoded;
        var line = new System.Text.StringBuilder()
            .Append(DateTime.Now.ToString("HH:mm:ss", CultureInfo.InvariantCulture))
            .Append(",kbps=").Append(hub.CurrentBitrateKbps)
            .Append(",encoded=").Append(frames - _traceLast.Frames)
            .Append(",keys=").Append(keys - _traceLast.Keys);
        _traceLast = (frames, keys);
        foreach (var session in _server.Sessions)
        {
            var (f, b) = _server.GetVideoCounters(session.Id);
            var last = _traceSessions.GetValueOrDefault(session.Id);
            _traceSessions[session.Id] = (f, b);
            line.Append(',').Append(session.ClientName).Append(":fps=").Append(f - last.Frames)
                .Append(",mbps=").Append(((b - last.Bytes) * 8 / 1e6).ToString("0.0", CultureInfo.InvariantCulture))
                .Append(",rtt=").Append(session.Latency?.TotalMilliseconds.ToString("0", CultureInfo.InvariantCulture) ?? "-");
        }

        foreach (var (dropped, backlog) in hub.ViewerStats)
        {
            line.Append(",dropped=").Append(dropped).Append(",backlog=").Append(backlog);
        }

        if (hub.AdaptationError is { } error)
        {
            line.Append(",adaptError=").Append(error.ReplaceLineEndings(" | "));
        }

        System.IO.File.AppendAllText(TracePath, line.AppendLine().ToString());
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
        RefreshPairingQr(server);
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

        // Per session, for the device lists.
        _rates.Clear();
        foreach (var session in server.Sessions)
        {
            var counters = server.GetVideoCounters(session.Id);
            var previous = _lastCounters.GetValueOrDefault(session.Id);
            _rates[session.Id] = ((counters.Frames - previous.Frames) / seconds, (counters.Bytes - previous.Bytes) * 8 / seconds / 1_000_000);
            _lastCounters[session.Id] = counters;
        }

        foreach (var gone in _lastCounters.Keys.Where(id => !_rates.ContainsKey(id)).ToList())
        {
            _lastCounters.Remove(gone);
        }

        if (Clients.Count > 0)
        {
            RefreshClients();
        }

        // Per client: frames are sent once to each viewer.
        var fps = (frames - _lastFramesSent) / seconds / clients;
        var mbps = (bytes - _lastBytesSent) * 8 / seconds / 1_000_000 / clients;
        (_lastFramesSent, _lastBytesSent, _lastSample) = (frames, bytes, now);

        IsStreaming = server.Video?.Format is not null;
        StreamFps = IsStreaming ? $"{fps:0} FPS" : Placeholder + " FPS";
        StreamMbps = IsStreaming ? $"{mbps.ToString("0.0", CultureInfo.CurrentCulture)} Mbps" : Placeholder + " Mbps";
        Raise(nameof(StreamFps), nameof(StreamMbps), nameof(IsStreaming), nameof(EncoderText), nameof(StreamFormatText));
    }

    /// <summary>Monitors from DXGI, scaled into a 600 x 160 preview keeping their arrangement.</summary>
    private void RefreshDisplays()
    {
        IReadOnlyList<SpaceLink.Core.DisplayInfo> displays;
        try
        {
            displays = new DxgiScreenStreamSource().GetDisplays();
        }
        catch (Exception e) when (e is SharpGen.Runtime.SharpGenException or InvalidOperationException)
        {
            displays = [];
        }

        Displays.Clear();
        if (displays.Count > 0)
        {
            var left = displays.Min(d => d.Left);
            var top = displays.Min(d => d.Top);
            var right = displays.Max(d => d.Left + d.Width);
            var bottom = displays.Max(d => d.Top + d.Height);
            var scale = Math.Min(600.0 / (right - left), 160.0 / (bottom - top));
            var offsetX = (600 - ((right - left) * scale)) / 2;
            var streamedId = _server?.Video?.DisplayId ?? Settings.DisplayId;
            var streamed = displays.FirstOrDefault(d => d.Id == streamedId) ?? displays.FirstOrDefault(d => d.IsPrimary);
            var number = 1;
            foreach (var display in displays.OrderBy(d => d.Left).ThenBy(d => d.Top))
            {
                Displays.Add(new DisplayRow(
                    display.Id,
                    Loc.Format("S.Disp.Number", number++),
                    display.IsVirtual ? Loc.Get("S.Disp.VirtualName") : display.Name,
                    $"{display.Width}×{display.Height}",
                    offsetX + ((display.Left - left) * scale),
                    (display.Top - top) * scale,
                    Math.Max(display.Width * scale - 6, 40),
                    Math.Max(display.Height * scale - 6, 30),
                    display.IsPrimary,
                    display == streamed,
                    display.IsVirtual));
            }
        }

        Raise(nameof(DisplayCount), nameof(StreamedDisplayText), nameof(StreamTargetText));
    }

    /// <summary>Saves the stream choices and applies them; a running stream switches over.</summary>
    private async void ApplyStreamSettings()
    {
        Settings.Save();
        Raise(nameof(StreamQuality), nameof(StreamResolution), nameof(StreamTargetText));
        if (_server?.Video is not { } video)
        {
            return;
        }

        try
        {
            // The shared stream shows the chosen PC display; devices' own monitors keep theirs.
            if (_policy is { } policy)
            {
                await policy.RefreshAsync(settingsChanged: true);
            }
            else
            {
                await video.ReconfigureAsync(Settings.ToStreamSettings(), Settings.DisplayId);
            }

            StreamApplyError = string.Empty;
        }
        catch (Exception e) when (e is InvalidOperationException or SharpGen.Runtime.SharpGenException)
        {
            StreamApplyError = e.Message;
        }

        Raise(nameof(StreamApplyError));
        RefreshDisplays();
        RefreshVideoRates();
    }

    private void CheckFirewall()
    {
        var port = _server?.Port ?? ProtocolInfo.DefaultPort;
        _ = Task.Run(() => Firewall.Check(port)).ContinueWith(
            t =>
            {
                _firewall = t.Result;
                Raise(nameof(FirewallText), nameof(FirewallOk), nameof(FirewallNeedsRule));
            },
            TaskScheduler.FromCurrentSynchronizationContext());
    }

    private void AddFirewallRule()
    {
        var port = _server?.Port ?? ProtocolInfo.DefaultPort;
        _ = Task.Run(() => Firewall.AddRule(port)).ContinueWith(_ => CheckFirewall(), TaskScheduler.FromCurrentSynchronizationContext());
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
        RefreshDisplays();
        Raise(nameof(FirewallText));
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
            HostActivityKind.ConnectionRequested => (Loc.Format("S.Act.ConnectionRequested", client), $"{a.Platform} · {a.Endpoint}", false),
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
        "android" => "", // tablet
        "web" => "", // globe
        _ => "", // laptop
    };

    /// <summary>LAN IPv4 addresses; those of adapters with a gateway (the usual Wi-Fi or Ethernet) first.</summary>
    private static IEnumerable<string> LocalAddresses() =>
        NetworkInterface.GetAllNetworkInterfaces()
            .Where(n => n.OperationalStatus == OperationalStatus.Up && n.NetworkInterfaceType != NetworkInterfaceType.Loopback)
            .OrderBy(n => n.GetIPProperties().GatewayAddresses.Any(g => g.Address.AddressFamily == AddressFamily.InterNetwork) ? 0 : 1)
            .SelectMany(n => n.GetIPProperties().UnicastAddresses)
            .Where(a => a.Address.AddressFamily == AddressFamily.InterNetwork && !a.Address.ToString().StartsWith("169.254.", StringComparison.Ordinal))
            .Select(a => a.Address.ToString())
            .Distinct();

    /// <summary>Re-renders the QR code when the PIN or the addresses changed.</summary>
    private void RefreshPairingQr(HostServer server)
    {
        var addresses = LocalAddresses().ToList();
        var text = addresses.Count == 0
            ? string.Empty
            : new PairingLink(addresses, server.Port, _trust.HostId, HostName, server.Pairing.CurrentPin, CertificateFingerprint).ToString();
        var browserUrl = addresses.Count == 0 || !HasWebClient ? string.Empty : $"https://{addresses[0]}:{server.Port}/";
        if (browserUrl != BrowserUrl)
        {
            BrowserUrl = browserUrl;
            BrowserQr = browserUrl.Length == 0 ? null : RenderQr(browserUrl);
            Raise(nameof(BrowserUrl), nameof(BrowserQr), nameof(HasBrowserQr));
        }

        if (text == PairingLinkText)
        {
            return;
        }

        PairingLinkText = text;
        PairingQr = text.Length == 0 ? null : RenderQr(text);
        Raise(nameof(PairingLinkText), nameof(PairingQr), nameof(HasPairingQr));
    }

    /// <summary>Black on white with a quiet zone: what phone cameras read best.</summary>
    private static System.Windows.Media.Imaging.BitmapSource RenderQr(string text)
    {
        using var generator = new QRCoder.QRCodeGenerator();
        using var data = generator.CreateQrCode(text, QRCoder.QRCodeGenerator.ECCLevel.M);
        var png = new QRCoder.PngByteQRCode(data).GetGraphic(8, [0, 0, 0, 255], [255, 255, 255, 255], drawQuietZones: true);
        var image = new System.Windows.Media.Imaging.BitmapImage();
        using (var stream = new System.IO.MemoryStream(png))
        {
            image.BeginInit();
            image.CacheOption = System.Windows.Media.Imaging.BitmapCacheOption.OnLoad;
            image.StreamSource = stream;
            image.EndInit();
        }

        image.Freeze();
        return image;
    }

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
