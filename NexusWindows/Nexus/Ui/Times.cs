using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Platform.Storage;
using static Nexus.Ui;
namespace Nexus;

static partial class Pages
{
    public static readonly Page Times = new("times", TimesPage), DaysOff = new("daysoff", DaysOffPage);

    /// <summary>Every kind of day beside the others, as a printed timetable has them.</summary>
    static async Task<Control> TimesPage()
    {
        var a = await Shell.Ask("timetable"); var open = (await Shell.Ask("service")).Flag("open"); if (a.Obj("table") is not { } t) return NewTimes(a, open); var days = t.List("days"); var courses = a.List("courses"); var more = Icon(Ic.More, "More", () => { }); var menu = new ContextMenu(); void Add(string n, Action go) { var i = new MenuItem { Header = n }; i.Click += (_, _) => go(); menu.Items.Add(i); }
        Add("First and last day…", () => _ = Editors.Term(t)); if (open) { Add("Find your school…", () => Shell.Into(Schools)); Add("Share your school’s schedule…", () => _ = Editors.ShareSchool()); } Add("Delete class times…", () => _ = Shell.Sure("Delete your class times?", "Classes no longer appear on Today and in the calendar.", "Delete", () => Shell.Act("timetable.delete"))); more.ContextMenu = menu; more.Click += (_, _) => menu.Open(more);
        var n = Math.Max(1, Math.Min(days.Length, (int)((Room + 14) / 236))); var g = new Grid { ColumnDefinitions = new ColumnDefinitions(string.Join(",", Enumerable.Repeat("*", n))), RowDefinitions = new RowDefinitions(string.Join(",", Enumerable.Repeat("Auto", Math.Max(1, (days.Length + n - 1) / n)))), ColumnSpacing = 14, RowSpacing = 16 };
        for (var i = 0; i < days.Length; i++)
        {
            var d = days[i]; var head = Cols("*,Auto", Text(L.Title(d.Text("name")), 15, t.Text("todayIs") == d.Text("name") ? L.Accent : null, head: true).Role(), days.Length < 2 ? null : Copy(d, days)).At(4, 0, 0, 6);
            var c = Down(0, head, Panel(Down(0, [.. d.List("blocks").Select(b => (Control)new Tap(L, Cols("Auto,*", new Border { Width = 4, CornerRadius = new CornerRadius(2), Background = b.Has("color") ? Look.Brush(b.Text("color")) : L.Line, Margin = new Thickness(0, 2, 10, 2) }, Down(1, Text(b.Maybe("className") ?? b.Text("label"), 14), Small(string.Join(" · ", new[] { b.Has("className") ? b.Text("label") : "", b.Text("times") }.Where(x => x != ""))), b.Has("clash") ? Small(b.Text("clash"), L.Warning, true) : null)), () => _ = Editors.Block(d, b, t), $"{b.Text("className")} {b.Text("label")}, {b.Text("times")}") { Padding = new Thickness(8, 6) }), Row("Add", null, Ic.Plus, () => _ = Editors.Block(d, null, t))]))); Grid.SetColumn(c, i % n); Grid.SetRow(c, i / n); g.Children.Add(c);
        }
        var names = t.Texts("rotation"); var classes = t.List("classes"); return Down(0, Title("Class times", t.Text("term"), t.Flag("rotates") ? Labelled("Today is", Pick("Today is", names.Select((x, i) => (i, x)).ToList(), Math.Max(0, Array.IndexOf(names, t.Text("todayIs"))), i => _ = Shell.Act("timetable.today", ("position", i)))) : null, Button("Days off", () => Shell.Into(DaysOff), icon: Ic.Calendar), more), g,
            Head("Classes", classes.Length), Panel(Down(0, [.. classes.Select(c => Row(c.Text("name"), string.Join(" · ", new[] { c.Text("room"), c.Text("teacher") }.Where(x => x != "")), null, () => _ = Editors.Lesson(c, courses), new Border { Width = 10, Height = 10, CornerRadius = new CornerRadius(5), Background = Look.Brush(c.Text("ink")) })), Row("Add a class", null, Ic.Plus, () => _ = Editors.Lesson(null, courses))])));
    }
    static Control Copy(J d, J[] days) { var b = Icon(Ic.Repeat, $"Copy the times of {d.Text("name")} to another day", () => { }, L.Quiet, 15); var m = new ContextMenu(); foreach (var o in days) if (o.Text("id") != d.Text("id")) { var i = new MenuItem { Header = "Copy to " + o.Text("name") }; i.Click += (_, _) => _ = Shell.Act("timetable.copy", ("from", d.Text("id")), ("day", o.Text("id"))); m.Items.Add(i); } b.ContextMenu = m; b.Click += (_, _) => m.Open(b); return b; }
    /// <summary>Enough to begin: how days repeat, how many classes, when they start. Everything can be corrected afterwards.</summary>
    static Control NewTimes(J a, bool open)
    {
        var kind = "fixedDaily"; int cycle = 3, count = 6, lasts = 50, gap = 5; var first = Editors.Time("The first starts", 480); NumericUpDown Many(string n, int v, int lo, int hi, int step, Action<int> set) { var u = new NumericUpDown { Value = v, Minimum = lo, Maximum = hi, Increment = step, Width = 130, FormatString = "0" }.Named(n); u.ValueChanged += (_, _) => { if (u.Value is { } x) set((int)x); }; return u; }
        var turn = Labelled("Days in the rotation", Many("Days in the rotation", cycle, 2, 10, 1, x => cycle = x)); turn.IsVisible = false; var presets = a.List("presets");
        return Short(Down(0, Title("Class times"), open ? Panel(Row("Find your school", "Schedules other students shared", Ic.Search, () => Shell.Into(Schools))).At(0, 0, 0, 8) : null, presets.Length == 0 ? null : Down(0, Head("Schools Nexus knows"), Panel(Down(0, presets.Select(p => Row(p.Text("name"), null, Ic.School, () => _ = Shell.Act("timetable.new", ("preset", p.Text("id"))))).ToArray()))), Head(presets.Length == 0 ? "Your school day" : "Any other school"),
            Panel(Down(14, Labelled("Days", Pick("Days", a.List("kinds").Select(k => (k.Text("id"), k.Text("name"))).ToList(), kind, x => { kind = x; turn.IsVisible = x == "rotation"; })), Editors.Wrap(turn, Labelled("Classes a day", Many("Classes a day", count, 1, 12, 1, x => count = x)), Labelled("The first starts", first), Labelled("Minutes each", Many("Minutes each", lasts, 15, 180, 5, x => lasts = x)), Labelled("Minutes between", Many("Minutes between", gap, 0, 60, 5, x => gap = x))), Button("Continue", () => _ = Shell.Act("timetable.new", ("kind", kind), ("cycle", cycle), ("count", count), ("first", Editors.Minute(first.Text) ?? 480), ("length", lasts), ("gap", gap)), true)), new Thickness(18, 16))), 640);
    }
    static async Task<Control> DaysOffPage()
    {
        var a = await Shell.Ask("daysoff"); var ahead = a.List("ahead"); var usual = a.List("usual"); return Short(Down(0, Title("Days off", null, Button("From your school’s calendar", () => _ = Editors.SchoolCalendar(a.Text("link")), icon: Ic.Link), Button("Add", () => _ = Editors.Off(), true, Ic.Plus)),
            ahead.Length == 0 ? Nothing("No breaks or special days ahead") : Panel(Down(0, ahead.Select(d => Row(d.Text("name"), $"{d.Text("words")} · {d.Text("count")}", d.Flag("closed") ? Ic.Calendar : Ic.Clock, end: Icon(Ic.Close, "Delete " + d.Text("name"), () => _ = Shell.Act("dayoff.remove", ("ids", d.Texts("ids"))), L.Quiet, 15))).ToArray())),
            usual.Length == 0 ? null : Down(0, Head("The usual breaks"), Chips(usual.Select(u => (u.Text("name"), u.Text("name"))), "", x => { var u = usual.First(y => y.Text("name") == x); _ = Editors.Off(u.Text("name"), u.Maybe("from"), u.Maybe("to")); }))), 760);
    }
    /// <summary>Asked on Today when a usual break has come and nobody has told Nexus: otherwise it goes on announcing classes.</summary>
    static async Task<Control?> BreakQuestion() { if ((await Shell.Ask("daysoff")).Obj("question") is not { } u) return null; return Panel(Cols("*,Auto", Text($"Is school out for {u.Text("name").ToLowerInvariant()}?").At(12), Across(6, Button("No", () => _ = Shell.Act("daysoff.refuse")), Button("Yes", () => _ = Editors.Off(u.Text("name"), u.Maybe("from"), u.Maybe("to")), true)))).At(0, 0, 0, 14); }
}

