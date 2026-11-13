using System.Globalization;
using System.Windows;

namespace SpaceLink.Host.App;

/// <summary>
/// UI language. Strings live in Strings/Strings.&lt;lang&gt;.xaml; XAML reads them
/// with DynamicResource so a language switch applies at once, and code reads
/// them through <see cref="Get"/> and <see cref="Format"/>.
/// </summary>
public static class Loc
{
    public static readonly IReadOnlyList<string> Languages = ["tr", "en"];

    private static ResourceDictionary? _strings;

    public static string Language { get; private set; } = "en";

    /// <summary>Raised after the language changed, for text built in code.</summary>
    public static event Action? Changed;

    /// <summary>Turkish when Windows is in Turkish, otherwise English.</summary>
    public static string SystemLanguage =>
        CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "tr" ? "tr" : "en";

    public static void Set(string language)
    {
        if (!Languages.Contains(language))
        {
            throw new ArgumentOutOfRangeException(nameof(language), language, "Unsupported language.");
        }

        var strings = new ResourceDictionary { Source = new Uri($"Strings/Strings.{language}.xaml", UriKind.Relative) };
        var merged = Application.Current.Resources.MergedDictionaries;
        if (_strings is not null)
        {
            merged.Remove(_strings);
        }

        merged.Add(strings);
        _strings = strings;
        Language = language;
        Changed?.Invoke();
    }

    public static string Get(string key) => Application.Current.TryFindResource(key) as string ?? key;

    public static string Format(string key, params object?[] args) =>
        string.Format(CultureInfo.CurrentCulture, Get(key), args);
}
