using System.Windows;

namespace SpaceLink.Host.App;

public partial class App : Application
{
    private void OnStartup(object sender, StartupEventArgs e)
    {
        // "--lang tr|en" overrides the Windows language (used for testing).
        var index = Array.IndexOf(e.Args, "--lang");
        var requested = index >= 0 && index + 1 < e.Args.Length ? e.Args[index + 1] : null;
        var saved = HostSettings.Load().Language;
        Loc.Set(requested is not null && Loc.Languages.Contains(requested)
            ? requested
            : saved is not null && Loc.Languages.Contains(saved) ? saved : Loc.SystemLanguage);

        // "--page overview|displays|devices|connections|settings" opens that page.
        var pageIndex = Array.IndexOf(e.Args, "--page");
        var page = pageIndex >= 0 && pageIndex + 1 < e.Args.Length ? e.Args[pageIndex + 1] : null;

        // "--background" (used by the Windows start-up entry): no window, just the server.
        var window = new MainWindow(page);
        if (e.Args.Contains(Autostart.BackgroundFlag))
        {
            window.StartInBackground();
        }
        else
        {
            window.Show();
        }
    }
}
