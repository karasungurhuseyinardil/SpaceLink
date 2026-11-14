using SpaceLink.Protocol;

namespace SpaceLink.Core.Input;

/// <summary>Where input of one session lands: the streamed display, and display pixels per stream pixel.</summary>
public readonly record struct InputTarget(string DisplayId, double Scale);

/// <summary>
/// Turns one session's InputEvent messages into injector calls. Checks
/// ranges, keeps track of what is held down (mouse buttons, keys, touch
/// contacts, the pen) and lets go of all of it in <see cref="ReleaseAll"/>,
/// so a client that disconnects mid-drag does not leave a button stuck.
/// Thread-safe: the receive loop and a permission change may call at once.
/// </summary>
public sealed class InputRouter(IInputInjector injector, Func<InputTarget?> target)
{
    public const int MaxCoordinate = 65535;
    public const int MaxPressure = 1024;
    public const int MaxTouchContacts = 10;
    public const int MaxTextLength = 256;
    private const int MaxDelta = 10_000;

    private static readonly int[] MouseBits = [InputButtons.Left, InputButtons.Right, InputButtons.Middle];

    private readonly Lock _gate = new();
    private readonly HashSet<string> _keys = [];
    private readonly HashSet<int> _touches = [];
    private int _buttons;
    private bool _penDown;
    private string? _touchDisplay;
    private string? _penDisplay;

    /// <summary>Events applied since the session started.</summary>
    public int Applied { get; private set; }

    /// <summary>Applies one event. False when it was out of range or not understood, and ignored.</summary>
    public bool Handle(InputEventMessage e)
    {
        lock (_gate)
        {
            var ok = e.Kind switch
            {
                InputKinds.Pointer => Pointer(e),
                InputKinds.Move => Move(e),
                InputKinds.Button => Button(e),
                InputKinds.Wheel => Wheel(e),
                InputKinds.Key => Key(e),
                InputKinds.Text => Text(e),
                _ => false,
            };
            if (ok)
            {
                Applied++;
            }

            return ok;
        }
    }

    /// <summary>Releases every button, key, contact and the pen still held.</summary>
    public void ReleaseAll()
    {
        lock (_gate)
        {
            foreach (var bit in MouseBits)
            {
                if ((_buttons & bit) != 0)
                {
                    injector.MouseButton(bit, false);
                }
            }

            _buttons = 0;
            foreach (var key in _keys)
            {
                injector.Key(key, false);
            }

            _keys.Clear();
            foreach (var id in _touches)
            {
                injector.Touch(_touchDisplay!, id, PointerPhase.Cancel, 0, 0, 0);
            }

            _touches.Clear();
            if (_penDown)
            {
                injector.Pen(_penDisplay!, PointerPhase.Cancel, 0, 0, 0, false, false);
                _penDown = false;
            }
        }
    }

    private static bool InRange(int x, int y) => x is >= 0 and <= MaxCoordinate && y is >= 0 and <= MaxCoordinate;

    private static PointerPhase? Phase(string action) => action switch
    {
        InputActions.Down => PointerPhase.Down,
        InputActions.Move => PointerPhase.Move,
        InputActions.Up => PointerPhase.Up,
        InputActions.Cancel => PointerPhase.Cancel,
        InputActions.Hover => PointerPhase.Hover,
        _ => null,
    };

    private bool Pointer(InputEventMessage e)
    {
        if (!InRange(e.X, e.Y) || target() is not { } t || Phase(e.Action) is not { } phase)
        {
            return false;
        }

        switch (e.Device)
        {
            case InputDevices.Mouse:
                injector.MouseMoveTo(t.DisplayId, e.X, e.Y);
                SetButtons(phase == PointerPhase.Cancel ? 0 : e.Buttons & (InputButtons.Left | InputButtons.Right | InputButtons.Middle));
                return true;

            case InputDevices.Touch:
                if (e.PointerId is < 0 or >= MaxTouchContacts)
                {
                    return false;
                }

                if (phase == PointerPhase.Down)
                {
                    if (!_touches.Add(e.PointerId))
                    {
                        phase = PointerPhase.Move; // A repeated down is a move.
                    }
                }
                else if (!_touches.Contains(e.PointerId) || phase == PointerPhase.Hover)
                {
                    return false;
                }
                else if (phase is PointerPhase.Up or PointerPhase.Cancel)
                {
                    _touches.Remove(e.PointerId);
                }

                _touchDisplay = t.DisplayId;
                injector.Touch(t.DisplayId, e.PointerId, phase, e.X, e.Y, Math.Clamp(e.Pressure, 0, MaxPressure));
                return true;

            case InputDevices.Pen:
                if (phase is PointerPhase.Move && !_penDown)
                {
                    phase = PointerPhase.Hover;
                }

                _penDown = phase is PointerPhase.Down or PointerPhase.Move;
                _penDisplay = t.DisplayId;
                injector.Pen(
                    t.DisplayId,
                    phase,
                    e.X,
                    e.Y,
                    Math.Clamp(e.Pressure, 0, MaxPressure),
                    (e.Buttons & InputButtons.Barrel) != 0,
                    (e.Buttons & InputButtons.Eraser) != 0);
                return true;

            default:
                return false;
        }
    }

    private bool Move(InputEventMessage e)
    {
        if (Math.Abs(e.DeltaX) > MaxDelta || Math.Abs(e.DeltaY) > MaxDelta || target() is not { } t)
        {
            return false;
        }

        var dx = (int)Math.Round(e.DeltaX * t.Scale);
        var dy = (int)Math.Round(e.DeltaY * t.Scale);
        if (dx != 0 || dy != 0)
        {
            injector.MouseMoveBy(dx, dy);
        }

        return true;
    }

    private bool Button(InputEventMessage e)
    {
        if (Array.IndexOf(MouseBits, e.Buttons) < 0 || e.Action is not (InputActions.Down or InputActions.Up))
        {
            return false;
        }

        SetButtons(e.Action == InputActions.Down ? _buttons | e.Buttons : _buttons & ~e.Buttons);
        return true;
    }

    private bool Wheel(InputEventMessage e)
    {
        if (Math.Abs(e.DeltaX) > MaxDelta || Math.Abs(e.DeltaY) > MaxDelta)
        {
            return false;
        }

        injector.MouseWheel(e.DeltaX, e.DeltaY);
        return true;
    }

    private bool Key(InputEventMessage e)
    {
        if (e.Code.Length is 0 or > 32 || e.Action is not (InputActions.Down or InputActions.Up))
        {
            return false;
        }

        var down = e.Action == InputActions.Down;
        if (!injector.Key(e.Code, down))
        {
            return false;
        }

        if (down)
        {
            _keys.Add(e.Code);
        }
        else
        {
            _keys.Remove(e.Code);
        }

        return true;
    }

    private bool Text(InputEventMessage e)
    {
        if (e.Text.Length is 0 or > MaxTextLength)
        {
            return false;
        }

        injector.Text(e.Text);
        return true;
    }

    private void SetButtons(int buttons)
    {
        foreach (var bit in MouseBits)
        {
            var was = (_buttons & bit) != 0;
            var now = (buttons & bit) != 0;
            if (was != now)
            {
                injector.MouseButton(bit, now);
            }
        }

        _buttons = buttons;
    }
}
