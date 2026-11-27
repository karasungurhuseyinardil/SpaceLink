using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Text;
using SpaceLink.Core.Display;

namespace SpaceLink.Host.App;

/// <summary>
/// Installs or removes the virtual display driver by running
/// Assets/virtual-display.ps1 with administrator rights (one UAC prompt).
/// </summary>
public static class VirtualDisplayInstaller
{
    /// <summary>The script's log of the last run.</summary>
    public static string LogPath { get; } = Path.Combine(Path.GetTempPath(), "SpaceLink", "virtual-display.log");

    /// <returns>Null on success, otherwise why it failed (in English, from the log).</returns>
    public static async Task<string?> RunAsync(bool install)
    {
        var folder = Path.GetDirectoryName(LogPath)!;
        Directory.CreateDirectory(folder);
        File.Delete(LogPath);
        var settings = Path.Combine(folder, "vdd_settings.xml");
        await File.WriteAllTextAsync(settings, VirtualDisplayModes.BuildDriverSettings(), new UTF8Encoding(false));

        string script;
        using (var resource = System.Windows.Application.GetResourceStream(new Uri("pack://application:,,,/Assets/virtual-display.ps1"))!.Stream)
        using (var reader = new StreamReader(resource))
        {
            script = await reader.ReadToEndAsync();
        }

        // The script travels on the command line, not as a file a non-elevated
        // process could change between writing it and running it elevated.
        var command = $"& {{ {script} }} -Action {(install ? "install" : "uninstall")} -SettingsFile '{Quote(settings)}' -PackageDir '{Quote(Path.Combine(AppContext.BaseDirectory, "drivers"))}' -Log '{Quote(LogPath)}'";
        var encoded = Convert.ToBase64String(Encoding.Unicode.GetBytes(command));
        var start = new ProcessStartInfo("powershell.exe", $"-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand {encoded}")
        {
            UseShellExecute = true,
            Verb = "runas",
            WindowStyle = ProcessWindowStyle.Hidden,
        };

        try
        {
            using var process = Process.Start(start)!;
            await process.WaitForExitAsync();
            if (process.ExitCode == 0)
            {
                return null;
            }
        }
        catch (Win32Exception e) when (e.NativeErrorCode == 1223)
        {
            return "cancelled";
        }

        return File.Exists(LogPath)
            ? File.ReadLines(LogPath).LastOrDefault(l => l.Contains("Failed", StringComparison.Ordinal)) ?? "failed"
            : "failed";
    }

    private static string Quote(string path) => path.Replace("'", "''", StringComparison.Ordinal);
}
