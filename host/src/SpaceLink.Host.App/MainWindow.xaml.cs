using System.Reflection;
using System.Windows;
using SpaceLink.Protocol;

namespace SpaceLink.Host.App;

public partial class MainWindow : Window
{
    public MainWindow()
    {
        InitializeComponent();

        var version = Assembly.GetExecutingAssembly().GetName().Version?.ToString(3) ?? "unknown";
        VersionText.Text = $"Version {version} · Protocol v{ProtocolInfo.Version}";
    }
}
