using System.Windows;
using System.Windows.Controls;
using System.Windows.Threading;

namespace SpaceLink.Host.App.Pages;

// Code-behind of the host pages. Pages bind to the HostState they inherit as
// DataContext from the main window; only view-only behavior lives here.

public partial class DashboardPage : UserControl
{
    public DashboardPage() => InitializeComponent();
}

public partial class DisplaysPage : UserControl
{
    public DisplaysPage() => InitializeComponent();
}

public partial class DevicesPage : UserControl
{
    public DevicesPage() => InitializeComponent();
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
        };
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
    }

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

    private void OnLanguageChecked(object sender, RoutedEventArgs e)
    {
        if (sender is RadioButton { Tag: string language } && language != Loc.Language)
        {
            Loc.Set(language);
        }
    }
}
