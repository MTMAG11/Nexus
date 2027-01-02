using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Platform.Storage;
using static Nexus.Ui;
namespace Nexus;

static partial class Pages
{
    // MARK: Appearance

    static string part = "themes", group = "", wanted = "";
    static async Task<Control> AppearancePage()
    {
        void Again() => _ = Shell.Here!.Render(); var themes = part == "themes"; var open = (await Shell.Ask("service")).Flag("open"); if (!open && part == "others") part = "themes"; themes |= part == "others"; var a = await Shell.Ask(themes ? "themes" : "art", ("text", wanted), ("collection", group == "" ? null : group));
        var q = Field(wanted, themes ? "Search themes" : "Search artwork"); q.Width = 220; q.KeyDown += (_, e) => { if (e.Key == Avalonia.Input.Key.Enter) { wanted = q.Text ?? ""; Again(); } }; q.LostFocus += (_, _) => { if (wanted != (q.Text ?? "")) { wanted = q.Text ?? ""; Again(); } };
        var all = Down(0, Title("Appearance", null, q, themes ? null : Button("Add a picture", () => _ = AddPicture(), icon: Ic.Plus), Button("Adjust", () => _ = Editors.Tune(), icon: Ic.Settings)), Cols("Auto,24,*", Tabs([("themes", "Themes"), .. open ? new[] { ("others", "From the community") } : [], ("art", "Artwork")], part, p => { part = p; group = ""; Again(); })), part == "others" ? null : Chips([("", "All"), .. a.List("collections").Select(c => (c.Text("id"), c.Text("name")))], group, g => { group = g; Again(); }).At(0, 2, 0, 8));
        var tiles = new List<Control>();
        if (part == "others") { all.Children.Add(await Others()); return all; }
        if (themes)
        {
            if (wanted == "" && group == "") { var two = Cols("*,*", new Border { Background = Look.Brush("#f2f2ef"), Height = 122 }, new Border { Background = Look.Brush("#161719"), Height = 122 }); tiles.Add(Choice("Automatic", L.Chosen == "system", two, () => _ = Shell.Act("wear", ("theme", "system")))); }
            foreach (var t in a.List("own").Concat(a.List("themes"))) { var k = new Look(t); tiles.Add(Choice(k.Name, L.Chosen == k.Id, new Border { Height = 122, Child = Miniature(k) }, () => _ = Editors.Try(k))); }
        }
        else foreach (var p in a.List("art")) tiles.Add(Choice(p.Text("title"), false, new Border { Height = 96, Child = new Art(p, width: 420) }, () => _ = Editors.Place(p)));
        if (tiles.Count == 0) { all.Children.Add(Nothing("Nothing by that name")); return all; }
        all.Children.Add(Tiles(tiles)); return all;
    }
    static Control Tiles(List<Control> tiles)
    {
        var n = Math.Max(2, (int)((Room + 14) / 214)); var g2 = new Grid { ColumnDefinitions = new ColumnDefinitions(string.Join(",", Enumerable.Repeat("*", n))), RowDefinitions = new RowDefinitions(string.Join(",", Enumerable.Repeat("Auto", (tiles.Count + n - 1) / n))), ColumnSpacing = 14, RowSpacing = 12 }; for (var i = 0; i < tiles.Count; i++) { Grid.SetColumn(tiles[i], i % n); Grid.SetRow(tiles[i], i / n); g2.Children.Add(tiles[i]); } return g2;
    }
    static Control Choice(string name, bool on, Control picture, Action go, string? by = null) => new Tap(L, Down(5, new Border { CornerRadius = L.Corner, ClipToBounds = true, BorderBrush = on ? L.Accent : L.Line, BorderThickness = new Thickness(on ? 3 : 1), Child = picture }, Text(name, 13, on ? L.Accent : null, on ? FontWeight.SemiBold : null).At(4, 0, 0, by == null ? 2 : -4), by == null ? null : Small(by).At(4, 0, 0, 2)), go, on ? name + ", in use" : name) { CornerRadius = L.Corner };
    /// <summary>A theme as it is: its ground, its picture, a panel with a title, a course and a button.</summary>
    static Control Miniature(Look t)
    {
        var g = new Grid(); g.Children.Add(Shell.Ground(t, true)); Control Line(IBrush c, double w) => Across(6, new Border { Width = 9, Height = 9, CornerRadius = new CornerRadius(5), BorderBrush = c, BorderThickness = new Thickness(1.5) }, new Border { Width = w, Height = 5, Background = Look.Fade(t.Ink, .75), CornerRadius = new CornerRadius(2), VerticalAlignment = VerticalAlignment.Center });
        var window = t.Panels == "window" || t.Hard > 0; var p = new Border { Background = t.Panel, CornerRadius = t.Panels == "rule" ? default : t.Corner, Padding = new Thickness(9, 8), BorderBrush = window || t.Panels == "rule" ? t.Ink : t.Line, BorderThickness = t.Panels == "rule" ? new Thickness(0, 1.5, 0, 0) : new Thickness(1), Child = Down(6, Line(t.Accent, 90), Line(t.Positive, 64), new Border { Width = 40, Height = 12, HorizontalAlignment = HorizontalAlignment.Left, Background = t.Accent, CornerRadius = new CornerRadius(Math.Min(6, t.Control.TopLeft)) }) }; if (t.Hard > 0) p.BoxShadow = new BoxShadows(new BoxShadow { OffsetX = 3, OffsetY = 3, Color = ((ISolidColorBrush)t.Ink).Color });
        // A world shows its picture, with a corner of its page lying on it.
        if (t.Art is { } a)
        {
            g.Children.Add(new Art(a)); g.Children.Add(new Border { HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom, Width = 124, Height = 66, Background = t.Ground, CornerRadius = new CornerRadius(7, 0, 0, 0), Padding = new Thickness(10, 7), Child =
                Down(6, new TextBlock { Text = t.Title("Today"), FontFamily = t.HeadFont, FontWeight = t.Head, FontSize = 13, Foreground = t.Ink }, Line(t.Accent, 78), Line(t.Positive, 54)) });
            return g;
        }
        g.Children.Add(new StackPanel { Margin = new Thickness(12, 10), Spacing = 7, Children = { new TextBlock { Text = t.Title("Today"), FontFamily = t.HeadFont, FontWeight = t.Head, FontSize = 15, Foreground = t.Ink }, p } }); return g;
    }
    /// <summary>Small enough to be shared, and without what the camera noted: it is drawn again, not copied.</summary>
    static async Task<(string Data, string Name)?> Picture()
    {
        var f = await Shell.Here!.StorageProvider.OpenFilePickerAsync(new FilePickerOpenOptions { Title = "Choose a picture", FileTypeFilter = [FilePickerFileTypes.ImageAll] }); if (f.Count == 0) return null;
        try { await using var s = await f[0].OpenReadAsync(); var m = new MemoryStream(); await s.CopyToAsync(m); return (await Task.Run(() => { using var b = SkiaSharp.SKBitmap.Decode(m.ToArray()) ?? throw new InvalidDataException(); var k = Math.Min(1, 1600.0 / Math.Max(b.Width, b.Height)); using var r = b.Resize(new SkiaSharp.SKImageInfo((int)(b.Width * k), (int)(b.Height * k)), new SkiaSharp.SKSamplingOptions(SkiaSharp.SKCubicResampler.Mitchell)); using var i = SkiaSharp.SKImage.FromBitmap(r); return Convert.ToBase64String(i.Encode(SkiaSharp.SKEncodedImageFormat.Jpeg, 82).ToArray()); }), Path.GetFileNameWithoutExtension(f[0].Name)); }
        catch (Exception e) when (e is IOException or InvalidDataException) { Shell.Say("That picture cannot be used.", bad: true); return null; }
    }
    static async Task AddPicture() { if (await Picture() is { } p && await Shell.Act("picture.keep", ("data", p.Data), ("name", p.Name)) != null) { group = "mine"; await Shell.Refresh(); } }

