using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;

namespace SpaceLink.Host.App.Pages;

// Code-behind of the host pages. Pages bind to the HostState they inherit as
// DataContext from the main window; only view-only behavior lives here.

public partial class DashboardPage : UserControl
{
    public DashboardPage() => InitializeComponent();

    private void OnIdentifyClick(object sender, RoutedEventArgs e) => DisplayIdentifier.Show(this);
}

public partial class DisplaysPage : UserControl
{
    public DisplaysPage()
    {
        InitializeComponent();
        DataContextChanged += (_, e) =>
        {
            if (e.NewValue is HostState state)
            {
                state.IdentifyRequested += () => DisplayIdentifier.Show(this);
                _loading = true;
                (state.DisplayMode switch { "extend" => ModeExtend, "second" => ModeSecond, _ => ModeMirror }).IsChecked = true;
                _loading = false;
            }
        };
    }

    private bool _loading;

    private void OnModeChecked(object sender, RoutedEventArgs e)
    {
        if (!_loading && sender is RadioButton { Tag: string mode } && DataContext is HostState state)
        {
            state.DisplayMode = mode;
        }
    }
}

/// <summary>Shows each monitor's number in its corner, as on the layout preview, for two seconds.</summary>
internal static class DisplayIdentifier
{
    public static void Show(Visual reference)
    {
        var dpi = VisualTreeHelper.GetDpi(reference);
        var screens = System.Windows.Forms.Screen.AllScreens.OrderBy(s => s.Bounds.Left).ThenBy(s => s.Bounds.Top).ToList();
        var windows = new List<Window>();
        for (var i = 0; i < screens.Count; i++)
        {
            var bounds = screens[i].Bounds;
            var window = new Window
            {
                WindowStyle = WindowStyle.None,
                ResizeMode = ResizeMode.NoResize,
                ShowInTaskbar = false,
                Topmost = true,
                ShowActivated = false,
                Width = 220,
                Height = 220,
                Left = (bounds.Left / dpi.DpiScaleX) + 40,
                Top = (bounds.Top / dpi.DpiScaleY) + 40,
                Background = (Brush)Application.Current.FindResource("Primary"),
                Content = new TextBlock
                {
                    Text = Loc.Format("S.Disp.Number", i + 1),
                    FontSize = 40,
                    FontWeight = FontWeights.SemiBold,
                    Foreground = (Brush)Application.Current.FindResource("OnPrimary"),
                    HorizontalAlignment = HorizontalAlignment.Center,
                    VerticalAlignment = VerticalAlignment.Center,
                },
            };
            window.Show();
            windows.Add(window);
        }

        var timer = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromSeconds(2) };
        timer.Tick += (_, _) =>
        {
            timer.Stop();
            windows.ForEach(w => w.Close());
        };
        timer.Start();
    }
}

public partial class DevicesPage : UserControl
{
    /// <summary>Below this width the detail panel goes under the list.</summary>
    private const double NarrowBelow = 900;

    public DevicesPage()
    {
        InitializeComponent();
        SizeChanged += OnSizeChanged;
    }

    private void OnSizeChanged(object sender, SizeChangedEventArgs e)
    {
        var narrow = e.NewSize.Width < NarrowBelow;
        Columns.ColumnDefinitions[1].Width = new GridLength(narrow ? 0 : 20);
        Columns.ColumnDefinitions[2].Width = narrow ? new GridLength(0) : new GridLength(2, GridUnitType.Star);
        Grid.SetColumn(DetailPanel, narrow ? 0 : 2);
        Grid.SetRow(DetailPanel, narrow ? 1 : 0);
        DetailPanel.Margin = new Thickness(0, narrow ? 20 : 0, 0, 0);
    }
}

public partial class ConnectionsPage : UserControl
{
    private readonly DispatcherTimer _copiedTimer = new() { Interval = TimeSpan.FromSeconds(2) };

    public ConnectionsPage()
    {
        InitializeComponent();
        _copiedTimer.Tick += (_, _) =>
        {
            _copiedTimer.Stop();
            CopyText.SetResourceReference(TextBlock.TextProperty, "S.Pair.Copy");
            CopyLinkText.SetResourceReference(TextBlock.TextProperty, "S.Pair.CopyLink");
            CopyBrowserText.SetResourceReference(TextBlock.TextProperty, "S.Pair.Copy");
        };
    }

    private void OnCopyBrowserClick(object sender, RoutedEventArgs e)
    {
        if (DataContext is HostState { BrowserUrl.Length: > 0 } state)
        {
            Clipboard.SetText(state.BrowserUrl);
            CopyBrowserText.SetResourceReference(TextBlock.TextProperty, "S.Pair.Copied");
            _copiedTimer.Stop();
            _copiedTimer.Start();
        }
    }

    private void OnCopyLinkClick(object sender, RoutedEventArgs e)
    {
        if (DataContext is HostState { PairingLinkText.Length: > 0 } state)
        {
            Clipboard.SetText(state.PairingLinkText);
            CopyLinkText.SetResourceReference(TextBlock.TextProperty, "S.Pair.Copied");
            _copiedTimer.Stop();
            _copiedTimer.Start();
        }
    }

    private void OnCopyClick(object sender, RoutedEventArgs e)
    {
        if (DataContext is HostState { IsRunning: true } state)
        {
            Clipboard.SetText(state.PrimaryAddress);
            CopyText.SetResourceReference(TextBlock.TextProperty, "S.Pair.Copied");
            _copiedTimer.Stop();
            _copiedTimer.Start();
        }
    }
}

public partial class SettingsPage : UserControl
{
    public SettingsPage()
    {
        InitializeComponent();
        (Loc.Language == "tr" ? LangTr : LangEn).IsChecked = true;
        DataContextChanged += (_, _) =>
        {
            if (DataContext is HostState state)
            {
                _loading = true;
                (state.StreamQuality switch { "latency" => QualityLatency, "fidelity" => QualityFidelity, _ => QualityBalanced }).IsChecked = true;
                (state.StreamResolution switch { "native" => ResNative, "720" => Res720, _ => Res1080 }).IsChecked = true;
                _loading = false;
            }
        };
    }

    private bool _loading;

    private void OnTabChecked(object sender, RoutedEventArgs e)
    {
        // Fires during InitializeComponent too, before the panels exist.
        if (GeneralPanel is null || StreamPanel is null)
        {
            return;
        }

        var general = TabGeneral.IsChecked == true;
        GeneralPanel.Visibility = general ? Visibility.Visible : Visibility.Collapsed;
        StreamPanel.Visibility = general ? Visibility.Collapsed : Visibility.Visible;
    }

    private void OnQualityChecked(object sender, RoutedEventArgs e)
    {
        if (!_loading && sender is RadioButton { Tag: string quality } && DataContext is HostState state)
        {
            state.StreamQuality = quality;
        }
    }

    private void OnResolutionChecked(object sender, RoutedEventArgs e)
    {
        if (!_loading && sender is RadioButton { Tag: string resolution } && DataContext is HostState state)
        {
            state.StreamResolution = resolution;
        }
    }

    private void OnLanguageChecked(object sender, RoutedEventArgs e)
    {
        if (sender is RadioButton { Tag: string language } && language != Loc.Language)
        {
            Loc.Set(language);
            if (DataContext is HostState state)
            {
                state.Settings.Language = language;
                state.Settings.Save();
            }
        }
    }
}

public partial class HelpPage : UserControl
{
    public HelpPage() => InitializeComponent();
}
