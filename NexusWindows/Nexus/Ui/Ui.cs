using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Controls.Presenters;
using Avalonia.Controls.Primitives;
using Avalonia.Controls.Templates;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Styling;
namespace Nexus;

/// <summary>Everything that can be pressed: quiet at rest, lit under the pointer, with a plain frame when reached by the keyboard. A real button to a screen reader.</summary>
class Tap : Button
{
    public IBrush Rest = Brushes.Transparent, Lit = Brushes.Transparent; public event Action? Hovered;
    static readonly ControlTheme look = new(typeof(Tap)) { Setters = { new Setter(TemplateProperty, new FuncControlTemplate<Tap>((b, _) => new Border { Name = "frame", [!Border.BackgroundProperty] = b[!BackgroundProperty], [!Border.CornerRadiusProperty] = b[!CornerRadiusProperty], [!Border.BorderBrushProperty] = b[!BorderBrushProperty], [!Border.BorderThicknessProperty] = b[!BorderThicknessProperty],
        Child = new ContentPresenter { [!ContentPresenter.ContentProperty] = b[!ContentProperty], [!Layoutable.MarginProperty] = b[!PaddingProperty], [!ContentPresenter.HorizontalContentAlignmentProperty] = b[!HorizontalContentAlignmentProperty], [!ContentPresenter.VerticalContentAlignmentProperty] = b[!VerticalContentAlignmentProperty] } })) } };
    public Tap(Look l, Control content, Action go, string? name = null)
    {
        Theme = look; Content = content; HorizontalContentAlignment = HorizontalAlignment.Stretch; VerticalContentAlignment = VerticalAlignment.Center; Background = Rest; Cursor = new Cursor(StandardCursorType.Hand); CornerRadius = l.Control; Focusable = true;
        Lit = Look.Fade(l.Ink, .06); Click += (_, e) => { e.Handled = true; go(); }; if (name != null) AutomationProperties.SetName(this, name);
        FocusAdorner = new FuncTemplate<Control>(() => new Border { BorderBrush = l.Accent, BorderThickness = new Thickness(2), CornerRadius = CornerRadius, Margin = new Thickness(-1) });
    }
    public Tap With(IBrush rest, IBrush lit) { Rest = rest; Lit = lit; Background = rest; return this; }
    protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs e) { base.OnPropertyChanged(e); if (e.Property == IsPointerOverProperty || e.Property == IsPressedProperty) { Background = IsPointerOver ? Lit : Rest; Opacity = IsPressed ? .8 : 1; Hovered?.Invoke(); } }
}

/// <summary>The few pieces every page is made of.</summary>
static class Ui
{
    public static Look L => Shell.Look;
    public static TextBlock Text(string s, double size = 14, IBrush? ink = null, FontWeight? weight = null, bool wrap = false, bool head = false, int lines = 0) => new()
    {
        Text = s, FontSize = size * L.Scale, Foreground = ink ?? L.Ink, FontFamily = head ? L.HeadFont : L.Font, FontWeight = weight ?? (head ? L.Head : L.Body), TextWrapping = wrap ? TextWrapping.Wrap : TextWrapping.NoWrap, TextTrimming = wrap && lines == 0 ? TextTrimming.None : TextTrimming.CharacterEllipsis, MaxLines = lines, VerticalAlignment = VerticalAlignment.Center
    };
    public static TextBlock Small(string s, IBrush? ink = null, bool wrap = false) => Text(s, 12, ink ?? L.Quiet, null, wrap);
    public static StackPanel Down(double gap, params Control?[] all) => Fill(new StackPanel { Spacing = gap }, all);
    public static StackPanel Across(double gap, params Control?[] all) => Fill(new StackPanel { Spacing = gap, Orientation = Orientation.Horizontal }, all);
    static StackPanel Fill(StackPanel p, Control?[] all) { foreach (var c in all) if (c != null) p.Children.Add(c); return p; }
    /// <summary>Columns: "Auto,*,Auto".</summary>
    public static Grid Cols(string cols, params Control?[] all) { var g = new Grid { ColumnDefinitions = new ColumnDefinitions(cols) }; for (var i = 0; i < all.Length; i++) if (all[i] is { } c) { Grid.SetColumn(c, i); g.Children.Add(c); } return g; }
    public static T At<T>(this T c, double l = 0, double t = 0, double r = 0, double b = 0) where T : Layoutable { c.Margin = new Thickness(l, t, r, b); return c; }
    public static T Named<T>(this T c, string name) where T : Control { AutomationProperties.SetName(c, name); return c; }
    public static T Tip<T>(this T c, string? tip) where T : Control { if (tip != null) ToolTip.SetTip(c, tip); return c; }

