using System.Drawing;
using Forms = System.Windows.Forms;

namespace SpaceLink.Host.App;

/// <summary>
/// Notification-area icon that keeps the host reachable while its window is
/// hidden. Double-click or "Open" shows the window; "Exit" quits.
/// </summary>
public sealed class TrayIcon : IDisposable
{
    private readonly Forms.NotifyIcon _icon;
    private readonly Forms.ToolStripMenuItem _open;
    private readonly Forms.ToolStripMenuItem _exit;
    private bool _hintShown;

    public TrayIcon(Action open, Action exit)
    {
        _open = new Forms.ToolStripMenuItem(string.Empty, null, (_, _) => open());
        _exit = new Forms.ToolStripMenuItem(string.Empty, null, (_, _) => exit());
        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add(_open);
        menu.Items.Add(new Forms.ToolStripSeparator());
        menu.Items.Add(_exit);

        _icon = new Forms.NotifyIcon
        {
            Icon = LoadIcon(),
            ContextMenuStrip = menu,
            Visible = false,
        };
        _icon.DoubleClick += (_, _) => open();
        UpdateTexts();
        Loc.Changed += UpdateTexts;
    }

    /// <summary>Shows the icon; the first time, also a short hint that the host is still running.</summary>
    public void Show()
    {
        _icon.Visible = true;
        if (!_hintShown)
        {
            _hintShown = true;
            _icon.ShowBalloonTip(4000, "SpaceLink Host", Loc.Get("S.Tray.StillRunning"), Forms.ToolTipIcon.Info);
        }
    }

    public void Hide() => _icon.Visible = false;

    public void Dispose()
    {
        Loc.Changed -= UpdateTexts;
        _icon.Visible = false;
        _icon.Dispose();
    }

    private void UpdateTexts()
    {
        _open.Text = Loc.Get("S.Tray.Open");
        _exit.Text = Loc.Get("S.Tray.Exit");
        _icon.Text = "SpaceLink Host";
    }

    private static Icon LoadIcon()
    {
        // The window icon is the logo; reuse it for the notification area.
        var resource = System.Windows.Application.GetResourceStream(new Uri("pack://application:,,,/Assets/logo.png"));
        if (resource is null)
        {
            return SystemIcons.Application;
        }

        using var bitmap = new Bitmap(resource.Stream);
        using var small = new Bitmap(bitmap, new Size(32, 32));
        return Icon.FromHandle(small.GetHicon());
    }
}
