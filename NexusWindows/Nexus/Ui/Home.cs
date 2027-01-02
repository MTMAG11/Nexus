using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using System.Text.Json.Nodes;
using static Nexus.Ui;
namespace Nexus;

// Today, the courses and the grades, laid out as on the Mac: one head for every page, the day as a thin line, courses as pictures, progress and work beside them (DESIGN.md, The Nexus system).
static partial class Pages
{
    /// <summary>The head of every page: one small line that says when or how much, the title under it, the page's tools at the right.</summary>
    static Control Title(string s, string? over = null, params Control?[] tools)
    {
        var t = Across(8, tools); foreach (var x in t.Children) x.VerticalAlignment = VerticalAlignment.Center; t.VerticalAlignment = VerticalAlignment.Bottom;
        var words = Down(2, string.IsNullOrEmpty(over) ? null : Text(over, 13, L.Accent, FontWeight.Medium), Text(L.Title(s), 27, head: true, wrap: true).Role());
        // Tools that would squeeze the title stand under it.
        if (Room < 520 && t.Children.Count > 1) { t.HorizontalAlignment = HorizontalAlignment.Left; var w = new ScrollViewer { Content = t, HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Hidden, VerticalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Disabled }; return Down(12, words, w).At(0, 0, 0, 18); }
        return Cols("*,Auto", words, t).At(0, 0, 0, 18);
    }
    static double Room => Shell.Here!.Bounds.Width - Shell.SideWide - (Shell.Studio != null ? 442 : Shell.Shown != null ? 412 : 0) - 2 * Shell.Inset;
    static Control Open_(string name, Action go) => new Tap(L, Text(name, 13, L.Quiet), go, name) { Padding = new Thickness(6, 2), CornerRadius = L.Pill };
    /// <summary>A part of Today: its name, where it leads, and a line under it where it stands beside others.</summary>
    static Control Part(string name, Control? end, bool ruled, params Control?[] inside)
    {
        var h = Cols("*,Auto", Text(L.Title(name), 16, head: true).Role(), end); h.MinHeight = 28; return Down(12, ruled ? Down(6, h, new Border { Height = 1, Background = L.Line }) : h, Down(0, inside));
    }

    // MARK: Today