    public static Tap Icon(Ic i, string name, Action go, IBrush? ink = null, double size = 18, string? keys = null)
    {
        var b = new Tap(L, new Border { Width = 34, Height = 34, Child = new Border { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, Child = i.Draw(size, ink ?? L.Ink) } }, go, name) { VerticalAlignment = VerticalAlignment.Center, CornerRadius = L.Pill };
        if (ink == Brushes.White) b.With(Look.Fade(Brushes.Black, .35), Look.Fade(Brushes.Black, .6)); return b.Tip(keys == null ? name : $"{name} ({keys})");
    }
    public static Tap Button(string text, Action go, bool strong = false, Ic? icon = null, IBrush? ink = null)
    {
        var c = ink ?? (strong ? L.OnAccent : L.Ink); var b = new Tap(L, Across(8, icon?.Draw(16, c), Text(text, 13, c, strong ? FontWeight.SemiBold : FontWeight.Medium)), go, text) { Padding = new Thickness(14, 0), MinHeight = 32, CornerRadius = L.Pill, HorizontalAlignment = HorizontalAlignment.Left };
        return strong ? b.With(L.Accent, Look.Brush(Look.Mix(((ISolidColorBrush)L.Accent).Color, ((ISolidColorBrush)L.Ink).Color, .14).ToString())) : b.With(L.Raised, Look.Brush(Look.Mix(((ISolidColorBrush)L.Raised).Color, ((ISolidColorBrush)L.Ink).Color, .08).ToString()));
    }
    public static Control Head(string s, int? count = null, bool danger = false) => Across(8, Text(L.Title(s), 15, danger ? L.Danger : null, head: true).Role(), count == null ? null : Text($"{count}", 13, L.Quiet)).At(0, 22, 0, 8);
    public static TextBlock Role(this TextBlock t) { AutomationProperties.SetHeadingLevel(t, 2); return t; }

