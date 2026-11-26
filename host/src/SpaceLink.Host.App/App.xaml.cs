using System.Windows;

namespace SpaceLink.Host.App;

public partial class App : Application
{
    // One SpaceLink Host per Windows session: a second one could not listen on
    // the port and would sit there "offline". Opening it again (shortcut, Start
    // menu) brings the running one to the front instead.
    private const string InstanceName = @"Local\SpaceLink.Host.Instance";
    private const string ShowSignalName = @"Local\SpaceLink.Host.Show";
    private Mutex? _instance;
    private EventWaitHandle? _showSignal;

    private void OnStartup(object sender, StartupEventArgs e)
    {
        _instance = new Mutex(initiallyOwned: true, InstanceName, out var first);
        _showSignal = new EventWaitHandle(false, EventResetMode.AutoReset, ShowSignalName);
        if (!first)
        {
            _showSignal.Set();
            Shutdown();
            return;
        }

        AccessibleNames.Register();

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
        var signal = _showSignal;
        var listener = new Thread(() =>
        {
            while (signal.WaitOne())
            {
                Dispatcher.BeginInvoke(window.BringToFront);
            }
        })
        {
            IsBackground = true,
            Name = "SpaceLink single instance",
        };
        listener.Start();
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
