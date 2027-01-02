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
    /// <summary>Lists side by side where the window has room, each kept short enough to read.</summary>
    static Control Beside(IReadOnlyList<Control> left, IReadOnlyList<Control> right) { if (Room < 640 || left.Count == 0 || right.Count == 0) return Down(0, [.. left, .. right]); var g = Cols("*,20,*", Down(0, [.. left]), null, Down(0, [.. right])); return g; }

    /// <summary>Lines stay short enough to read, and start where every page starts.</summary>
    static Control Short(Control c, double w) { c.Width = Math.Max(300, Math.Min(Room, w)); c.HorizontalAlignment = HorizontalAlignment.Left; return c; }

    static IBrush Down_(double a, double b) => new LinearGradientBrush { StartPoint = new RelativePoint(0, 0, RelativeUnit.Relative), EndPoint = new RelativePoint(0, 1, RelativeUnit.Relative), GradientStops = { new GradientStop(Color.FromArgb((byte)(a * 255), 0, 0, 0), .2), new GradientStop(Color.FromArgb((byte)(b * 255), 0, 0, 0), 1) } };

    // MARK: Tasks

    static string filter = "all";
    static async Task<Control> TasksPage()
    {
        var t = await Shell.Ask("tasks", ("filter", filter)); var s = t.List("sections"); var n = s.Sum(x => x.Int("count")); var all = Down(0, Title("Tasks", n == 0 ? null : $"{n} {(filter == "done" ? "done" : "open")}", Button("New task", () => _ = Editors.Add(), true, Ic.Plus)), Tabs(t.List("filters").Select(f => (f.Text("id"), f.Text("name"))), filter, f => { filter = f; _ = Shell.Here!.Render(); }));
        if (s.All(x => x.List("items").Length == 0)) { all.Children.Add(Nothing(filter == "done" ? "Nothing done yet" : "Nothing to do")); return all; }
        if (Room < 800) { foreach (var p in Sections(s)) all.Children.Add(p); return all; }
        // What presses stands at the left, what has time at the right.
        bool Later(J x) => x.Text("kind") is "week" or "later" or "noDate" or "undated" or "done"; var near = Sections(s.Where(x => !Later(x))).ToList(); var far = Sections(s.Where(Later)).ToList(); all.Children.Add(near.Count == 0 || far.Count == 0 ? Short(Down(0, [.. near, .. far]), 860) : Cols("*,32,*", Down(0, [.. near]), null, Down(0, [.. far]))); return all;
    }

    static Func<string> asked = () => "";
    public static Page Search(Func<string> text) { asked = text; return new("search", async () => {
        var r = (await Shell.Ask("search", ("text", asked()))).List("results"); if (r.Length == 0) return Nothing(asked().Trim().Length > 1 ? "Nothing found" : "Keep typing");
        return Short(Down(0, Title("Search"), Panel(Down(0, r.Select(x => Row(x.Text("title"), Cut(x.Text("sub")), x.Has("url") ? x.Text("materialKind") == "folder" ? Ic.Folder : Ic.File : x.Has("course") ? Ic.Courses : x.Has("ref") ? Ic.Tasks : Ic.Calendar, () => { if (x.Has("url")) Found(x); else if (x.Maybe("ref") is { } w) Shell.Show(w); else if (x.Maybe("course") is { } c) Shell.Into(Course(c)); else { if (x.Maybe("day") is { } d) day = DateOnly.Parse(d[..10]); Shell.Go(Calendar); } })).ToArray()))), 860); }); }
    /// <summary>A material that was read from the school: a folder and a discussion open here, the rest at the school.</summary>
    static void Found(J x) { if (x.Text("materialKind") == "folder" && x.Has("folder")) Shell.Into(Folder(x.Text("in"), x.Text("folder"), x.Text("title"))); else if (x.Text("materialKind") == "discussion") Shell.Into(Talk(x.Text("url"), x.Text("title"))); else Go(x.Text("url"), x.Text("title")); }
    static string Cut(string s) => s.Length > 140 ? s[..140] + "…" : s;

    // MARK: One piece of work, beside the page

    public static async Task<Control?> Pane(string id)
    {
        var a = await Shell.Ask("work", ("ref", id)); if (a.Obj("work") is not { } w) return null; bool done = w.Flag("done"), mine = w.Flag("mine"), cover = w.Has("cover"); var ink = cover ? Brushes.White : L.Ink;
        var more = Icon(Ic.More, "More", () => { }, ink); var menu = Menu(w); more.ContextMenu = menu; more.Click += (_, _) => menu.Open(more);
        var tools = Cols("*,Auto", null, Across(4, mine ? Icon(Ic.Edit, "Edit", () => _ = Editors.Task(id), ink) : null, more, Icon(Ic.Close, "Close", () => Shell.Show(null), ink, keys: "Esc"))).At(8, 8, 8, 0); tools.VerticalAlignment = VerticalAlignment.Top;
        var course = w.Maybe("course") is { Length: > 0 } cn ? new Tap(L, Text(cn, 13, cover ? ink : Look.Brush(w.Text("color")), FontWeight.SemiBold), () => Shell.Into(Course(w.Text("courseID"))), cn) { Padding = new Thickness(4, 1), Margin = new Thickness(-4, 0, 0, 0), HorizontalAlignment = HorizontalAlignment.Left } : null;
        var said = Down(2, course, Text(w.Text("title"), 20, ink, wrap: true, head: true, lines: 3).Role(), Text(w.Text("dueLong"), 13, cover ? Look.Fade(Brushes.White, .92) : w.Flag("late") || w.Flag("missing") ? L.Danger : L.Quiet, wrap: true));
        var top = new Grid(); if (cover) { top.MinHeight = 150; top.Children.Add(new Art(w.Obj("cover")!, moves: Shell.At != "today")); top.Children.Add(new Border { Background = Down_(.25, .76) }); said.VerticalAlignment = VerticalAlignment.Bottom; top.Children.Add(said.At(20, 46, 20, 15)); top.Children.Add(new Border { Height = 3, VerticalAlignment = VerticalAlignment.Bottom, Background = Look.Brush(w.Text("color")) }); } top.Children.Add(tools);
        var facts = new[] { w.Maybe("score") is { } sc ? "Score " + sc : null, w.Maybe("handIn"), w.Maybe("folder"), w.Maybe("project"), w.Maybe("repeats") is { Length: > 0 } r ? "Repeats " + r : null }.Where(x => !string.IsNullOrEmpty(x)).ToArray();
        var notes = Field(w.Text("notes"), mine ? "Notes" : "Only for you", true); var keep = Button("Save", () => _ = mine ? Shell.Act("task.save", ("id", w.Text("id")), ("notes", notes.Text ?? "")) : Shell.Act("work.save", ("ref", id), ("notes", notes.Text ?? "")), true); keep.IsVisible = false; keep.HorizontalAlignment = HorizontalAlignment.Right; notes.TextChanged += (_, _) => keep.IsVisible = (notes.Text ?? "") != w.Text("notes");
        var page = await WorkPage(w, id); var files = w.List("files"); var inside = Down(6, cover ? null : said, facts.Length > 0 ? Facts(facts) : null,
            Across(8, Button(done ? "Done" : "Mark done", () => _ = Shell.Act("done", ("ref", id), ("done", !done)), !done, Ic.Check), w.Maybe("url") is { } u ? page.Submit is { } hand ? Button(page.Handed ? "Hand in again" : "Hand in", () => Go(hand, w.Text("title")), icon: Ic.Open) : Button("Schoology", () => Go(u, w.Text("title")), icon: Ic.Open) : null).At(0, 8, 0, 4), done ? null : Across(8, Button("Focus", () => FocusOn(id), icon: Ic.Play), Button("Set time aside", () => _ = Editors.Plan(id), icon: Ic.Clock)),
            a.List("plans").Length == 0 ? null : Down(0, Head("Time set aside"), Down(0, a.List("plans").Select(p => Row(p.Text("words"), null, Ic.Clock, end: Across(0, p.Flag("done") ? null : Icon(Ic.Check, "This is done", () => _ = Shell.Act("plan.done", ("id", p.Text("id"))), L.Quiet, 15), Icon(Ic.Close, "Remove", () => _ = Shell.Act("plan.delete", ("id", p.Text("id"))), L.Quiet, 15)))).ToArray()).At(-10, 0)),
            page.Body, page.Body != null ? null : w.Maybe("text") is { } tx && tx.Trim().Length > 0 ? new SelectableTextBlock { Text = tx, TextWrapping = TextWrapping.Wrap, FontFamily = L.Font, FontSize = 14 * L.Scale, Foreground = L.Ink, LineHeight = 21 * L.Scale }.At(0, 8) : null, w.Flag("preview") && !page.Whole ? Small("Only the beginning is known. The rest is on Schoology.", wrap: true) : null,
            page.Body == null && files.Length > 0 ? Down(0, Head("Attachments", files.Length), Down(0, files.Select(File).ToArray()).At(-10, 0)) : null, Down(0, Head(mine ? "Notes" : "My notes"), Down(8, notes, keep)), w.Maybe("checked") is { } ck ? Small(ck, wrap: true).At(0, 6) : null);
        return Panel(new Border { CornerRadius = L.Panels == "rule" ? default : L.Corner, ClipToBounds = true, Child = new Grid { RowDefinitions = new RowDefinitions("Auto,*"), Children = { top, In(1, new ScrollViewer { Content = inside.At(20, cover ? 16 : 0, 20, 20) }) } } }, new Thickness(0)).Named(w.Text("title"));
    }
    static Control In(int row, Control c) { Grid.SetRow(c, row); return c; }
    static Control File(J f) => Row(f.Text("title"), f.Maybe("of"), f.Text("title").Contains('.') ? Ic.File : Ic.Link, () => Go(f.Text("url"), f.Text("title")), Ic.Open.Draw(15, L.Quiet));

    // MARK: Courses

    static string shows = "materials";
    /// <summary>What is known about a piece of work, each in its own small field.</summary>
    static Control Facts(string[] all) { var w = new WrapPanel(); foreach (var f in all) w.Children.Add(new Border { Background = L.Raised, CornerRadius = L.Pill, Padding = new Thickness(10, 3), Margin = new Thickness(0, 0, 6, 6), Child = Small(f, L.Ink) }); return w.At(0, 4, 0, 0); }
    /// <summary>The grade on a cover: a light pill that reads on every picture, and leads to where it comes from.</summary>
    static Control Pill_(string mark, Action go) { var t = new Tap(L, Text(mark, 15, Brushes.Black, FontWeight.SemiBold), go, "Grade " + mark + ", show grades") { Padding = new Thickness(13, 6), CornerRadius = L.Pill, Background = new SolidColorBrush(Color.FromArgb(238, 255, 255, 255)), VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(16, 0, 0, 2) }; return t; }
    static async Task<Control> CoursePage(string id)
    {
        var c = (await Shell.Ask("course", ("id", id))).Obj("course"); if (c == null) return Nothing("This course is not here any more"); var folders = c.List("folders"); var w = Brushes.White;
        var parts = new List<(string, string)>(); if (SignedIn || folders.Length > 0) parts.Add(("materials", "Materials")); parts.Add(("work", "Assignments")); parts.Add(("grades", "Grades")); if (SignedIn) { parts.Add(("updates", "Updates")); parts.Add(("people", "People")); } var part = parts.Any(p => p.Item1 == shows) ? shows : "work";
        bool signed = SignedIn; var wide = Room >= 760; var place = string.Join(" · ", new[] { c.Text("meets"), c.Int("open") is > 0 and var k ? $"{k} open" : "" }.Where(x => x != "")); var mark = c.Maybe("percent") ?? c.Maybe("letter");
        var head = new Grid { Height = wide ? 196 : 168 }; head.Children.Add(new Art(c.Obj("cover") ?? c, moves: true)); head.Children.Add(new Border { Background = Down_(0, .74) });
        var line = Cols("*,Auto", Down(3, Text(c.Text("name"), 30, w, head: true, lines: 2, wrap: true).Role(), place == "" ? null : Text(place, 13, Look.Fade(w, .92))), mark == null ? null : Pill_(mark, () => { shows = "grades"; _ = Shell.Here!.Render(); })).At(22, 0, 22, 16); line.VerticalAlignment = VerticalAlignment.Bottom; head.Children.Add(line);
        var tools = Across(6, c.Maybe("url") is { } u ? Icon(Ic.Open, "Open in Schoology", () => Go(u, c.Text("name")), w) : null, Icon(Ic.Look, "Name, color and picture", () => _ = Editors.Course(c), w)).At(0, 12, 12); tools.HorizontalAlignment = HorizontalAlignment.Right; tools.VerticalAlignment = VerticalAlignment.Top; head.Children.Add(tools);
        var all = Down(0, Panel(new Border { CornerRadius = L.Corner, ClipToBounds = true, Child = Down(0, head, new Border { Height = 3, Background = Look.Brush(c.Text("ink")) }) }, new Thickness(0)).At(0, 4, 0, 14), parts.Count > 1 ? Tabs(parts, part, p => { shows = p; _ = Shell.Here!.Render(); }).At(0, 0, 0, part is "materials" or "updates" && signed ? 14 : 4) : null);
        // What the chosen part does not say stands beside it: what is due next, and how the grade moved.
        var beside = new List<Control?> { part != "work" && c.List("soon") is { Length: > 0 } soon ? Down(0, Head("To do"), Works(soon, false)) : null, part != "grades" && c.List("changes") is { Length: > 0 } moved ? Down(0, Head("Grade changes"), Panel(Down(0, moved.Take(4).Select(Grade).ToArray()))) : null }.Where(x => x != null).ToList(); var two = wide && beside.Count > 0;
        var main = Down(0);
        if (signed && part is "materials" or "updates" or "people") main.Children.Add(part switch { "materials" => await MaterialsPart(id, c.Text("name")), "updates" => await UpdatesPart(id), _ => await PeoplePart(id, two) });
        else if (part == "materials") foreach (var f in folders) main.Children.Add(Down(0, Head(f.Text("name")), Panel(Down(0, [.. f.List("files").Select(File), .. f.List("items").Select(x => Work(x, false))]))));
        else if (part == "grades") { if (signed) await Read("grades", ("course", id)); main.Children.Add(await Sheet(id, Look.Brush(c.Text("ink")))); }
        else if (c.List("work") is { Length: > 0 } s) { bool Later(J x) => x.Text("kind") is "week" or "later" or "undated" or "settled" or "past"; var near = Sections(s.Where(x => !Later(x)), false).ToList(); var far = Sections(s.Where(Later), false).ToList(); main.Children.Add(!two && Room >= 760 ? Beside(near, far) : Down(0, [.. near, .. far])); }
        else main.Children.Add(Nothing("No open work"));
        all.Children.Add(two ? Cols("1.78*,32,*", main, null, Down(0, [.. beside])) : Down(0, [main, .. part == "materials" ? beside : []]));
        return all;
    }

    // MARK: Calendar

    static DateOnly? day; static bool month; static int starts = 1;
    static async Task<Control> CalendarPage()
    {
        var today = DateOnly.Parse(Shell.Today); var at = day ?? today; DateOnly First(DateOnly d) => d.AddDays(-(((int)d.DayOfWeek - (starts - 1) + 7) % 7)); var first = First(month ? new DateOnly(at.Year, at.Month, 1) : at);
        var a = await Shell.Ask("days", ("from", first.ToString("yyyy-MM-dd")), ("days", month ? 42 : 7), ("hours", !month), ("month", at.ToString("yyyy-MM-dd"))); if (a.Int("weekStart") is > 0 and var ws && ws != starts) { starts = ws; return await CalendarPage(); }
        var days = a.List("days"); void Move(int n) { day = month ? at.AddMonths(n) : at.AddDays(7 * n); _ = Shell.Here!.Render(); }
        var step = new Border { Background = L.Raised, CornerRadius = L.Pill, Height = 32, Child = Across(0, Arrow(Ic.Back, month ? "Month before" : "Week before", () => Move(-1)), new Tap(L, Text("Today", 13, day == null || day == today ? L.Quiet : null, FontWeight.Medium), () => { day = null; _ = Shell.Here!.Render(); }, "Today") { Padding = new Thickness(8, 0), MinHeight = 26, CornerRadius = L.Pill }, Arrow(Ic.Next, month ? "Next month" : "Next week", () => Move(1))), Padding = new Thickness(3, 0) }; foreach (var x in ((StackPanel)step.Child).Children) x.VerticalAlignment = VerticalAlignment.Center;
        var title = Title(a.Text("title"), "Calendar", step, Tabs([("week", "Week"), ("month", "Month")], month ? "month" : "week", x => { month = x == "month"; _ = Shell.Here!.Render(); }), Button("New event", () => _ = Editors.Event(null, "", at.ToString("yyyy-MM-dd"), 960), true, Ic.Plus));
        var g = new Grid { RowDefinitions = new RowDefinitions("Auto,Auto,*"), Margin = new Thickness(Shell.Inset, 12, Shell.Inset, 18) }; g.Children.Add(title);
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

    static Control LeftMark() { var m = Shell.Mark(50, L, L.Ink).At(0, 0, 0, 8); m.HorizontalAlignment = HorizontalAlignment.Left; return m; }
    static readonly string[] first = ["hanami", "lily-pond", "meadow", "cloud-sea", "ringed-giant", "cathedral-wood"];
    /// <summary>The same choices as on the Mac and the phones, beside the pictures the courses will wear.</summary>
    public static async Task<Control> Welcome()
    {
        var could = (await Shell.Ask("drive")).Flag("could"); var b = Shell.Here!.Bounds; var wide = b.Width >= 860;
        Control Way(string title, string words, Ic icon, Action go, bool main = false) { var ink = main ? L.OnAccent : L.Ink; return new Tap(L, Cols("Auto,*", icon.Draw(21, ink).At(2, 0, 14, 0), Down(1, Text(title, 15, ink, FontWeight.SemiBold), Text(words, 13, main ? Look.Fade(L.OnAccent, .85) : L.Quiet, wrap: true))), go, title) { Padding = new Thickness(15, 11), CornerRadius = new CornerRadius(L.Pill.TopLeft * .85) }.With(main ? L.Accent : L.Raised, main ? Look.Fade(L.Accent, .88) : Look.Fade(L.Ink, .12)); }
        var words = Down(10, LeftMark(), new TextBlock { Text = "Welcome to Nexus", FontFamily = Look.Display, FontWeight = FontWeight.Bold, FontSize = 34, Foreground = L.Ink }, Text("All your school stuff in one place, and it looks the way you want.", 15, L.Quiet, wrap: true).At(0, 0, 0, 14),
            Way("Sign in to Schoology", "Nexus reads your courses, work and grades right here on your computer.", Ic.School, () => Shell.Into(SignIn), true), Way("I have Nexus on another device", "Your phone, a tablet or another computer.", Ic.Devices, () => _ = Editors.Code()),
            could ? Way("I have Nexus in Google Drive", "Everything you kept there comes back.", Ic.Folder, async () => { if (await Shell.Act("account.local") != null) Shell.Into(Drive); }) : null, Way("I use Nexus in Chrome", "Nexus takes what the extension already knows.", Ic.Link, async () => { if (await Shell.Act("account.local") != null) Shell.Into(Browser); }),
            new Tap(L, Text("See a sample", 13, L.Accent, FontWeight.Medium), () => _ = Shell.Act("account.sample"), "See a sample") { Padding = new Thickness(6, 5), HorizontalAlignment = HorizontalAlignment.Left, CornerRadius = L.Pill }.At(-6, 8, 0, 0), Small("Your Schoology password only ever goes to your school’s own page.", wrap: true));
        words.Width = Math.Min(400, b.Width - 72); words.VerticalAlignment = VerticalAlignment.Center; var left = new ScrollViewer { Content = words.At(36, 8, 36, 24) }; if (!wide) return left;
        var g = new Grid { ColumnDefinitions = new ColumnDefinitions("472,*") }; g.Children.Add(left); var pictures = new Grid { ColumnDefinitions = new ColumnDefinitions("*,*"), RowDefinitions = new RowDefinitions("*,*,*"), ColumnSpacing = 12, RowSpacing = 12, Margin = new Thickness(0, 4, 20, 20) };
        for (var i = 0; i < 6; i++) { var p = new Border { CornerRadius = new CornerRadius(18), ClipToBounds = true, Child = new Art(J.Parse($"{{\"kind\":\"art\",\"file\":\"{first[i]}\",\"color\":\"#20222a\"}}"), moves: true, width: 900) }; Grid.SetColumn(p, i % 2); Grid.SetRow(p, i / 2); pictures.Children.Add(p); } Grid.SetColumn(pictures, 1); g.Children.Add(pictures); return g;
    }
}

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
