using Avalonia;
using Avalonia.Controls;
using Avalonia.Media;
namespace Nexus;

/// <summary>A theme as the core worked it out: colours that can be read on this ground, corners, type. Drawn, never decided, here.</summary>
sealed class Look(J j)
{
    public readonly J J = j;
    public string Id => J.Text("id"); public string Name => J.Text("name"); public string Chosen => J.Text("chosen"); public bool Dark => J.Flag("dark");
    public static Color Hex(string? s, string d = "#808080") => Color.TryParse(string.IsNullOrEmpty(s) ? d : s, out var c) ? c : Color.Parse(d);
    public static IBrush Brush(string? s, string d = "#808080") => new SolidColorBrush(Hex(s, d));
    /// <summary>What of a ring or bar is not filled yet: its own color, strong enough to be seen on white and on black.</summary>
    public const double Track = .34;
    public static IBrush Fade(IBrush b, double a) => new SolidColorBrush(((ISolidColorBrush)b).Color, a);
    public static Color Mix(Color a, Color b, double t) => Color.FromRgb((byte)(a.R + (b.R - a.R) * t), (byte)(a.G + (b.G - a.G) * t), (byte)(a.B + (b.B - a.B) * t));
    public readonly IBrush Ground = Brush(j.Text("ground"), "#f2f2ef"), Panel = Brush(j.Text("panel"), "#ffffff"), Raised = Brush(j.Text("raised"), "#ecebe7"), Ink = Brush(j.Text("ink"), "#191a1d"), Quiet = Brush(j.Text("quiet"), "#5c5f66"), Line = Brush(j.Text("line"), "#e0dfda"),
        Accent = Brush(j.Text("accent"), "#5550d6"), OnAccent = Brush(j.Text("onAccent"), "#ffffff"), Danger = Brush(j.Text("danger"), "#b42f26"), Warning = Brush(j.Text("warning"), "#8f5300"), Positive = Brush(j.Text("positive"), "#146c47"), Side = Brush(j.Text("side"), "#eae9e5"), SideInk = Brush(j.Text("sideInk"), "#474a52");
    public CornerRadius Corner => new(J.Num("corner", 8)); public CornerRadius Control => new(J.Num("control", 6)); /// <summary>Controls are round in every theme but the square ones.</summary>
    public CornerRadius Pill => J.Num("control", 6) == 0 ? default : new(16);
    public double Border => J.Num("border"); public double Hard => J.Num("hardShadow"); public string Panels => J.Text("panels"); public string Titles => J.Text("titles"); public string Selection => J.Text("selection");
    public double Scale => J.Num("scale", 1); public double Space => J.Num("space", 1); public J? Back => J.Obj("back"); public J? Art => J.Obj("art");
    public FontFamily Font => Family(J.Text("font")); public FontFamily HeadFont => Family(J.Text("headingFont")); public FontWeight Head => (FontWeight)Math.Clamp(J.Int("heading", 700), 300, 900); public FontWeight Body => (FontWeight)Math.Clamp(J.Int("body", 400), 300, 600);
    // Windows' own families; what follows them is for a look on another system.
    static readonly Dictionary<string, FontFamily> families = new()
    {
        ["system"] = new("Segoe UI Variable Text, Segoe UI, .AppleSystemUIFont, Inter"), ["serif"] = new("Cambria, Georgia, Times New Roman"), ["editorial"] = new("Constantia, Palatino Linotype, Palatino, Georgia"), ["mono"] = new("Cascadia Mono, Consolas, Menlo"), ["geneva"] = new("Tahoma, Verdana, Geneva"),
        ["typewriter"] = new("Courier New, Courier"), ["rounded"] = new("Segoe UI Variable Display, Segoe UI, Arial Rounded MT Bold"), ["geometric"] = new("Century Gothic, Bahnschrift, Futura, Avenir Next"), ["grotesk"] = new("Bahnschrift, Arial, Helvetica Neue"), ["humanist"] = new("Candara, Trebuchet MS, Optima"),
        // The ones Nexus brings (Artwork/type.py).
        ["pixel"] = Own("Pixel"), ["display"] = Own("Display"), ["tech"] = Own("Tech"), ["soft"] = Own("Soft"), ["story"] = Own("Story")
    };
    static FontFamily Own(string n) => new("avares://Nexus/Assets/Type#Nexus " + n);
    public static FontFamily Display => families["display"];
    static FontFamily Family(string n) => families.TryGetValue(n, out var f) ? f : families["system"];
    public string Title(string s) => Titles switch { "uppercase" => s.ToUpper(), "command" => "> " + s, _ => s };

