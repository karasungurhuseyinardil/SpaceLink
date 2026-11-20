using System.Collections.Concurrent;
using System.Runtime.InteropServices;
using SpaceLink.Core.Input;
using SpaceLink.Protocol;
using static SpaceLink.Windows.Input.NativeInput;

namespace SpaceLink.Windows.Input;

/// <summary>
/// Injects input with SendInput (mouse, keyboard), touch injection, and a
/// synthetic pen device. All calls run in order on one thread that is
/// per-monitor DPI aware, so positions are real pixels on every display.
///
/// Windows does not let a normal process inject into windows of an elevated
/// process (UAC), nor into the secure desktop (lock screen, UAC prompt).
/// </summary>
public sealed class WindowsInputInjector : IInputInjector
{
    private const int MaxContacts = 10;
    private static readonly TimeSpan MonitorCacheAge = TimeSpan.FromSeconds(2);

    // Injected touch contacts that are not updated for a while are cancelled
    // by Windows; holding a finger still must not end a drag.
    private static readonly TimeSpan TouchKeepAlive = TimeSpan.FromMilliseconds(100);

    private readonly BlockingCollection<Action> _queue = new(new ConcurrentQueue<Action>(), 4096);
    private readonly Thread _thread;
    private readonly Dictionary<int, Contact> _contacts = [];
    private Dictionary<string, Rect> _monitors = [];
    private DateTime _monitorsRead;
    private bool? _touchReady;
    private IntPtr _pen;
    private bool _penFailed;
    private DateTime _lastTouch;

    public WindowsInputInjector()
    {
        _thread = new Thread(Run) { IsBackground = true, Name = "SpaceLink input" };
        _thread.Start();
    }

    /// <summary>Last injection failure, for diagnostics; null when none.</summary>
    public string? LastError { get; private set; }

    public void MouseMoveTo(string displayId, int x, int y) => Post(() =>
    {
        if (ToPixel(displayId, x, y) is not { } p)
        {
            return;
        }

        var vx = GetSystemMetrics(SmXVirtualScreen);
        var vy = GetSystemMetrics(SmYVirtualScreen);
        var vw = Math.Max(2, GetSystemMetrics(SmCxVirtualScreen));
        var vh = Math.Max(2, GetSystemMetrics(SmCyVirtualScreen));
        SendMouse(
            (int)Math.Round((p.X - vx) * 65535.0 / (vw - 1)),
            (int)Math.Round((p.Y - vy) * 65535.0 / (vh - 1)),
            0,
            MouseMove | MouseAbsolute | MouseVirtualDesk);
    });

    public void MouseMoveBy(int dx, int dy) => Post(() => SendMouse(dx, dy, 0, MouseMove));

    public void MouseButton(int button, bool down) => Post(() =>
    {
        var flags = button switch
        {
            InputButtons.Left => down ? MouseLeftDown : MouseLeftUp,
            InputButtons.Right => down ? MouseRightDown : MouseRightUp,
            InputButtons.Middle => down ? MouseMiddleDown : MouseMiddleUp,
            _ => 0u,
        };
        if (flags != 0)
        {
            SendMouse(0, 0, 0, flags);
        }
    });

    public void MouseWheel(int deltaX, int deltaY) => Post(() =>
    {
        if (deltaY != 0)
        {
            SendMouse(0, 0, -deltaY, NativeInput.MouseWheel);
        }

        if (deltaX != 0)
        {
            SendMouse(0, 0, deltaX, MouseHWheel);
        }
    });

    public void Touch(string displayId, int contactId, PointerPhase phase, int x, int y, int pressure) => Post(() =>
    {
        if (!EnsureTouch())
        {
            return;
        }

        if (phase is PointerPhase.Up or PointerPhase.Cancel)
        {
            if (_contacts.TryGetValue(contactId, out var lifted))
            {
                lifted.Flags = PointerFlagUp | (phase == PointerPhase.Cancel ? PointerFlagCanceled : 0);
                InjectContacts();
                _contacts.Remove(contactId);
            }

            return;
        }

        if (ToPixel(displayId, x, y) is not { } p)
        {
            return;
        }

        var isNew = !_contacts.TryGetValue(contactId, out var contact);
        if (isNew)
        {
            if (_contacts.Count >= MaxContacts)
            {
                return;
            }

            contact = new Contact();
            _contacts[contactId] = contact;
        }

        contact!.X = p.X;
        contact.Y = p.Y;
        contact.Pressure = (uint)Math.Clamp(pressure, 0, 1024);
        contact.Flags = isNew ? PointerFlagDown | PointerFlagInRange | PointerFlagInContact : Moving;
        InjectContacts();
    });

