using System.Globalization;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Platform.Storage;
using static Nexus.Ui;
namespace Nexus;

/// <summary>Everything that is asked in front of a page.</summary>
static partial class Editors
{
    static string Iso(DateOnly d) => d.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture);
    static CalendarDatePicker Day(string name, DateOnly? d) => new CalendarDatePicker { Background = L.Raised, BorderBrush = L.Line, BorderThickness = new Thickness(1), CornerRadius = L.Control, SelectedDate = d?.ToDateTime(default), MinWidth = 140, MinHeight = 34, FontFamily = L.Font, PlaceholderText = "None", CustomDateFormatString = "ddd, MMM d", SelectedDateFormat = CalendarDatePickerFormat.Custom }.Named(name);
    static DateOnly? Of(CalendarDatePicker p) => p.SelectedDate is { } d ? DateOnly.FromDateTime(d) : null;
    /// <summary>A time typed the way people type it: 4, 4pm, 16:30, 4:30 PM.</summary>
    public static int? Minute(string? s)
    {
        s = (s ?? "").Trim().ToLowerInvariant().Replace('\u202f', ' '); if (s == "") return null; if (DateTime.TryParse(s, CultureInfo.CurrentCulture, DateTimeStyles.NoCurrentDateDefault, out var t) && s.Contains(':')) return t.Hour * 60 + t.Minute;
        var pm = s.Contains('p'); var am = s.Contains('a'); var n = s.TrimEnd('p', 'a', 'm', '.', ' ').Split(':'); if (!int.TryParse(n[0], out var h) || h > 23) return null; var m = n.Length > 1 && int.TryParse(n[1], out var x) ? x : 0; if (m > 59) return null; if (pm && h < 12) h += 12; else if (am && h == 12) h = 0; else if (!pm && !am && h is > 0 and < 7) h += 12; return h * 60 + m;
    }
    static string Clock(int? m) => m is { } v ? DateTime.Today.AddMinutes(v).ToString("t", CultureInfo.CurrentCulture) : "";
    internal static TextBox Time(string name, int? m) { var t = Field(Clock(m), name); t.Width = 104; t.LostFocus += (_, _) => { if (Minute(t.Text) is { } v) t.Text = Clock(v); }; return t; }
    static readonly (string, string)[] repeats = [("", "Never"), ("daily", "Every day"), ("weekdays", "Weekdays"), ("weekly", "Every week"), ("monthly", "Every month"), ("yearly", "Every year")];
    internal static Control Wrap(params Control?[] all) { var w = new WrapPanel { Orientation = Orientation.Horizontal }; foreach (var c in all) if (c != null) { c.Margin = new Thickness(0, 0, 10, 10); w.Children.Add(c); } return w; }

    /// <summary>One line in one's own words. What was understood is shown while typing.</summary>
    public static Task Add(string text = "", string? project = null)
    {
        var t = Field(text, "Print poem friday 4pm !high"); var seen = Across(6); seen.MinHeight = 30; var turn = 0;
        async void Look_() { var n = ++turn; if (string.IsNullOrWhiteSpace(t.Text)) { seen.Children.Clear(); return; } J r; try { r = await Shell.Ask("capture", ("text", t.Text), ("look", true)); } catch (Refused) { return; } if (n != turn) return; seen.Children.Clear(); void Chip(Ic i, string? s) { if (!string.IsNullOrEmpty(s)) seen.Children.Add(new Border { Background = L.Raised, CornerRadius = L.Control, Padding = new Thickness(9, 5), Child = Across(6, i.Draw(14, L.Ink), Text(s, 13)) }); } Chip(Ic.Calendar, r.Maybe("due")); Chip(Ic.Repeat, r.Maybe("repeats")); if (r.Flag("high")) Chip(Ic.Bell, "High"); Chip(Ic.Courses, r.Maybe("course")); }
        t.TextChanged += (_, _) => Look_(); Look_(); return Shell.Question("New task", Down(10, t, seen), "Add", async () => !string.IsNullOrWhiteSpace(t.Text) && await Shell.Act("capture", ("text", t.Text), ("project", project)) != null, width: 520);
    }
    public static async Task Task(string id)
    {
        if ((await Shell.Ask("work", ("ref", id))).Obj("work") is not { } w) return; var courses = (await Shell.Ask("courses")).List("courses"); var projects = (await Shell.Ask("projects")).List("projects"); var project = w.Text("projectID");
        var title = Field(w.Text("title"), "Name"); var day = Day("Day", w.Maybe("day") is { } d ? DateOnly.Parse(d) : null); var time = Time("Time", w.Has("minute") ? w.Int("minute") : null); string rep = w.Text("repeats"), course = w.Text("courseID"); var pri = w.Int("priority");
        await Shell.Question("Edit task", Down(12, Labelled("Name", title), Wrap(Labelled("Day", day), Labelled("Time", time), Labelled("Repeats", Pick("Repeats", repeats, rep, x => rep = x)), Labelled("Course", Pick("Course", [("", "None"), .. courses.Select(c => (c.Text("id"), c.Text("name")))], course, x => course = x)), projects.Length == 0 ? null : Labelled("Project", Pick("Project", [("", "None"), .. projects.Select(p => (p.Text("id"), p.Text("name")))], project, x => project = x)), Labelled("Priority", Pick("Priority", [(0, "None"), (1, "Low"), (2, "Medium"), (3, "High")], pri, x => pri = x)))), "Save",
            async () => !string.IsNullOrWhiteSpace(title.Text) && await Shell.Act("task.save", ("id", w.Text("id")), ("title", title.Text), ("day", Of(day) is { } v ? Iso(v) : ""), ("minute", Of(day) == null ? null : Minute(time.Text)), ("repeats", rep), ("priority", pri), ("course", course), ("project", project)) != null, width: 520, also: "Delete", alsoGo: () => _ = Shell.Act("delete", ("ref", id)));
    }
    public static async Task Event(J? e, string name, string on, int at)
    {
        if (e != null && !e.Flag("movable")) { await Shell.Question(name, Down(4, e.Text("place") != "" ? Text(e.Text("place")) : null, Small("This comes from a calendar and is changed there.")), "Close", () => System.Threading.Tasks.Task.FromResult(true), no: false); return; }
        DateOnly D(string k) => e?.Maybe(k) is { Length: >= 10 } s ? DateOnly.Parse(s[..10]) : DateOnly.Parse(on); int M(string k, int d) => e?.Maybe(k) is { Length: >= 16 } s ? int.Parse(s[11..13]) * 60 + int.Parse(s[14..16]) : d;
        var title = Field(name, "Name"); var place = Field(e?.Text("place") ?? "", "Place"); var all = e?.Flag("allDay") ?? false; var last = D("end"); if (all && e != null && last > D("start")) last = last.AddDays(-1); var a = Day("Starts", D("start")); var b = Day("Ends", last); var ta = Time("At", M("start", at)); var tb = Time("At", M("end", Math.Min(1439, at + 60))); string rep = e?.Text("repeats") ?? "", cat = e?.Text("category") ?? "personal"; ta.IsVisible = tb.IsVisible = !all;
        var len = last.DayNumber - D("start").DayNumber; a.SelectedDateChanged += (_, _) => { if (Of(a) is { } v) b.SelectedDate = v.AddDays(len).ToDateTime(default); };
        async Task<bool> Send(string what)
        {
            if (string.IsNullOrWhiteSpace(title.Text) || Of(a) is not { } x || Of(b) is not { } y) return false; int m = Minute(ta.Text) ?? 960, n = Minute(tb.Text) ?? m + 60; string T(DateOnly d, int k) => $"{Iso(d)}T{k / 60:00}:{k % 60:00}"; var scope = "all";
            if (e?.Has("repeats") == true) { scope = ""; await Scope(what, s => scope = s); if (scope == "") return false; }
            var r = what == "delete" ? await Shell.Act("event.delete", ("id", e!.Text("id")), ("occurrence", e.Maybe("occurrence")), ("scope", scope)) : await Shell.Act("event.save", [.. e == null ? [] : new (string, object?)[] { ("id", e.Text("id")), ("occurrence", e.Maybe("occurrence")), ("scope", scope) }, ("title", title.Text), ("place", place.Text ?? ""), ("category", cat), ("allDay", all), ("start", T(x, all ? 0 : m)), ("end", all ? T(y.AddDays(1), 0) : T(y, n)), ("repeats", rep)]); return r != null;
        }
        await Shell.Question(e == null ? "New event" : "Edit event", Down(12, Labelled("Name", title), Labelled("Place", place), Switch("All day", all, v => { all = v; ta.IsVisible = tb.IsVisible = !v; }).At(-10, 0), Wrap(Labelled("Starts", Across(8, a, ta)), Labelled("Ends", Across(8, b, tb))), Wrap(Labelled("Repeats", Pick("Repeats", repeats, rep, x => rep = x)), Labelled("Kind", Pick("Kind", [("personal", "Personal"), ("school", "School"), ("activity", "Sports and activities"), ("work", "Work"), ("appointment", "Appointment"), ("other", "Other")], cat, x => cat = x)))), "Save", () => Send("save"), width: 580, also: e == null ? null : "Delete", alsoGo: () => _ = Send("delete"));
    }
    static async Task Scope(string what, Action<string> set) { var s = "this"; await Shell.Question(what == "delete" ? "Delete which?" : "Change which?", Down(4, new (string, string)[] { ("this", "This event"), ("following", "This and following events"), ("all", "All events") }.Select(x => { var r = new RadioButton { Content = Text(x.Item2), GroupName = "scope", IsChecked = x.Item1 == s, MinHeight = 32 }.Named(x.Item2); r.IsCheckedChanged += (_, _) => { if (r.IsChecked == true) s = x.Item1; }; return (Control)r; }).ToArray()), what == "delete" ? "Delete" : "Change", () => { set(s); return System.Threading.Tasks.Task.FromResult(true); }, danger: what == "delete"); }

    static readonly string[] colours = ["#3E8EDE", "#D9547A", "#E8912D", "#8A6BD1", "#5FA05A", "#2AA39A", "#C74440", "#B58A1B", "#5B6FD6", "#A65FA8", "#4C7A89", "#7A6A5B"];
    public static Control Swatches(string[] all, string now, Action<string> set)
    {
        var w = new WrapPanel(); void Draw() { w.Children.Clear(); foreach (var h in all) { var on = h.Equals(now, StringComparison.OrdinalIgnoreCase); var c = h == "" ? L.Raised : Look.Brush(h); w.Children.Add(new Tap(L, new Border { Width = 32, Height = 32, Child = on ? new Border { Child = Ic.Check.Draw(18, h == "" ? L.Ink : Brushes.White), HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center } : null }, () => { now = h; set(h); Draw(); }, h == "" ? "The theme’s own" : "Colour " + h) { CornerRadius = new CornerRadius(16), Margin = new Thickness(0, 0, 8, 8) }.With(c, c)); } } Draw(); return w;
    }
    public static Task Course(J c)
    {
        var id = c.Text("id"); var name = Field(c.Text("name"), c.Text("fullName")); var color = c.Text("color"); return Shell.Question("Course", Down(12, new Border { Height = 110, CornerRadius = L.Corner, ClipToBounds = true, Child = new Art(c.Obj("cover") ?? c, moves: true) }, Labelled("Name", name), Labelled("Colour", Swatches(colours, color, x => color = x)), Button("Choose a picture", () => { Shell.Close_(); Pages.Artwork(); }, icon: Ic.Look)), "Save", async () => await Shell.Act("course.save", ("id", id), ("name", name.Text ?? ""), ("color", color)) != null);
    }

    // MARK: Appearance

    public static async Task Try(Look t, J? from = null)
    {
        var art = t.Art; var show = new Border { Height = 230, CornerRadius = L.Corner, ClipToBounds = true, BorderBrush = L.Line, BorderThickness = new Thickness(1) }; var g = new Grid(); g.Children.Add(Shell.Ground(t, true)); if (art != null) g.Children.Add(new Border { Height = 96, VerticalAlignment = VerticalAlignment.Top, Child = new Art(art, moves: true) });
        TextBlock T(string s, double z, IBrush i, bool h = false) => new() { Text = s, FontSize = z, Foreground = i, FontFamily = h ? t.HeadFont : t.Font, FontWeight = h ? t.Head : t.Body }; var p = new Border { VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(18), Background = t.Panel, CornerRadius = t.Panels == "rule" ? default : t.Corner, BorderBrush = t.Panels == "window" ? t.Ink : t.Line, BorderThickness = new Thickness(1), Padding = new Thickness(14, 10), Child = Down(3, T(t.Title("Today"), 18, t.Ink, true), T("Cell respiration lab report", 14, t.Ink), T("Biology · Tonight", 13, t.Quiet), T("Overdue", 13, t.Danger)) }; g.Children.Add(p); show.Child = g;
        var own = from == null && (await Shell.Ask("service")).Flag("open") && (await Shell.Ask("themes")).List("own").Any(x => x.Text("id") == t.Id);
        await Shell.Question(t.Name, Down(12, show, from == null ? null : By(from)), from == null && L.Chosen == t.Id ? "Wearing it" : "Use this theme", async () => await (from == null ? Shell.Act("wear", ("theme", t.Id)) : Shell.Act("community.take", ("id", from.Text("id")))) != null, width: 480, also: own ? "Publish…" : null, alsoGo: () => _ = Publish(t), calm: true);
    }
    public static async Task Place(J a)
    {
        var courses = (await Shell.Ask("courses")).List("courses"); var on = new HashSet<string>(); var behind = false; var star = a.Flag("starred"); var list = new WrapPanel(); foreach (var c in courses) { var k = new CheckBox { Content = Text(c.Text("name")), MinWidth = 190, MinHeight = 32 }.Named(c.Text("name")); k.IsCheckedChanged += (_, _) => { if (k.IsChecked == true) on.Add(c.Text("id")); else on.Remove(c.Text("id")); }; list.Children.Add(k); }
        await Shell.Question(a.Text("title"), Down(12, new Border { Height = 200, CornerRadius = L.Corner, ClipToBounds = true, Child = new Art(a, moves: true) }, courses.Length > 0 ? Labelled("On courses", list) : null, Switch("Behind every page", false, v => behind = v).At(-10, 0), a.Text("key") != "" ? Switch("Favorite", star, v => _ = Shell.Ask("star.look", ("key", a.Text("key")))).At(-10, 0) : null), "Use this picture", async () => (on.Count > 0 || behind) && await Shell.Act("place", ("art", a.Text("ref")), ("courses", on.ToArray()), ("behind", behind)) != null, width: 520);
    }
    public static Task Tune()
    {
        var own = L.J.Text("ownAccent"); var size = new Slider { Minimum = .85, Maximum = 1.3, Value = L.Scale, TickFrequency = .05, IsSnapToTickEnabled = true, Width = 240, HorizontalAlignment = HorizontalAlignment.Left }.Named("Text size"); var behind = L.Back != null; var see = new Slider { Minimum = .05, Maximum = 1, Value = L.Back?.Num("opacity", .3) ?? .3, Width = 240, HorizontalAlignment = HorizontalAlignment.Left }.Named("How strong the picture is"); var was = see.Value;
        return Shell.Question("Adjust", Down(14, Labelled("Accent", Swatches(["", "#5550d6", "#2f6fdb", "#0f8a7e", "#3f8f3a", "#c98a00", "#d2562a", "#c93a5b", "#a349b8"], own, x => own = x)), Labelled("Text size", size), behind ? Switch("Picture behind the pages", true, v => behind = v).At(-10, 0) : null, L.Back != null ? Labelled("How strong it is", see) : null), "Save", async () =>
        {
            var more = new List<(string, object?)> { ("accent", own), ("scale", Math.Round(size.Value, 2)) }; if (L.Back != null) { if (!behind) more.Add(("behind", false)); else if (Math.Abs(see.Value - was) > .01) more.Add(("opacity", Math.Round(see.Value, 2))); } return await Shell.Act("tune", [.. more]) != null;
        }, also: "As the theme was made", alsoGo: () => _ = Shell.Act("tune", ("reset", true)));
    }

    // MARK: School

    public static Task Zone()
    {
        var q = Field("", "City, country or EST"); var list = new StackPanel(); async void Look_() { var z = (await Shell.Ask("zones", ("text", q.Text ?? ""))).List("zones"); list.Children.Clear(); foreach (var x in z.Take(30)) list.Children.Add(Row(x.Text("city"), x.Text("detail"), null, async () => { if (await Shell.Act("setting", ("key", "zone"), ("value", x.Text("id"))) != null) Shell.Close_(); })); }
        q.TextChanged += (_, _) => Look_(); Look_(); return Shell.Question("School time zone", Down(10, q, new ScrollViewer { Height = 300, Content = list }), "Close", () => System.Threading.Tasks.Task.FromResult(true), no: false);
    }
    public static Task DayOff() { var d = DateOnly.Parse(Shell.Today); var a = Day("First day", d); var b = Day("Last day", d); var n = Field("No school", "Name"); a.SelectedDateChanged += (_, _) => { if (Of(a) > Of(b)) b.SelectedDate = a.SelectedDate; }; return Shell.Question("Day off", Down(12, Labelled("Name", n), Wrap(Labelled("First day", a), Labelled("Last day", b))), "Add", async () => Of(a) is { } x && await Shell.Act("dayoff.add", ("from", Iso(x)), ("to", Iso(Of(b) ?? x)), ("name", n.Text ?? "")) != null); }

    // MARK: Devices and backup

    static TextBox Secret(string hint) { var t = Field("", hint); t.PasswordChar = '•'; return t; }
    public static Task Code() { var t = Field("", "Paste the code", true); return Shell.Question("Setup code", Down(12, Text("On the other device: Settings, Devices, Add a device. Then paste its code here.", wrap: true), t), "Join", async () => { if (string.IsNullOrWhiteSpace(t.Text) || await Shell.Act("sharing.join", ("code", t.Text.Trim())) == null) return false; Shell.Go(Pages.Devices); return true; }); }
    public static Task Server() { var at = Field("https://", "Address of the folder"); var n = Field("", "Name"); var p = Secret("Password"); return Shell.Question("A server of yours", Down(12, Labelled("Address of the folder", at), Labelled("Name", n), Labelled("Password", p), Small("Windows keeps the password safe on this computer.", wrap: true)), "Connect", async () => { if (await Shell.Act("sharing.begin", ("folder", (at.Text ?? "").Trim()), ("user", n.Text ?? ""), ("password", p.Text ?? ""), ("name", Uri.TryCreate(at.Text, UriKind.Absolute, out var u) ? u.Host : "Server")) == null) return false; await Shell.Act("sharing.now"); return true; }); }
    static bool rounds;
    /// <summary>While a code is on the screen, or an answer is awaited, the folder is looked at every few seconds.</summary>
    public static async Task Rounds(Func<bool> going)
    {
        if (rounds) return; rounds = true; try { while (going()) { try { var r = await Engine.Ask("sharing.round"); if ((r.Maybe("joined") ?? r.Maybe("gave")) is { } who) { Shell.Close_(); await Shell.Refresh(); Shell.Say("Connected with " + who); return; } } catch (Refused e) { Shell.Say(e.Message, bad: true); return; } await System.Threading.Tasks.Task.Delay(4000); } } finally { rounds = false; }
    }
    public static async Task Show()
    {
        (string, object?)[] way = []; try { if (Shell.Account?.Text("id") is { } id && HomeServer.IsHome(id)) { var w = HomeServer.Way(id); way = [("address", w.Address), ("user", w.User), ("password", w.Password)]; } } catch (Refused e) { Shell.Say(e.Message, bad: true); return; }
        if ((await Shell.Act("sharing.code", way))?.Maybe("code") is not { } code) return; var open = true;
        var t = Shell.Question("Add a device", Down(14, Text("On your phone: Settings, Devices, Scan a code. Keep this open until it says connected.", wrap: true), new Squares(code) { Width = 340, Height = 340, HorizontalAlignment = HorizontalAlignment.Center }, Small("For ten minutes, and for one device. Another computer can take the copied text instead.", wrap: true)), "Copy as text", async () => { if (Shell.Here!.Clipboard is { } c) await Avalonia.Input.Platform.ClipboardExtensions.SetTextAsync(c, code); Shell.Say("Copied"); return false; });
        _ = Rounds(() => open); await t; open = false;
    }
    /// <summary>The code for a camera: dark on white in every theme, with the quiet edge scanners need.</summary>
    sealed class Squares : Control
    {
        readonly List<System.Collections.BitArray> m;
        public Squares(string text) { using var g = new QRCoder.QRCodeGenerator(); m = g.CreateQrCode(text, QRCoder.QRCodeGenerator.ECCLevel.L).ModuleMatrix; Avalonia.Automation.AutomationProperties.SetName(this, "Setup code to scan"); }
        public override void Render(DrawingContext c)
        {
            var k = Math.Min(Bounds.Width, Bounds.Height) / m.Count; var r = new StreamGeometry(); using (var x = r.Open()) for (var i = 0; i < m.Count; i++) for (var j = 0; j < m.Count; j++) if (m[i][j]) { x.BeginFigure(new Point(j * k, i * k), true); x.LineTo(new Point((j + 1) * k, i * k)); x.LineTo(new Point((j + 1) * k, (i + 1) * k)); x.LineTo(new Point(j * k, (i + 1) * k)); x.EndFigure(true); }
            c.DrawRectangle(Brushes.White, null, new RoundedRect(new Rect(Bounds.Size), 8)); using (c.PushRenderOptions(new RenderOptions { EdgeMode = Avalonia.Media.EdgeMode.Aliased })) c.DrawGeometry(Brushes.Black, null, r);
        }
    }
    static readonly FilePickerFileType kind = new("Nexus backup") { Patterns = ["*.nexusbackup"] };
    public static Task Backup()
    {
        var p = Secret("Password (optional)"); return Shell.Question("Save a backup", Down(12, Text("With a password, nobody else can open it. Without one, whoever has the file can.", wrap: true), p), "Save", async () =>
        {
            var f = await Shell.Here!.StorageProvider.SaveFilePickerAsync(new FilePickerSaveOptions { SuggestedFileName = $"Nexus {Shell.Today}.nexusbackup", FileTypeChoices = [kind], DefaultExtension = "nexusbackup" }); if (f?.TryGetLocalPath() is not { } at) return false; if (await Shell.Act("backup", ("path", at), ("password", p.Text ?? "")) == null) return false; Shell.Say("Backup saved"); return true;
        });
    }
    public static async Task Restore()
    {
        var f = await Shell.Here!.StorageProvider.OpenFilePickerAsync(new FilePickerOpenOptions { Title = "Restore a backup", FileTypeFilter = [kind, FilePickerFileTypes.All] }); if (f.Count == 0 || f[0].TryGetLocalPath() is not { } at) return; bool locked; try { locked = (await Engine.Ask("backup.locked", ("path", at))).Flag("locked"); } catch (Refused e) { Shell.Say(e.Message, bad: true); return; }
        var p = Secret("Password"); await Shell.Question("Restore this backup?", Down(12, Text("What is in this account now is replaced. A copy of it is kept first, and recorded grades are only added to.", wrap: true), locked ? p : null), "Restore", async () => { if (await Shell.Act("restore", ("path", at), ("password", p.Text ?? "")) == null) return false; Shell.Say("Restored"); return true; });
    }
}