    /// <summary>A surface in the manner of the theme: a card, a ruled sheet, a window with an edge.</summary>
    public static Border Panel(Control child, Thickness? pad = null)
    {
        var b = new Border { Background = L.Panel, CornerRadius = L.Panels == "rule" ? default : L.Corner, Padding = pad ?? new Thickness(6), Child = child, ClipToBounds = false };
        if (L.Panels == "rule") { b.BorderBrush = L.Ink; b.BorderThickness = new Thickness(0, 1.5, 0, 0); }
        else if (L.Panels == "window" || L.Hard > 0) { b.BorderBrush = L.Ink; b.BorderThickness = new Thickness(Math.Max(1, Math.Min(L.Border, 3))); }
        else if (L.Border > 0) { b.BorderBrush = L.Line; b.BorderThickness = new Thickness(1); }
        if (L.Hard > 0) b.BoxShadow = new BoxShadows(new BoxShadow { OffsetX = L.Hard, OffsetY = L.Hard, Color = ((ISolidColorBrush)L.Ink).Color }); else if (L.J.Num("shadow") is > 0 and var s) b.BoxShadow = new BoxShadows(new BoxShadow { OffsetY = 2, Blur = 6 + s * 2, Color = Color.FromArgb(28, 0, 0, 0) });
        return b;
    }
    static Control Middle(Control c) { c.VerticalAlignment = VerticalAlignment.Center; return c; }
    /// <summary>A line of a list that leads somewhere or holds one control.</summary>
    public static Control Row(string title, string? sub = null, Ic? icon = null, Action? go = null, Control? end = null, IBrush? ink = null, IBrush? tint = null)
    {
        var g = Cols("Auto,*,Auto", icon == null ? null : new Border { Margin = new Thickness(2, 0, 12, 0), Child = icon.Draw(18, tint ?? ink ?? L.Quiet), VerticalAlignment = VerticalAlignment.Center }, Middle(Down(1, Text(title, 14, ink), string.IsNullOrEmpty(sub) ? null : Small(sub))), end); g.MinHeight = 28;
        if (end != null) end.Margin = new Thickness(12, 0, 0, 0);
        return go == null ? new Border { Padding = new Thickness(10, 6), Child = g } : new Tap(L, g, go, sub == null ? title : $"{title}, {sub}") { Padding = new Thickness(10, 6) };
    }
    public static Control Switch(string title, bool on, Action<bool> set, string? sub = null) { var s = new ToggleSwitch { IsChecked = on, OnContent = null, OffContent = null, MinWidth = 0 }.Named(title); s.IsCheckedChanged += (_, _) => set(s.IsChecked == true); return Row(title, sub, end: s); }
    public static Control Chips(IEnumerable<(string Id, string Name)> all, string now, Action<string> pick)
    {
        var w = new WrapPanel { Orientation = Orientation.Horizontal };
        foreach (var (id, name) in all) { var on = id == now; var b = new Tap(L, Text(name, 13, on ? L.OnAccent : L.Ink, on ? FontWeight.SemiBold : null), () => pick(id), name) { Padding = new Thickness(12, 0), MinHeight = 30, CornerRadius = L.Pill, Margin = new Thickness(0, 0, 6, 6) }; if (on) b.With(L.Accent, L.Accent); else b.With(L.Raised, Look.Fade(L.Ink, .11)); AutomationProperties.SetItemStatus(b, on ? "selected" : ""); w.Children.Add(b); }
        return w;
    }
    /// <summary>A few choices of which one is on: a trough, and the chosen one raised in it. Many go to `Chips`.</summary>
    public static Control Tabs(IEnumerable<(string Id, string Name)> all, string now, Action<string> pick, IReadOnlyDictionary<string, Ic>? icons = null)
    {
        var s = Across(2); foreach (var (id, name) in all)
        {
            var on = id == now; var ink = on ? L.Ink : L.Quiet; var b = new Tap(L, icons != null && icons.TryGetValue(id, out var i) ? i.Draw(16, ink).Centre(true) : Text(name, 13, ink, FontWeight.Medium), () => { if (!on) pick(id); }, name) { Padding = new Thickness(icons == null ? 13 : 9, 0), MinHeight = 26, CornerRadius = L.Pill }; if (icons != null) b.Tip(name);
            if (on) { var c = L.Dark ? L.Line : L.Panel; b.With(c, c); if (!L.Dark) b.BorderBrush = Look.Fade(L.Ink, .08); } AutomationProperties.SetItemStatus(b, on ? "selected" : ""); s.Children.Add(b);
        }
        return new ScrollViewer { HorizontalScrollBarVisibility = ScrollBarVisibility.Hidden, VerticalScrollBarVisibility = ScrollBarVisibility.Disabled, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Center, Content = new Border { Background = L.Raised, CornerRadius = L.Pill, Padding = new Thickness(3), Child = s } };
    }
    public static Control Nothing(string title, string? sub = null) => Down(4, Text(title, 17, head: true).Centre(), sub == null ? null : Text(sub, 14, L.Quiet, wrap: true).Centre()).At(24, 64, 24, 24);
    public static T Centre<T>(this T c, bool both = false) where T : Layoutable { c.HorizontalAlignment = HorizontalAlignment.Center; if (both) c.VerticalAlignment = VerticalAlignment.Center; if (c is TextBlock t) t.TextAlignment = TextAlignment.Center; return c; }

