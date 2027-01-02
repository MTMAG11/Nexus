using System.Globalization;
using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using static Nexus.Ui;
namespace Nexus;

static partial class Pages
{
    public static readonly Page Today = new("today", TodayPage), Tasks = new("tasks", TasksPage), Calendar = new("calendar", CalendarPage, true), Courses = new("courses", CoursesPage), Settings = new("settings", SettingsPage), Appearance = new("appearance", AppearancePage), Devices = new("devices", DevicesPage);
    public static Page Course(string id) => new("course " + id, () => CoursePage(id));
    static Control Title(string s, string? sub = null, params Control?[] tools) => Cols("*,Auto", Down(2, Text(L.Title(s), 28, head: true).Role(), string.IsNullOrEmpty(sub) ? null : Text(sub, 14, L.Quiet)), Across(6, tools)).At(4, 4, 0, 14);
    static double Room => Shell.Here!.Bounds.Width - (Shell.Here.Bounds.Width < 900 ? 66 : 212) - (Shell.Shown != null || Shell.Studio != null ? 410 : 0) - 44;
    /// <summary>Lists side by side where the window has room, each kept short enough to read.</summary>
    static Control Beside(IReadOnlyList<Control> left, IReadOnlyList<Control> right) { if (Room < 640 || left.Count == 0 || right.Count == 0) return Down(0, [.. left, .. right]); var g = Cols("*,20,*", Down(0, [.. left]), null, Down(0, [.. right])); return g; }

    /// <summary>Lines stay short enough to read, and start where every page starts.</summary>
    static Control Short(Control c, double w) { c.Width = Math.Max(300, Math.Min(Room, w)); c.HorizontalAlignment = HorizontalAlignment.Left; return c; }

    // MARK: Today

