using System.Text.Json.Nodes;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using static Nexus.Ui;
namespace Nexus;

/// <summary>What is left, drawn round. Nothing runs for it: the time it ends is known, and it is read once a second only while it can be seen.</summary>
sealed class Countdown : Panel
{
    readonly J? t; readonly TextBlock words; readonly TextBlock? under; readonly DispatcherTimer tick; readonly IBrush ink, rest; readonly bool ring; readonly Control? face; double part = 1;
    public static string Clock(double s) { var x = Math.Max(0, (int)Math.Ceiling(s)); return x >= 3600 ? $"{x / 3600}:{x / 60 % 60:00}:{x % 60:00}" : $"{x / 60}:{x % 60:00}"; }
    static double Left(J t) => t.Flag("paused") || Engine.StoppedAt != null ? t.Num("left") : Math.Max(0, t.Num("end") - DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() / 1000.0);
    public static bool Over(J t) => t.Flag("over") || !t.Flag("paused") && Left(t) <= 0;
    public Countdown(J? t, int minutes, bool ring, IBrush ink)
    {
        this.t = t; this.ring = ring; this.ink = ink; rest = L.Line; words = Text("", ring ? 54 : 14, null, ring ? FontWeight.Light : FontWeight.SemiBold); under = ring ? Text(t == null ? "minutes" : t.Flag("paused") ? "Paused" : t.Flag("rest") ? "Break" : $"of {t.Int("minutes")} minutes", 14, L.Quiet).Centre() : null;
        Control c = ring ? Down(0, words.Centre(), under) : words; c.VerticalAlignment = VerticalAlignment.Center; c.HorizontalAlignment = ring ? HorizontalAlignment.Center : HorizontalAlignment.Right; Children.Add(c); if (ring) { Width = Height = 260; Children.Insert(0, face = new Circle(this)); }
        tick = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) }; tick.Tick += (_, _) => { if (Shell.Here is { IsVisible: true, WindowState: not WindowState.Minimized }) Show(); }; if (t == null) words.Text = $"{minutes}"; else Show();
    }
    void Show()
    {
        if (t == null) return; var s = Left(t); if (Over(t)) { words.Text = t.Flag("rest") ? "Break over" : "Time is up"; if (ring) { words.FontSize = 28 * L.Scale; under!.IsVisible = false; } part = 0; tick.Stop(); if (!t.Flag("over")) Dispatcher.UIThread.Post(async () => { try { await Engine.Ask("focus"); await Shell.Refresh(); } catch (Refused) { } }); }
        else { words.Text = Clock(s); part = s / t.Num("length", 1); } face?.InvalidateVisual();
    }
    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e) { base.OnAttachedToVisualTree(e); if (t != null && !t.Flag("paused") && !Over(t) && Engine.StoppedAt == null) tick.Start(); }
    protected override void OnDetachedFromVisualTree(VisualTreeAttachmentEventArgs e) { tick.Stop(); base.OnDetachedFromVisualTree(e); }
    sealed class Circle(Countdown of) : Control { public override void Render(DrawingContext c) => of.Draw(c); }
    void Draw(DrawingContext c)
    {
        var m = new Point(Bounds.Width / 2, Bounds.Height / 2); var r = m.X - 8; c.DrawEllipse(null, new Pen(rest, 9), m, r, r); if (part <= 0) return; if (part >= .999) { c.DrawEllipse(null, new Pen(ink, 9), m, r, r); return; }
        var a = part * Math.PI * 2; var g = new StreamGeometry(); using (var x = g.Open()) { x.BeginFigure(new Point(m.X, m.Y - r), false); x.ArcTo(new Point(m.X + r * Math.Sin(a), m.Y - r * Math.Cos(a)), new Size(r, r), 0, part > .5, SweepDirection.Clockwise); x.EndFigure(false); } c.DrawGeometry(null, new Pen(ink, 9, lineCap: PenLineCap.Round), g);
    }
}

static partial class Pages
{
    public static readonly Page Focus = new("focus", FocusPage), Projects = new("projects", ProjectsPage), GPA = new("gpa", GpaPage);
    public static Page Project(string id) => new("project " + id, () => ProjectPage(id)); public static Page Note(string? id, string? project = null) => new("note " + (id ?? "new " + project), () => NotePage(id, project), true);

    // MARK: Focus