    /// <summary>The ring that marks work done: the course's colour, a tick when done.</summary>
    public static Tap Tick(J w)
    {
        var done = w.Flag("done"); var c = w.Has("color") ? Look.Brush(w.Text("color")) : L.Accent;
        var ring = new Border { Width = 20, Height = 20, CornerRadius = new CornerRadius(10), BorderThickness = new Thickness(2), BorderBrush = c, Background = done ? c : Brushes.Transparent, Child = done ? Ic.Check.Draw(14, L.Panel) : null };
        Func<Point>? at = null; var b = new Tap(L, new Border { Width = 34, Height = 34, Child = ring.Centre() }, () => { if (!done && at is { } p) Shell.Paper.Throw(p(), c); _ = Shell.Act("done", ("ref", w.Text("ref")), ("done", !done)); }, (done ? "Not done: " : "Done: ") + w.Text("title")) { CornerRadius = new CornerRadius(17) }; ring.VerticalAlignment = VerticalAlignment.Center; at = () => Avalonia.VisualExtensions.TranslatePoint(b, new Point(17, 17), Shell.Paper) ?? default; return b;
    }
    /// <summary>One piece of work. A click opens it beside the list; the other button of the mouse offers the rest.</summary>
    public static Control Work(J w, bool course = true)
    {
        var id = w.Text("ref"); var facts = Across(6);
        if (w.Flag("missing")) facts.Children.Add(Small("Missing", L.Danger)); if (w.Flag("high")) facts.Children.Add(Text("High", 12, L.Danger, FontWeight.SemiBold)); if (w.Flag("test")) facts.Children.Add(Text("Test", 12, L.Ink, FontWeight.SemiBold));
        if (course && w.Maybe("course") is { Length: > 0 } c) facts.Children.Add(Text(c, 12, w.Flag("done") ? L.Quiet : Look.Brush(w.Text("inkText")), FontWeight.SemiBold)); else if (course && w.Flag("mine")) facts.Children.Add(Small("My task"));
        var title = Text(w.Text("title"), 14, w.Flag("done") ? L.Quiet : null, wrap: true, lines: 2); if (w.Flag("done")) title.TextDecorations = TextDecorations.Strikethrough;
        var row = new Tap(L, Cols("*,Auto,Auto", Middle(Down(1, title, facts.Children.Count > 0 ? facts : null)), w.Flag("starred") ? new Border { Child = Ic.Starred.Draw(14, L.Warning), Margin = new Thickness(8, 0, 0, 0) } : null, Text(w.Text("due"), 13, w.Flag("late") ? L.Danger : L.Quiet).At(12)), () => Shell.Show(id), $"{w.Text("title")}, {w.Text("course")}, {w.Text("due")}") { Padding = new Thickness(6, 7, 10, 7), MinHeight = 44 };
        if (Shell.Shown == id) row.With(Look.Fade(L.Accent, .14), Look.Fade(L.Accent, .2));
        row.ContextMenu = Menu(w); return Cols("Auto,*", Tick(w), row);
    }
    /// <summary>Work as cards, each with the edge of its course.</summary>
    public static Control Works(IEnumerable<J> all, bool course = true) => Down(8, all.Select(w => { var c = w.Has("color") ? Look.Brush(w.Text("color")) : L.Accent; var p = Panel(Cols("5,*", new Border { Background = w.Flag("done") ? Look.Fade(c, .4) : c }, Work(w, course).At(4, 5, 4, 5)), new Thickness(0)); p.ClipToBounds = true; return (Control)p; }).ToArray());
    public static ContextMenu Menu(J w)
    {
        var id = w.Text("ref"); var m = new ContextMenu(); void Add(string t, Action go) { var i = new MenuItem { Header = t }; i.Click += (_, _) => go(); m.Items.Add(i); }
        Add(w.Flag("done") ? "Not done" : "Done", () => _ = Shell.Act("done", ("ref", id), ("done", !w.Flag("done")))); Add(w.Flag("starred") ? "Remove from Prioritized" : "Prioritize", () => _ = Shell.Act("star", ("ref", id), ("on", !w.Flag("starred"))));
        if (w.Flag("mine"))
        {
            m.Items.Add(new Separator()); var t = DateOnly.Parse(Shell.Today); foreach (var (n, d) in new[] { ("Move to today", t), ("Move to tomorrow", t.AddDays(1)), ("Move to next week", t.AddDays(7)) }) Add(n, () => _ = Shell.Act("move", ("ref", id), ("day", d.ToString("yyyy-MM-dd"))));
            m.Items.Add(new Separator()); Add("Edit…", () => _ = Editors.Task(id)); Add("Delete", () => _ = Shell.Act("delete", ("ref", id)));
        }
        return m;
    }
    public static IEnumerable<Control> Sections(IEnumerable<J> all, bool course = true) => all.Where(s => s.List("items").Length > 0).Select(s => (Control)Down(0, Head(s.Text("title"), s.Int("count"), s.Text("kind") is "late" or "overdue" or "missing"), Works(s.List("items"), course)));

    public static TextBox Field(string text, string hint, bool many = false) { var t = new TextBox { Text = text, PlaceholderText = hint, FontFamily = L.Font, FontSize = 14 * L.Scale, MinHeight = 32, VerticalContentAlignment = many ? VerticalAlignment.Top : VerticalAlignment.Center }.Named(hint); if (many) { t.CornerRadius = L.Control; t.AcceptsReturn = true; t.TextWrapping = TextWrapping.Wrap; t.MinHeight = 76; } return t; }
    public static ComboBox Pick<T>(string name, IReadOnlyList<(T Id, string Name)> all, T now, Action<T> set) { var c = new ComboBox { ItemsSource = all.Select(x => x.Name).ToList(), SelectedIndex = Math.Max(0, all.ToList().FindIndex(x => Equals(x.Id, now))), MinWidth = 130, MinHeight = 32, FontFamily = L.Font, FontSize = 14 * L.Scale }.Named(name); c.SelectionChanged += (_, _) => { if (c.SelectedIndex >= 0) set(all[c.SelectedIndex].Id); }; return c; }
    public static Control Labelled(string label, Control c) => Down(4, Small(label), c);
}