    static async Task<Control> TodayPage()
    {
        var t = await Shell.Ask("today"); var line = t.Obj("line"); var stops = line?.List("stops") ?? []; var lists = t.List("lists");
        var near = lists.Where(x => x.Text("kind") != "soon" && x.Text("title") is not ("Tomorrow" or "Coming up")).ToArray(); var later = lists.Except(near).ToArray();
        var all = Down(0, Cols("*,Auto", Down(3, Text(t.Text("date"), 14, L.Accent, FontWeight.SemiBold), Text(L.Title(t.Text("sentence")), 32, head: true, wrap: true).Role()), Shell.Studio != null ? null : Centred(Button("Customize", () => _ = Shell.OpenStudio(), icon: Ic.Look))).At(4, 4, 0, 18)); var left = new List<Control>();
        foreach (var d in line?.List("allDay") ?? []) all.Children.Add(Across(8, new Border { Width = 8, Height = 8, CornerRadius = new CornerRadius(4), Background = Look.Brush(d.Text("color")), VerticalAlignment = VerticalAlignment.Center }, Text(d.Text("title"))).At(4, 0, 0, 8));
        if (await BreakQuestion() is { } ask) all.Children.Add(ask);
        if (stops.Length > 0) left.Add(DayBand(stops, Room < 760 ? Room : Room * .58));
        if (t.Has("nothing")) all.Children.Add(Nothing(t.Flag("empty") ? "" : t.Text("nothing"), t.Flag("empty") ? "Add a task, or connect Chrome or another device in Settings." : null));
        var right = Sections(later).ToList(); if (t.List("grades") is { Length: > 0 } g) right.Add(Down(0, Head("New grades"), Panel(Down(0, g.Select(Grade).ToArray()))));
        if (t.Obj("progress") is { } p) right.Add(Down(0, Head("This week"), Panel(Cols("Auto,*", new Rings(p), Down(0, p.List("rings").Take(7).Select(Ring).ToArray()).At(18, 0, 0, 0)), new Thickness(16, 14))));
        if (t.List("courses") is { Length: > 0 } cs) left.Add(Down(0, Head("Courses"), Wall(cs, Room < 760 ? Room : Room * .58))); right.InsertRange(0, Sections(near));
        if (Room < 760) { left.AddRange(right); all.Children.Add(Down(0, [.. left])); } else all.Children.Add(Cols("1.38*,24,*", Down(0, [.. left]), null, Down(0, [.. right]).At(0, -20))); return all;
    }
    static IBrush RingInk(J r) => r.Has("color") ? Look.Brush(r.Text("color")) : L.Accent;
    static Control Ring(J r) => new Tap(L, Cols("Auto,*,Auto", new Border { Width = 8, Height = 8, CornerRadius = new CornerRadius(4), Background = RingInk(r), VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 8, 0) }, Text(r.Text("name"), 13), Small($"{r.Int("done")}/{r.Int("total")}")), () => { if (r.Maybe("course") is { } c) Shell.Into(Course(c)); else Shell.Go(Tasks); }, $"{r.Text("name")}, {r.Int("done")} of {r.Int("total")} done") { Padding = new Thickness(6, 4) };
    /// <summary>A ring for each course, one inside the other, filled as its work for the week is finished.</summary>
    sealed class Rings : Control
    {
        readonly J[] rings; readonly string big, small;
        public Rings(J p) { rings = p.List("rings"); big = p.Int("percent") + "%"; small = $"{p.Int("done")}/{p.Int("total")}"; Width = Height = 132; VerticalAlignment = VerticalAlignment.Top; AutomationProperties.SetName(this, $"{p.Int("done")} of {p.Int("total")} done this week. {p.Text("words")}"); ToolTip.SetTip(this, p.Text("words")); }
        public override void Render(DrawingContext c)
        {
            double size = Width, step = Math.Min(size * .062, size * .235 / Math.Max(1, rings.Length)), wide = Math.Min(size * .042, step * .68), mid = size / 2;
            for (var i = 0; i < rings.Length; i++)
            {
                var ink = RingInk(rings[i]); double r = mid - wide / 2 - i * step, part = Math.Clamp(rings[i].Num("part"), 0, 1); c.DrawEllipse(null, new Pen(Look.Fade(ink, .24), wide), new Point(mid, mid), r, r); if (part <= 0) continue;
                var pen = new Pen(ink, wide, lineCap: PenLineCap.Round); if (part >= 1) { c.DrawEllipse(null, pen, new Point(mid, mid), r, r); continue; }
                var end = part * 2 * Math.PI - Math.PI / 2; var g = new StreamGeometry(); using (var s = g.Open()) { s.BeginFigure(new Point(mid, mid - r), false); s.ArcTo(new Point(mid + r * Math.Cos(end), mid + r * Math.Sin(end)), new Size(r, r), 0, part > .5, SweepDirection.Clockwise); s.EndFigure(false); } c.DrawGeometry(null, pen, g);
            }
            void Say(string t, double at, double y, FontWeight w) { var f = new FormattedText(t, System.Globalization.CultureInfo.CurrentCulture, FlowDirection.LeftToRight, new Typeface(FontFamily.Default, weight: w), at, L.Ink); c.DrawText(f, new Point(mid - f.Width / 2, y)); }
            Say(big, 21, mid - 20, FontWeight.Bold); Say(small, 12, mid + 5, FontWeight.Medium);
        }
    }
    /// <summary>What is on now, large over its picture, and under it the whole day to scale: a lesson twice as long is twice as wide, and a free hour is a gap.</summary>
    static Control DayBand(J[] stops, double room)
    {
        var s = stops.FirstOrDefault(x => x.Flag("now")) ?? stops.FirstOrDefault(x => !x.Flag("past")); Control strip = room >= 640 ? new Strip(stops) { Height = 52 } : Down(0, stops.Where(x => !x.Flag("past") && x != s).Select(Stop).ToArray());
        if (s == null) return Panel(strip, new Thickness(12, 10));
        var now = s.Flag("now"); var w = Brushes.White; var over = Cols("*,Auto", Down(1, Text(now ? "Now · until " + s.Text("until") : "Next · " + s.Text("time"), 13, w), Text(s.Text("title"), 30, w, head: true), s.Has("place") ? Text(s.Text("place"), 14, w) : null), now ? Down(-4, Text($"{s.Int("left")}", 44, w, FontWeight.Light).Centre(), Text("min left", 12, w).Centre()) : Text(s.Text("soon"), 18, w)); over.VerticalAlignment = VerticalAlignment.Bottom; ((Control)over.Children[1]).VerticalAlignment = VerticalAlignment.Bottom;
        var picture = new Grid { Height = 176 }; picture.Children.Add(s.Obj("cover") is { } c ? new Art(c, moves: true) : new Border { Background = Look.Brush(s.Text("color")) }); picture.Children.Add(new Border { Background = Down_(.05, .72) }); picture.Children.Add(new Border { Padding = new Thickness(22, 16), Child = over });
        if (now) picture.Children.Add(new Border { VerticalAlignment = VerticalAlignment.Bottom, Height = 3, Background = Look.Fade(w, .3), Child = new Border { HorizontalAlignment = HorizontalAlignment.Left, Background = w, RenderTransformOrigin = new RelativePoint(0, 0, RelativeUnit.Relative), Child = new Share(s.Num("part")) } });
        var band = Panel(new Border { CornerRadius = L.Panels == "rule" ? default : L.Corner, ClipToBounds = true, Child = Down(0, picture, new Border { Padding = new Thickness(12, 10, 12, 12), Child = strip }) }, new Thickness(0)); if (s.Maybe("course") is { } id) { picture.Cursor = new Cursor(StandardCursorType.Hand); picture.PointerPressed += (_, e) => { if (e.GetCurrentPoint(picture).Properties.IsLeftButtonPressed) Shell.Into(Course(id)); }; } return band;
    }
    /// <summary>One thing of the day on a line of its own, where the day to scale would have no room for words.</summary>
    static Control Stop(J x) => new Tap(L, Cols("70,Auto,*,Auto", Small(x.Text("time")), new Border { Width = 8, Height = 8, CornerRadius = new CornerRadius(4), Background = Look.Brush(x.Text("color")), VerticalAlignment = VerticalAlignment.Center, Margin = new Thickness(0, 0, 10, 0) }, Text(x.Text("title"), 14), Small(x.Maybe("soon") ?? x.Text("place"))), () => { if (x.Maybe("course") is { } id) Shell.Into(Course(id)); else Shell.Go(Calendar); }, $"{x.Text("title")}, {x.Text("time")}") { Padding = new Thickness(8, 6) };
    static IBrush Down_(double a, double b) => new LinearGradientBrush { StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative), EndPoint = new RelativePoint(0, 1, RelativeUnit.Relative), GradientStops = { new GradientStop(Color.FromArgb((byte)(a * 255), 0, 0, 0), .2), new GradientStop(Color.FromArgb((byte)(b * 255), 0, 0, 0), 1) } };
    /// <summary>Takes a part of the width its place has.</summary>
    sealed class Share(double part) : Control { protected override Size MeasureOverride(Size s) => new(double.IsInfinity(s.Width) ? 0 : s.Width * Math.Clamp(part, 0, 1), 3); }
    static Control Grade(J g) => new Tap(L, Cols("*,Auto", Down(1, Text(g.Text("title")), Small(g.Maybe("name") ?? g.Text("on"))), Across(6, g.Has("from") ? Text(g.Text("from") + "  →", 13, L.Quiet) : null, Text(g.Text("to"), 14, null, FontWeight.SemiBold))), () => { if (g.Maybe("course") is { } c) Shell.Into(Course(c)); }, $"{g.Text("title")}, {g.Text("to")}") { Padding = new Thickness(10, 6) };

    // MARK: Tasks

    static string filter = "all";
    static async Task<Control> TasksPage()
    {
        var t = await Shell.Ask("tasks", ("filter", filter)); var s = t.List("sections"); var all = Down(0, Title("Tasks"), Chips(t.List("filters").Select(f => (f.Text("id"), f.Text("name"))), filter, f => { filter = f; _ = Shell.Here!.Render(); }));
        if (s.All(x => x.List("items").Length == 0)) { all.Children.Add(Nothing(filter == "done" ? "Nothing done yet" : "Nothing to do")); return all; }
        var parts = Sections(s).ToList(); foreach (var p in parts) all.Children.Add(p); return Short(all, 860);
    }

    static Func<string> asked = () => "";
    public static Page Search(Func<string> text) { asked = text; return new("search", async () => {
        var r = (await Shell.Ask("search", ("text", asked()))).List("results"); if (r.Length == 0) return Nothing(asked().Trim().Length > 1 ? "Nothing found" : "Keep typing");
        return Short(Down(0, Title("Search"), Panel(Down(0, r.Select(x => Row(x.Text("title"), Cut(x.Text("sub")), x.Has("course") ? Ic.Courses : x.Has("ref") ? Ic.Tasks : Ic.Calendar, () => { if (x.Maybe("ref") is { } w) Shell.Show(w); else if (x.Maybe("course") is { } c) Shell.Into(Course(c)); else { if (x.Maybe("day") is { } d) day = DateOnly.Parse(d[..10]); Shell.Go(Calendar); } })).ToArray()))), 860); }); }
    static string Cut(string s) => s.Length > 140 ? s[..140] + "…" : s;

    // MARK: One piece of work, beside the page

    public static async Task<Control?> Pane(string id)
    {
        var a = await Shell.Ask("work", ("ref", id)); if (a.Obj("work") is not { } w) return null; bool done = w.Flag("done"), mine = w.Flag("mine"), cover = w.Has("cover"); var ink = cover ? Brushes.White : L.Ink;
        var more = Icon(Ic.More, "More", () => { }, ink); var menu = Menu(w); more.ContextMenu = menu; more.Click += (_, _) => menu.Open(more);
        var tools = Cols("*,Auto", null, Across(4, mine ? Icon(Ic.Edit, "Edit", () => _ = Editors.Task(id), ink) : null, more, Icon(Ic.Close, "Close", () => Shell.Show(null), ink, keys: "Esc"))).At(8, 8, 8, 0); tools.VerticalAlignment = VerticalAlignment.Top;
        var top = new Grid(); if (cover) { top.Height = 128; top.Children.Add(new Art(w.Obj("cover")!, moves: Shell.At != "today")); } top.Children.Add(tools);
        var facts = new[] { w.Maybe("score") is { } sc ? "Score " + sc : null, w.Maybe("handIn"), w.Maybe("folder"), w.Maybe("project"), w.Maybe("repeats") is { Length: > 0 } r ? "Repeats " + r : null }.Where(x => !string.IsNullOrEmpty(x)).ToArray();
        var notes = Field(w.Text("notes"), mine ? "Notes" : "Only for you", true); var keep = Button("Save", () => _ = mine ? Shell.Act("task.save", ("id", w.Text("id")), ("notes", notes.Text ?? "")) : Shell.Act("work.save", ("ref", id), ("notes", notes.Text ?? "")), true); keep.IsVisible = false; keep.HorizontalAlignment = HorizontalAlignment.Right; notes.TextChanged += (_, _) => keep.IsVisible = (notes.Text ?? "") != w.Text("notes");
        var course = w.Maybe("course") is { Length: > 0 } cn ? new Tap(L, Text(cn, 13, Look.Brush(w.Text("color")), FontWeight.SemiBold), () => Shell.Into(Course(w.Text("courseID"))), cn) { Padding = new Thickness(4, 2), Margin = new Thickness(-4, 0, 0, 0), HorizontalAlignment = HorizontalAlignment.Left } : null;
        var files = w.List("files"); var inside = Down(6, course, Text(w.Text("title"), 20, wrap: true, head: true).Role(), Text(w.Text("dueLong"), 14, w.Flag("late") || w.Flag("missing") ? L.Danger : L.Quiet, wrap: true), facts.Length > 0 ? Small(string.Join(" · ", facts), wrap: true) : null,
            Across(8, Button(done ? "Done" : "Mark done", () => _ = Shell.Act("done", ("ref", id), ("done", !done)), !done, Ic.Check), w.Maybe("url") is { } u ? Button("Schoology", () => _ = Browsers.Open(u), icon: Ic.Open).Tip("Open in the browser") : null).At(0, 8, 0, 4), done ? null : Across(8, Button("Focus", () => FocusOn(id), icon: Ic.Play), Button("Set time aside", () => _ = Editors.Plan(id), icon: Ic.Clock)),
            a.List("plans").Length == 0 ? null : Down(0, Head("Time set aside"), Down(0, a.List("plans").Select(p => Row(p.Text("words"), null, Ic.Clock, end: Across(0, p.Flag("done") ? null : Icon(Ic.Check, "This is done", () => _ = Shell.Act("plan.done", ("id", p.Text("id"))), L.Quiet, 15), Icon(Ic.Close, "Remove", () => _ = Shell.Act("plan.delete", ("id", p.Text("id"))), L.Quiet, 15)))).ToArray()).At(-10, 0)),
            w.Maybe("text") is { } tx && tx.Trim().Length > 0 ? new SelectableTextBlock { Text = tx, TextWrapping = TextWrapping.Wrap, FontFamily = L.Font, FontSize = 14 * L.Scale, Foreground = L.Ink, LineHeight = 21 * L.Scale }.At(0, 8) : null, w.Flag("preview") ? Small("Only the beginning is known. The rest is on Schoology.", wrap: true) : null,
            files.Length > 0 ? Down(0, Head("Materials", files.Length), Down(0, files.Select(File).ToArray()).At(-10, 0)) : null, Down(0, Head(mine ? "Notes" : "My notes"), Down(8, notes, keep)), w.Maybe("checked") is { } ck ? Small(ck, wrap: true).At(0, 6) : null);
        return Panel(new Border { CornerRadius = L.Panels == "rule" ? default : L.Corner, ClipToBounds = true, Child = new Grid { RowDefinitions = new RowDefinitions("Auto,*"), Children = { top, In(1, new ScrollViewer { Content = inside.At(20, cover ? 16 : 0, 20, 20) }) } } }, new Thickness(0)).Named(w.Text("title"));
    }
    static Control In(int row, Control c) { Grid.SetRow(c, row); return c; }
    static Control File(J f) => Row(f.Text("title"), f.Maybe("of"), f.Text("title").Contains('.') ? Ic.File : Ic.Link, () => _ = Browsers.Open(f.Text("url")), Ic.Open.Draw(15, L.Quiet));

    // MARK: Courses

    static async Task<Control> CoursesPage()
    {
        var a = await Shell.Ask("courses"); var all = a.List("courses"); var hidden = a.List("hidden"); if (all.Length == 0 && hidden.Length == 0) return Down(0, Title("Courses"), Nothing("No courses yet", "They come from Schoology, through Nexus in your browser or on another device."));
        return Down(0, Title("Courses", null, Button("GPA", () => Shell.Into(GPA)), Shell.Studio != null ? null : Button("Customize", () => _ = Shell.OpenStudio(), icon: Ic.Look)), Wall(all, Room), hidden.Length == 0 ? null : Down(0, Head("Hidden"), Panel(Down(0, hidden.Select(h => Row(h.Text("name"), end: Button("Show", () => _ = Shell.Act("course.save", ("id", h.Text("id")), ("hidden", false))))).ToArray()))));
    }
    static Tap Centred(Tap t) { t.VerticalAlignment = VerticalAlignment.Center; return t; }
    static Control Wall(J[] all, double room)
    {
        var n = Math.Max(1, (int)((room + 16) / 232)); var g = new Grid { ColumnDefinitions = new ColumnDefinitions(string.Join(",", Enumerable.Repeat("*", n))), RowDefinitions = new RowDefinitions(string.Join(",", Enumerable.Repeat("Auto", (all.Length + n - 1) / n + 1))), ColumnSpacing = 16, RowSpacing = 16 };
        for (var i = 0; i < all.Length; i++) { var c = Tile(all[i]); Grid.SetColumn(c, i % n); Grid.SetRow(c, i / n); g.Children.Add(c); }
        return g;
    }
    static Control Tile(J c)
    {
        var next = c.Obj("next"); var id = c.Text("id"); var said = string.Join(" · ", new[] { c.Maybe("percent"), c.Maybe("letter") }.Where(x => !string.IsNullOrEmpty(x))); var top = new Grid { Height = 112 }; top.Children.Add(new Art(c.Obj("cover") ?? c, moves: true, width: 640));
        if (said != "") top.Children.Add(new Border { Background = Look.Fade(Brushes.White, .9), CornerRadius = new CornerRadius(12), Padding = new Thickness(9, 3), Margin = new Thickness(9), HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Child = Text(said, 12, Look.Brush(c.Text("pill")), FontWeight.SemiBold) });
        var under = Down(2, Text(c.Text("name"), 16, Look.Brush(c.Text("text")), head: true), Text(next?.Text("title") ?? "Nothing due", 13, next == null ? L.Quiet : null), Small(next?.Text("due") ?? " ", next?.Flag("late") == true ? L.Danger : null));
        var box = Panel(new Border { CornerRadius = L.Panels == "rule" ? default : L.Corner, ClipToBounds = true, Child = Down(0, top, new Border { Padding = new Thickness(14, 10, 14, 12), Child = under }) }, new Thickness(0)); var t = new Tap(L, box, () => Shell.Into(Course(id)), $"{c.Text("name")}{(said == "" ? "" : ", " + said)}") { CornerRadius = L.Corner };
        t.Hovered += () => box.RenderTransform = t.IsPointerOver && !Art.Still ? new TranslateTransform(0, -3) : null;
        var m = new ContextMenu(); foreach (var (n, go) in new (string, Action)[] { ("Name, colour and picture…", () => _ = Editors.Course(c)), (c.Flag("pinned") ? "Do not keep first" : "Keep first", () => _ = Shell.Act("course.save", ("id", id), ("pinned", !c.Flag("pinned")))), ("Hide", () => _ = Shell.Act("course.save", ("id", id), ("hidden", true))) }) { var i = new MenuItem { Header = n }; i.Click += (_, _) => go(); m.Items.Add(i); } t.ContextMenu = m; return Panel(t, new Thickness(0));
    }
    static string shows = "work";
    static async Task<Control> CoursePage(string id)
    {
        var c = (await Shell.Ask("course", ("id", id))).Obj("course"); if (c == null) return Nothing("This course is not here any more"); var folders = c.List("folders"); var w = Brushes.White;
        var parts = new List<(string, string)> { ("work", "Work") }; if (folders.Length > 0) parts.Add(("materials", "Materials")); parts.Add(("grades", "Grades")); var part = parts.Any(p => p.Item1 == shows) ? shows : "work";
        var head = new Grid { Height = 190 }; head.Children.Add(new Art(c.Obj("cover") ?? c, moves: true)); head.Children.Add(new Border { Background = Down_(0, .7) }); var line = Cols("*,Auto", Text(c.Text("name"), 30, w, head: true).Role(), Text(c.Maybe("percent") ?? c.Text("letter"), 30, w, FontWeight.Light)).At(22, 0, 22, 16); line.VerticalAlignment = VerticalAlignment.Bottom; head.Children.Add(line);
        var tools = Across(6, c.Maybe("url") is { } u ? Icon(Ic.Open, "Open in Schoology", () => _ = Browsers.Open(u), w) : null, Icon(Ic.Look, "Name, colour and picture", () => _ = Editors.Course(c), w)).At(0, 12, 12); tools.HorizontalAlignment = HorizontalAlignment.Right; tools.VerticalAlignment = VerticalAlignment.Top; head.Children.Add(tools);
        var all = Down(0, Panel(new Border { CornerRadius = L.Corner, ClipToBounds = true, Child = head }, new Thickness(0)).At(0, 4, 0, 14), parts.Count > 1 ? Chips(parts, part, p => { shows = p; _ = Shell.Here!.Render(); }) : null);
        if (part == "materials") foreach (var f in folders) all.Children.Add(Down(0, Head(f.Text("name")), Panel(Down(0, [.. f.List("files").Select(File), .. f.List("items").Select(x => Work(x, false))]))));
        else if (part == "grades") all.Children.Add(await Sheet(id, Look.Brush(c.Text("ink"))));
        else { var s = c.List("work"); if (s.Length == 0) all.Children.Add(Nothing("No open work")); foreach (var x in Sections(s, false)) all.Children.Add(x); }
        return all;
    }

    // MARK: Calendar

    static DateOnly? day; static bool month; static int starts = 1;
    static async Task<Control> CalendarPage()
    {
        var today = DateOnly.Parse(Shell.Today); var at = day ?? today; DateOnly First(DateOnly d) => d.AddDays(-(((int)d.DayOfWeek - (starts - 1) + 7) % 7)); var first = First(month ? new DateOnly(at.Year, at.Month, 1) : at);
        var a = await Shell.Ask("days", ("from", first.ToString("yyyy-MM-dd")), ("days", month ? 42 : 7), ("hours", !month), ("month", at.ToString("yyyy-MM-dd"))); if (a.Int("weekStart") is > 0 and var ws && ws != starts) { starts = ws; return await CalendarPage(); }
        var days = a.List("days"); void Move(int n) { day = month ? at.AddMonths(n) : at.AddDays(7 * n); _ = Shell.Here!.Render(); }
        var title = Title(a.Text("title"), null, day == null || day == today ? null : Button("Today", () => { day = null; _ = Shell.Here!.Render(); }), Icon(Ic.Back, month ? "Month before" : "Week before", () => Move(-1)), Icon(Ic.Next, month ? "Next month" : "Next week", () => Move(1)), Button(month ? "Week" : "Month", () => { month = !month; _ = Shell.Here!.Render(); }), Button("New event", () => _ = Editors.Event(null, "", at.ToString("yyyy-MM-dd"), 960), icon: Ic.Plus));
        var g = new Grid { RowDefinitions = new RowDefinitions("Auto,Auto,*"), Margin = new Thickness(20, 4, 24, 16) }; g.Children.Add(title);
        if (month)
        {
            var names = new Grid { ColumnDefinitions = new ColumnDefinitions("*,*,*,*,*,*,*") }; for (var i = 0; i < 7; i++) { var t = Small(days[i].Text("weekday")).At(8, 0, 0, 6); Grid.SetColumn(t, i); names.Children.Add(t); } g.Children.Add(In(1, names));
            var weeks = days.Length / 7; if (days.Skip(35).All(d => DateOnly.Parse(d.Text("day")).Month != at.Month)) weeks = 5; var cells = new Grid { ColumnDefinitions = new ColumnDefinitions("*,*,*,*,*,*,*"), RowDefinitions = new RowDefinitions(string.Join(",", Enumerable.Repeat("*", weeks))) };
            for (var i = 0; i < weeks * 7; i++) { var c = Cell(days[i], DateOnly.Parse(days[i].Text("day")).Month == at.Month); Grid.SetColumn(c, i % 7); Grid.SetRow(c, i / 7); cells.Children.Add(c); } g.Children.Add(In(2, Panel(cells, new Thickness(0)))); return g;
        }
        var top = new Grid { ColumnDefinitions = new ColumnDefinitions("56,*,*,*,*,*,*,*"), Margin = new Thickness(0, 0, 14, 6) };
        for (var i = 0; i < days.Length; i++)
        {
            var d = days[i]; var on = d.Flag("today"); var quiet = d.List("items").Where(x => x.Flag("allDay") || x.Flag("deadline") && x.Text("time") == "Tonight").ToArray();
            var c = Down(3, Across(6, Text(d.Text("weekday"), 12, L.Quiet), new Border { Background = on ? L.Accent : Brushes.Transparent, CornerRadius = new CornerRadius(12), Padding = new Thickness(7, 1), Child = Text($"{d.Int("number")}", 14, on ? L.OnAccent : L.Ink, on ? FontWeight.Bold : null) }, Small(d.Maybe("closed") ?? d.Text("label"))).At(6)); foreach (var x in quiet.Take(3)) c.Children.Add(Chip(x, d)); if (quiet.Length > 3) c.Children.Add(Small($"{quiet.Length - 3} more").At(6)); Grid.SetColumn(c, i + 1); top.Children.Add(c);
        }
        g.Children.Add(In(1, top)); var hours = new Hours(days, a.Int("nowMinute")); g.Children.Add(In(2, new ScrollViewer { Content = hours, Offset = new Vector(0, hours.First) })); return g;
    }
    static Control Chip(J x, J d) { var c = Look.Hex(x.Text("color")); return new Tap(L, Text(x.Text("title"), 12, x.Flag("done") ? L.Quiet : L.Ink), () => Open(x, d), $"{x.Text("title")}, {x.Text("time")}") { Padding = new Thickness(6, 0), MinHeight = 20, Margin = new Thickness(2, 0), BorderBrush = new SolidColorBrush(c), BorderThickness = new Thickness(3, 0, 0, 0) }.With(Tint(c, .22), Tint(c, .34)).Tip(x.Text("title")); }
    static IBrush Tint(Color c, double a) => new SolidColorBrush(Look.Mix(((ISolidColorBrush)L.Panel).Color, c, a));
    static Control Cell(J d, bool inside)
    {
        var on = d.Flag("today"); var things = d.List("items").Where(x => !x.Flag("class")).ToArray(); var s = Down(2, Across(4, new Border { Background = on ? L.Accent : Brushes.Transparent, CornerRadius = new CornerRadius(11), Padding = new Thickness(6, 1), Child = Text($"{d.Int("number")}", 12, on ? L.OnAccent : inside ? L.Ink : L.Quiet, on ? FontWeight.Bold : null) }, d.Maybe("closed") is { } c ? Small(c) : null)); foreach (var x in things.Take(4)) s.Children.Add(Chip(x, d)); if (things.Length > 4) s.Children.Add(Small($"{things.Length - 4} more").At(6));
        var b = new Border { BorderBrush = L.Line, BorderThickness = new Thickness(0, 0, 1, 1), Background = inside ? Brushes.Transparent : Look.Fade(L.Ink, .03), Padding = new Thickness(3), ClipToBounds = true, Child = s }; b.DoubleTapped += (_, _) => { day = DateOnly.Parse(d.Text("day")); month = false; _ = Shell.Here!.Render(); }; return b;
    }
    public static void Open(J x, J? d) { if (x.Maybe("link") is { } u && u.StartsWith("https://")) { GoogleHere.Process(u); return; } if (x.Maybe("ref") is { } r) Shell.Show(r); else if (x.Obj("event") is { } e) _ = Editors.Event(e, x.Text("title"), d?.Text("day") ?? Shell.Today, 0); else if (x.Maybe("course") is { } c) Shell.Into(Course(c)); }

    // MARK: The first screen

    public static async Task<Control> Welcome()
    {
        var w = Brushes.White; var g = new Grid { Margin = new Thickness(0, -48, 0, 0) }; g.Children.Add(new Art(J.Parse("""{"kind":"art","file":"hanami","color":"#20222a"}"""), moves: false, wide: true)); g.Children.Add(new Border { Background = new LinearGradientBrush { StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative), EndPoint = new RelativePoint(1, 0, RelativeUnit.Relative), GradientStops = { new GradientStop(Color.Parse("#e6101218"), 0), new GradientStop(Color.Parse("#00101218"), .75) } } });
        var light = Look.Brush("#ffffff"); var dark = Look.Brush("#20222a"); Tap B(string t, Action go, IBrush back, IBrush ink) { var b = Button(t, go, ink: ink); b.MinHeight = 44; b.HorizontalAlignment = HorizontalAlignment.Stretch; return b.With(back, Look.Fade(back, .85)); }
        var could = (await Shell.Ask("drive")).Flag("could"); var s = Down(12, Text("Nexus", 46, w, FontWeight.Bold), Text("Your school day, your way.", 18, w).At(0, 0, 0, 18), B("I use Nexus in Chrome", async () => { if (await Shell.Act("account.local") != null) Shell.Into(Browser); }, L.Accent, L.OnAccent), B("I have Nexus on another device", () => _ = Editors.Code(), light, dark), could ? B("I have Nexus in Google Drive", async () => { if (await Shell.Act("account.local") != null) Shell.Into(Drive); }, light, dark) : null, B("See a sample", () => _ = Shell.Act("account.sample"), Look.Fade(w, .14), w)); s.Width = 340; s.HorizontalAlignment = HorizontalAlignment.Left; s.VerticalAlignment = VerticalAlignment.Center; s.Margin = new Thickness(64, 0); g.Children.Add(s); return g;
    }
}

