using System.Diagnostics;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Text;

// SpaceLink latency probe (developer tool).
//
//   LatencyProbe latency [samples]   screen-to-screen latency through the Windows client on this PC
//   LatencyProbe motion [seconds]    continuous motion on the left half of the screen (frame-rate tests)
//
// Latency: a large panel on the left half of the primary display switches
// between black and white. The SpaceLink Windows client, on the right half,
// shows the host's screen; the probe reads the screen until the client's
// picture of the panel changes too. One clock measures the whole chain:
// capture, encode, network (loopback), decode, the client's drawing and
// Windows composition. Both sides share the monitor's scan-out, which is not
// included. Results go to standard output and latency-results.txt.
internal static class Program
{
    private const string ClientProcess = "spacelink_client";

    [STAThread]
    private static int Main(string[] args)
    {
        Application.SetHighDpiMode(HighDpiMode.PerMonitorV2);
        Application.EnableVisualStyles();
        var mode = args.Length > 0 ? args[0] : "latency";
        var count = args.Length > 1 && int.TryParse(args[1], out var n) ? n : mode == "motion" ? 30 : 40;

        var screen = Screen.PrimaryScreen!.Bounds;
        var panel = new Form
        {
            FormBorderStyle = FormBorderStyle.None,
            StartPosition = FormStartPosition.Manual,
            Bounds = new Rectangle(screen.Left, screen.Top + 60, screen.Width / 2 - 40, screen.Height - 160),
            TopMost = true,
            ShowInTaskbar = false,
            BackColor = Color.Black,
        };

        var output = new StringBuilder();
        void Log(string line)
        {
            output.AppendLine(line);
            Console.WriteLine(line);
        }

        panel.Shown += async (_, _) =>
        {
            try
            {
                if (mode == "motion")
                {
                    await MotionAsync(panel, TimeSpan.FromSeconds(count));
                }
                else
                {
                    await LatencyAsync(panel, count, Log);
                }
            }
            catch (Exception e)
            {
                Log("ERROR " + e.Message);
            }

            File.WriteAllText(Path.Combine(AppContext.BaseDirectory, "latency-results.txt"), output.ToString());
            panel.Close();
        };
        Application.Run(panel);
        return 0;
    }

    /// <summary>A bar sweeping across the panel at the display's rate: every frame changes.</summary>
    private static async Task MotionAsync(Form panel, TimeSpan duration)
    {
        var clock = Stopwatch.StartNew();
        using var bar = new Panel { BackColor = Color.White, Width = 80, Height = panel.Height };
        panel.Controls.Add(bar);
        while (clock.Elapsed < duration)
        {
            var phase = clock.Elapsed.TotalSeconds % 2 / 2;
            bar.Left = (int)(phase * (panel.Width - bar.Width));
            panel.BackColor = Color.FromArgb((int)(phase * 120), 40, 90);
            panel.Update();
            DwmFlush();
            await Task.Yield();
        }
    }

    private static async Task LatencyAsync(Form panel, int samples, Action<string> log)
    {
        var client = Process.GetProcessesByName(ClientProcess).FirstOrDefault(p => p.MainWindowHandle != 0)
            ?? throw new InvalidOperationException("Start the SpaceLink Windows client and connect it first.");
        var screen = Screen.PrimaryScreen!.Bounds;

        // Client on the right half, clear of the panel.
        SetWindowPos(client.MainWindowHandle, IntPtr.Zero, screen.Width / 2, screen.Top, screen.Width / 2, screen.Height - 48, 0x0040);
        await Task.Delay(1500);
        GetWindowRect(client.MainWindowHandle, out var window);

        // Where the client's picture shows the panel: the picture is the whole
        // display fitted into the client; its left half is the panel. A band
        // in the middle of that, well inside both.
        var w = window.Right - window.Left;
        var h = window.Bottom - window.Top;
        var probe = new Rectangle(window.Left + (int)(w * 0.12), window.Top + (int)(h * 0.47), (int)(w * 0.25), Math.Max(4, (int)(h * 0.04)));

        double Brightness() => MeanLuma(probe);

        // Calibrate: what the client shows for a black and a white panel.
        panel.BackColor = Color.White;
        panel.Update();
        await Task.Delay(1500);
        var white = Brightness();
        panel.BackColor = Color.Black;
        panel.Update();
        await Task.Delay(1500);
        var black = Brightness();
        log($"calibration black={black:0} white={white:0} probe={probe}");
        if (white - black < 40)
        {
            throw new InvalidOperationException("The client's picture does not follow the panel. Is the client connected and showing the primary display?");
        }

        var threshold = (white + black) / 2;
        var results = new List<double>();
        var random = new Random(1);
        for (var i = 0; i < samples; i++)
        {
            var toWhite = panel.BackColor == Color.Black;
            await Task.Delay(350 + random.Next(150));
            panel.BackColor = toWhite ? Color.White : Color.Black;
            panel.Update();
            DwmFlush(); // The change is on the composed screen from here.
            var clock = Stopwatch.StartNew();
            var seen = false;
            while (clock.ElapsedMilliseconds < 2000)
            {
                var value = Brightness();
                if (toWhite ? value > threshold : value < threshold)
                {
                    seen = true;
                    break;
                }
            }

            if (seen)
            {
                results.Add(clock.Elapsed.TotalMilliseconds);
            }
            else
            {
                log($"sample {i}: not seen within 2 s");
            }
        }

        results.Sort();
        double At(double q) => results[(int)Math.Clamp(Math.Round(q * (results.Count - 1)), 0, results.Count - 1)];
        log($"samples={results.Count} min={results[0]:0.0} p10={At(0.1):0.0} median={At(0.5):0.0} p90={At(0.9):0.0} max={results[^1]:0.0} ms");
    }

    /// <summary>Mean luma of a screen rectangle, read from the composed desktop.</summary>
    private static double MeanLuma(Rectangle area)
    {
        using var bitmap = new Bitmap(area.Width, area.Height, System.Drawing.Imaging.PixelFormat.Format32bppRgb);
        using (var g = Graphics.FromImage(bitmap))
        {
            g.CopyFromScreen(area.Location, Point.Empty, area.Size);
        }

        var data = bitmap.LockBits(new Rectangle(Point.Empty, area.Size), System.Drawing.Imaging.ImageLockMode.ReadOnly, bitmap.PixelFormat);
        try
        {
            var bytes = new byte[data.Stride * area.Height];
            Marshal.Copy(data.Scan0, bytes, 0, bytes.Length);
            long sum = 0;
            for (var y = 0; y < area.Height; y++)
            {
                for (var x = 0; x < area.Width; x++)
                {
                    var i = y * data.Stride + x * 4;
                    sum += (bytes[i] * 29 + bytes[i + 1] * 150 + bytes[i + 2] * 77) >> 8;
                }
            }

            return (double)sum / (area.Width * area.Height);
        }
        finally
        {
            bitmap.UnlockBits(data);
        }
    }

    [DllImport("dwmapi.dll")]
    private static extern int DwmFlush();

    [DllImport("user32.dll")]
    private static extern bool SetWindowPos(IntPtr hWnd, IntPtr after, int x, int y, int cx, int cy, uint flags);

    [DllImport("user32.dll")]
    private static extern bool GetWindowRect(IntPtr hWnd, out Rect rect);

    private struct Rect
    {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }
}
