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
    static string subject = "Themes", family = "", dressing = "";
    public static void StudioAt(string s) { subject = s; _ = Shell.Here!.Render(); }
    public static async Task<Control> StudioPanel()
    {
        var s = Shell.Studio!; void Again() => _ = Shell.Here!.Render();
        Tap Step(Ic i, string name, string what, bool can) { var b = Icon(i, name, () => _ = Shell.Try(what), can ? L.Ink : Look.Fade(L.Quiet, .4)); b.IsEnabled = can; return b; }
        var done = Button("Done", () => _ = Shell.EndStudio(true), true); var bar = Cols("Auto,*,Auto", Button("Cancel", () => _ = Shell.EndStudio(false)), Across(2, Step(Ic.Undo, "Undo", "studio.undo", s.Flag("undo")), Step(Ic.Redo, "Redo", "studio.redo", s.Flag("redo"))).Centre(), done).At(14, 12, 14, 12);
        var top = Down(4, bar, Chips(new[] { "Themes", "Colors", "Covers", "Today", "Motion" }.Select(x => (x, x)), subject, x => { subject = x; Again(); }).At(14, 0, 8, 0));
        Control inside = subject switch { "Themes" => await TryThemes(top, Again), "Colors" => TryColors(), "Covers" => await TryCovers(top, Again), "Today" => await TryParts(), _ => Movement() };
        var g = new Grid { RowDefinitions = new RowDefinitions("Auto,*") }; g.Children.Add(top); g.Children.Add(In(1, new ScrollViewer { Content = new Border { Child = inside, Padding = new Thickness(14, 6, 14, 20) }, HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Disabled, Tag = $"studio {subject} {family} {dressing}" }));
        var box = Panel(g, new Thickness(0)); box.ClipToBounds = true; return box;
    }
    static Control Two(IReadOnlyList<Control> all)
    {
        var g = new Grid { ColumnDefinitions = new ColumnDefinitions("*,*"), RowDefinitions = new RowDefinitions(string.Join(",", Enumerable.Repeat("Auto", (all.Count + 1) / 2))), ColumnSpacing = 10, RowSpacing = 8 };
        for (var i = 0; i < all.Count; i++) { Grid.SetColumn(all[i], i % 2); Grid.SetRow(all[i], i / 2); g.Children.Add(all[i]); } return g;
    }
    static async Task<Control> TryThemes(StackPanel top, Action again)
    {
        var a = await Shell.Ask("themes", ("collection", family == "" ? null : family)); var c = a.List("collections").Select(x => (x.Text("id"), x.Text("name"))).ToList(); c.Insert(0, ("", "All")); var pick = Ui.Pick("Collection", c, family, x => { family = x; again(); }); top.Children.Add(pick.At(14, 4, 0, 4));
        var tiles = new List<Control>(); if (family == "") tiles.Add(Choice("Automatic", L.Chosen == "system", Cols("*,*", new Border { Background = Look.Brush("#f2f2ef"), Height = 104 }, new Border { Background = Look.Brush("#161719"), Height = 104 }), () => _ = Shell.Try("wear", ("theme", "system"))));
        foreach (var t in (family == "" ? a.List("own") : []).Concat(a.List("themes"))) { var k = new Look(t); tiles.Add(Choice(k.Name, L.Chosen == k.Id, new Border { Height = 104, Child = Miniature(k) }, () => _ = Shell.Try("wear", ("theme", k.Id)))); } return Two(tiles);
    }
    static Control TryColors()
    {
        Slider Slide(string name, double least, double most, double now, string what)
        {
            var s = new Slider { Minimum = least, Maximum = most, Value = now, HorizontalAlignment = HorizontalAlignment.Stretch }.Named(name); var wait = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(350) };
            wait.Tick += (_, _) => { wait.Stop(); Shell.Held = false; _ = Shell.Try("tune", (what, Math.Round(s.Value, 2))); }; s.PropertyChanged += (_, e) => { if (e.Property == Slider.ValueProperty) { Shell.Held = true; wait.Stop(); wait.Start(); } }; return s;
        }
        var own = L.J.Text("ownAccent"); return Down(16, Labelled("Accent", Editors.Swatches(["", "#5550d6", "#2f6fdb", "#0f8a7e", "#3f8f3a", "#c98a00", "#d2562a", "#c93a5b", "#a349b8"], own, x => _ = Shell.Try("tune", ("accent", x)))), Labelled("Text size", Slide("Text size", .85, 1.3, L.Scale, "scale")),
            L.Back is { } b ? Labelled("Background", Slide("How strong the background is", 0, 1, b.Num("opacity", .3), "opacity")) : null, Button("As the theme was made", () => _ = Shell.Try("tune", ("reset", true))));
    }
    static async Task<Control> TryCovers(StackPanel top, Action again)
    {
        var all = (await Shell.Ask("courses")).List("courses"); if (all.Length == 0) return Nothing("No courses yet"); var c = all.FirstOrDefault(x => x.Text("id") == dressing) ?? all[0]; var id = c.Text("id"); var now = c.Obj("cover")?.Text("file");
        top.Children.Add(Ui.Pick("Course", all.Select(x => (x.Text("id"), x.Text("name"))).ToList(), id, x => { dressing = x; again(); }).At(14, 4, 0, 4)); void Put(string art) => _ = Shell.Try("place", ("art", art), ("courses", new[] { id }));
        var tiles = new List<Control> { Choice("The theme’s", false, new Border { Height = 84, Background = L.Raised, Child = Ic.Look.Draw(20, L.Ink).Centre(true) }, () => Put("")) }; foreach (var p in (await Shell.Ask("art")).List("art")) tiles.Add(Choice(p.Text("title"), p.Text("file") is { Length: > 0 } f && f == now, new Border { Height = 84, Child = new Art(p, width: 320) }, () => Put(p.Text("ref")))); return Two(tiles);
    }
    static async Task<Control> TryParts() => Down(0, (await Shell.Ask("today")).List("parts").Select(p => Switch(p.Text("name"), p.Flag("on"), v => _ = Shell.Try("part", ("part", p.Text("id")), ("on", v)))).ToArray()).At(-10, 0);
    /// <summary>Of this computer, not of the theme: kept at once.</summary>
    static Control Movement() => Down(0, Switch("Moving pictures", Prefs.Flag("moving", true), v => { Prefs.Set("moving", v); _ = Shell.Here!.Render(); }), Switch("Confetti when something is done", Prefs.Flag("confetti", true), v => Prefs.Set("confetti", v))).At(-10, 0);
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
