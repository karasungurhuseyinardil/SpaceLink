using SpaceLink.Core.Input;
using SpaceLink.Protocol;

namespace SpaceLink.Core.Tests;

public class InputRouterTests
{
    private readonly RecordingInjector _injector = new();
    private InputTarget? _target = new InputTarget("DISPLAY1", 1.5);

    private InputRouter Router() => new(_injector, () => _target);

    private static InputEventMessage Event(
        string kind,
        string device = "",
        string action = "",
        int pointerId = 0,
        int x = 0,
        int y = 0,
        int buttons = 0,
        int pressure = 0,
        int dx = 0,
        int dy = 0,
        string code = "",
        string text = "") => new(kind, device, action, pointerId, x, y, buttons, pressure, dx, dy, code, text);

    [Fact]
    public void Mouse_MovesThenPressesAndReleasesChangedButtonsOnly()
    {
        var router = Router();

        Assert.True(router.Handle(Event(InputKinds.Pointer, InputDevices.Mouse, InputActions.Move, x: 100, y: 200)));
        Assert.True(router.Handle(Event(InputKinds.Pointer, InputDevices.Mouse, InputActions.Down, x: 100, y: 200, buttons: InputButtons.Left)));
        Assert.True(router.Handle(Event(InputKinds.Pointer, InputDevices.Mouse, InputActions.Down, x: 100, y: 200, buttons: InputButtons.Left | InputButtons.Right)));
        Assert.True(router.Handle(Event(InputKinds.Pointer, InputDevices.Mouse, InputActions.Up, x: 100, y: 200, buttons: InputButtons.Right)));

        Assert.Equal(
            [
                "moveTo DISPLAY1 100,200", "moveTo DISPLAY1 100,200", "button 1 down",
                "moveTo DISPLAY1 100,200", "button 2 down", "moveTo DISPLAY1 100,200", "button 1 up",
            ],
            _injector.Calls);
    }

    [Theory]
    [InlineData(-1, 0)]
    [InlineData(0, 65536)]
    public void Pointer_OutsideTheRange_IsIgnored(int x, int y)
    {
        Assert.False(Router().Handle(Event(InputKinds.Pointer, InputDevices.Mouse, InputActions.Move, x: x, y: y)));
        Assert.Empty(_injector.Calls);
    }

    [Fact]
    public void Pointer_WithoutAStream_IsIgnored()
    {
        _target = null;
        Assert.False(Router().Handle(Event(InputKinds.Pointer, InputDevices.Mouse, InputActions.Move)));
        Assert.Empty(_injector.Calls);
    }

    [Fact]
    public void RelativeMove_IsScaledToDisplayPixels()
    {
        Assert.True(Router().Handle(Event(InputKinds.Move, dx: 10, dy: -4)));
        Assert.Equal(["moveBy 15,-6"], _injector.Calls);
    }

    [Fact]
    public void Touch_MoveOrUpOfAnUnknownContact_IsIgnored_AndTenContactsAtMost()
    {
        var router = Router();
        Assert.False(router.Handle(Event(InputKinds.Pointer, InputDevices.Touch, InputActions.Move, pointerId: 3)));
        Assert.False(router.Handle(Event(InputKinds.Pointer, InputDevices.Touch, InputActions.Down, pointerId: 10)));

        Assert.True(router.Handle(Event(InputKinds.Pointer, InputDevices.Touch, InputActions.Down, pointerId: 3, x: 5, y: 6, pressure: 2000)));
        Assert.True(router.Handle(Event(InputKinds.Pointer, InputDevices.Touch, InputActions.Up, pointerId: 3, x: 5, y: 6)));
        Assert.False(router.Handle(Event(InputKinds.Pointer, InputDevices.Touch, InputActions.Up, pointerId: 3)));

        Assert.Equal(["touch 3 Down 5,6 p1024", "touch 3 Up 5,6 p0"], _injector.Calls);
    }