    static string aim = ""; static int lasts = 25;
    public static void FocusOn(string id) { aim = id; Shell.Show(null); Shell.Into(Focus); }
    static async Task<Control> FocusPage()
    {
        var a = (await Shell.Ask("focus")).Obj("focus")!; var t = a.Obj("on"); var inside = Down(16); inside.Width = 420; inside.HorizontalAlignment = HorizontalAlignment.Center; void Again() => _ = Shell.Here!.Render(); Control Mid(Control c) { c.HorizontalAlignment = HorizontalAlignment.Center; return c; }
        if (t == null)
        {
            var w = aim == "" ? null : (await Shell.Ask("work", ("ref", aim))).Obj("work"); inside.Children.Add(Mid(new Countdown(null, lasts, true, L.Accent))); inside.Children.Add(Mid(Chips(a.Numbers("lengths").Select(x => ($"{(int)x}", $"{(int)x} min")), $"{lasts}", x => { lasts = int.Parse(x); Again(); })));
            var open = (await Shell.Ask("tasks")).List("sections").Where(x => x.Text("kind") != "done").SelectMany(x => x.List("items")).DistinctBy(x => x.Text("ref")).ToArray(); var pick = Pick("What are you working on?", [("", "Nothing in particular"), .. open.Select(x => (x.Text("ref"), x.Text("title") + (x.Text("course") is { Length: > 0 } c ? "  ·  " + c : "")))], w == null ? "" : aim, x => aim = x); pick.HorizontalAlignment = HorizontalAlignment.Stretch; inside.Children.Add(pick);
            var go = Button("Start", () => _ = Shell.Act("focus.start", ("ref", aim == "" ? null : aim), ("minutes", lasts)), true, Ic.Play); go.MinHeight = 44; inside.Children.Add(Mid(go));
        }
        else
        {
            var over = Countdown.Over(t); var rest = t.Flag("rest"); inside.Children.Add(Mid(new Countdown(t, 0, true, t.Has("color") ? Look.Brush(t.Text("color")) : L.Accent))); if (t.Text("title") != "") inside.Children.Add(Down(2, Text(t.Text("title"), 20, wrap: true, head: true).Centre(), t.Text("course") != "" ? Small(t.Text("course")).Centre() : null));
            var p = t.Flag("paused"); inside.Children.Add(Mid(over ? Across(8, rest ? null : Button("Take a break", () => _ = Shell.Act("focus.rest")), Button(rest ? "Back to work" : "Go on", () => _ = Shell.Act("focus.again"), true), !rest && t.Has("ref") ? Button("It is done", async () => { await Shell.Act("done", ("ref", t.Text("ref")), ("done", true)); await Shell.Act("focus.stop"); }) : null, Button("Finish", () => _ = Shell.Act("focus.stop")))
                : Across(8, Button("+5 min", () => _ = Shell.Act("focus.add", ("minutes", 5))), Button(p ? "Go on" : "Pause", () => _ = Shell.Act(p ? "focus.resume" : "focus.pause"), true, p ? Ic.Play : Ic.Pause), Button("Stop", () => _ = Shell.Act("focus.stop")))));
        }
        return Down(20, Title("Focus", a.Int("worked") > 0 ? $"{a.Int("worked")} minutes worked today" : null), inside);
    }

    // MARK: Projects and notes

