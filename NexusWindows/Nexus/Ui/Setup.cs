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

    static string part = "themes", group = "", wanted = ""; static string? trying, placing;
    static async Task<Control> AppearancePage()
    {
        void Again() => _ = Shell.Here!.Render(); var themes = part == "themes"; var a = await Shell.Ask(themes ? "themes" : "art", ("text", wanted), ("collection", group == "" ? null : group));
        var q = Field(wanted, themes ? "Search themes" : "Search artwork"); q.Width = 220; q.KeyDown += (_, e) => { if (e.Key == Avalonia.Input.Key.Enter) { wanted = q.Text ?? ""; Again(); } }; q.LostFocus += (_, _) => { if (wanted != (q.Text ?? "")) { wanted = q.Text ?? ""; Again(); } };
        var all = Down(0, Title("Appearance", null, q, themes ? null : Button("Add a picture", () => _ = AddPicture(), icon: Ic.Plus), Button("Adjust", () => _ = Editors.Tune(), icon: Ic.Settings)), Cols("Auto,24,*", Chips([("themes", "Themes"), ("art", "Artwork")], part, p => { part = p; group = ""; Again(); })), Chips([("", "All"), .. a.List("collections").Select(c => (c.Text("id"), c.Text("name")))], group, g => { group = g; Again(); }).At(0, 2, 0, 8));
        var n = Math.Max(2, (int)((Room + 14) / 214)); var tiles = new List<Control>();
        if (themes)
        {
            if (wanted == "" && group == "") { var two = Cols("*,*", new Border { Background = Look.Brush("#f2f2ef"), Height = 122 }, new Border { Background = Look.Brush("#161719"), Height = 122 }); tiles.Add(Choice("Automatic", L.Chosen == "system", two, () => _ = Shell.Act("wear", ("theme", "system")))); }
            foreach (var t in a.List("own").Concat(a.List("themes"))) { var k = new Look(t); tiles.Add(Choice(k.Name, L.Chosen == k.Id, new Border { Height = 122, Child = Miniature(k) }, () => _ = Editors.Try(k))); }
        }
        else foreach (var p in a.List("art")) tiles.Add(Choice(p.Text("title"), false, new Border { Height = 96, Child = new Art(p, width: 420) }, () => _ = Editors.Place(p)));
        if (tiles.Count == 0) { all.Children.Add(Nothing("Nothing by that name")); return all; }
        var g2 = new Grid { ColumnDefinitions = new ColumnDefinitions(string.Join(",", Enumerable.Repeat("*", n))), RowDefinitions = new RowDefinitions(string.Join(",", Enumerable.Repeat("Auto", (tiles.Count + n - 1) / n))), ColumnSpacing = 14, RowSpacing = 12 }; for (var i = 0; i < tiles.Count; i++) { Grid.SetColumn(tiles[i], i % n); Grid.SetRow(tiles[i], i / n); g2.Children.Add(tiles[i]); } all.Children.Add(g2); return all;
    }
    static Control Choice(string name, bool on, Control picture, Action go) => new Tap(L, Down(5, new Border { CornerRadius = L.Corner, ClipToBounds = true, BorderBrush = on ? L.Accent : L.Line, BorderThickness = new Thickness(on ? 3 : 1), Child = picture }, Text(name, 13, on ? L.Accent : null, on ? FontWeight.SemiBold : null).At(4, 0, 0, 2)), go, on ? name + ", in use" : name) { CornerRadius = L.Corner };
    /// <summary>A theme as it is: its ground, its picture, a panel with a title, a course and a button.</summary>
    static Control Miniature(Look t)
    {
        var g = new Grid(); g.Children.Add(Shell.Ground(t, true)); Control Line(IBrush c, double w) => Across(6, new Border { Width = 9, Height = 9, CornerRadius = new CornerRadius(5), BorderBrush = c, BorderThickness = new Thickness(1.5) }, new Border { Width = w, Height = 5, Background = Look.Fade(t.Ink, .75), CornerRadius = new CornerRadius(2), VerticalAlignment = VerticalAlignment.Center });
        var window = t.Panels == "window" || t.Hard > 0; var p = new Border { Background = t.Panel, CornerRadius = t.Panels == "rule" ? default : t.Corner, Padding = new Thickness(9, 8), BorderBrush = window || t.Panels == "rule" ? t.Ink : t.Line, BorderThickness = t.Panels == "rule" ? new Thickness(0, 1.5, 0, 0) : new Thickness(1), Child = Down(6, Line(t.Accent, 90), Line(t.Positive, 64), new Border { Width = 40, Height = 12, HorizontalAlignment = HorizontalAlignment.Left, Background = t.Accent, CornerRadius = new CornerRadius(Math.Min(6, t.Control.TopLeft)) }) }; if (t.Hard > 0) p.BoxShadow = new BoxShadows(new BoxShadow { OffsetX = 3, OffsetY = 3, Color = ((ISolidColorBrush)t.Ink).Color });
        g.Children.Add(new StackPanel { Margin = new Thickness(12, 10), Spacing = 7, Children = { new TextBlock { Text = t.Title("Today"), FontFamily = t.HeadFont, FontWeight = t.Head, FontSize = 15, Foreground = t.Ink }, p } }); return g;
    }
    static async Task AddPicture()
    {
        var f = await Shell.Here!.StorageProvider.OpenFilePickerAsync(new FilePickerOpenOptions { Title = "Choose a picture", FileTypeFilter = [FilePickerFileTypes.ImageAll] }); if (f.Count == 0) return;
        try
        {
            // Small enough to be shared, and without what the camera noted: it is drawn again, not copied.
            await using var s = await f[0].OpenReadAsync(); var m = new MemoryStream(); await s.CopyToAsync(m); var d = await Task.Run(() => { using var b = SkiaSharp.SKBitmap.Decode(m.ToArray()) ?? throw new InvalidDataException(); var k = Math.Min(1, 1600.0 / Math.Max(b.Width, b.Height)); using var r = b.Resize(new SkiaSharp.SKImageInfo((int)(b.Width * k), (int)(b.Height * k)), new SkiaSharp.SKSamplingOptions(SkiaSharp.SKCubicResampler.Mitchell)); using var i = SkiaSharp.SKImage.FromBitmap(r); return Convert.ToBase64String(i.Encode(SkiaSharp.SKEncodedImageFormat.Jpeg, 82).ToArray()); });
            if (await Shell.Act("picture.keep", ("data", d), ("name", Path.GetFileNameWithoutExtension(f[0].Name))) != null) { group = "mine"; await Shell.Refresh(); }
        }
        catch (Exception e) when (e is IOException or InvalidDataException) { Shell.Say("That picture cannot be used.", bad: true); }
    }

    // MARK: Settings

    static async Task<Control> SettingsPage()
    {
        var s = await Shell.Ask("settings"); void Set(string k, object v) => _ = Shell.Act("setting", ("key", k), ("value", v)); void Again() => _ = Shell.Here!.Render(); var on = s.Flag("notifications");
        var left = new List<Control> { Head("Reminders"), Panel(Down(0, Switch("Remind me", on, v => Set("notifications", v)), on ? Switch("Schoolwork", s.Flag("notifyAssignments"), v => Set("notifyAssignments", v), $"{s.Int("leadHours")} hours before") : null, on ? Switch("My tasks", s.Flag("notifyTasks"), v => Set("notifyTasks", v)) : null, on ? Switch("Events", s.Flag("notifyEvents"), v => Set("notifyEvents", v), $"{s.Int("eventLeadMinutes")} minutes before") : null, on ? Switch("Classes", s.Flag("notifyClasses"), v => Set("notifyClasses", v)) : null)) };
        left.AddRange([Head("School"), Panel(Down(0, [Row("Time zone", s.Text("zoneName"), Ic.Clock, () => _ = Editors.Zone()), Row("Add a day off", null, Ic.Calendar, () => _ = Editors.DayOff()), .. s.List("daysOff").Take(8).Select(d => Row(d.Text("name"), d.Text("words"), end: Icon(Ic.Close, "Remove", () => _ = Shell.Act("dayoff.remove", ("ids", d.Texts("ids"))), L.Quiet, 15))), Switch("Handed in means done", s.Flag("completeWhenSubmitted"), v => Set("completeWhenSubmitted", v))]))]);
        var profiles = await Browsers.All(); var chosen = Prefs.Text("browser") is { } b ? b + "|" + Prefs.Text("profile") : "";
        var right = new List<Control> { Head("This computer"), Panel(Down(0, Switch("Keep running in the tray", Prefs.Flag("tray", true), v => Prefs.Set("tray", v), "Closing the window leaves Nexus beside the clock"), System_.Here ? Switch("Start with Windows", System_.Autostart, v => System_.Autostart = v) : null, Switch("Moving pictures", Prefs.Flag("moving", true), v => { Prefs.Set("moving", v); Again(); }),
            profiles.Count > 0 ? Row("Open school links in", end: Pick("Open school links in", [("", "The usual browser"), .. profiles.Select(p => (p.Browser + "|" + p.Directory, p.Label))], chosen, id => { var p = profiles.FirstOrDefault(x => x.Browser + "|" + x.Directory == id); Prefs.Set("browser", p?.Browser); Prefs.Set("profile", p?.Directory); Prefs.Set("profileAccount", p?.Account); })) : null)),
            Head("Devices and backup"), Panel(Down(0, Row("Devices", null, Ic.Devices, () => Shell.Into(Devices)), Row("Save a backup", null, Ic.File, () => _ = Editors.Backup()), Row("Restore a backup", null, Ic.Repeat, () => _ = Editors.Restore()))),
            Head("Accounts"), Panel(Down(0, [.. s.List("accounts").Select(x => Row(x.Text("name"), x.Text("kind") == "sample" ? "Invented, to look around" : x.Maybe("school"), Ic.Person, () => { if (!x.Flag("current")) _ = Use(x); }, x.Flag("current") ? Ic.Check.Draw(17, L.Accent) : null)), Row("Add an account", null, Ic.Plus, () => _ = Shell.Act("account.local")), s.List("accounts").Any(x => x.Text("kind") == "sample") ? new Panel() : Row("Look around with a sample student", null, Ic.Search, () => _ = Shell.Act("account.sample")),
                .. s.List("accounts").Where(x => x.Flag("current")).Select(x => Row("Remove this account from this computer", null, Ic.Trash, () => _ = Shell.Sure($"Remove “{x.Text("name")}”?", "Its tasks, notes and settings on this computer are deleted. This cannot be undone.", "Remove", () => Shell.Act("account.remove", ("id", x.Text("id")))), ink: L.Danger))])) };
        return Down(0, Title("Settings"), Beside(left, right), Small($"Nexus for Windows {App.Version} · an alpha").At(4, 20));
    }
    static async Task Use(J x) { Shell.Shown = null; await Shell.Act("account.use", ("id", x.Text("id"))); }

    // MARK: Devices

    static async Task<Control> DevicesPage()
    {
        var s = await Shell.Ask("sharing"); bool on = s.Flag("on"), joining = s.Flag("joining"), school = s.Flag("linked"); var state = Down(0);
        if (on) state.Children.Add(Row(s.Text("folder", "Folder"), s.Has("last") ? "Last exchange " + s.Text("last") : joining ? "Waiting for the other device" : "Nothing exchanged yet", Ic.Folder, end: Button("Now", () => _ = Shell.Act("sharing.now"))));
        else if (school || s.Flag("wantsFolder")) { state.Children.Add(Row("Choose a folder", s.Flag("wantsFolder") && s.Has("folder") ? $"The one your other device calls “{s.Text("folder")}”" : "In OneDrive, Google Drive, Dropbox or a shared drive", Ic.Folder, () => _ = Folder(joining))); state.Children.Add(Row("Use a server of mine", "WebDAV: Nextcloud, a NAS or a computer at home", Ic.Link, () => _ = Editors.Server())); }
        if (s.Maybe("problem") is { } p) state.Children.Add(Text(p, 13, L.Danger, wrap: true).At(12, 4, 12, 8)); foreach (var d in s.Texts("devices")) state.Children.Add(Row(d == "" ? "A device" : d, null, Ic.Devices));
        if (on && joining) _ = Editors.Rounds(() => Shell.At == "devices");
        return Short(Down(0, Title("Devices"), state.Children.Count > 0 ? Panel(state) : null, Panel(Down(0, Row("Enter a setup code", "From Nexus on your phone or another computer", Ic.Link, () => _ = Editors.Code()), on && !joining ? Row("Add a device", null, Ic.Plus, () => _ = Editors.Show()) : null)).At(0, 14, 0, 0),
            on ? Down(0, Head("Grades"), Panel(Down(0, Switch("Show grades from my other devices", s.Flag("takes"), v => _ = Shell.Act("sharing.grades", ("take", v))), Switch("Give grades to my other devices", s.Flag("gives"), v => _ = Shell.Act("sharing.grades", ("give", v))))),
                Panel(Down(0, Row("Remove all other devices", null, Ic.Shield, () => _ = Shell.Sure("Remove all other devices?", "They keep what they have and hear nothing new. To connect one again, add it here.", "Remove", () => Shell.Act("sharing.alone")), ink: L.Danger), Row("Stop sharing", null, Ic.Close, () => _ = Shell.Sure("Stop sharing?", "What is here stays here. The other devices keep what they have.", "Stop", () => Shell.Act("sharing.stop")), ink: L.Danger))).At(0, 14, 0, 0)) : null,
            Text("The folder holds sealed files. Whoever runs it cannot read them, and your Schoology password is never in them.", 13, L.Quiet, wrap: true).At(4, 14)), 720);
    }
    static async Task Folder(bool joining) { var f = await Shell.Here!.StorageProvider.OpenFolderPickerAsync(new FolderPickerOpenOptions { Title = "Choose the folder your devices share" }); if (f.Count == 0 || f[0].TryGetLocalPath() is not { } at) return; if (await Shell.Act("sharing.begin", ("folder", at), ("name", Path.GetFileName(at.TrimEnd('\\', '/')))) != null && !joining) await Shell.Act("sharing.now"); }
}
