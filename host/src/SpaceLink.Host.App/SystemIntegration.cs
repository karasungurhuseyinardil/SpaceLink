using System.Diagnostics;
using System.IO;
using System.Text.Json;
using Microsoft.Win32;

namespace SpaceLink.Host.App;

/// <summary>Host preferences kept in %AppData%\SpaceLink\settings.json.</summary>
public sealed class HostSettings
{
    private static readonly string FilePath = System.IO.Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "SpaceLink", "settings.json");

    private static readonly JsonSerializerOptions JsonOptions = new() { WriteIndented = true };

    /// <summary>Closing the window keeps the host running in the notification area.</summary>
    public bool MinimizeToTray { get; set; } = true;

    /// <summary>mirror, extend or second: what clients are to this PC's desktop (Win+P).</summary>
    public string DisplayMode { get; set; } = "mirror";

    /// <summary>Paired devices also wait for approval each time they connect.</summary>
    public bool AskBeforeConnecting { get; set; } = true;

    /// <summary>UI language ("tr" or "en"); null follows Windows.</summary>
    public string? Language { get; set; }

    /// <summary>Display to stream (DXGI device name); null for the primary display.</summary>
    public string? DisplayId { get; set; }

    /// <summary>"latency", "balanced" or "fidelity".</summary>
    public string Quality { get; set; } = "balanced";

    /// <summary>Largest picture sent: "native", "1080" or "720".</summary>
    public string Resolution { get; set; } = "1080";

    /// <summary>The stream settings these choices stand for.</summary>
    public SpaceLink.Core.StreamSettings ToStreamSettings()
    {
        var (width, height) = Resolution switch
        {
            "native" => (3840, 2160),
            "720" => (1280, 720),
            _ => (1920, 1080),
        };

        // Bitrates for 1080p; scaled by the picture area for other sizes.
        var (fps, kbps) = Quality switch
        {
            "latency" => (60, 10_000),
            "fidelity" => (30, 25_000),
            _ => (30, 12_000),
        };
        // "native" allows up to 4K but most displays are 1080p: its bitrate is
        // that of 1080p, not 4K (a 48 Mbit/s stream swamped a phone on Wi-Fi).
        var area = Resolution == "native" ? 1.0 : (double)width * height / (1920 * 1080);
        return new SpaceLink.Core.StreamSettings(width, height, fps, (int)Math.Clamp(kbps * area, 3_000, 60_000));
    }

    public static HostSettings Load()
    {
        try
        {
            return File.Exists(FilePath)
                ? JsonSerializer.Deserialize<HostSettings>(File.ReadAllText(FilePath), JsonOptions) ?? new HostSettings()
                : new HostSettings();
        }
        catch (Exception e) when (e is IOException or JsonException or UnauthorizedAccessException)
        {
            return new HostSettings();
        }
    }

    public void Save()
    {
        Directory.CreateDirectory(System.IO.Path.GetDirectoryName(FilePath)!);
        File.WriteAllText(FilePath, JsonSerializer.Serialize(this, JsonOptions));
    }
}

/// <summary>Starting with Windows, through the per-user Run key (no administrator rights needed).</summary>
public static class Autostart
{
    private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string ValueName = "SpaceLink Host";

    /// <summary>Command-line flag the Run entry passes: start hidden in the notification area.</summary>
    public const string BackgroundFlag = "--background";

    public static bool IsEnabled
    {
        get
        {
            using var key = Registry.CurrentUser.OpenSubKey(RunKey);
            return key?.GetValue(ValueName) is string command && command.Contains(ExecutablePath, StringComparison.OrdinalIgnoreCase);
        }
    }

    public static void Set(bool enabled)
    {
        using var key = Registry.CurrentUser.CreateSubKey(RunKey);
        if (enabled)
        {
            key.SetValue(ValueName, $"\"{ExecutablePath}\" {BackgroundFlag}");
        }
        else
        {
            key.DeleteValue(ValueName, throwOnMissingValue: false);
        }
    }