    public void Pen(string displayId, PointerPhase phase, int x, int y, int pressure, bool barrel, bool eraser) => Post(() =>
    {
        if (!EnsurePen() || ToPixel(displayId, x, y) is not { } p)
        {
            return;
        }

        var flags = phase switch
        {
            PointerPhase.Down => PointerFlagDown | PointerFlagInRange | PointerFlagInContact | PointerFlagFirstButton,
            PointerPhase.Move => PointerFlagUpdate | PointerFlagInRange | PointerFlagInContact | PointerFlagFirstButton,
            PointerPhase.Up => PointerFlagUp | PointerFlagInRange,
            PointerPhase.Cancel => PointerFlagUp | PointerFlagCanceled,
            _ => PointerFlagUpdate | PointerFlagInRange,
        };
        var penFlags = (barrel ? PenFlagBarrel : 0) | (eraser ? PenFlagEraser | PenFlagInverted : 0);
        var info = new PointerTypeInfo
        {
            Type = PtPen,
            Pen = new PointerPenInfo
            {
                PointerInfo = new PointerInfo
                {
                    PointerType = PtPen,
                    PointerId = 1,
                    PointerFlags = flags,
                    PixelLocation = p,
                },
                PenFlags = penFlags,
                PenMask = PenMaskPressure,
                Pressure = (uint)(phase is PointerPhase.Down or PointerPhase.Move ? Math.Clamp(pressure, 1, 1024) : 0),
            },
        };
        if (!InjectSyntheticPointerInput(_pen, [info], 1))
        {
            LastError = $"Pen injection failed ({Marshal.GetLastPInvokeError()}).";
        }
    });

    public bool Key(string code, bool down)
    {
        if (!KeyCodes.Table.TryGetValue(code, out var key))
        {
            return false;
        }

        Post(() =>
        {
            var input = new InputRecord { Type = InputKeyboard };
            if (key.Scan != 0)
            {
                input.Keyboard.Scan = key.Scan;
                input.Keyboard.Flags = KeyScanCode | (key.Extended ? KeyExtended : 0) | (down ? 0 : KeyUp);
            }
            else
            {
                input.Keyboard.Vk = key.VirtualKey;
                input.Keyboard.Flags = down ? 0 : KeyUp;
            }

            Send([input]);
        });
        return true;
    }

    public void Text(string text) => Post(() =>
    {
        var inputs = new List<InputRecord>(text.Length * 2);
        foreach (var c in text)
        {
            if (c is '\n' or '\r')
            {
                if (c == '\n')
                {
                    var enter = KeyCodes.Table["Enter"].Scan;
                    inputs.Add(Keyboard(0, enter, KeyScanCode));
                    inputs.Add(Keyboard(0, enter, KeyScanCode | KeyUp));
                }

                continue;
            }

            inputs.Add(Keyboard(0, c, KeyUnicode));
            inputs.Add(Keyboard(0, c, KeyUnicode | KeyUp));
        }

        if (inputs.Count > 0)
        {
            Send([.. inputs]);
        }
    });

    public void Dispose()
    {
        _queue.CompleteAdding();
        _thread.Join(TimeSpan.FromSeconds(2));
        _queue.Dispose();
    }

    private const uint Moving = PointerFlagUpdate | PointerFlagInRange | PointerFlagInContact;

    private static InputRecord Keyboard(ushort vk, ushort scan, uint flags) =>
        new() { Type = InputKeyboard, Keyboard = new KeyboardInput { Vk = vk, Scan = scan, Flags = flags } };

    private void Post(Action action)
    {
        // A flood of events from a misbehaving client is dropped, not queued without end.
        if (!_queue.IsAddingCompleted)
        {
            _queue.TryAdd(action);
        }
    }

    private void Run()
    {
        SetThreadDpiAwarenessContext(DpiAwarenessPerMonitorV2);
        try
        {
            while (!_queue.IsCompleted)
            {
                if (_queue.TryTake(out var action, _contacts.Count > 0 ? (int)TouchKeepAlive.TotalMilliseconds : Timeout.Infinite))
                {
                    try
                    {
                        action();
                    }
                    catch (Exception e)
                    {
                        LastError = e.Message;
                    }
                }

                if (_contacts.Count > 0 && DateTime.UtcNow - _lastTouch >= TouchKeepAlive)
                {
                    foreach (var contact in _contacts.Values)
                    {
                        contact.Flags = Moving;
                    }

                    InjectContacts();
                }
            }
        }
        catch (InvalidOperationException)
        {
            // Completed while waiting.
        }
        finally
        {
            if (_pen != IntPtr.Zero)
            {
                DestroySyntheticPointerDevice(_pen);
            }
        }
    }

