namespace SpaceLink.Windows.Input;

/// <summary>
/// W3C KeyboardEvent.code values to PC keyboard scan codes (set 1). Scan
/// codes name a physical key, so the host's own keyboard layout decides the
/// character, as it would for a keyboard plugged into the host. Keys without
/// a plain scan code (Pause, media keys) use a virtual-key code instead.
/// </summary>
internal static class KeyCodes
{
    /// <summary>Scan code, whether it has the E0 prefix, or a virtual key when Scan is 0.</summary>
    public readonly record struct Key(ushort Scan, bool Extended, ushort VirtualKey = 0);

    public static IReadOnlyDictionary<string, Key> Table { get; } = Build();

    private static Dictionary<string, Key> Build()
    {
        var t = new Dictionary<string, Key>(StringComparer.Ordinal);
        void S(string code, ushort scan, bool extended = false) => t[code] = new Key(scan, extended);
        void V(string code, ushort vk) => t[code] = new Key(0, false, vk);

        S("Escape", 0x01);
        for (var i = 1; i <= 9; i++)
        {
            S($"Digit{i}", (ushort)(0x01 + i));
        }

        S("Digit0", 0x0B);
        S("Minus", 0x0C);
        S("Equal", 0x0D);
        S("Backspace", 0x0E);
        S("Tab", 0x0F);
        var rows = new[] { ("QWERTYUIOP", 0x10), ("ASDFGHJKL", 0x1E), ("ZXCVBNM", 0x2C) };
        foreach (var (letters, start) in rows)
        {
            for (var i = 0; i < letters.Length; i++)
            {
                S($"Key{letters[i]}", (ushort)(start + i));
            }
        }

        S("BracketLeft", 0x1A);
        S("BracketRight", 0x1B);
        S("Enter", 0x1C);
        S("ControlLeft", 0x1D);
        S("Semicolon", 0x27);
        S("Quote", 0x28);
        S("Backquote", 0x29);
        S("ShiftLeft", 0x2A);
        S("Backslash", 0x2B);
        S("Comma", 0x33);
        S("Period", 0x34);
        S("Slash", 0x35);
        S("ShiftRight", 0x36);
        S("NumpadMultiply", 0x37);
        S("AltLeft", 0x38);
        S("Space", 0x39);
        S("CapsLock", 0x3A);
        for (var i = 1; i <= 10; i++)
        {
            S($"F{i}", (ushort)(0x3A + i));
        }

        S("NumLock", 0x45);
        S("ScrollLock", 0x46);
        S("Numpad7", 0x47);
        S("Numpad8", 0x48);
        S("Numpad9", 0x49);
        S("NumpadSubtract", 0x4A);
        S("Numpad4", 0x4B);
        S("Numpad5", 0x4C);
        S("Numpad6", 0x4D);
        S("NumpadAdd", 0x4E);
        S("Numpad1", 0x4F);
        S("Numpad2", 0x50);
        S("Numpad3", 0x51);
        S("Numpad0", 0x52);
        S("NumpadDecimal", 0x53);
        S("IntlBackslash", 0x56);
        S("F11", 0x57);
        S("F12", 0x58);
        S("NumpadEnter", 0x1C, true);
        S("ControlRight", 0x1D, true);
        S("NumpadDivide", 0x35, true);
        S("PrintScreen", 0x37, true);
        S("AltRight", 0x38, true);
        S("Home", 0x47, true);
        S("ArrowUp", 0x48, true);
        S("PageUp", 0x49, true);
        S("ArrowLeft", 0x4B, true);
        S("ArrowRight", 0x4D, true);
        S("End", 0x4F, true);
        S("ArrowDown", 0x50, true);
        S("PageDown", 0x51, true);
        S("Insert", 0x52, true);
        S("Delete", 0x53, true);
        S("MetaLeft", 0x5B, true);
        S("MetaRight", 0x5C, true);
        S("ContextMenu", 0x5D, true);

        V("Pause", 0x13);
        V("AudioVolumeMute", 0xAD);
        V("AudioVolumeDown", 0xAE);
        V("AudioVolumeUp", 0xAF);
        V("MediaTrackNext", 0xB0);
        V("MediaTrackPrevious", 0xB1);
        V("MediaStop", 0xB2);
        V("MediaPlayPause", 0xB3);
        return t;
    }
}