    /// <summary>The controls that come with the framework (fields, switches, menus) in this theme's colours.</summary>
    public void Dress(Application app)
    {
        app.RequestedThemeVariant = Dark ? Avalonia.Styling.ThemeVariant.Dark : Avalonia.Styling.ThemeVariant.Light;
        var r = app.Resources; void Put(IBrush b, params string[] keys) { foreach (var k in keys) r[k] = b; }
        foreach (var k in new[] { "SystemAccentColor", "SystemAccentColorDark1", "SystemAccentColorDark2", "SystemAccentColorDark3", "SystemAccentColorLight1", "SystemAccentColorLight2", "SystemAccentColorLight3" }) r[k] = ((ISolidColorBrush)Accent).Color;
        r["ControlCornerRadius"] = Pill; r["OverlayCornerRadius"] = Control; r["ContentControlThemeFontFamily"] = Font; r["ControlContentThemeFontSize"] = 14 * Scale;
        Put(Ink, "TextControlForeground", "TextControlForegroundPointerOver", "TextControlForegroundFocused", "ComboBoxForeground", "ComboBoxItemForeground", "ComboBoxItemForegroundPointerOver", "ComboBoxItemForegroundSelected", "ComboBoxItemForegroundSelectedPointerOver", "ComboBoxDropDownGlyphForeground", "MenuFlyoutItemForeground", "MenuFlyoutItemForegroundPointerOver", "MenuFlyoutItemForegroundPressed", "ToolTipForeground", "ToggleSwitchContentForeground",
            "DatePickerButtonForeground", "DatePickerButtonForegroundPointerOver", "DatePickerButtonForegroundPressed", "TimePickerButtonForeground", "TimePickerButtonForegroundPointerOver", "TimePickerButtonForegroundPressed", "CalendarViewForeground", "CalendarViewNavigationButtonForeground", "CalendarDatePickerForeground");
        Put(Quiet, "TextControlPlaceholderForeground", "TextControlPlaceholderForegroundPointerOver", "TextControlPlaceholderForegroundFocused", "ToggleSwitchStrokeOff", "ToggleSwitchKnobFillOff", "ToggleSwitchStrokeOffPointerOver", "ToggleSwitchKnobFillOffPointerOver");
        Put(Raised, "TextControlBackground", "TextControlBackgroundPointerOver", "ComboBoxBackground", "ComboBoxBackgroundPointerOver", "ComboBoxBackgroundPressed", "ComboBoxItemBackgroundPointerOver", "ComboBoxItemBackgroundSelected", "ComboBoxItemBackgroundSelectedPointerOver", "MenuFlyoutItemBackgroundPointerOver", "MenuFlyoutItemBackgroundPressed", "DatePickerButtonBackground", "DatePickerButtonBackgroundPointerOver", "TimePickerButtonBackground", "TimePickerButtonBackgroundPointerOver", "SliderTrackFill", "SliderTrackFillPointerOver");
        Put(Panel, "TextControlBackgroundFocused", "ComboBoxDropDownBackground", "MenuFlyoutPresenterBackground", "ToolTipBackground", "DatePickerFlyoutPresenterBackground", "TimePickerFlyoutPresenterBackground", "CalendarViewBackground", "FlyoutPresenterBackground");
        Put(Line, "TextControlBorderBrush", "TextControlBorderBrushPointerOver", "ComboBoxBorderBrush", "ComboBoxBorderBrushPointerOver", "ComboBoxDropDownBorderBrush", "MenuFlyoutPresenterBorderBrush", "ToolTipBorderBrush", "DatePickerButtonBorderBrush", "TimePickerButtonBorderBrush", "MenuFlyoutSeparatorBackground", "FlyoutBorderThemeBrush");
        Put(Accent, "TextControlBorderBrushFocused", "ToggleSwitchFillOn", "ToggleSwitchFillOnPointerOver", "ToggleSwitchFillOnPressed", "SliderTrackValueFill", "SliderTrackValueFillPointerOver", "SliderThumbBackground", "SliderThumbBackgroundPointerOver", "SliderThumbBackgroundPressed", "TextControlSelectionHighlightColor");
        Put(OnAccent, "ToggleSwitchKnobFillOn", "ToggleSwitchKnobFillOnPointerOver", "ToggleSwitchKnobFillOnPressed"); Put(Brushes.Transparent, "ToggleSwitchFillOff", "ToggleSwitchFillOffPointerOver", "ToggleSwitchFillOffPressed");
    }
}