    [Fact]
    public void Pen_MoveWhileNotTouching_IsHover()
    {
        var router = Router();
        router.Handle(Event(InputKinds.Pointer, InputDevices.Pen, InputActions.Move, x: 1, y: 2));
        router.Handle(Event(InputKinds.Pointer, InputDevices.Pen, InputActions.Down, x: 1, y: 2, pressure: 300, buttons: InputButtons.Barrel));
        router.Handle(Event(InputKinds.Pointer, InputDevices.Pen, InputActions.Move, x: 3, y: 4, pressure: 400));

        Assert.Equal(["pen Hover 1,2 p0 False", "pen Down 1,2 p300 True", "pen Move 3,4 p400 False"], _injector.Calls);
    }

    [Fact]
    public void ReleaseAll_LetsGoOfEverythingHeld()
    {
        var router = Router();
        router.Handle(Event(InputKinds.Button, action: InputActions.Down, buttons: InputButtons.Left));
        router.Handle(Event(InputKinds.Key, action: InputActions.Down, code: "ShiftLeft"));
        router.Handle(Event(InputKinds.Pointer, InputDevices.Touch, InputActions.Down, pointerId: 0));
        router.Handle(Event(InputKinds.Pointer, InputDevices.Pen, InputActions.Down));
        _injector.Calls.Clear();

        router.ReleaseAll();
        router.ReleaseAll(); // Nothing left the second time.

        Assert.Equal(["button 1 up", "key ShiftLeft up", "touch 0 Cancel 0,0 p0", "pen Cancel 0,0 p0 False"], _injector.Calls);
    }

    [Fact]
    public void Keys_TextAndWheel_AreValidated()
    {
        var router = Router();
        Assert.True(router.Handle(Event(InputKinds.Key, action: InputActions.Down, code: "KeyA")));
        Assert.False(router.Handle(Event(InputKinds.Key, action: InputActions.Down, code: "NoSuchKey")));
        Assert.False(router.Handle(Event(InputKinds.Key, action: "press", code: "KeyA")));
        Assert.True(router.Handle(Event(InputKinds.Text, text: "ğ")));
        Assert.False(router.Handle(Event(InputKinds.Text, text: new string('a', InputRouter.MaxTextLength + 1))));
        Assert.True(router.Handle(Event(InputKinds.Wheel, dy: 120)));
        Assert.False(router.Handle(Event(InputKinds.Wheel, dy: 1_000_000)));
        Assert.False(router.Handle(Event("teleport")));
        Assert.Equal(["key KeyA down", "text ğ", "wheel 0,120"], _injector.Calls);
        Assert.Equal(3, router.Applied);
    }
}

/// <summary>Records injector calls as short strings.</summary>
internal sealed class RecordingInjector : IInputInjector
{
    public List<string> Calls { get; } = [];

    public void MouseMoveTo(string displayId, int x, int y) => Add($"moveTo {displayId} {x},{y}");

    public void MouseMoveBy(int dx, int dy) => Add($"moveBy {dx},{dy}");

    public void MouseButton(int button, bool down) => Add($"button {button} {(down ? "down" : "up")}");

    public void MouseWheel(int deltaX, int deltaY) => Add($"wheel {deltaX},{deltaY}");

    public void Touch(string displayId, int contactId, PointerPhase phase, int x, int y, int pressure) =>
        Add($"touch {contactId} {phase} {x},{y} p{pressure}");

    public void Pen(string displayId, PointerPhase phase, int x, int y, int pressure, bool barrel, bool eraser) =>
        Add($"pen {phase} {x},{y} p{pressure} {barrel}");

    public bool Key(string code, bool down)
    {
        if (code == "NoSuchKey")
        {
            return false;
        }

        Add($"key {code} {(down ? "down" : "up")}");
        return true;
    }

    public void Text(string text) => Add($"text {text}");

    public void Dispose()
    {
    }

    public string[] Snapshot()
    {
        lock (Calls)
        {
            return [.. Calls];
        }
    }

    private void Add(string call)
    {
        lock (Calls)
        {
            Calls.Add(call);
        }
    }
}