    static bool done_; static int week;
    static async Task<Control> TodayPage()
    {
        var t = await Shell.Ask("today"); var line = t.Obj("line"); var stops = line?.List("stops") ?? []; var wide = Room >= 720 && !t.Flag("oneColumn"); var studio = Shell.Studio != null;
        var page = Down(0, Title(t.Text("sentence"), t.Text("date"), studio ? null : Button("Customize", () => _ = Shell.OpenStudio(), true, Ic.Look)), SchoolStrip()); if (await BreakQuestion() is { } ask) page.Children.Add(ask);
        Control? day = null, courses = null, todo = null, progress = null, events = null, projects = null;
        if (line != null && (stops.Length > 0 || line.Has("note") || line.List("allDay").Length > 0)) day = Part("Today’s schedule", Across(2, Open_("Calendar", () => Shell.Go(Calendar)), Open_("Class times", () => Shell.Into(Times))), false, Day_(line, stops));
        var left = wide ? Room * .64 - 20 : Room; if (t.List("courses") is { Length: > 0 } cs) courses = Wall(cs, left);
        var lists = t.List("lists"); if (done_) lists = (await Shell.Ask("tasks", ("filter", "done"))).List("sections");
        var tabs = Tabs([("open", "To do"), ("done", "Done")], done_ ? "done" : "open", x => { done_ = x == "done"; _ = Shell.Here!.Render(); }, new Dictionary<string, Ic> { ["open"] = Ic.Tasks, ["done"] = Ic.Check });
        var add = new Tap(L, new Grid { Children = { new Avalonia.Controls.Shapes.Rectangle { Stroke = L.Line, StrokeThickness = 1.5, StrokeDashArray = [4, 3], RadiusX = L.Pill.TopLeft * .6, RadiusY = L.Pill.TopLeft * .6 }, Across(9, Ic.Plus.Draw(15, L.Quiet), Text("Add a task, like “essay Friday”", 13)).At(12, 9, 12, 9) } }, () => _ = Editors.Add(), "Add a task") { CornerRadius = new CornerRadius(L.Pill.TopLeft * .6) };
        todo = Part("To do", Across(8, Open_("All tasks", () => Shell.Go(Tasks)), tabs), wide, [add, .. Sections(lists), !done_ && t.Has("nothing") ? Down(4, Text(t.Flag("empty") ? "Nothing here yet" : t.Text("nothing"), 14), t.Flag("empty") ? Small("Add a task, or connect Schoology in Settings.", wrap: true) : null).At(2, 18, 0, 4) : null,
            t.List("grades") is { Length: > 0 } g ? Down(0, Head("New grades"), Panel(Down(0, g.Select(Grade).ToArray()))) : null]);
        var p = week == 0 ? t.Obj("progress") : (await Shell.Ask("progress", ("week", week))).Obj("progress"); var on = t.List("blocks").Any(b => b.Text("id") == "progress" && b.Flag("on")); if (on && week != 0) p = await Shell.Ask("progress", ("week", week)); if (on && p != null) progress = Progress_(p, wide);
        if (t.List("events") is { Length: > 0 } es) events = Part("Events", Open_("Calendar", () => Shell.Go(Calendar)), false, Panel(Down(0, es.Select(x => (Control)Row(x.Text("title"), string.Join(" · ", new[] { x.Text("when"), x.Text("sub") }.Where(y => y != "")), Ic.Calendar, () => Shell.Go(Calendar), ink: Look.Brush(x.Text("color")))).ToArray())));
        if (t.List("projects") is { Length: > 0 } ps) projects = Part("Projects", Open_("All projects", () => Shell.Into(Projects)), false, Panel(Down(0, ps.Select(ProjectRow).ToArray())));
        var order = t.List("blocks").Where(b => b.Flag("on")).Select(b => b.Text("id")).ToList(); Control? Of(string id) => id switch { "day" => day, "courses" => courses, "progress" => progress, "todo" => todo, "events" => events, "projects" => projects, _ => null };
        if (!wide) { foreach (var id in order) if (Of(id) is { } c) page.Children.Add(c.At(0, 0, 0, 30)); return page; }
        // The day runs over the whole page; the rest stands under it in two columns, each in the student's order.
        var beside = new StackPanel { Spacing = 30 }; var main = new StackPanel { Spacing = 30 }; foreach (var id in t.Flag("arranged") ? order.Where(x => x is "todo" or "progress") : ["progress", "todo"]) if (Of(id) is { } c) (courses == null && events == null && projects == null && id == "todo" ? main : beside).Children.Add(c); foreach (var id in order.Where(x => x is "courses" or "events" or "projects")) if (Of(id) is { } c) main.Children.Add(c);
        Control two = beside.Children.Count == 0 ? main : Cols("1.78*,40,*", main, null, beside); two.Margin = new Thickness(0, 0, 0, 30); if (day != null) day.Margin = new Thickness(0, 0, 0, 30);
        var last = courses != null && order.IndexOf("day") > order.IndexOf("courses"); foreach (var c in last ? new[] { two, day } : [day, two]) if (c != null) page.Children.Add(c); return page;
    }
    /// <summary>What is on, in words, and under it the day as a thin line: every class in its colour and as wide as it is long, with a pin where now is.</summary>
    static Control Day_(J line, J[] stops)
    {
        var all = Down(10); foreach (var d in line.List("allDay")) all.Children.Add(Across(8, new Border { Width = 8, Height = 8, CornerRadius = new CornerRadius(4), Background = Look.Brush(d.Text("color")), VerticalAlignment = VerticalAlignment.Center }, Text(d.Text("title")), Small("All day")));
        var now = stops.FirstOrDefault(x => x.Flag("now")); var next = stops.FirstOrDefault(x => !x.Flag("past") && !x.Flag("now"));
        if (now != null || next != null)
        {
            string After(J s) => $"Next: {s.Text("title")} at {s.Text("time")}" + (s.Has("place") ? ", " + s.Text("place") : ""); var first = now ?? next!;
            all.Children.Add(Cols("Auto,Auto,*", Text(first.Text("title"), 14, null, FontWeight.Medium), Text(now != null ? $"{now.Int("left")} min left" : first.Maybe("soon") ?? first.Text("time"), 14, L.Accent, FontWeight.Medium).At(10, 0, 10), Text(string.Join(" · ", new[] { first.Maybe("place"), now != null && next != null ? After(next) : null }.Where(x => !string.IsNullOrEmpty(x))), 14, L.Quiet)));
        }
        else if (line.Has("note")) all.Children.Add(Down(1, Text(line.Text("note"), 14, null, FontWeight.Medium), line.Has("noteText") ? Text(line.Text("noteText"), 14, L.Quiet, wrap: true) : null));
        if (stops.Length > 0) all.Children.Add(new Ribbon(stops, Room / stops.Length >= 84)); return all;
    }
    /// <summary>The week's work in the way the student chose, with the week before and after an arrow away.</summary>
    static Control Progress_(J p, bool wide)
    {
        void To(int n) { week = Math.Clamp(n, -26, 26); _ = Shell.Here!.Render(); } var rings = p.List("rings"); var kind = p.Text("kind", "rings");
        var back = new Tap(L, Small(p.Text("span")), () => To(0), week == 0 ? "This week" : "Back to this week") { Padding = new Thickness(4, 2), CornerRadius = L.Pill }.Tip(week == 0 ? "This week" : "Back to this week"); Control body;
        if (p.Int("total") == 0) body = Text(week < 0 ? "Nothing was due that week." : week == 0 ? "Nothing is due this week." : "Nothing is due that week.", 13, L.Quiet).At(0, 20);
        else if (kind == "bars") body = Down(9, rings.Select(r => (Control)new Tap(L, Down(4, Cols("*,Auto", Text(r.Text("name"), 13), Small($"{r.Int("done")}/{r.Int("total")}")), new Filled([(RingInk(r), 1, r.Num("part"))]) { Height = 7 }), () => Ringed(r), $"{r.Text("name")}, {r.Int("done")} of {r.Int("total")} done") { Padding = new Thickness(2) }).ToArray());
        else if (kind == "line") body = Down(8, Cols("*,Auto", Text($"{p.Int("done")} of {p.Int("total")} done", 13), Small($"{p.Int("percent")}%")), new Filled(rings.Select(r => (RingInk(r), (double)r.Int("total"), r.Num("part"))).ToArray()) { Height = 8 }.Tip(p.Text("words")));
        else { var names = Down(0, rings.Take(8).Select(Ring).ToArray()); var figure = new Rings(p, wide ? 168 : 132); body = wide ? Down(10, figure.Centre(), names) : Cols("Auto,*", figure, names.At(22)); }
        return Part("Progress", Across(0, Arrow(Ic.Back, "Week before", () => To(week - 1)), back, Arrow(Ic.Next, "Week after", () => To(week + 1))), wide, body);
    }
    static Tap Arrow(Ic i, string name, Action go) => new Tap(L, new Border { Width = 26, Height = 26, Child = i.Draw(13, L.Quiet).Centre(true) }, go, name) { CornerRadius = L.Pill }.Tip(name);
    static void Ringed(J r) { if (r.Maybe("course") is { } c) Shell.Into(Course(c)); else Shell.Go(Tasks); }
    static IBrush RingInk(J r) => r.Has("color") ? Look.Brush(r.Text("color")) : L.Accent;
    static Control Ring(J r) => new Tap(L, Cols("Auto,*,Auto", new Border { Width = 8, Height = 8, CornerRadius = new CornerRadius(4), Background = RingInk(r), VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 8, 0) }, Text(r.Text("name"), 13), Small($"{r.Int("done")}/{r.Int("total")}")), () => Ringed(r), $"{r.Text("name")}, {r.Int("done")} of {r.Int("total")} done") { Padding = new Thickness(6, 3) };
    /// <summary>Parts beside each other, each as long as its share and filled as far as it is done.</summary>
    sealed class Filled((IBrush Ink, double Share, double Part)[] parts) : Control
    {
        public override void Render(DrawingContext c)
        {
            var gap = 3.0; var all = Math.Max(1e-6, parts.Sum(p => p.Share)); var w = Bounds.Width - gap * (parts.Length - 1); double x = 0, h = Bounds.Height; using var _ = c.PushClip(new RoundedRect(new Rect(Bounds.Size), h / 2));
            foreach (var (ink, share, part) in parts) { var n = w * share / all; c.FillRectangle(Look.Fade(ink, Look.Track), new Rect(x, 0, n, h)); if (part > 0) c.FillRectangle(ink, new Rect(x, 0, n * Math.Min(1, part), h)); x += n + gap; }
        }
    }
    /// <summary>A ring for each course, one inside the other, filled as its work for the week is finished.</summary>
    sealed class Rings : Control
    {
        readonly J[] rings; readonly string big, small;
        public Rings(J p, double size) { rings = p.List("rings"); big = p.Int("percent") + "%"; small = $"{p.Int("done")}/{p.Int("total")}"; Width = Height = size; VerticalAlignment = VerticalAlignment.Top; AutomationProperties.SetName(this, $"{p.Int("done")} of {p.Int("total")} done. {p.Text("words")}"); ToolTip.SetTip(this, p.Text("words")); }
        public override void Render(DrawingContext c)
        {
            double size = Width, step = Math.Min(size * .078, size * .28 / Math.Max(1, rings.Length)), wide = Math.Min(size * .056, step * .72), mid = size / 2;
            for (var i = 0; i < rings.Length; i++)
            {
                var ink = RingInk(rings[i]); double r = mid - wide / 2 - i * step, part = Math.Clamp(rings[i].Num("part"), 0, 1); c.DrawEllipse(null, new Pen(Look.Fade(ink, Look.Track), wide), new Point(mid, mid), r, r);
                // A ring nothing is finished in yet still says whose it is: a dot where it will start.
                if (part <= 0) { c.DrawEllipse(ink, null, new Point(mid, mid - r), wide / 2, wide / 2); continue; }
                var pen = new Pen(ink, wide, lineCap: PenLineCap.Round); if (part >= 1) { c.DrawEllipse(null, pen, new Point(mid, mid), r, r); continue; }
                var end = part * 2 * Math.PI - Math.PI / 2; var g = new StreamGeometry(); using (var s = g.Open()) { s.BeginFigure(new Point(mid, mid - r), false); s.ArcTo(new Point(mid + r * Math.Cos(end), mid + r * Math.Sin(end)), new Size(r, r), 0, part > .5, SweepDirection.Clockwise); s.EndFigure(false); } c.DrawGeometry(null, pen, g);
            }
            void Say(string t, double at, double y, FontWeight w) { var f = new FormattedText(t, System.Globalization.CultureInfo.CurrentCulture, FlowDirection.LeftToRight, new Typeface(L.Font, weight: w), at, L.Ink); c.DrawText(f, new Point(mid - f.Width / 2, y)); }
            Say(big, size * .155, mid - size * .145, FontWeight.Bold); Say(small, size * .085, mid + size * .04, FontWeight.Medium);
        }
    }
    static Control Grade(J g) => new Tap(L, Cols("*,Auto", Down(1, Text(g.Text("title")), Small(g.Maybe("name") ?? g.Text("on"))), Across(6, g.Has("from") ? Text(g.Text("from") + "  →", 13, L.Quiet) : null, Text(g.Text("to"), 14, null, FontWeight.SemiBold))), () => { if (g.Maybe("course") is { } c) Shell.Into(Course(c)); }, $"{g.Text("title")}, {g.Text("to")}") { Padding = new Thickness(10, 6) };

    // MARK: Courses

    static readonly Dictionary<string, Ic> shapes = new() { ["large"] = Ic.Grid, ["small"] = Ic.Small, ["list"] = Ic.Rows };
    static async Task<Control> CoursesPage()
    {
        var a = await Shell.Ask("courses"); var all = a.List("courses"); var hidden = a.List("hidden"); if (all.Length == 0 && hidden.Length == 0) return Down(0, Title("Courses"), SchoolStrip(), Nothing("No courses yet", "They come from Schoology. Sign in, or connect Chrome or another device in Settings."));
        var shape = Prefs.Text("courseShape") ?? "large"; var open = all.Sum(c => c.Int("open"));
        var body = shape == "list" ? Panel(Down(0, all.Select(Line_).ToArray())) : Wall(all, Room, shape == "small");
        return Down(0, Title("Courses", $"{all.Length} {(all.Length == 1 ? "course" : "courses")}" + (open > 0 ? $" · {open} open" : ""), Tabs([("large", "Covers"), ("small", "Small"), ("list", "List")], shape, x => { Prefs.Set("courseShape", x); _ = Shell.Here!.Render(); }, shapes), Shell.Studio != null ? null : Button("Customize", () => _ = Shell.OpenStudio(), true, Ic.Look)), SchoolStrip(), body,
            hidden.Length == 0 ? null : Down(0, Head("Hidden"), Panel(Down(0, hidden.Select(h => Row(h.Text("name"), end: Button("Show", () => _ = Shell.Act("course.save", ("id", h.Text("id")), ("hidden", false))))).ToArray()))));
    }
    static Control Wall(J[] all, double room, bool small = false) => Tiled(all.Select(c => Tile(c, small)).ToArray(), room, small ? 190 : 236, 20);
    static Grid Tiled(IReadOnlyList<Control> all, double room, double least, double gap)
    {
        var n = Math.Max(1, (int)((room + gap) / (least + gap))); var g = new Grid { ColumnDefinitions = new ColumnDefinitions(string.Join(",", Enumerable.Repeat("*", n))), RowDefinitions = new RowDefinitions(string.Join(",", Enumerable.Repeat("Auto", (all.Count + n - 1) / n + 1))), ColumnSpacing = gap, RowSpacing = gap };
        for (var i = 0; i < all.Count; i++) { Grid.SetColumn(all[i], i % n); Grid.SetRow(all[i], i / n); g.Children.Add(all[i]); } return g;
    }
    static string Said(J c) => string.Join(" · ", new[] { c.Maybe("percent"), c.Maybe("letter") }.Where(x => !string.IsNullOrEmpty(x)));
    static Control Pill(J c, string said) => new Border { Background = Look.Fade(Brushes.White, .92), CornerRadius = L.Pill, MinHeight = 24, Padding = new Thickness(10, 0), Child = Text(said, 12, Look.Brush(c.Text("pill")), FontWeight.SemiBold) };
    static ContextMenu CourseMenu(J c)
    {
        var id = c.Text("id"); var m = new ContextMenu(); foreach (var (n, go) in new (string, Action)[] { ("Name, colour and picture…", () => _ = Editors.Course(c)), (c.Flag("pinned") ? "Do not keep first" : "Keep first", () => _ = Shell.Act("course.save", ("id", id), ("pinned", !c.Flag("pinned")))), ("Hide", () => _ = Shell.Act("course.save", ("id", id), ("hidden", true))) }) { var i = new MenuItem { Header = n }; i.Click += (_, _) => go(); m.Items.Add(i); } return m;
    }
    static void OpenAt(string id, string part) { shows = part; Shell.Into(Course(id)); }
    static Control Tile(J c, bool small)
    {
        var next = c.Obj("next"); var id = c.Text("id"); var said = Said(c); var top = new Grid { Height = small ? 74 : 120 }; top.Children.Add(new Art(c.Obj("cover") ?? c, moves: true, width: 640)); var ink = Look.Brush(c.Text("text"));
        if (said != "") top.Children.Add(Pill(c, said).At(10, 10, 10, 10)); foreach (var x in top.Children.Skip(1)) { x.HorizontalAlignment = HorizontalAlignment.Left; x.VerticalAlignment = VerticalAlignment.Top; }
        Tap Tool(Ic i, string name, string part, int n = 0) => new Tap(L, Across(6, i.Draw(17, L.Quiet), n > 0 ? new Border { Background = Look.Brush(c.Text("color")), CornerRadius = new CornerRadius(9), MinWidth = 18, MinHeight = 18, Padding = new Thickness(5, 0), Child = Text($"{n}", 11, Brushes.White, FontWeight.SemiBold).Centre() } : null), () => OpenAt(id, part), n > 0 ? $"{name}, {n} open" : name) { Padding = new Thickness(8, 5), CornerRadius = L.Pill }.Tip(name);
        // The one thing that is next can be ticked where it stands.
        Control work = next == null ? Text("Nothing due", 13, L.Quiet).At(0, 7) : Cols("Auto,*,Auto", Tick(next).At(-8), new Tap(L, Text(next.Text("title"), 13), () => Shell.Show(next.Text("ref")), next.Text("title")) { Padding = new Thickness(2, 4) }, Small(next.Text("due"), next.Flag("late") ? L.Danger : null).At(8));
        var under = Down(small ? 0 : 1, Text(c.Text("name"), 16, ink, head: true), small ? Small(next?.Text("title") ?? "Nothing due") : work, small ? null : Across(2, Tool(Ic.Folder, "Materials", "materials"), Tool(Ic.Tasks, "Work", "work", c.Int("open")), Tool(Ic.Chart, "Grades", "grades")).At(-8, 2, 0, 0));
        var box = Panel(new Border { CornerRadius = L.Panels == "rule" ? default : L.Corner, ClipToBounds = true, Child = Down(0, top, new Border { Padding = new Thickness(14, 11, 14, small ? 12 : 8), Child = under }) }, new Thickness(0)); var t = new Tap(L, box, () => Shell.Into(Course(id)), $"{c.Text("name")}{(said == "" ? "" : ", " + said)}") { CornerRadius = L.Corner };
        t.Hovered += () => box.RenderTransform = t.IsPointerOver && !Art.Still ? new TranslateTransform(0, -3) : null; t.ContextMenu = CourseMenu(c); return t;
    }
    static Control Line_(J c)
    {
        var next = c.Obj("next"); var said = Said(c); var id = c.Text("id"); var t = new Tap(L, Cols("Auto,1.2*,*,Auto", new Border { Width = 66, Height = 40, CornerRadius = new CornerRadius(Math.Min(8, L.Corner.TopLeft)), ClipToBounds = true, Child = new Art(c.Obj("cover") ?? c, width: 200) }, Text(c.Text("name"), 15, Look.Brush(c.Text("text")), head: true).At(14), Room < 560 ? null : Text(next == null ? "Nothing due" : $"{next.Text("title")} · {next.Text("due")}", 13, next?.Flag("late") == true ? L.Danger : L.Quiet).At(14), Text(said, 14, null, FontWeight.SemiBold).At(14, 0, 4)), () => Shell.Into(Course(id)), $"{c.Text("name")}{(said == "" ? "" : ", " + said)}") { Padding = new Thickness(8, 7) };
        t.ContextMenu = CourseMenu(c); return t;
    }

    // MARK: Grades

    static readonly Dictionary<string, string> letters = []; static string? opened;
    static async Task<Control> GpaPage()
    {
        var a = await Shell.Ask("gpa", ("tried", new JsonObject(letters.Select(x => KeyValuePair.Create(x.Key, (JsonNode?)JsonValue.Create(x.Value)))))); var all = a.List("courses"); void Again() => _ = Shell.Here!.Render(); if (all.Length == 0) return Down(0, Title("Grades"), SchoolStrip(), Nothing("No courses yet"));
        var k = a.Int("counted"); var trying = letters.Count > 0; var cards = (await Shell.Ask("courses")).List("courses").ToDictionary(c => c.Text("id")); var list = Prefs.Flag("gradesList"); var new_ = (await Shell.Ask("today")).List("grades");
        var sum = Panel(Down(4, Text(trying ? "What if" : "GPA", 13, trying ? L.Warning : L.Quiet), Cols("Auto,*", Text(a.Text("unweighted", "None yet"), 42, head: true), Down(1, a.Has("weighted") ? Text($"{a.Text("weighted")} with extra points for honors and AP", 13, wrap: true) : null, Small(k == 0 ? "No letter grades yet. Try one at a course." : $"From {k} {(k == 1 ? "letter" : "letters")} on a 4.0 scale. Your school may count differently.", wrap: true)).At(18)), trying ? Button("Back to my grades", () => { letters.Clear(); Again(); }).At(0, 8, 0, 0) : null), new Thickness(20, 14, 20, 16));
        Control? news = new_.Length == 0 ? null : Panel(Down(2, Text("Latest changes", 13, L.Quiet).At(10, 6, 0, 2), Down(0, new_.Take(3).Select(Grade).ToArray())), new Thickness(8));
        Control Letter(J c) { var id = c.Text("id"); var now = c.Text("letter"); var p = Ui.Pick("Try another grade in " + c.Text("name"), [.. now == "" ? new (string, string)[] { ("", "None") } : [], .. a.Texts("letters").Select(x => (x, x))], now, x => { if (x != "") letters[id] = x; Again(); }); p.MinWidth = 78; p.VerticalAlignment = VerticalAlignment.Center; return p.Tip("Try another grade. Nothing is kept."); }
        Control Counted(J c) { var id = c.Text("id"); var v = c.Num("credits"); return Down(10, Across(14, Labelled("Level", Ui.Pick("Level", [("regular", "Regular"), ("honors", "Honors"), ("ap", "AP")], c.Text("level"), x => _ = Shell.Act("gpa.set", ("id", id), ("level", x)))), Labelled("Counts", Toggle("Counts", c.Flag("counts"), x => _ = Shell.Act("gpa.set", ("id", id), ("counts", x))))), Labelled("Credits", Across(6, Button("−", () => { if (v > .25) _ = Shell.Act("gpa.set", ("id", id), ("credits", v - .25)); }).Named("Fewer credits"), Text($"{v:0.##}"), Button("+", () => _ = Shell.Act("gpa.set", ("id", id), ("credits", v + .25))).Named("More credits")))); }
        void Fold(string id) { opened = opened == id ? null : id; Again(); }
        Control Card(J c)
        {
            var id = c.Text("id"); var card = cards.GetValueOrDefault(id); var ink = card == null ? null : Look.Brush(card.Text("text")); var big = c.Text("percent") is { Length: > 0 } p ? p : c.Text("letter") is { Length: > 0 } l ? l : "No grade";
            var top = new Tap(L, new Border { Height = 62, Child = new Art(card?.Obj("cover") ?? card ?? c, moves: true, width: 480) }, () => OpenAt(id, "grades"), c.Text("name")) { CornerRadius = default };
            return Panel(new Border { CornerRadius = L.Panels == "rule" ? default : L.Corner, ClipToBounds = true, Child = Down(0, top, Down(4, Cols("*,Auto", Text(c.Text("name"), 15, c.Flag("counts") ? ink : L.Quiet, head: true), Arrow(opened == id ? Ic.Up : Ic.Settings, "How it counts", () => Fold(id))), Cols("*,Auto", Text(big, big.Length > 7 ? 18 : 28, big == "No grade" ? L.Quiet : null, head: true), Letter(c)), c.Text("words") != "" ? Small(c.Text("words")) : null, opened == id ? Counted(c).At(0, 10, 0, 2) : null).At(14, 8, 12, 14)) }, new Thickness(0));
        }
        Control Line(J c) { var id = c.Text("id"); return Down(0, Cols("*,Auto,Auto", new Tap(L, Cols("Auto,*", new Border { Width = 9, Height = 9, CornerRadius = new CornerRadius(5), Background = Look.Brush(c.Text("color")), Margin = new Thickness(0, 0, 12, 0), VerticalAlignment = VerticalAlignment.Center }, Mid(Down(1, Text(c.Text("name"), 14, c.Flag("counts") ? null : L.Quiet), c.Text("words") != "" ? Small(c.Text("words")) : null))), () => Fold(id), c.Text("name")) { Padding = new Thickness(10, 8), MinHeight = 46 }, Mid(Text(c.Text("percent"), 13, L.Quiet).At(8, 0, 10)), Letter(c)).At(0, 0, 8), opened == id ? Down(10, Counted(c), Button("Open the course", () => OpenAt(id, "grades"))).At(32, 4, 10, 12) : null); }
        var tabs = Tabs([("cards", "Cards"), ("list", "List")], list ? "list" : "cards", x => { Prefs.Set("gradesList", x == "list"); Again(); }, new Dictionary<string, Ic> { ["cards"] = Ic.Grid, ["list"] = Ic.Rows });
        Control head = news == null ? sum : Room < 640 ? Down(14, sum, news) : Cols("*,20,*", sum, null, news);
        return Down(0, Title("Grades", $"{all.Length} {(all.Length == 1 ? "course" : "courses")}", tabs), SchoolStrip(), head.At(0, 0, 0, 24), list ? Panel(Down(0, all.Select(Line).ToArray())) : Tiled(all.Select(Card).ToArray(), Room, 226, 20));
    }
}

