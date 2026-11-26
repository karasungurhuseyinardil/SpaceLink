using System.ComponentModel;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using SpaceLink.Host.App.Pages;

namespace SpaceLink.Host.App;

public partial class MainWindow : Window
{
    private readonly HostState _state = new();
    private readonly Dictionary<string, (UserControl Page, string TitleKey, RadioButton Nav)> _pages;
    private readonly TrayIcon _tray;
    private bool _closing;
    private bool _exitRequested;

    public MainWindow(string? initialPage = null)
    {
        InitializeComponent();
        DataContext = _state;

        _tray = new TrayIcon(ShowFromTray, ExitApplication);

        _pages = new()
        {
            ["overview"] = (new DashboardPage(), "S.Title.Overview", NavOverview),
            ["displays"] = (new DisplaysPage(), "S.Title.Displays", NavDisplays),
            ["devices"] = (new DevicesPage(), "S.Title.Devices", NavDevices),
            ["connections"] = (new ConnectionsPage(), "S.Title.Connections", NavConnections),
            ["settings"] = (new SettingsPage(), "S.Title.Settings", NavSettings),
            ["help"] = (new HelpPage(), "S.Title.Help", NavHelp),
        };

        Navigate(initialPage is not null && _pages.ContainsKey(initialPage) ? initialPage : "overview");

        // A device asking to pair needs the user: show the page with the PIN and the request.
        _state.PairingRequested += () =>
        {
            Navigate("connections");
            if (!IsVisible)
            {
                ShowFromTray();
            }

            if (WindowState == WindowState.Minimized)
            {
                WindowState = WindowState.Normal;
            }

            Activate();
        };

        FitToWorkArea();
        StateChanged += (_, _) => KeepInsideScreenWhenMaximized();
        _state.ConfirmRequested += ShowConfirm;

        SourceInitialized += (_, _) =>
        {
            UseDarkTitleBar();
            UseRoundedCorners();
        };
        Loaded += async (_, _) => await _state.StartAsync();
        Closing += OnClosing;
    }

    /// <summary>Asks Windows to draw this window's title bar dark, to match the UI.</summary>
    private void UseDarkTitleBar()
    {
        const int DwmwaUseImmersiveDarkMode = 20;
        var enabled = 1;
        var handle = new WindowInteropHelper(this).Handle;

        // Fails harmlessly on Windows versions without dark title bars.
        _ = DwmSetWindowAttribute(handle, DwmwaUseImmersiveDarkMode, ref enabled, sizeof(int));
    }

    /// <summary>
    /// The designed size is 1280x860, but with display scaling (125% on a
    /// 1080p screen leaves about 830 px) it can be taller than the screen and
    /// the window's top, with its buttons, ends up off screen.
    /// </summary>
    private void FitToWorkArea()
    {
        var area = SystemParameters.WorkArea;
        Width = Math.Min(Width, area.Width - 24);
        Height = Math.Min(Height, area.Height - 24);

        // Centred on the primary display. CenterScreen would use the display
        // the mouse is on, which can be a phone's virtual monitor.
        WindowStartupLocation = WindowStartupLocation.Manual;
        Left = area.Left + ((area.Width - Width) / 2);
        Top = area.Top + ((area.Height - Height) / 2);
        MinWidth = Math.Min(MinWidth, Width);
        MinHeight = Math.Min(MinHeight, Height);
    }

    /// <summary>A maximized window without the system frame overhangs the screen by the frame width.</summary>
    private void KeepInsideScreenWhenMaximized()
    {
        RootGrid.Margin = WindowState == WindowState.Maximized
            ? new Thickness(SystemParameters.WindowResizeBorderThickness.Left + SystemParameters.WindowNonClientFrameThickness.Left / 2)
            : new Thickness(0);
    }

    /// <summary>Windows 11 rounds and shadows the window as it would with the system frame.</summary>
    private void UseRoundedCorners()
    {
        const int DwmwaWindowCornerPreference = 33;
        var round = 2;
        _ = DwmSetWindowAttribute(new WindowInteropHelper(this).Handle, DwmwaWindowCornerPreference, ref round, sizeof(int));
    }

    private Action? _confirm;

    private void ShowConfirm(ConfirmRequest request)
    {
        ConfirmTitle.Text = request.Title;
        ConfirmMessage.Text = request.Message;
        ConfirmDetail.Text = request.Detail;
        ConfirmYesText.Text = request.ConfirmText;
        System.Windows.Automation.AutomationProperties.SetName(ConfirmYes, request.ConfirmText);
        _confirm = request.Confirm;
        ConfirmOverlay.Visibility = Visibility.Visible;
        ConfirmCancel.Focus(); // Enter or Esc right away keeps things as they are
    }

    private void CloseConfirm()
    {
        _confirm = null;
        ConfirmOverlay.Visibility = Visibility.Collapsed;
    }

    private void OnConfirmCancel(object sender, RoutedEventArgs e) => CloseConfirm();

    private void OnConfirmYes(object sender, RoutedEventArgs e)
    {
        var confirm = _confirm;
        CloseConfirm();
        confirm?.Invoke();
    }

    private void OnCloseClick(object sender, RoutedEventArgs e) => Close();

    private void OnMinimizeClick(object sender, RoutedEventArgs e) => WindowState = WindowState.Minimized;

    private void OnMaximizeClick(object sender, RoutedEventArgs e) =>
        WindowState = WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized;

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr window, int attribute, ref int value, int size);

    private void Navigate(string key)
    {
        var (page, titleKey, nav) = _pages[key];
        nav.IsChecked = true;
        PageHost.Content = page;
        PageTitle.SetResourceReference(TextBlock.TextProperty, titleKey);
        PageScroll.ScrollToTop();
    }

    private void OnNavChecked(object sender, RoutedEventArgs e)
    {
        // Fires during InitializeComponent too, before the pages exist.
        if (_pages is not null && sender is RadioButton { Tag: string key })
        {
            Navigate(key);
        }
    }

    private void OnConnectClick(object sender, RoutedEventArgs e) => Navigate("connections");

    /// <summary>Runs the server without showing the window (start-up with Windows).</summary>
    public void StartInBackground()
    {
        // The window must exist for the server to start (Loaded); show it hidden.
        ShowInTaskbar = false;
        WindowState = WindowState.Minimized;
        Show();
        if (_state.MinimizeToTray)
        {
            Hide();
            _tray.Show();
        }
        else
        {
            ShowInTaskbar = true;
        }
    }

    /// <summary>Shows the window, from the notification area or minimized (another launch asked for it).</summary>
    public void BringToFront()
    {
        ShowFromTray();
        Topmost = true; // Windows may refuse focus to a background process; this still brings it up.
        Topmost = false;
    }

    private void ShowFromTray()
    {
        _tray.Hide();
        ShowInTaskbar = true;
        Show();
        if (WindowState == WindowState.Minimized)
        {
            WindowState = WindowState.Normal;
        }

        Activate();
    }

    private void ExitApplication()
    {
        _exitRequested = true;
        Close();
    }

    private async void OnClosing(object? sender, CancelEventArgs e)
    {
        if (_closing)
        {
            return;
        }

        // Closing the window keeps the server running in the notification area.
        if (!_exitRequested && _state.MinimizeToTray)
        {
            e.Cancel = true;
            Hide();
            _tray.Show();
            return;
        }

        // Hold the window open until the mDNS registration is withdrawn.
        e.Cancel = true;
        _closing = true;
        await _state.DisposeAsync();
        _tray.Dispose();
        Close();
    }
}
