namespace SpaceLink.Core.Input;

/// <summary>Stage of a touch contact or pen stroke.</summary>
public enum PointerPhase
{
    Down,
    Move,
    Up,
    Cancel,

    /// <summary>Pen in range but not touching.</summary>
    Hover,
}

/// <summary>
/// Puts input into the host's desktop. The Windows implementation is
/// SpaceLink.Windows/Input/WindowsInputInjector.cs. Positions are 0–65535
/// across the display named by <c>displayId</c>; the implementation maps them
/// to that display's pixels. Calls may be queued; they must not block.
/// </summary>
public interface IInputInjector : IDisposable
{
    void MouseMoveTo(string displayId, int x, int y);

    /// <summary>Moves the pointer by display pixels.</summary>
    void MouseMoveBy(int dx, int dy);

    /// <param name="button">One of the <see cref="SpaceLink.Protocol.InputButtons"/> mouse bits.</param>
    void MouseButton(int button, bool down);

    /// <summary>Scrolls at the pointer. 120 per notch; positive is down and right.</summary>
    void MouseWheel(int deltaX, int deltaY);

    /// <summary>One touch contact. <paramref name="contactId"/> is 0–9; pressure 0–1024.</summary>
    void Touch(string displayId, int contactId, PointerPhase phase, int x, int y, int pressure);

    /// <summary>The pen. Pressure 0–1024.</summary>
    void Pen(string displayId, PointerPhase phase, int x, int y, int pressure, bool barrel, bool eraser);

    /// <summary>A physical key by W3C KeyboardEvent.code. False when the code is not known.</summary>
    bool Key(string code, bool down);

    /// <summary>Types text, independent of the host's keyboard layout.</summary>
    void Text(string text);
}