    public static string ExecutablePath => Environment.ProcessPath ?? string.Empty;
}

public enum FirewallState
{
    /// <summary>An enabled inbound rule lets clients reach the host on the current network.</summary>
    Allowed,

    /// <summary>No enabled inbound rule covers the host on the current network type.</summary>
    Blocked,

    /// <summary>Windows Firewall is off for the current network.</summary>
    FirewallOff,

    /// <summary>The firewall could not be queried.</summary>
    Unknown,
}

/// <summary>Checks and fixes Windows Firewall for the host's listening port.</summary>
public static class Firewall
{
    private const int ProtocolTcp = 6;
    private const int DirectionIn = 1;
    private const int ActionAllow = 1;
    private const string RuleName = "SpaceLink Host";

    /// <summary>Whether clients can reach <paramref name="port"/>, and whether the current network is public.</summary>
    public static (FirewallState State, bool PublicNetwork) Check(int port)
    {
        try
        {
            var type = Type.GetTypeFromProgID("HNetCfg.FwPolicy2");
            if (type is null)
            {
                return (FirewallState.Unknown, false);
            }

            dynamic policy = Activator.CreateInstance(type)!;
            int profiles = policy.CurrentProfileTypes; // 1 domain, 2 private, 4 public
            var publicNetwork = (profiles & 4) != 0;

            var enabled = false;
            foreach (var profile in new[] { 1, 2, 4 })
            {
                if ((profiles & profile) != 0 && (bool)policy.FirewallEnabled[profile])
                {
                    enabled = true;
                }
            }

            if (!enabled)
            {
                return (FirewallState.FirewallOff, publicNetwork);
            }

            foreach (dynamic rule in policy.Rules)
            {
                if (!(bool)rule.Enabled || (int)rule.Direction != DirectionIn || (int)rule.Action != ActionAllow || ((int)rule.Profiles & profiles) == 0)
                {
                    continue;
                }

                string? application = rule.ApplicationName;
                var matchesProgram = application is not null && string.Equals(application, Autostart.ExecutablePath, StringComparison.OrdinalIgnoreCase);
                var portRule = application is null && (int)rule.Protocol == ProtocolTcp && PortListed((string?)rule.LocalPorts, port);
                if (matchesProgram || portRule)
                {
                    return (FirewallState.Allowed, publicNetwork);
                }
            }

            return (FirewallState.Blocked, publicNetwork);
        }
        catch (Exception e) when (e is System.Runtime.InteropServices.COMException or Microsoft.CSharp.RuntimeBinder.RuntimeBinderException or UnauthorizedAccessException)
        {
            return (FirewallState.Unknown, false);
        }
    }

    /// <summary>
    /// Adds an inbound rule for the port on private and domain networks. Needs
    /// administrator rights, so Windows asks the user. False when declined or failed.
    /// </summary>
    public static bool AddRule(int port)
    {
        var arguments = $"advfirewall firewall add rule name=\"{RuleName}\" dir=in action=allow protocol=TCP localport={port} profile=private,domain";
        try
        {
            using var process = Process.Start(new ProcessStartInfo("netsh", arguments)
            {
                UseShellExecute = true,
                Verb = "runas",
                WindowStyle = ProcessWindowStyle.Hidden,
            });
            process?.WaitForExit(30_000);
            return process is { HasExited: true, ExitCode: 0 };
        }
        catch (System.ComponentModel.Win32Exception)
        {
            return false; // The user declined the administrator prompt.
        }
    }

    private static bool PortListed(string? ports, int port)
    {
        if (string.IsNullOrEmpty(ports) || ports == "*")
        {
            return ports == "*";
        }

        foreach (var part in ports.Split(','))
        {
            var range = part.Split('-');
            if (range.Length == 1 && int.TryParse(range[0], out var single) && single == port)
            {
                return true;
            }

            if (range.Length == 2 && int.TryParse(range[0], out var from) && int.TryParse(range[1], out var to) && port >= from && port <= to)
            {
                return true;
            }
        }

        return false;
    }
}