    static async Task<Control> ProjectsPage()
    {
        var a = await Shell.Ask("projects"); var all = a.List("projects"); var old = a.List("archived"); var notes = a.List("notes"); var page = Down(0, Title("Projects", null, Button("New note", () => Shell.Into(Note(null)), icon: Ic.File), Button("New project", () => _ = Editors.Project(null), true, Ic.Plus)));
        if (all.Length + notes.Length + old.Length == 0) { page.Children.Add(Nothing("No projects yet", "Keep the tasks, steps and notes of something bigger together.")); return page; }
        page.Children.Add(Cards(all)); if (notes.Length > 0) page.Children.Add(Down(0, Head("Notes", notes.Length), Panel(Down(0, notes.Select(NoteRow).ToArray())))); if (old.Length > 0) page.Children.Add(Down(0, Head("Archived", old.Length), Cards(old))); return page;
    }
    static Control Cards(J[] all)
    {
        var n = Math.Max(1, (int)((Room + 14) / 300)); var g = new Grid { ColumnDefinitions = new ColumnDefinitions(string.Join(",", Enumerable.Repeat("*", n))), RowDefinitions = new RowDefinitions(string.Join(",", Enumerable.Repeat("Auto", Math.Max(1, (all.Length + n - 1) / n)))), ColumnSpacing = 14, RowSpacing = 14 };
        for (var i = 0; i < all.Length; i++) { var p = all[i]; var c = Panel(new Tap(L, Down(10, Cols("*,Auto", Text(p.Text("name"), 16, wrap: true, head: true, lines: 2), p.Has("due") ? Text(p.Text("due"), 13, p.Flag("late") ? L.Danger : L.Quiet).At(10) : null), Bar(p)), () => Shell.Into(Project(p.Text("id"))), $"{p.Text("name")}, {p.Int("done")} of {p.Int("all")} done") { Padding = new Thickness(16, 14) }, new Thickness(0)); Grid.SetColumn(c, i % n); Grid.SetRow(c, i / n); g.Children.Add(c); } return g;
    }
    static Control Bar(J p) { var k = Math.Max(1, p.Int("all")); return Cols("*,Auto", new ProgressBar { Minimum = 0, Maximum = k, Value = p.Int("done"), Height = 5, MinHeight = 5, MinWidth = 0, Foreground = Look.Brush(p.Text("color")), Background = L.Line, CornerRadius = new CornerRadius(3), VerticalAlignment = VerticalAlignment.Center }, Small(p.Int("all") == 0 ? "Nothing in it yet" : $"{p.Int("done")} of {p.Int("all")}").At(10)); }
    static Control NoteRow(J x) => Row(x.Text("title") is { Length: > 0 } t ? t : Cut(x.Text("body").Split('\n').FirstOrDefault(s => s.Trim() != "") ?? "Untitled"), x.Text("title") == "" ? x.Text("on") : x.Text("on") + " · " + Cut(x.Text("body").Replace('\n', ' ')), Ic.File, () => Shell.Into(Note(x.Text("id"))));
    static async Task<Control> ProjectPage(string id)
    {
        var a = await Shell.Ask("project", ("id", id)); if (a.Obj("project") is not { } p) return Nothing("This project is not here any more"); var step = Field("", "Add a step, such as Draft friday"); step.KeyDown += (_, e) => { if (e.Key == Key.Enter && !string.IsNullOrWhiteSpace(step.Text)) { e.Handled = true; _ = Shell.Act("step.add", ("id", id), ("text", step.Text)); } };
        var steps = a.List("steps").Select(s => { var d = s.Flag("done"); var t = Text(s.Text("title"), 14, d ? L.Quiet : null, wrap: true); if (d) t.TextDecorations = TextDecorations.Strikethrough; return (Control)Cols("Auto,*,Auto,Auto", Ring(d, Look.Brush(p.Text("color")), s.Text("title"), () => _ = Shell.Act("step.done", ("id", id), ("step", s.Text("id")), ("done", !d))), t, s.Has("due") ? Small(s.Text("due")).At(8, 0, 4) : null, Icon(Ic.Close, "Delete " + s.Text("title"), () => _ = Shell.Act("step.delete", ("id", id), ("step", s.Text("id"))), L.Quiet, 14)); });
        var left = new List<Control> { Down(0, Head("Steps"), Panel(Down(2, [.. steps, step.At(6, 6, 6, 4)]))), Down(0, Head("Tasks"), Panel(Down(0, [.. a.List("tasks").Select(w => Work(w)), Row("Add a task", null, Ic.Plus, () => _ = Editors.Add(project: id))]))) }; var right = new List<Control> { Down(0, Head("Notes"), Panel(Down(0, [.. a.List("notes").Select(NoteRow), Row("Add a note", null, Ic.Plus, () => Shell.Into(Note(null, id)))]))) };
        return Down(0, Title(p.Text("name"), p.Has("due") ? "Due " + p.Text("due") : null, Button("Edit", () => _ = Editors.Project(p), icon: Ic.Edit), Button(p.Flag("archived") ? "Bring back" : "Archive", () => _ = Shell.Act("project.save", ("id", id), ("archived", !p.Flag("archived"))), icon: Ic.Folder), Icon(Ic.Trash, "Delete", () => _ = Shell.Sure($"Delete “{p.Text("name")}”?", "Its steps are deleted. Its tasks and notes stay, on their own.", "Delete", async () => { await Shell.Act("project.delete", ("id", id)); Shell.Go(Projects); }))), p.Int("all") > 0 ? Bar(p).At(4) : null, p.Text("notes") != "" ? Text(p.Text("notes"), 14, wrap: true).At(4, 12) : null, Beside(left, right));
    }
    static Tap Ring(bool done, IBrush c, string name, Action go) { var ring = new Border { Width = 20, Height = 20, CornerRadius = new CornerRadius(10), BorderThickness = new Thickness(2), BorderBrush = c, Background = done ? c : Brushes.Transparent, Child = done ? Ic.Check.Draw(14, L.Panel) : null, VerticalAlignment = VerticalAlignment.Center, HorizontalAlignment = HorizontalAlignment.Center }; return new Tap(L, new Border { Width = 34, Height = 34, Child = ring }, go, (done ? "Not done: " : "Done: ") + name) { CornerRadius = new CornerRadius(17) }; }
    /// <summary>Saved as it is written, a moment after the last key and when it is left. The page is not built again meanwhile: the words belong to whoever types.</summary>
    static async Task<Control> NotePage(string? id, string? project)
    {
        if (writing is { } old && old.Key == (id ?? "new " + project)) return old.Page; J? n = null; if (id != null && (n = (await Shell.Ask("note", ("id", id))).Obj("note")) == null) return Nothing("This note is not here any more");
        var title = Field(n?.Text("title") ?? "", "Title"); title.FontSize = 22 * L.Scale; var body = Field(n?.Text("body") ?? "", "Write something", true); body.FontSize = 15 * L.Scale; var kept = (title.Text, body.Text); var gone = false; var wait = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1.2) };
        async Task Save() { wait.Stop(); if (gone || kept == (title.Text, body.Text) || string.IsNullOrWhiteSpace(title.Text + body.Text)) return; kept = (title.Text, body.Text); try { var r = await Engine.Ask("note.save", [.. id == null ? project == null ? [] : new (string, object?)[] { ("project", project) } : [("id", id)], ("title", title.Text ?? ""), ("body", body.Text ?? "")]); id ??= r.Maybe("id"); } catch (Refused e) { Shell.Say(e.Message, bad: true); } }
        wait.Tick += (_, _) => _ = Save(); foreach (var t in new[] { title, body }) { t.TextChanged += (_, _) => { wait.Stop(); wait.Start(); }; t.Background = Brushes.Transparent; t.BorderThickness = default; }
        var g = new Grid { RowDefinitions = new RowDefinitions("Auto,Auto,*"), Margin = new Thickness(20, 4, 24, 20) }; g.Children.Add(Cols("*,Auto", null, Across(6, Button("Done", () => { if (Shell.Before) Shell.Back(); else Shell.Go(Projects); }, true), Icon(Ic.Trash, "Delete", async () => { gone = true; if (id != null) await Shell.Act("note.delete", ("id", id)); if (Shell.Before) Shell.Back(); else Shell.Go(Projects); }))).At(0, 4, 0, 10)); g.Children.Add(In(1, title)); g.Children.Add(In(2, body.At(0, 8))); g.DetachedFromVisualTree += (_, _) => { writing = null; _ = Save(); }; writing = (id ?? "new " + project, g); return g;
    }
    static (string Key, Control Page)? writing;

    // MARK: Grades

    static readonly Dictionary<string, string> letters = []; static string? opened;
    static async Task<Control> GpaPage()
    {
        var a = await Shell.Ask("gpa", ("tried", new JsonObject(letters.Select(x => KeyValuePair.Create(x.Key, (JsonNode?)JsonValue.Create(x.Value)))))); var all = a.List("courses"); void Again() => _ = Shell.Here!.Render(); if (all.Length == 0) return Down(0, Title("Grades"), Nothing("No courses yet")); var k = a.Int("counted"); var trying = letters.Count > 0;
        var sum = Panel(Down(4, Text(trying ? "What if" : "GPA", 13, trying ? L.Warning : L.Quiet), Text(a.Text("unweighted", "None yet"), 52, null, FontWeight.Light), a.Has("weighted") ? Text($"{a.Text("weighted")} with extra points for honors and AP", wrap: true) : null, Small(k == 0 ? "No letter grades yet. Try one at a course." : $"From {k} {(k == 1 ? "letter" : "letters")} on a 4.0 scale. Your school may count differently.", wrap: true), trying ? Button("Back to my grades", () => { letters.Clear(); Again(); }).At(0, 8) : null), new Thickness(20, 16));
        var list = Down(0); var names = a.Texts("letters"); foreach (var c in all)
        {
            var id = c.Text("id"); var now = c.Text("letter"); var try_ = Pick("Try another grade in " + c.Text("name"), [.. now == "" ? new (string, string)[] { ("", "None") } : [], .. names.Select(x => (x, x))], now, x => { if (x != "") letters[id] = x; Again(); }); try_.MinWidth = 84;
            var row = Cols("*,Auto,Auto", new Tap(L, Cols("Auto,*", new Border { Width = 9, Height = 9, CornerRadius = new CornerRadius(5), Background = Look.Brush(c.Text("color")), Margin = new Thickness(0, 0, 12, 0), VerticalAlignment = VerticalAlignment.Center }, Mid(Down(1, Text(c.Text("name"), 14, c.Flag("counts") ? null : L.Quiet), c.Text("words") != "" ? Small(c.Text("words")) : null))), () => { opened = opened == id ? null : id; Again(); }, c.Text("name")) { Padding = new Thickness(10, 8), MinHeight = 46 }, Mid(Text(c.Text("percent"), 13, L.Quiet).At(8, 0, 10)), try_); list.Children.Add(row.At(0, 0, 8));
            if (opened == id) { var v = c.Num("credits"); list.Children.Add(Across(18, Labelled("Level", Pick("Level", [("regular", "Regular"), ("honors", "Honors"), ("ap", "AP")], c.Text("level"), x => _ = Shell.Act("gpa.set", ("id", id), ("level", x)))), Labelled("Credits", Across(4, Button("−", () => { if (v > .25) _ = Shell.Act("gpa.set", ("id", id), ("credits", v - .25)); }).Named("Fewer credits"), Text($"{v:0.##}"), Button("+", () => _ = Shell.Act("gpa.set", ("id", id), ("credits", v + .25))).Named("More credits"))), Labelled("Counts", Toggle("Counts", c.Flag("counts"), x => _ = Shell.Act("gpa.set", ("id", id), ("counts", x)))), Button("Open the course", () => { shows = "grades"; Shell.Into(Course(id)); }).At(0, 18)).At(32, 4, 10, 12)); }
        }
        return Down(0, Title("Grades"), Room < 640 ? Down(14, sum, Panel(list)) : Cols("300,20,*", Up(sum), null, Up(Panel(list))));
    }
    static Control Mid(Control c) { c.VerticalAlignment = VerticalAlignment.Center; return c; }
    static Control Up(Control c) { c.VerticalAlignment = VerticalAlignment.Top; return c; }
    static ToggleSwitch Toggle(string name, bool on, Action<bool> set) { var s = new ToggleSwitch { IsChecked = on, OnContent = null, OffContent = null, MinWidth = 0 }.Named(name); s.IsCheckedChanged += (_, _) => set(s.IsChecked == true); return s; }

    public static void Grades(string id, bool trial = false) { shows = "grades"; triedIn = id; trying_ = trial; Shell.Shown = null; Shell.Go(Course(id)); }
    static readonly Dictionary<string, (double Score, double Max)> tried = []; static string? triedIn; static bool trying_;
    /// <summary>One course's sheet as the school keeps it, and the same sheet with other scores: only while it is looked at, never kept.</summary>
    static async Task<Control> Sheet(string id, IBrush color)
    {
        if (triedIn != id) { triedIn = id; tried.Clear(); trying_ = false; } void Again() => _ = Shell.Here!.Render(); var o = new JsonObject(); foreach (var (key, v) in tried) o[key] = new JsonObject { ["score"] = v.Score, ["max"] = v.Max };
        var g = await Shell.Ask("sheet", ("id", id), ("entries", o)); if (g.Flag("off")) return Nothing("Grades are not read", "You chose that on the device that reads them."); var groups = g.List("groups"); if (!g.Has("percent") && !g.Has("letter") && groups.Length == 0) return Nothing("No grades yet"); var w = g.Obj("would"); var would = trying_ && w?.Has("percent") == true;
        var say = would ? Down(2, Text(w!.Text("percent"), 38, L.Accent, FontWeight.Light), Small(string.Join(" · ", new[] { w.Text("letter"), w.Has("from") ? "from " + w.Text("from") : "" }.Where(x => x != "")))) : Down(2, Text(g.Maybe("percent") ?? g.Text("letter"), 38, null, FontWeight.Light), Small(string.Join(" · ", new[] { g.Has("percent") ? g.Text("letter") : "", g.Text("period"), g.Text("read") }.Where(x => x != ""))));
        var series = g.Pairs("series"); var top = Panel(Down(6, Cols("*,Auto,Auto", say, !trying_ && series.Length > 1 ? new Steps(series, color) { Width = Math.Min(300, Room * .4), Height = 64 }.At(12, 0, 16) : null, g.Flag("canTry") ? Button(trying_ ? "Done" : "What if", () => { trying_ = !trying_; if (!trying_) tried.Clear(); Again(); }) : null), trying_ ? Small(g.Text("guide") is { Length: > 0 } gd ? gd : "Click a score to change it. Nothing is kept or sent.", wrap: true) : null), new Thickness(18, 12)).At(0, 8);
        var all = Down(0, top); foreach (var x in groups)
        {
            var period = x.Text("kind") == "period"; all.Children.Add(Cols("Auto,Auto,*,Auto", Text(L.Title(x.Text("name")), period ? 18 : 14, head: true).Role(), Small(x.Text("weight")).At(8), null, Text(x.Text("mark"), 13, L.Quiet)).At(4, period ? 22 : 14, 12, 6)); if (x.List("items").Length > 0) all.Children.Add(Panel(Down(0, x.List("items").Select(i => Scored(i, color)).ToArray())));
        }
        if (trying_) return all; var changes = g.List("changes"); var history = g.List("history"); var a = changes.Length > 0 ? new List<Control> { Down(0, Head("Changes", changes.Length), Panel(Down(0, changes.Take(30).Select(Grade).ToArray()))) } : []; var b = history.Length > 1 ? new List<Control> { Down(0, Head("Recorded grade", history.Length), Panel(Down(0, history.Take(30).Select(h => (Control)Cols("*,Auto", Text(h.Text("on"), 14, L.Quiet), Text(h.Text("percent"))).At(10, 6)).ToArray()))) } : []; if (a.Count + b.Count > 0) all.Children.Add(Beside(a, b)); return all;
    }
    static Control Scored(J i, IBrush color)
    {
        var mine = trying_ && i.Has("tried"); var line = Down(4, Cols("*,Auto", Down(1, Text(i.Text("title"), 14, wrap: true, lines: 2), i.Text("under") != "" ? Small(i.Text("under")) : null), Text(mine ? i.Text("tried") : i.Text("shown"), 14, mine ? L.Accent : i.Flag("missing") ? L.Danger : i.Flag("graded") ? null : L.Quiet, mine ? FontWeight.SemiBold : null).At(12)), i.Text("comment") != "" ? new Border { BorderBrush = color, BorderThickness = new Thickness(2, 0, 0, 0), Padding = new Thickness(10, 0), Child = Text(i.Text("comment"), 13, L.Quiet, wrap: true) } : null);
        Action? go = trying_ ? () => _ = Editors.Score(i, tried.TryGetValue(i.Text("key"), out var now) ? now : null, v => { if (v is { } x) tried[i.Text("key")] = x; else tried.Remove(i.Text("key")); _ = Shell.Here!.Render(); }) : i.Has("ref") ? () => Shell.Show(i.Text("ref")) : i.Has("url") ? () => _ = Browsers.Open(i.Text("url")) : null;
        return go == null ? new Border { Padding = new Thickness(10, 8), Child = line } : new Tap(L, line, go, $"{i.Text("title")}, {i.Text("shown")}") { Padding = new Thickness(10, 8) };
    }
    /// <summary>What has been recorded, drawn as steps because that is what it is.</summary>
    sealed class Steps(double[][] v, IBrush ink) : Control
    {
        public override void Render(DrawingContext c)
        {
            double lo = v.Min(x => x[1]) - 1, hi = v.Max(x => x[1]) + 1, from = v[0][0], to = Math.Max(v[^1][0], from + 1), w = Bounds.Width - 8, h = Bounds.Height - 8; Point P(double[] x) => new((x[0] - from) / (to - from) * w, 4 + h * (1 - (x[1] - lo) / (hi - lo))); var g = new StreamGeometry(); var last = P(v[0]);
            using (var x = g.Open()) { x.BeginFigure(last, false); foreach (var y in v.Skip(1)) { var p = P(y); x.LineTo(new Point(p.X, last.Y)); x.LineTo(p); last = p; } x.EndFigure(false); } c.DrawGeometry(null, new Pen(ink, 2.5, lineJoin: PenLineJoin.Round), g); c.DrawEllipse(ink, null, last, 4, 4);
        }
    }
}