/// <summary>The day as a thin line: every class in its own colour and as wide as it is long, its name and hour under it where there is room, and a pin where now is.</summary>
sealed class Ribbon : Panel
{
    readonly J[] stops; readonly double[] share; const double Gap = 8;
    public Ribbon(J[] stops, bool names)
    {
        this.stops = stops; share = stops.Select(s => Math.Clamp(s.Num("end") - s.Num("start"), 1500, 7200)).ToArray();
        foreach (var s in stops)
        {
            bool on = s.Flag("now"), past = s.Flag("past"); var c = Look.Brush(s.Text("color")); var bar = new Grid { Height = 14 }; bar.Children.Add(new Border { Height = 5, CornerRadius = new CornerRadius(2.5), Background = past ? Look.Fade(c, .4) : on ? Look.Fade(c, .4) : c });
            if (on) bar.Children.Add(new Pin(s.Num("part"), c));
            var t = new Tap(Shell.Look, Ui.Down(3, bar, names ? Ui.Text(s.Text("title"), 13, past ? Shell.Look.Quiet : null, on ? FontWeight.SemiBold : null) : null, names ? Ui.Small(s.Text("time")) : null), () => { if (s.Maybe("course") is { } id) Shell.Into(Pages.Course(id)); else Shell.Go(Pages.Calendar); }, $"{s.Text("title")}, {s.Text("time")}, {s.Text("place")}") { Padding = new Thickness(0, 2), VerticalContentAlignment = VerticalAlignment.Top, CornerRadius = new CornerRadius(4) };
            t.With(Brushes.Transparent, Brushes.Transparent); t.Tip(string.Join("\n", new[] { s.Text("title"), $"{s.Text("time")} – {s.Text("until")}", s.Text("place") }.Where(x => x != ""))); Children.Add(t);
        }
    }
    double Wide(int i, double w) => (w - Gap * (stops.Length - 1)) * share[i] / share.Sum();
    protected override Size MeasureOverride(Size s) { var w = double.IsInfinity(s.Width) ? 700 : s.Width; var h = 0.0; for (var i = 0; i < stops.Length; i++) { Children[i].Measure(new Size(Math.Max(1, Wide(i, w)), 200)); h = Math.Max(h, Children[i].DesiredSize.Height); } return new Size(w, h); }
    protected override Size ArrangeOverride(Size s) { double x = 0; for (var i = 0; i < stops.Length; i++) { var n = Wide(i, s.Width); Children[i].Arrange(new Rect(x, 0, Math.Max(1, n), s.Height)); x += n + Gap; } return s; }
    sealed class Pin(double part, IBrush ink) : Control
    {
        public override void Render(DrawingContext c) { var x = Math.Clamp(part, 0, 1) * Bounds.Width; c.DrawRectangle(ink, null, new RoundedRect(new Rect(0, 4.5, x, 5), 2.5)); c.DrawEllipse(Shell.Look.Ground, null, new Point(Math.Clamp(x, 7, Math.Max(7, Bounds.Width - 7)), 7), 7.5, 7.5); c.DrawEllipse(ink, null, new Point(Math.Clamp(x, 7, Math.Max(7, Bounds.Width - 7)), 7), 5.5, 5.5); }
    }
}