/// <summary>The day to scale, from its first thing to its last.</summary>
sealed class Strip : Panel
{
    readonly J[] stops; readonly double from, to;
    public Strip(J[] stops)
    {
        this.stops = stops; from = stops.Min(s => s.Num("start")); to = Math.Max(stops.Max(s => s.Num("end")), from + 3600);
        foreach (var s in stops)
        {
            var on = s.Flag("now"); var c = Look.Hex(s.Text("color")); var t = new Tap(L, Down(0, Text(s.Text("title"), 13, null, on ? FontWeight.SemiBold : null), Shell.Here!.Bounds.Width < 900 ? null : Small(s.Text("time"))), () => { if (s.Maybe("course") is { } id) Shell.Into(Pages.Course(id)); else Shell.Go(Pages.Calendar); }, $"{s.Text("title")}, {s.Text("time")}, {s.Text("place")}") { Padding = new Thickness(8, 4, 4, 4), BorderBrush = new SolidColorBrush(c), BorderThickness = new Thickness(0, 3, 0, 0), CornerRadius = default, Opacity = s.Flag("past") ? .55 : 1, ClipToBounds = true }.Tip($"{s.Text("title")}\n{s.Text("time")} – {s.Text("until")}" + (s.Has("place") ? "\n" + s.Text("place") : ""));
            var p = ((ISolidColorBrush)L.Panel).Color; Children.Add(t.With(new SolidColorBrush(Look.Mix(p, c, on ? .26 : .09)), new SolidColorBrush(Look.Mix(p, c, on ? .34 : .2))));
        }
    }
    protected override Size MeasureOverride(Size s) { var w = double.IsInfinity(s.Width) ? 600 : s.Width; for (var i = 0; i < stops.Length; i++) Children[i].Measure(new Size(Wide(i, w), 52)); return new Size(w, 52); }
    double Wide(int i, double w) => Math.Max(12, (stops[i].Num("end") - stops[i].Num("start")) * w / (to - from) - 3);
    protected override Size ArrangeOverride(Size s)
    {
for (var i = 0; i < stops.Length; i++) Children[i].Arrange(new Rect((stops[i].Num("start") - from) * s.Width / (to - from), 0, Wide(i, s.Width), s.Height)); return s;
    }
}
/// <summary>Grades over time, as one line.</summary>
/// <summary>A week, hour by hour. Things that are the student's own can be dragged to another time or day; an empty place takes a new event.</summary>
sealed class Hours : Panel
{
    const double Hour = 56, Gutter = 56; readonly J[] days; readonly int now; readonly List<(J X, int Day, Control C)> all = []; public double First { get; }
    (Control C, J X, int Day, Point From)? held; Vector moved;
    public Hours(J[] days, int now)
    {
        this.days = days; this.now = now; Background = Brushes.Transparent; Height = Hour * 24; Children.Add(new Lines(this, false) { IsHitTestVisible = false }); var from = days.SelectMany(d => d.List("hours")).Select(x => x.Int("from")).DefaultIfEmpty(480).Min(); First = Math.Max(0, (from - 25) * Hour / 60);
        for (var i = 0; i < days.Length; i++) foreach (var x in days[i].List("hours"))
        {
            var n = i; var d = days[i]; var c = Look.Hex(x.Text("color")); var p = ((ISolidColorBrush)L.Panel).Color; var a = x.Flag("class") ? .14 : .28; var len = x.Int("to") - x.Int("from"); IBrush T(double k) => new SolidColorBrush(Look.Mix(p, c, k));
            var t = new Tap(L, Down(0, Text(x.Text("title"), 12, x.Flag("done") ? L.Quiet : null, FontWeight.Medium), len >= 40 && x.Text("sub") != "" ? Small(x.Text("sub")) : null), () => { }, $"{x.Text("title")}, {x.Text("time")}, {d.Text("name")}") { VerticalContentAlignment = VerticalAlignment.Top, Padding = new Thickness(6, 2, 3, 2), BorderBrush = new SolidColorBrush(c), BorderThickness = new Thickness(3, 0, 0, 0), ClipToBounds = true }.With(T(a), T(a + .1)).Tip($"{x.Text("title")}\n{x.Text("time")}" + (x.Text("sub") != "" ? "\n" + x.Text("sub") : ""));
            t.Click += (_, _) => { if (moved == default) Pages.Open(x, d); };
            if (x.Obj("event")?.Flag("movable") == true)
            {
                t.AddHandler(PointerPressedEvent, (_, e) => { held = (t, x, n, e.GetPosition(this)); moved = default; }, Avalonia.Interactivity.RoutingStrategies.Tunnel);
                t.AddHandler(PointerMovedEvent, (_, e) => { if (held is not { } h || h.C != t || !e.GetCurrentPoint(this).Properties.IsLeftButtonPressed) return; var v = e.GetPosition(this) - h.From; if (moved == default && Math.Abs(v.X) + Math.Abs(v.Y) < 6) return; moved = v; Shell.Held = true; t.ZIndex = 5; t.Opacity = .85; InvalidateArrange(); }, Avalonia.Interactivity.RoutingStrategies.Tunnel);
                t.AddHandler(PointerReleasedEvent, (_, _) => { if (held is not { } h || h.C != t) return; held = null; Shell.Held = false; var (dd, mm) = Snap(h.Day); t.ZIndex = 0; t.Opacity = 1; if (dd != 0 || mm != 0) { var ev = x.Obj("event")!; _ = Drop(ev, dd, mm); } else InvalidateArrange(); }, Avalonia.Interactivity.RoutingStrategies.Tunnel);
                t.PointerCaptureLost += (_, _) => { if (held?.C != t) return; held = null; Shell.Held = false; t.ZIndex = 0; t.Opacity = 1; InvalidateArrange(); };     // another window came to the front: nothing moves
            }
            all.Add((x, i, t)); Children.Add(t);
        }
        Children.Add(new Lines(this, true) { IsHitTestVisible = false, ZIndex = 9 });
        DoubleTapped += (_, e) => { if (e.Source != this) return; var p = e.GetPosition(this); var i = (int)((p.X - Gutter) / Wide); if (p.X < Gutter || i >= days.Length) return; _ = Editors.Event(null, "", days[i].Text("day"), (int)(p.Y / Hour * 2) * 30); };
    }
    static async Task Drop(J ev, int days, int minutes) { if (await Shell.Act("event.move", ("id", ev.Text("id")), ("occurrence", ev.Maybe("occurrence")), ("scope", "this"), ("days", days), ("minutes", minutes)) == null) await Shell.Refresh(); }
    double Wide => (Bounds.Width - Gutter - 14) / days.Length;
    (int Days, int Minutes) Snap(int day) => (Math.Clamp((int)Math.Round(moved.X / Wide), -day, days.Length - 1 - day), (int)Math.Round(moved.Y / Hour * 4) * 15);
    protected override Size MeasureOverride(Size s) { var w = double.IsInfinity(s.Width) ? 700 : s.Width; foreach (var (x, _, c) in all) c.Measure(new Size(Math.Max(8, (w - Gutter - 14) / days.Length / Math.Max(1, x.Int("lanes")) - 3), High(x))); foreach (var c in Children) if (c is Lines) c.Measure(new Size(w, Hour * 24)); return new Size(w, Hour * 24); }
    static double High(J x) => Math.Max(20, (x.Int("to") - x.Int("from")) * Hour / 60 - 2);
    protected override Size ArrangeOverride(Size s)
    {
        var w = (s.Width - Gutter - 14) / days.Length; foreach (var c in Children) if (c is Lines) c.Arrange(new Rect(s)); foreach (var (x, i, c) in all)
        {
            double lane = w / Math.Max(1, x.Int("lanes")), top = x.Int("from") * Hour / 60, h = High(x), dx = 0, dy = 0; if (held is { } g && g.C == c && moved != default) { var (dd, mm) = Snap(i); dx = dd * w; dy = mm * Hour / 60; }
            c.Arrange(new Rect(Gutter + i * w + x.Int("lane") * lane + dx, top + dy, Math.Max(8, lane - 3), h));
        }
        return s;
    }
    void Draw(DrawingContext c, bool over)
    {
        var w = Wide; if (over) { for (var i = 0; i < days.Length; i++) if (days[i].Flag("today")) { var y = now * Hour / 60; c.DrawLine(new Pen(L.Danger, 2), new Point(Gutter + i * w - 3, y), new Point(Gutter + (i + 1) * w - 3, y)); c.DrawEllipse(L.Danger, null, new Point(Gutter + i * w - 3, y), 4, 4); } return; }
        var pen = new Pen(L.Line, 1); var form = DateTimeFormatInfo.CurrentInfo.ShortTimePattern.Contains('H') ? "HH:mm" : "h tt";
        for (var h = 0; h < 24; h++) { var y = Math.Round(h * Hour) + .5; c.DrawLine(pen, new Point(Gutter, y), new Point(Bounds.Width - 14, y)); if (h > 0) { var t = new FormattedText(DateTime.Today.AddHours(h).ToString(form), CultureInfo.CurrentCulture, FlowDirection.LeftToRight, new Typeface(L.Font), 11, L.Quiet); c.DrawText(t, new Point(Gutter - 8 - t.Width, y - t.Height / 2)); } }
    }
    /// <summary>The hours under everything, and the line of now over everything.</summary>
    sealed class Lines(Hours h, bool over) : Control { public override void Render(DrawingContext c) => h.Draw(c, over); }
}
static partial class Pages { public static void Artwork() { part = "art"; group = ""; Shell.Go(Appearance); } }
