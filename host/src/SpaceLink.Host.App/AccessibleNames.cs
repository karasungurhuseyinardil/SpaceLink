using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Media;

namespace SpaceLink.Host.App;

/// <summary>
/// Gives buttons, switches and check boxes a name for screen readers and UI
/// Automation. Most of them show an icon glyph and a label inside a panel,
/// from which WPF derives no name at all. The name is the visible label
/// (icons skipped); in a row that stands for a device, the device's name is
/// added, so "Forget" and "Control" can be told apart from row to row.
/// </summary>
public static class AccessibleNames
{
    public static void Register()
    {
        // Loaded reaches only elements with a Loaded handler of their own (WPF skips the
        // rest); SizeChanged reaches every element when it is first laid out.
        EventManager.RegisterClassHandler(typeof(ButtonBase), FrameworkElement.SizeChangedEvent, new SizeChangedEventHandler(OnSizeChanged));
        Loc.Changed += () => Application.Current?.Dispatcher.BeginInvoke(RefreshAll);
    }

    private static void OnSizeChanged(object sender, SizeChangedEventArgs e)
    {
        if (sender is ButtonBase button && !(bool)button.GetValue(AssignedProperty))
        {
            Apply(button);
        }
    }

    private static readonly DependencyProperty AssignedProperty =
        DependencyProperty.RegisterAttached("Assigned", typeof(bool), typeof(AccessibleNames));

    private static void Apply(ButtonBase button)
    {
        var device = button.DataContext switch
        {
            TrustedRow row => row.Name,
            PendingRow row => row.Name,
            ClientRow row => row.Name,
            _ => null,
        };
        var assigned = (bool)button.GetValue(AssignedProperty);
        if (!assigned && device is null && !string.IsNullOrEmpty(AutomationProperties.GetName(button)))
        {
            return; // named in XAML (window buttons, settings switches): left as it is
        }

        // The visible label; for a switch, the label beside it.
        var label = VisibleText(button);
        if (string.IsNullOrEmpty(label) && VisualTreeHelper.GetParent(button) is Panel panel)
        {
            label = string.Join(" ", panel.Children.OfType<TextBlock>().Where(t => !IsIcon(t)).Select(t => t.Text)).Trim();
        }

        if (string.IsNullOrEmpty(label))
        {
            return;
        }

        AutomationProperties.SetName(button, device is null ? label : $"{label}: {device}");
        button.SetValue(AssignedProperty, true);
    }

    private static bool IsIcon(TextBlock text) =>
        Application.Current?.TryFindResource("IconFont") is FontFamily icons && text.FontFamily.Equals(icons);

    /// <summary>Text of the TextBlocks inside, without icon glyphs.</summary>
    private static string VisibleText(DependencyObject root)
    {
        var parts = new List<string>();
        Collect(root, parts);
        return string.Join(" ", parts).Trim();
    }

    private static void Collect(DependencyObject node, List<string> parts)
    {
        if (node is TextBlock text)
        {
            if (!IsIcon(text) && !string.IsNullOrWhiteSpace(text.Text) && text.IsVisible)
            {
                parts.Add(text.Text);
            }

            return;
        }

        for (var i = 0; i < VisualTreeHelper.GetChildrenCount(node); i++)
        {
            Collect(VisualTreeHelper.GetChild(node, i), parts);
        }
    }

    /// <summary>After a language switch the labels change; so do the names.</summary>
    private static void RefreshAll()
    {
        foreach (Window window in Application.Current.Windows)
        {
            Refresh(window);
        }
    }

    private static void Refresh(DependencyObject node)
    {
        if (node is ButtonBase button && (bool)button.GetValue(AssignedProperty))
        {
            Apply(button);
        }

        for (var i = 0; i < VisualTreeHelper.GetChildrenCount(node); i++)
        {
            Refresh(VisualTreeHelper.GetChild(node, i));
        }
    }
}