    // MARK: Settings

    static async Task<Control> SettingsPage()
    {
        var s = await Shell.Ask("settings"); void Set(string k, object v) => _ = Shell.Act("setting", ("key", k), ("value", v)); void Again() => _ = Shell.Here!.Render(); var on = s.Flag("notifications");
        var hours = Enumerable.Range(0, 24).Select(h => (h, DateTime.Today.AddHours(h).ToString("t"))).ToList(); int from = s.Int("quietFrom"), until = s.Int("quietUntil"); void Quiet(int a, int b) => _ = Shell.Act("setting", ("key", "quiet"), ("from", a), ("until", b)); var c = (await Shell.Ask("state")).Obj("school") ?? J.Empty; var linked = (await Shell.Ask("sharing")).Flag("linked"); var left = new List<Control> { Head("Reminders"), Panel(Down(0, Switch("Remind me", on, v => Set("notifications", v)), on ? Switch("Schoolwork", s.Flag("notifyAssignments"), v => Set("notifyAssignments", v), $"{s.Int("leadHours")} hours before") : null, on ? Switch("My tasks", s.Flag("notifyTasks"), v => Set("notifyTasks", v)) : null, on ? Switch("Events", s.Flag("notifyEvents"), v => Set("notifyEvents", v), $"{s.Int("eventLeadMinutes")} minutes before") : null, on ? Switch("Classes", s.Flag("notifyClasses"), v => Set("notifyClasses", v)) : null, on ? Row("Quiet", end: Across(6, Pick("Quiet from", hours, from, h => { from = h; Quiet(from, until); }), Text("to", 13, L.Quiet), Pick("Quiet until", hours, until, h => { until = h; Quiet(from, until); }))) : null)) };
        var days = await Shell.Ask("calendar.google"); left.AddRange([Head("School"), Panel(Down(0, [.. SchoolRows(c), Row("Chrome or Edge", linked ? "Connected" : "Reads your schoolwork while you browse", Ic.Link, () => Shell.Into(Browser)), c.Flag("canSignIn") ? Row("Calendar link", c.Flag("feed") ? c.Text("last", "Used") : "What is due, without the extension", Ic.Calendar, () => _ = Editors.Feed(c.Flag("feed"))) : new Panel(), days.Flag("offered") ? Row("Google Calendar", days.Flag("on") ? days.Text("email", "On") : "Your own events beside your classes", Ic.Calendar, () => Shell.Into(GoogleDays)) : new Panel(), Row("Time zone", s.Text("zoneName"), Ic.Devices, () => _ = Editors.Zone()), Row("Class times", null, Ic.Clock, () => Shell.Into(Times)), Row("Days off", s.List("daysOff") is { Length: > 0 } o ? $"{o[0].Text("name")}, {o[0].Text("words")}" : null, Ic.Calendar, () => Shell.Into(DaysOff)), Switch("Handed in means done", s.Flag("completeWhenSubmitted"), v => Set("completeWhenSubmitted", v)), Switch("Progress on Today", s.Flag("progress"), v => Set("progress", v))]))]);
        var profiles = await Browsers.All(); var chosen = Prefs.Text("browser") is { } b ? b + "|" + Prefs.Text("profile") : "";
        var right = new List<Control> { Head("This computer"), Panel(Down(0, Row("Customize", L.Name, Ic.Look, () => _ = Shell.OpenStudio()), Row("All themes and artwork", null, Ic.File, () => Shell.Into(Appearance)), Switch("Keep running in the tray", Prefs.Flag("tray", true), v => Prefs.Set("tray", v), "Closing the window leaves Nexus beside the clock"), System_.Here ? Switch("Start with Windows", System_.Autostart, v => System_.Autostart = v) : null, Switch("Moving pictures", Prefs.Flag("moving", true), v => { Prefs.Set("moving", v); Again(); }),
            profiles.Count > 0 ? Row("Open school links in", end: Pick("Open school links in", [("", "The usual browser"), .. profiles.Select(p => (p.Browser + "|" + p.Directory, p.Label))], chosen, id => { var p = profiles.FirstOrDefault(x => x.Browser + "|" + x.Directory == id); Prefs.Set("browser", p?.Browser); Prefs.Set("profile", p?.Directory); Prefs.Set("profileAccount", p?.Account); })) : null)),
            Head("Devices and backup"), Panel(Down(0, Row("Devices", null, Ic.Devices, () => Shell.Into(Devices)), Row("Save a backup", null, Ic.File, () => _ = Editors.Backup()), Row("Restore a backup", null, Ic.Repeat, () => _ = Editors.Restore()))),
            Head("Accounts"), Panel(Down(0, [.. s.List("accounts").Select(x => Row(x.Text("name"), x.Text("kind") == "sample" ? "Invented, to look around" : x.Maybe("school"), Ic.Person, () => { if (!x.Flag("current")) _ = Use(x); }, x.Flag("current") ? Ic.Check.Draw(17, L.Accent) : null)), Row("Add an account", null, Ic.Plus, () => _ = Shell.Act("account.local")), s.List("accounts").Any(x => x.Text("kind") == "sample") ? new Panel() : Row("See a sample", null, Ic.Search, () => _ = Shell.Act("account.sample")),
                .. s.List("accounts").Where(x => x.Flag("current")).Select(x => Row("Remove this account from this computer", null, Ic.Trash, () => _ = Shell.Sure($"Remove “{x.Text("name")}”?", "Its tasks, notes and settings on this computer are deleted. This cannot be undone.", "Remove", () => Forget(x.Text("id"))), ink: L.Danger))])) };
        if (await Updates() is { } newer) right.AddRange(newer);
        return Down(0, Title("Settings"), Beside(left, right), Across(16, Small($"Nexus for Windows {App.Version}"), Button((await Shell.Ask("service")).Flag("open") ? "Send feedback" : "Report a problem", () => Shell.Into(Report))).At(4, 20));
    }
    /// <summary>Whose sign-in it is, whether grades are read, and the way out.</summary>
    static IEnumerable<Control> SchoolRows(J c)
    {
        if (!c.Flag("canSignIn")) yield break; if (!c.Flag("signedIn")) { yield return Row("Sign in to Schoology", "On your school’s own page", Ic.School, () => { if (c.Has("host")) _ = Again(); else Shell.Into(SignIn); }); yield break; }
        yield return Row(c.Text("host", "Schoology"), c.Flag("reading") ? "Reading…" : c.Maybe("last"), Ic.School, end: Across(6, Button("Read now", () => _ = Shell.ReadSchool()), Button("Sign out", () => _ = Shell.Sure("Sign out of Schoology?", "What was read stays here.", "Sign out", async () => { live.Clear(); await Shell.Act("school.signout"); }))));
        yield return Switch("Read my grades", c.Flag("grades"), v => { if (v) _ = Shell.Act("school.grades", ("on", true)); else { SchoolWeb.RefuseGrades(); _ = Shell.Question("Stop reading grades", Text("What was recorded so far can stay, or be erased from this computer.", 14, wrap: true), "Keep what’s recorded", async () => await Shell.Act("school.grades", ("on", false)) != null, also: "Erase it", alsoGo: () => _ = Shell.Act("school.grades", ("on", false), ("erase", true))); } });
    }
    static async Task Forget(string id) { if (await Shell.Act("account.remove", ("id", id)) != null) HomeServer.Drop(id); }
    static async Task Use(J x) { Shell.Shown = null; await Shell.Act("account.use", ("id", x.Text("id"))); }

