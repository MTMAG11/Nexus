using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using static Nexus.Ui;
namespace Nexus;

/// <summary>Customizing beside the real page: whatever is touched is worn at once by the page next to it, and nothing is kept before Done.</summary>
static partial class Pages
{
    static string subject = "Themes", family = "", dressing = "", sought = "";
    static readonly (string Name, Ic Icon)[] subjects = [("Themes", Ic.Look), ("Today", Ic.Today), ("Covers", Ic.Picture), ("Colors", Ic.Drop), ("Background", Ic.Grid), ("Text", Ic.Text), ("Motion", Ic.Spark)];
    public static void StudioAt(string s) { subject = s; sought = ""; _ = Shell.Here!.Render(); }
    public static async Task<Control> StudioPanel()
    {
        var s = Shell.Studio!; void Again() => _ = Shell.Here!.Render();
        Tap Step(Ic i, string name, string what, bool can) { var b = Icon(i, name, () => _ = Shell.Try(what), can ? L.Ink : Look.Fade(L.Quiet, .4)); b.IsEnabled = can; return b; }
        var was = Icon(Ic.Compare, "Hold to see what it was", () => { }, s.Flag("changed") ? L.Ink : Look.Fade(L.Quiet, .4)); was.IsEnabled = s.Flag("changed") || s.Flag("comparing");
        was.AddHandler(Avalonia.Input.InputElement.PointerPressedEvent, (_, _) => { Shell.Comparing = true; _ = Shell.Compare(true); }, Avalonia.Interactivity.RoutingStrategies.Tunnel);
        var rail = Down(4, subjects.Select(x =>
        {
            var on = x.Name == subject; var ink = on ? L.Accent : L.Quiet; var b = new Tap(L, Down(4, x.Icon.Draw(19, ink).Centre(), Text(x.Name, 11, ink, FontWeight.Medium).Centre()), () => StudioAt(x.Name), x.Name) { Width = 78, MinHeight = 54, CornerRadius = new CornerRadius(L.Pill.TopLeft * .65) }; if (on) b.With(Look.Fade(L.Accent, .14), Look.Fade(L.Accent, .2)); AutomationProperties.SetItemStatus(b, on ? "selected" : ""); return (Control)b;
        }).ToArray()).At(8, 14, 8, 8);
        var top = new StackPanel { Spacing = 10, Margin = new Thickness(16, 16, 16, 4) }; top.Children.Add(Text(subject == "Text" ? "Text and spacing" : subject, 17, head: true).Role());
        Control inside = subject switch { "Themes" => await TryThemes(top, Again), "Colors" => TryColors(), "Covers" => await TryCovers(top, Again), "Background" => await TryBehind(top, Again), "Text" => TryText(), "Today" => await TryParts(), _ => Movement() };
        var page = new Grid { RowDefinitions = new RowDefinitions("Auto,*") }; page.Children.Add(top); page.Children.Add(In(1, new ScrollViewer { Content = new Border { Child = inside, Padding = new Thickness(16, 8, 16, 20) }, HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Disabled, Tag = $"studio {subject} {family} {dressing} {sought}" }));
        var foot = new Border { BorderBrush = L.Line, BorderThickness = new Thickness(0, 1, 0, 0), Padding = new Thickness(10, 9, 12, 9), Child = Cols("Auto,*,Auto", Across(0, Step(Ic.Undo, "Undo", "studio.undo", s.Flag("undo")), Step(Ic.Redo, "Redo", "studio.redo", s.Flag("redo")), was), null, Across(8, Button("Cancel", () => _ = Shell.EndStudio(false)), Button("Done", () => _ = Shell.EndStudio(true), true))) };
        var g = new Grid { RowDefinitions = new RowDefinitions("*,Auto"), ColumnDefinitions = new ColumnDefinitions("Auto,Auto,*") }; var line = new Border { Width = 1, Background = L.Line }; Grid.SetColumn(line, 1); Grid.SetColumn(page, 2); Grid.SetRow(foot, 1); Grid.SetColumnSpan(foot, 3); g.Children.AddRange([rail, line, page, foot]);
        var box = Panel(g, new Thickness(0)); box.ClipToBounds = true; return box;
    }
    static TextBox Seek(string hint, Action again)
    {
        var q = Field(sought, hint); q.InnerLeftContent = new Border { Child = Ic.Search.Draw(14, L.Quiet), Margin = new Thickness(10, 0, 0, 0) }; void Look_() { if (sought != (q.Text ?? "")) { sought = q.Text ?? ""; again(); } }
        q.KeyDown += (_, e) => { if (e.Key == Avalonia.Input.Key.Enter) { e.Handled = true; Look_(); } }; q.LostFocus += (_, _) => Look_(); return q;
    }
    static Grid Two(IReadOnlyList<Control> all)
    {
        var g = new Grid { ColumnDefinitions = new ColumnDefinitions("*,*"), RowDefinitions = new RowDefinitions(string.Join(",", Enumerable.Repeat("Auto", (all.Count + 1) / 2 + 1))), ColumnSpacing = 10, RowSpacing = 10 };
        for (var i = 0; i < all.Count; i++) { Grid.SetColumn(all[i], i % 2); Grid.SetRow(all[i], i / 2); g.Children.Add(all[i]); } return g;
    }
    static async Task<Control> TryThemes(StackPanel top, Action again)
    {
        string[] sorts = ["", "light", "dark", "stars", "own"]; var which = sorts.Contains(family) ? family : ""; var set = which == family ? null : family; var a = await Shell.Ask("themes", ("text", sought), ("collection", set), ("darkOnly", which == "dark" ? true : which == "light" ? false : null));
        top.Children.Add(Seek("Space, cozy, dark…", again)); top.Children.Add(Tabs([("", "All"), ("light", "Light"), ("dark", "Dark"), ("stars", "Favorites"), ("own", "Yours")], which, x => { family = x; again(); }));
        var made = a.List("themes"); var own = a.List("own"); var all = which switch { "stars" => made.Where(t => t.Flag("starred")), "own" => own, "" when sought == "" => own.Concat(made), _ => made }; var tiles = new List<Control>();
        if (family == "" && sought == "") tiles.Add(Choice("Automatic", L.Chosen == "system", Cols("*,*", new Border { Background = Look.Brush("#f2f2ef"), Height = 104 }, new Border { Background = Look.Brush("#161719"), Height = 104 }), () => _ = Shell.Try("wear", ("theme", "system"))));
        foreach (var t in all)
        {
            var k = new Look(t); var star = t.Flag("starred"); var c = (Tap)Choice(star ? "★ " + k.Name : k.Name, L.Chosen == k.Id, new Border { Height = 104, Child = Miniature(k) }, () => _ = Shell.Try("wear", ("theme", k.Id)));
            var m = new ContextMenu(); var i = new MenuItem { Header = star ? "Remove the star" : "Star" }; i.Click += (_, _) => _ = Shell.Act("star.look", ("key", "theme:" + k.Id)); m.Items.Add(i); c.ContextMenu = m; tiles.Add(c);
        }
        if (tiles.Count == 0) return Small(which == "stars" ? "Press a theme with the other mouse button to star it." : which == "own" ? "Themes you save or get from others are here." : "Nothing found. Try another word.", wrap: true);
        var rest = made.Where(t => t.Text("id") != L.Id).ToArray(); return Down(16, Two(tiles), rest.Length < 2 ? null : Button("Surprise me", () => _ = Shell.Try("wear", ("theme", rest[Random.Shared.Next(rest.Length)].Text("id"))), icon: Ic.Repeat));
    }
    static Slider Slide(string name, double least, double most, double now, string what, double step = .01)
    {
        var s = new Slider { Minimum = least, Maximum = most, Value = now, SmallChange = step, HorizontalAlignment = HorizontalAlignment.Stretch }.Named(name); var wait = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(350) };
        wait.Tick += (_, _) => { wait.Stop(); Shell.Held = false; _ = Shell.Try("tune", (what, Math.Round(s.Value / step) * step)); }; s.PropertyChanged += (_, e) => { if (e.Property == Slider.ValueProperty) { Shell.Held = true; wait.Stop(); wait.Start(); } }; return s;
    }
    static Control TryColors()
    {
        var own = L.J.Text("ownAccent"); var hex = Field(own, "#5550d6"); hex.KeyDown += (_, e) => { if (e.Key == Avalonia.Input.Key.Enter && Color.TryParse(hex.Text, out Color _)) _ = Shell.Try("tune", ("accent", hex.Text)); };
        return Down(18, Labelled("Accent, for buttons and for where you are", Editors.Swatches(["#5550d6", "#2563eb", "#0e7490", "#0f766e", "#2f7d5b", "#8a6d00", "#c2410c", "#be123c", "#be185d", "#7e22ce", "#475569", "#111111"], own, x => _ = Shell.Try("tune", ("accent", x)))), Labelled("Any color, by its number", hex), own == "" ? null : Button("Use the theme’s", () => _ = Shell.Try("tune", ("accent", ""))), Small("Your courses keep their own colors. Press a course with the other mouse button to change one.", wrap: true));
    }
    static Control TryText() => Down(18, Labelled("Text size", Cols("Auto,*,Auto", Text("A", 12), Slide("Text size", .85, 1.3, L.Scale, "scale", .05).At(10, 0), Text("A", 19))), Labelled("Spacing", Tabs([("compact", "Compact"), ("comfortable", "Normal"), ("spacious", "Roomy")], L.J.Text("density", "comfortable"), x => _ = Shell.Try("tune", ("density", x)))), Button("As the theme was made", () => _ = Shell.Try("tune", ("reset", true))));
    static async Task<Control> TryBehind(StackPanel top, Action again)
    {
        var on = L.Back != null; if (on) top.Children.Add(Labelled("How strong", Slide("How strong the picture is", .05, .7, Math.Clamp(L.Back!.Num("opacity", .3), .05, .7), "opacity", .02))); var now = L.Back?.Obj("art")?.Text("file");
        top.Children.Add(Seek("Rain, flowers, city…", again)); var tiles = new List<Control> { Choice("None", !on, new Border { Height = 74, Background = L.Raised, Child = Ic.Close.Draw(18, L.Ink).Centre(true) }, () => _ = Shell.Try("tune", ("behind", false))) };
        foreach (var p in (await Shell.Ask("art", ("text", sought))).List("art")) tiles.Add(Choice(p.Text("title"), on && p.Text("file") is { Length: > 0 } f && f == now, new Border { Height = 74, Child = new Art(p, width: 320) }, () => _ = Shell.Try("place", ("art", p.Text("ref")), ("courses", Array.Empty<string>()), ("behind", true)))); return Two(tiles);
    }
    static async Task<Control> TryCovers(StackPanel top, Action again)
    {
        var all = (await Shell.Ask("courses")).List("courses"); if (all.Length == 0) return Small("Your courses come first. Sign in to Schoology and they show up here.", wrap: true); var c = all.FirstOrDefault(x => x.Text("id") == dressing) ?? all[0]; var id = c.Text("id"); var art = c.Obj("cover"); var now = art?.Text("file"); var place = art?.Maybe("ref");
        var w = new WrapPanel(); foreach (var x in all) { var i = x.Text("id"); var on = i == id; w.Children.Add(new Tap(L, new Border { Width = 58, Height = 36, CornerRadius = new CornerRadius(8), ClipToBounds = true, BorderThickness = new Thickness(on ? 2.5 : 0), BorderBrush = L.Accent, Child = new Art(x.Obj("cover") ?? x, width: 200) }, () => { dressing = i; again(); }, x.Text("name")) { Margin = new Thickness(0, 0, 6, 6), CornerRadius = new CornerRadius(8) }.Tip(x.Text("name"))); }
        top.Children.Add(w); top.Children.Add(Text(c.Text("name"), 13, Look.Brush(c.Text("text")), FontWeight.SemiBold)); void Put(string a, double zoom = 1) => _ = Shell.Try("place", ("art", a), ("courses", new[] { id }), ("zoom", zoom));
        if (c.Maybe("own") is { } mine) { var z = new Slider { Minimum = 1, Maximum = 3, Value = Math.Max(1, art?.Num("zoom", 1) ?? 1) }.Named("Zoom"); var wait = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(350) }; wait.Tick += (_, _) => { wait.Stop(); Shell.Held = false; Put(mine, Math.Round(z.Value, 2)); }; z.PropertyChanged += (_, e) => { if (e.Property == Slider.ValueProperty) { Shell.Held = true; wait.Stop(); wait.Start(); } }; top.Children.Add(Cols("Auto,*", Small("Zoom").At(0, 0, 10), z)); }
        top.Children.Add(Seek("Rain, flowers, city…", again)); var tiles = new List<Control> { Choice("The theme’s", !c.Has("own"), new Border { Height = 74, Background = L.Raised, Child = Ic.Look.Draw(20, L.Ink).Centre(true) }, () => Put("")) };
        foreach (var p in (await Shell.Ask("art", ("text", sought))).List("art")) tiles.Add(Choice(p.Text("title"), c.Has("own") && p.Text("ref") == c.Text("own"), new Border { Height = 74, Child = new Art(p, width: 320) }, () => Put(p.Text("ref")))); return Two(tiles);
    }
    /// <summary>The parts of Today: switched on and off, and dragged to where the student wants them.</summary>
    static async Task<Control> TryParts()
    {
        var t = await Shell.Ask("today"); var all = t.List("blocks"); const double high = 42; var list = new StackPanel();
        for (var n = 0; n < all.Length; n++)
        {
            var i = n; var b = all[n]; var id = b.Text("id"); void Move(int to) { if (to != i && to >= 0 && to < all.Length) _ = Shell.Try("block", ("block", id), ("to", to)); }
            var grip = new Border { Background = Brushes.Transparent, Padding = new Thickness(4, 0, 10, 0), Cursor = new Avalonia.Input.Cursor(Avalonia.Input.StandardCursorType.SizeNorthSouth), Child = Ic.Grip.Draw(16, L.Quiet) };
            var row = new Border { Height = high, Background = L.Panel, CornerRadius = L.Control, Child = Cols("Auto,*,Auto,Auto,Auto", grip, Text(b.Text("name"), 14, b.Flag("on") ? null : L.Quiet), Arrow(Ic.Up, $"Move {b.Text("name")} up", () => Move(i - 1)), Arrow(Ic.Down, $"Move {b.Text("name")} down", () => Move(i + 1)), b.Has("part") ? Toggle(b.Text("name"), b.Flag("on"), v => _ = Shell.Try("part", ("part", b.Text("part")), ("on", v))).At(8, 0) : new Border { Width = 56 }) };
            double? from = null; grip.PointerPressed += (_, e) => { from = e.GetPosition(list).Y; Shell.Held = true; row.ZIndex = 5; e.Pointer.Capture(grip); e.Handled = true; }; grip.PointerMoved += (_, e) => { if (from is { } y) row.RenderTransform = new TranslateTransform(0, e.GetPosition(list).Y - y); };
            void Drop(double? to) { if (from is not { } y) return; from = null; Shell.Held = false; row.ZIndex = 0; row.RenderTransform = null; if (to is { } at) Move(Math.Clamp(i + (int)Math.Round((at - y) / high), 0, all.Length - 1)); } grip.PointerReleased += (_, e) => Drop(e.GetPosition(list).Y); grip.PointerCaptureLost += (_, _) => Drop(null); list.Children.Add(row);
        }
        var kinds = t.List("progressKinds"); return Down(18, Small("Switch parts on and off, and drag them where you want them.", wrap: true), list, Labelled("Progress", Tabs(kinds.Select(k => (k.Text("id"), k.Text("name"))), kinds.FirstOrDefault(k => k.Flag("on"))?.Text("id") ?? "rings", x => _ = Shell.Try("progress.kind", ("kind", x)))),
            Down(2, Small("In the to-do list"), Down(0, t.List("parts").Select(x => Switch(x.Text("name"), x.Flag("on"), v => _ = Shell.Try("part", ("part", x.Text("id")), ("on", v)))).ToArray())), Switch("Everything in one column", t.Flag("oneColumn"), v => _ = Shell.Try("column", ("on", v))), Button("Back to the usual layout", () => _ = Shell.Try("home.reset")));
    }
    /// <summary>Of this computer, not of the theme: kept at once.</summary>
    static Control Movement() => Down(12, Down(0, Switch("Course pictures move", Prefs.Flag("moving", true), v => { Prefs.Set("moving", v); _ = Shell.Here!.Render(); }), Switch("Confetti when you finish something", Prefs.Flag("confetti", true), v => Prefs.Set("confetti", v))).At(-10, 0), Small("Everything rests while you’re in another program and when Windows’ own animations are off.", wrap: true));
}