static partial class Editors
{
    public static Task Project(J? p)
    {
        var name = Field(p?.Text("name") ?? "", "Name"); var day = Day("Due", p?.Maybe("day") is { } d ? DateOnly.Parse(d) : null); var color = p?.Text("hex") ?? ""; var notes = Field(p?.Text("notes") ?? "", "Notes", true);
        return Shell.Question(p == null ? "New project" : "Edit project", Down(12, Labelled("Name", name), Labelled("Due", day), Labelled("Color", Swatches(colours, color, x => color = x)), Labelled("Notes", notes)), "Save", async () => { if (string.IsNullOrWhiteSpace(name.Text)) return false; var r = await Shell.Act("project.save", [.. p == null ? [] : new (string, object?)[] { ("id", p.Text("id")) }, ("name", name.Text), ("day", Of(day) is { } v ? Iso(v) : ""), .. color == "" ? [] : new (string, object?)[] { ("color", color) }, ("notes", notes.Text ?? "")]); if (r != null && p == null) Shell.Into(Pages.Project(r.Text("id"))); return r != null; });
    }
    static double? Number(string? s) => double.TryParse((s ?? "").Trim().Replace(',', '.'), System.Globalization.NumberStyles.AllowDecimalPoint, System.Globalization.CultureInfo.InvariantCulture, out var v) && double.IsFinite(v) ? v : null;
    public static Task Score(J i, (double Score, double Max)? now, Action<(double, double)?> set)
    {
        string S(double v) => v.ToString("0.###", System.Globalization.CultureInfo.InvariantCulture); var a = Field(now is { } x ? S(x.Score) : i.Has("score") ? S(i.Num("score")) : "", "Score"); var b = Field(now is { } y ? S(y.Max) : i.Has("max") ? S(i.Num("max")) : "", "Points"); a.Width = b.Width = 110;
        return Shell.Question(i.Text("title"), Across(10, Labelled("Score", a), Text("of").At(0, 18), Labelled("Points", b)), "Try", () => { if (Number(a.Text) is not { } s || Number(b.Text) is not (> 0 and var m)) return System.Threading.Tasks.Task.FromResult(false); set((s, m)); return System.Threading.Tasks.Task.FromResult(true); }, also: now == null ? null : "Put back", alsoGo: () => set(null));
    }
    /// <summary>Time set aside for a piece of work: free hours before it is due, or an hour of one's own.</summary>
    public static async Task Plan(string id)
    {
        var lasts = 45; var day = Day("Day", DateOnly.Parse(Shell.Today)); var at = Time("At", 960); var list = new StackPanel(); async Task Keep(string d, int m, int k) { if (await Shell.Act("plan.save", ("ref", id), ("day", d), ("minute", m), ("minutes", k)) != null) Shell.Close_(); }
        async void Look_() { try { var o = (await Shell.Ask("plan.offer", ("ref", id), ("minutes", lasts))).List("offers"); list.Children.Clear(); foreach (var x in o) list.Children.Add(Row(x.Text("words"), null, Ic.Calendar, () => _ = Keep(x.Text("day"), x.Int("minute"), x.Int("minutes")))); } catch (Refused) { } } Look_();
        await Shell.Question("Set time aside", Down(12, Labelled("How long", Pick("How long", [(15, "15 minutes"), (30, "30 minutes"), (45, "45 minutes"), (60, "1 hour"), (90, "1½ hours"), (120, "2 hours")], lasts, x => { lasts = x; Look_(); })), list, Wrap(Labelled("Or on", day), Labelled("At", at))), "Set aside", async () => { if (Of(day) is { } d && Minute(at.Text) is { } m) await Keep(Iso(d), m, lasts); return false; });
    }
    public static Task Feed(bool on)
    {
        var t = Field("", "webcal://…"); return Shell.Question("Calendar link", Down(12, Text("What is due and when, straight from Schoology, without the extension. On Schoology: Settings, Account Settings, Share Your Schoology Calendar, Enable. Copy the link it shows and paste it here.", wrap: true), t, Small("It is private to you, and Windows keeps it safe on this computer.", wrap: true)), on ? "Replace" : "Use it", async () => (t.Text ?? "").Trim().Length > 12 && await Shell.Act("feed.set", ("link", t.Text!.Trim())) != null, also: on ? "Remove" : null, alsoGo: () => _ = Shell.Act("feed.set", ("link", "")));
    }
}