    // MARK: Something went wrong

    public static readonly Page Report = new("report", ReportPage); static string said = ""; static bool along = true;
    /// <summary>One's own words, and what Nexus can say about itself, all of it to be read before it goes anywhere.</summary>
    static async Task<Control> ReportPage()
    {
        var here = await Shell.Ask("service"); if (here.Flag("open")) return await FeedbackPage(); var facts = await Trouble.Text(); var t = Field(said, "What happened, and what did you expect?", true); t.MinHeight = 120; t.TextChanged += (_, _) => said = t.Text ?? ""; var shown = new SelectableTextBlock { Text = facts, TextWrapping = TextWrapping.Wrap, FontFamily = L.Font, FontSize = 13 * L.Scale, Foreground = L.Quiet, IsVisible = along }.At(12, 0, 12, 12); string All() => string.Join("\n\n", new[] { said.Trim(), along ? facts : "" }.Where(x => x != ""));
        return Short(Down(0, Title("Report a problem"), t, Across(8, Button("Copy the report", async () => { if (Shell.Here!.Clipboard is { } c) { await Avalonia.Input.Platform.ClipboardExtensions.SetTextAsync(c, All()); Shell.Say("Copied. Paste it into a message."); } }, true, Ic.File)).At(0, 12, 0, 14),
            Panel(Down(0, Switch("Add this", along, v => { along = v; shown.IsVisible = v; }, "Numbers and versions. No names, schoolwork or grades."), shown)), await Tested()), 720);
    }