static partial class Editors
{
    public static Task Term(J t) { var a = Day("First day", DateOnly.Parse(t.Text("start"))); var b = Day("Last day", t.Maybe("end") is { } e ? DateOnly.Parse(e) : null); return Shell.Question("School year or term", Wrap(Labelled("First day", a), Labelled("Last day", b)), "Save", async () => Of(a) is { } x && await Shell.Act("timetable.term", ("start", Iso(x)), ("end", Of(b) is { } y ? Iso(y) : "")) != null); }
    public static Task Block(J d, J? b, J t)
    {
        var blocks = d.List("blocks"); var kind = b?.Text("kind") ?? "classPeriod"; var cl = b?.Text("class") ?? ""; var from = b?.Int("start") ?? Math.Min(1380, (blocks.Length > 0 ? blocks.Max(x => x.Int("end")) : 475) + 5); var a = Time("Starts", from); var z = Time("Ends", b?.Int("end") ?? Math.Min(1439, from + 50)); var label = Field(b?.Text("label") ?? "", "Name"); if (b == null) label.PlaceholderText = $"Period {blocks.Count(x => x.Text("kind") == "classPeriod") + 1}";
        var here = false; var only = Switch("Only on " + d.Text("name"), false, v => here = v).At(-10, 0); only.IsVisible = false; var pick = Labelled("Class", Pick("Class", [("", "Free"), .. t.List("classes").Select(c => (c.Text("id"), c.Text("name")))], cl, x => { cl = x; only.IsVisible = b?.Has("period") == true && x != b.Text("class"); })); pick.IsVisible = kind == "classPeriod";
        return Shell.Question(b == null ? d.Text("name") : $"{d.Text("name")}: {b.Text("label")}", Down(12, Wrap(Labelled("Kind", Pick("Kind", t.List("kinds").Select(k => (k.Text("id"), k.Text("name"))).ToList(), kind, x => { kind = x; pick.IsVisible = x == "classPeriod"; })), pick), Wrap(Labelled("Starts", a), Labelled("Ends", z), Labelled("Name", label)), only), "Save", async () =>
        {
            if (Minute(a.Text) is not { } m || Minute(z.Text) is not { } n || n <= m) { Shell.Say("The end comes after the start.", bad: true); return false; } var o = new List<(string, object?)> { ("day", d.Text("id")), ("kind", kind), ("start", m), ("end", n), ("onlyHere", here) }; if (b != null) o.Add(("id", b.Text("id"))); if (kind == "classPeriod") o.Add(("class", cl)); if (b != null || !string.IsNullOrWhiteSpace(label.Text)) o.Add(("label", label.Text ?? "")); return await Shell.Act("timetable.block", [.. o]) != null;
        }, also: b == null ? null : "Delete", alsoGo: () => _ = Shell.Act("timetable.block.delete", ("id", b!.Text("id"))));
    }
    public static Task Lesson(J? c, J[] courses)
    {
        var name = Field(c?.Text("name") ?? "", "Name"); var room = Field(c?.Text("room") ?? "", "Room"); var teacher = Field(c?.Text("teacher") ?? "", "Teacher"); room.Width = 120; teacher.Width = 220; var course = c?.Text("course") ?? ""; var was = c?.Text("color") ?? ""; var color = was;
        return Shell.Question(c == null ? "New class" : "Edit class", Down(12, courses.Length == 0 ? null : Labelled("Course", Pick("Course", [("", "None"), .. courses.Select(x => (x.Text("id"), x.Text("name")))], course, x => { course = x; if (string.IsNullOrWhiteSpace(name.Text)) name.Text = courses.FirstOrDefault(y => y.Text("id") == x)?.Text("name") ?? ""; })), Labelled("Name", name), Wrap(Labelled("Room", room), Labelled("Teacher", teacher)), Labelled("Color", Swatches(colours, color, x => color = x))), "Save", async () => !string.IsNullOrWhiteSpace(name.Text) && await Shell.Act("timetable.class", [.. c == null ? [] : new (string, object?)[] { ("id", c.Text("id")) }, ("name", name.Text), ("room", room.Text ?? ""), ("teacher", teacher.Text ?? ""), ("course", course), .. color == was ? [] : new (string, object?)[] { ("color", color) }]) != null, also: c == null ? null : "Delete", alsoGo: () => _ = Shell.Act("timetable.class.delete", ("id", c!.Text("id"))));
    }
    public static async Task Off(string name = "", string? from = null, string? to = null)
    {
        var info = await Shell.Ask("daysoff"); var kind = "off"; var late = "early"; var squeezed = true; var shape = ""; bool? waits = null; var n = Field(name, "Name"); var a = Day("First day", DateOnly.Parse(from ?? Shell.Today)); var b = Day("Last day", DateOnly.Parse(to ?? from ?? Shell.Today)); var at = Time("Ends at", 750); var back = Small(""); var turns = info.Flag("rotates");
        (string, object?)[] All() => [("kind", kind), ("name", n.Text ?? ""), ("from", Of(a) is { } x ? Iso(x) : Shell.Today), ("to", Of(b) is { } y ? Iso(y) : Of(a) is { } z ? Iso(z) : Shell.Today), ("late", late == "late"), ("minute", Minute(at.Text)), ("squeezed", squeezed), .. shape == "" ? [] : new (string, object?)[] { ("shape", shape) }, .. waits is { } w ? new (string, object?)[] { ("waits", w) } : []];
        var brief = Down(12, Wrap(Labelled("Which end", Pick("Which end", [("early", "Ends early"), ("late", "Starts late")], late, x => { late = x; at.Text = Clock(x == "late" ? 600 : 750); })), Labelled("At", at)), Switch("Every class, but shorter", true, v => squeezed = v).At(-10, 0)); var other = Labelled("Schedule", Pick("Schedule", [("", "As usual"), .. info.List("shapes").Select(s => (s.Text("id"), s.Text("name")))], shape, x => shape = x)); Control? rest = null; rest = Down(0, Switch("The rotation waits", info.Flag("waits"), v => { waits = v; Look_(); }).At(-10, 0), back);
        async void Look_() { brief.IsVisible = kind == "short"; other.IsVisible = kind == "other"; rest!.IsVisible = kind == "off" && turns; if (rest.IsVisible) try { back.Text = (await Shell.Ask("daysoff.look", All())).Text("back"); } catch (Refused) { } }
        a.SelectedDateChanged += (_, _) => { if (Of(a) > Of(b)) b.SelectedDate = a.SelectedDate; Look_(); }; b.SelectedDateChanged += (_, _) => Look_(); Look_();
        await Shell.Question("Special day", Down(12, info.Flag("hasTimes") ? Labelled("Kind", Pick("Kind", [("off", "Day off"), ("short", "Short day"), ("other", "Exams")], kind, x => { kind = x; Look_(); })) : null, Labelled("Name", n), Wrap(Labelled("First day", a), Labelled("Last day", b)), brief, other, rest), "Add", async () => Of(a) != null && await Shell.Act("daysoff.add", All()) != null, width: 500);
    }
    /// <summary>Read once and looked through: only what changes the school day is offered, and only what is ticked goes in.</summary>
    public static async Task SchoolCalendar(string old)
    {
        var t = Field(old, "Link to the calendar"); J[]? found = null; async Task<bool> Find(params (string, object?)[] how) { try { found = (await Shell.Ask("daysoff.find", how)).List("days"); return true; } catch (Refused e) { Shell.Say(e.Message, bad: true); return false; } }
        await Shell.Question("School calendar", Down(12, t, Button("Open a calendar file", async () => { var f = await Shell.Here!.StorageProvider.OpenFilePickerAsync(new FilePickerOpenOptions { Title = "Open a calendar", FileTypeFilter = [new("Calendar") { Patterns = ["*.ics"] }] }); if (f.Count > 0 && f[0].TryGetLocalPath() is { } at && await Find(("path", at))) Shell.Close_(); }, icon: Ic.Folder), Small("Look for “Subscribe” or “iCal” on your school’s website.", wrap: true)), "Find", async () => !string.IsNullOrWhiteSpace(t.Text) && await Find(("link", t.Text.Trim())));
        if (found == null) return; if (found.Length == 0) { Shell.Say("Nothing ahead in it changes a school day."); return; } var on = found.Where(d => d.Flag("sure")).Select(d => d.Text("id")).ToHashSet();
        await Shell.Question("School calendar", Down(2, found.Select(d => { var c = new CheckBox { IsChecked = on.Contains(d.Text("id")), Content = Down(0, Text(d.Text("name")), Small(d.Text("words"))), MinHeight = 40 }.Named(d.Text("name")); c.IsCheckedChanged += (_, _) => { if (c.IsChecked == true) on.Add(d.Text("id")); else on.Remove(d.Text("id")); }; return (Control)c; }).ToArray()), "Add", async () => on.Count > 0 && await Shell.Act("daysoff.take", ("ids", on.ToArray())) != null, width: 520);
    }
}