/// <summary>A handful of paper from where the tick was, once, and gone in under a second.</summary>
sealed class Confetti : Control
{
    readonly List<(double A, double Far, double Size, double Turn, IBrush Ink)> bits = []; Point from; double k = 1; readonly DispatcherTimer t = new() { Interval = TimeSpan.FromMilliseconds(16) }; readonly System.Diagnostics.Stopwatch clock = new();
    public Confetti() { IsHitTestVisible = false; AutomationProperties.SetAccessibilityView(this, AccessibilityView.Raw); t.Tick += (_, _) => { k = Math.Min(1, clock.ElapsedMilliseconds / 820.0); if (k >= 1) { t.Stop(); bits.Clear(); } InvalidateVisual(); }; }
    public void Throw(Point at, IBrush color)
    {
        if (!Prefs.Flag("confetti", true) || OperatingSystem.IsWindows() && !Motion.Wanted) return; var r = Random.Shared; from = at; bits.Clear(); IBrush[] ink = [color, Shell.Look.Accent, Shell.Look.Warning];
        for (var i = 0; i < 22; i++) bits.Add((r.NextDouble() * Math.Tau, 40 + r.NextDouble() * 80, 3 + r.NextDouble() * 4, r.NextDouble() * Math.Tau, ink[i % 3])); k = 0; clock.Restart(); t.Start();
    }
    public override void Render(DrawingContext c)
    {
        var e = 1 - Math.Pow(1 - k, 3); foreach (var b in bits) { var p = new Point(from.X + Math.Cos(b.A) * b.Far * e, from.Y + Math.Sin(b.A) * b.Far * e + 60 * k * k); using (c.PushOpacity(1 - k * k)) using (c.PushTransform(Matrix.CreateRotation(b.Turn + 5 * k) * Matrix.CreateTranslation(p.X, p.Y))) c.FillRectangle(b.Ink, new Rect(-b.Size, -b.Size / 2, b.Size * 2, b.Size)); }
    }
}