    // MARK: The browser

    public static readonly Page Browser = new("browser", BrowserPage);
    /// <summary>The extension comes with the program, in a folder of its own. Until it is in the store, Chrome wants to be shown that folder once.</summary>
    static async Task<Control> BrowserPage()
    {
        var s = await Shell.Ask("sharing"); var at = Path.Combine(AppContext.BaseDirectory, "Extension"); async Task Copied(string t) { if (Shell.Here!.Clipboard is { } c) { await Avalonia.Input.Platform.ClipboardExtensions.SetTextAsync(c, t); Shell.Say("Copied"); } }
        Control Step(int n, string words, params Control?[] more) => Cols("Auto,*", new Border { Width = 30, Height = 30, CornerRadius = new CornerRadius(15), Background = L.Raised, VerticalAlignment = VerticalAlignment.Top, Child = Text($"{n}", 14, null, FontWeight.SemiBold).Centre(true) }, Down(8, [Text(words, 15, wrap: true).At(0, 5), .. more]).At(14)).At(16, 12);
        return Short(Down(0, Title("Chrome or Edge", s.Flag("linked") ? "Connected to " + s.Text("school", "Schoology") : null), Panel(Down(0,
            Step(1, "In Chrome, open the extensions page and switch on Developer mode at its top right.", Across(8, Button("Copy chrome://extensions", () => _ = Copied("chrome://extensions")), Button("Copy edge://extensions", () => _ = Copied("edge://extensions")))),
            Step(2, "Press Load unpacked and choose this folder.", Across(8, Button("Copy the folder’s path", () => _ = Copied(at), true), System_.Here ? Button("Show it", () => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo("explorer.exe") { ArgumentList = { at }, UseShellExecute = false }), icon: Ic.Folder) : null)),
            Step(3, "Open Schoology there and sign in as always. In the Nexus panel, choose Nexus Desk under Settings.")))), 720);
    }

    // MARK: Devices

    static async Task<Control> DevicesPage()
    {
        var s = await Shell.Ask("sharing"); var nexus = await Shell.Ask("service"); var drive = await Shell.Ask("drive"); var byDrive = drive.Flag("on"); var mine = nexus.Flag("account"); bool on = s.Flag("on"), joining = s.Flag("joining"), school = s.Flag("linked"); var state = Down(0); var id = Shell.Account?.Text("id") ?? ""; var home = on && HomeServer.IsHome(id); if (home && HomeServer.Problem is { } hp) state.Children.Add(Text(hp, 13, L.Danger, wrap: true).At(12, 4, 12, 8));
        // Each way is as good as the others; the folder and the server are for those who have one.
        if (byDrive) return Short(Down(0, Title("Devices"), Panel(Down(0, Row("Google Drive", s.Maybe("problem") ?? (s.Has("last") ? "Last exchange " + s.Text("last") : "Nothing exchanged yet"), Ic.Devices, () => Shell.Into(Drive)), Row("Recently deleted", null, Ic.Trash, () => Shell.Into(Deleted)))), Head("Grades"), Panel(Down(0, Switch("Show grades from my other devices", s.Flag("takes"), v => _ = Shell.Act("sharing.grades", ("take", v))), Switch("Give grades to my other devices", s.Flag("gives"), v => _ = Shell.Act("sharing.grades", ("give", v)))))), 720);
        if (on) state.Children.Add(Row(home ? "Kept on this computer" : s.Text("folder", "Folder"), s.Has("last") ? "Last exchange " + s.Text("last") : joining ? "Waiting for the other device" : "Nothing exchanged yet", home ? Ic.Devices : Ic.Folder, end: Button("Now", () => _ = Shell.Act("sharing.now"))));
        else if (school || s.Flag("wantsFolder")) { if (!joining && school) state.Children.Add(Row("Keep it on this computer", "Your phone finds it on the same Wi-Fi. Nothing goes to the internet.", Ic.Devices, () => _ = Home())); state.Children.Add(Row("Choose a folder", s.Flag("wantsFolder") && s.Has("folder") ? $"The one your other device calls “{s.Text("folder")}”" : "In OneDrive, Google Drive, Dropbox or a shared drive", Ic.Folder, () => _ = Folder(joining))); state.Children.Add(Row("Use a server of mine", "WebDAV: Nextcloud, a NAS or a computer at home", Ic.Link, () => _ = Editors.Server())); }
        if (s.Maybe("problem") is { } p) state.Children.Add(Text(p, 13, L.Danger, wrap: true).At(12, 4, 12, 8)); foreach (var d in s.Texts("devices")) state.Children.Add(Row(d == "" ? "A device" : d, null, Ic.Devices));
        if (on && joining) _ = Editors.Rounds(() => Shell.At == "devices");
        return Short(Down(0, Title("Devices"), Panel(Down(0, drive.Flag("offered") && !mine ? Row("Google Drive", drive.Flag("in") ? null : "Your devices sync through a hidden folder in your own Google Drive", Ic.Devices, () => Shell.Into(Drive)) : null, nexus.Flag("open") || mine ? Row("Nexus Cloud", mine ? "On" : "Your devices sync through our server", Ic.Person, () => Shell.Into(Account)) : null, Row("Recently deleted", null, Ic.Trash, () => Shell.Into(Deleted)))).At(0, 0, 0, 14), state.Children.Count > 0 ? Panel(state) : null, mine ? null : Panel(Down(0, Row("Enter a setup code", "From Nexus on your phone or another computer", Ic.Link, () => _ = Editors.Code()), on && !joining ? Row("Add a device", null, Ic.Plus, () => _ = Editors.Show()) : null)).At(0, 14, 0, 0),
            on ? Down(0, Head("Grades"), Panel(Down(0, Switch("Show grades from my other devices", s.Flag("takes"), v => _ = Shell.Act("sharing.grades", ("take", v))), Switch("Give grades to my other devices", s.Flag("gives"), v => _ = Shell.Act("sharing.grades", ("give", v))))),
                Panel(Down(0, Row("Remove all other devices", null, Ic.Shield, () => _ = Shell.Sure("Remove all other devices?", "They keep what they have and hear nothing new. To connect one again, add it here.", "Remove", () => Shell.Act("sharing.alone")), ink: L.Danger), Row("Stop sharing", null, Ic.Close, () => _ = Shell.Sure("Stop sharing?", "What is here stays here. The other devices keep what they have.", "Stop", async () => { if (await Shell.Act("sharing.stop") != null) HomeServer.Drop(id); }), ink: L.Danger))).At(0, 14, 0, 0)) : null,
            home ? Text("If your phone does not find this computer, allow Nexus for private networks in Windows Security, Firewall. Both have to be on the same Wi-Fi, and this computer awake.", 13, L.Quiet, wrap: true).At(4, 14, 4, 0) : null,
            Text("The folder holds sealed files. Whoever runs it cannot read them, and your Schoology password is never in them.", 13, L.Quiet, wrap: true).At(4, 14)), 720);
    }
    /// <summary>This computer keeps the folder for the student's other devices, and the code to add one follows at once.</summary>
    static async Task Home()
    {
        if (Shell.Account?.Text("id") is not { } id) return; string at; try { at = HomeServer.Make(id); } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidOperationException) { Shell.Say("The folder could not be made here.", bad: true); return; }
        if (await Shell.Act("sharing.begin", ("folder", at), ("name", Environment.MachineName)) == null) { HomeServer.Drop(id); return; } if (await Shell.Act("sharing.now") != null) await Editors.Show();
    }
    static async Task Folder(bool joining) { var f = await Shell.Here!.StorageProvider.OpenFolderPickerAsync(new FolderPickerOpenOptions { Title = "Choose the folder your devices share" }); if (f.Count == 0 || f[0].TryGetLocalPath() is not { } at) return; if (await Shell.Act("sharing.begin", ("folder", at), ("name", Path.GetFileName(at.TrimEnd('\\', '/')))) != null && !joining) await Shell.Act("sharing.now"); }
}