    private void SendMouse(int dx, int dy, int data, uint flags) =>
        Send([new InputRecord { Type = InputMouse, Mouse = new MouseInput { Dx = dx, Dy = dy, MouseData = data, Flags = flags } }]);

    private void Send(InputRecord[] inputs)
    {
        if (SendInput((uint)inputs.Length, inputs, Marshal.SizeOf<InputRecord>()) != inputs.Length)
        {
            LastError = $"SendInput was blocked ({Marshal.GetLastPInvokeError()}); the target may run as administrator.";
        }
    }

    private bool EnsureTouch()
    {
        _touchReady ??= InitializeTouchInjection(MaxContacts, TouchFeedbackDefault);
        if (_touchReady == false)
        {
            LastError = "Touch injection is not available on this PC.";
        }

        return _touchReady.Value;
    }

    private bool EnsurePen()
    {
        if (_pen == IntPtr.Zero && !_penFailed)
        {
            _pen = CreateSyntheticPointerDevice(PtPen, 1, PointerFeedbackDefault);
            _penFailed = _pen == IntPtr.Zero;
            if (_penFailed)
            {
                LastError = "Pen injection needs Windows 10 version 1809 or later.";
            }
        }

        return !_penFailed;
    }

    private void InjectContacts()
    {
        var contacts = new PointerTouchInfo[_contacts.Count];
        var i = 0;
        foreach (var (id, c) in _contacts)
        {
            contacts[i++] = new PointerTouchInfo
            {
                PointerInfo = new PointerInfo
                {
                    PointerType = PtTouch,
                    PointerId = (uint)id,
                    // Windows picks the primary contact itself; setting the flag makes the call fail (87).
                    PointerFlags = c.Flags,
                    PixelLocation = new Point { X = c.X, Y = c.Y },
                },
                TouchMask = TouchMaskContactArea | TouchMaskPressure,
                Contact = new Rect { Left = c.X - 2, Top = c.Y - 2, Right = c.X + 2, Bottom = c.Y + 2 },
                Pressure = c.Pressure == 0 ? 512 : c.Pressure,
            };
        }

        if (contacts.Length > 0 && !InjectTouchInput((uint)contacts.Length, contacts))
        {
            LastError = $"Touch injection failed ({Marshal.GetLastPInvokeError()}).";
        }

        // Down and up are one-time; the next frame reports every contact as moving.
        foreach (var c in _contacts.Values)
        {
            c.Flags = Moving;
        }

        _lastTouch = DateTime.UtcNow;
    }

    /// <summary>Maps 0–65535 across the named display to desktop pixels; null when the display is gone.</summary>
    private Point? ToPixel(string displayId, int x, int y)
    {
        if (!_monitors.TryGetValue(displayId, out var rect) || DateTime.UtcNow - _monitorsRead > MonitorCacheAge)
        {
            _monitors = ReadMonitors();
            _monitorsRead = DateTime.UtcNow;
            if (!_monitors.TryGetValue(displayId, out rect))
            {
                return null;
            }
        }

        return new Point
        {
            X = rect.Left + (int)Math.Round(Math.Clamp(x, 0, 65535) * (rect.Right - rect.Left - 1) / 65535.0),
            Y = rect.Top + (int)Math.Round(Math.Clamp(y, 0, 65535) * (rect.Bottom - rect.Top - 1) / 65535.0),
        };
    }

    /// <summary>Monitor rectangles in real pixels by device name (\\.\DISPLAY1), the same names DXGI uses.</summary>
    internal static Dictionary<string, Rect> ReadMonitors()
    {
        var monitors = new Dictionary<string, Rect>(StringComparer.OrdinalIgnoreCase);
        var previous = SetThreadDpiAwarenessContext(DpiAwarenessPerMonitorV2);
        try
        {
            EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (monitor, _, _, _) =>
            {
                var info = new MonitorInfoEx { Size = Marshal.SizeOf<MonitorInfoEx>() };
                if (GetMonitorInfoW(monitor, ref info))
                {
                    monitors[info.Device] = info.Monitor;
                }

                return true;
            }, IntPtr.Zero);
        }
        finally
        {
            SetThreadDpiAwarenessContext(previous);
        }

        return monitors;
    }

    private sealed class Contact
    {
        public int X;
        public int Y;
        public uint Pressure;
        public uint Flags;
    }
}
