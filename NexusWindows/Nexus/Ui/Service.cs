using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Platform.Storage;
using static Nexus.Ui;
namespace Nexus;

// The optional Nexus service: the account, feedback, and what others made. Nothing of it shows before there is a service to ask.
static partial class Pages
{
    /// <summary>A page that asks the service. When it does not answer, the page says so and offers another try.</summary>
    static async Task<J?> Reach(string what, List<Control> into, params (string, object?)[] more)
    {
        try { return await Shell.Ask(what, more); } catch (Refused e) { into.Add(Panel(Row(e.Message, null, Ic.Devices, end: Button("Try again", () => _ = Shell.Here!.Render())))); return null; }
    }

    /// <summary>What everybody should know now, such as sync being slow for an hour. Nothing nearly always.</summary>
    static async Task Notices(List<Control> into) { try { foreach (var x in (await Shell.Ask("notices")).List("notices")) into.Add(Panel(Row(x.Text("title"), x.Maybe("text"), Ic.Bell)).At(0, 0, 0, 12)); } catch (Refused) { } }

    public static readonly Page Account = new("nexus", AccountPage);
    static async Task<Control> AccountPage()
    {
        var all = new List<Control> { Title("Nexus account") }; if (await Reach("nexus", all) is not { } a) return Short(Down(0, [.. all]), 720);
        await Notices(all); if (a.Maybe("problem") is { } p) all.Add(Text(p, 13, L.Danger, wrap: true).At(4, 0, 4, 12));
        if (!a.Flag("on"))
        {
            if (a.Maybe("first") is { } f) all.Add(Text(f, 14, L.Quiet, wrap: true).At(4, 0));
            else all.Add(Panel(Down(0, Row("Make an account", "Keeps your devices the same. No name or email needed.", Ic.Person, () => _ = Editors.MakeAccount(a.Maybe("other"))), Row("I have an account", "With a link code or your recovery code", Ic.Link, () => _ = Editors.EnterAccount(a.Maybe("other"))))));
        }
        else
        {
            all.Add(Panel(Down(0, [.. a.List("devices").Select(d => Row(d.Text("name"), d.Flag("me") ? "This computer" : "Last here " + d.Text("seen"), Ic.Devices, () => _ = Editors.AccountDevice(d))), Row("Add a device", null, Ic.Plus, () => _ = Editors.LinkCode())])));
            if (a.Maybe("room") is { } r) all.Add(Small(r + " MB used").At(4, 8));
            all.Add(Panel(Down(0, Row("New recovery code", "The old one stops working", Ic.Shield, () => _ = Shell.Sure("Make a new recovery code?", "The old one stops working at once.", "Make a new one", () => Editors.Proved("nexus.renew", r => { if (r.Maybe("code") is { } c) Editors.After(() => Editors.Recovery(c)); }))),
                Row("Change the keys", "For a device that was lost or stolen", Ic.Shield, () => _ = Editors.NewKeys()),
                Row("Leave the account", null, Ic.Close, () => _ = Shell.Sure("Leave the account?", "Everything on this computer stays. It stops sharing with your other devices.", "Leave", () => Shell.Act("nexus.leave")), ink: L.Danger),
                Row("Delete the account", null, Ic.Trash, () => _ = Shell.Sure("Delete the account?", "What Nexus keeps for it is deleted and cannot be brought back. Your devices keep everything they have.", "Delete", () => Editors.Proved("nexus.erase")), ink: L.Danger))).At(0, 14, 0, 0));
        }
        all.Add(Text("What is shared is sealed on your devices first. The Nexus service cannot read it, and your Schoology password is never in it.", 13, L.Quiet, wrap: true).At(4, 14)); return Short(Down(0, [.. all]), 720);
    }

    // MARK: Updates

    static (string, object?)[] Me => [("build", typeof(App).Assembly.GetName().Version?.Revision ?? 0), ("system", Environment.OSVersion.Version.ToString(3))];
    /// <summary>Asked once a day at most, and only when there is a service and a key it is signed with. Nothing is loaded or installed by itself.</summary>
    public static async Task LookForUpdate()
    {
        try { var u = await Engine.Ask("updates", Me); if (!u.Flag("open") || !u.Flag("due")) return; u = await Engine.Ask("updates.check", Me); if (u.Maybe("version") is { } v) Shell.Say($"Nexus {v} is here. It is in Settings."); }
        catch (Refused) { }      // the student did not ask, so there is nothing to say
    }
    static async Task<Control[]?> Updates()
    {
        var u = await Shell.Ask("updates", Me); if (!u.Flag("open")) return null; var rows = new List<Control?>();
        if (u.Maybe("version") is { } v)
        {
            rows.Add(Row($"Nexus {v}", $"{u.Int("size") / 1048576.0:0} MB", Ic.Repeat, end: Button("Update", () => _ = Shell.Sure($"Update to Nexus {v}?", "It is loaded, checked, and put in place of this one. Nexus closes and opens again. Your work stays as it is.", "Update", Update))));
            if (u.Texts("notes") is { Length: > 0 } notes) rows.Add(Text(string.Join("\n", notes.Select(n => "• " + n)), 13, L.Quiet, wrap: true).At(16, 0, 16, 10));
        }
        else rows.Add(Row(u.Flag("held") ? "This version was taken back" : "Nexus is up to date", u.Flag("held") ? "A repaired one is on its way" : null, Ic.Check, end: Button("Look again", async () => { if (await Shell.Act("updates.check", Me) != null) await Shell.Refresh(); })));
        rows.Add(Switch("Look once a day", u.Flag("automatic"), x => _ = Shell.Act("updates.set", ("automatic", x)))); rows.Add(Switch("Try new versions early", u.Flag("beta"), x => _ = Shell.Act("updates.set", ("beta", x)), "They may have mistakes"));
        return [Head("Updates"), Panel(Down(0, [.. rows]))];
    }
    /// <summary>The installer is Nexus' own, tested to update a program that is open. It asks this one to end, and opens the new one.</summary>
    static async Task Update()
    {
        Shell.Say("Loading the update…"); if ((await Shell.Act("updates.load", Me))?.Maybe("path") is not { } path) return;
        if (!System_.Here || !path.EndsWith("-setup.exe", StringComparison.OrdinalIgnoreCase)) { Shell.Say("The update is not an installer for this computer.", bad: true); return; }
        try { System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(path, "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /AGAIN=1") { UseShellExecute = false }); } catch (System.ComponentModel.Win32Exception) { Shell.Say("Windows did not open the update.", bad: true); }
    }

    // MARK: Feedback

    static string about = "bug", reach = ""; static readonly List<string> shots = [];
    static async Task<Control> FeedbackPage()
    {
        var all = new List<Control> { Title("Send feedback") }; (string, object?)[] facts = [("version", App.Version), ("system", Trouble.Words_())]; if (await Reach("feedback", all, facts) is not { } a) return Short(Down(0, [.. all]), 720);
        await Notices(all); var t = Field(said, "What happened, or what would you like?", true); t.MinHeight = 120; t.TextChanged += (_, _) => said = t.Text ?? ""; var r = Field(reach, "How to reach you (optional)"); r.TextChanged += (_, _) => reach = r.Text ?? "";
        var pictures = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 10 }; void Draw() { pictures.Children.Clear(); foreach (var x in shots.ToArray()) pictures.Children.Add(Down(4, new Image { Source = new Avalonia.Media.Imaging.Bitmap(new MemoryStream(Convert.FromBase64String(x))), Height = 110 }.Named("The picture that is sent"), Button("Remove", () => { shots.Remove(x); Draw(); }))); if (shots.Count < 3) pictures.Children.Add(Button("Add a picture", async () => { if (await Picture() is { } d) { shots.Add(d.Data); Draw(); } }, icon: Ic.Plus)); }
        Draw(); var shown = new SelectableTextBlock { Text = string.Join("\n", a.Texts("facts")), TextWrapping = TextWrapping.Wrap, FontFamily = L.Font, FontSize = 13 * L.Scale, Foreground = L.Quiet, IsVisible = along }.At(12, 0, 12, 12);
        all.AddRange([Pick("About", a.List("kinds").Select(k => (k.Text("id"), k.Text("name"))).ToList(), about, x => about = x).At(0, 0, 0, 12), t, r.At(0, 12), pictures, Small(a.Text("warning"), wrap: true).At(4, 8), Panel(Down(0, Switch("Add this", along, v => { along = v; shown.IsVisible = v; }), shown)), Small(a.Text("promise"), wrap: true).At(4, 8),
            Button("Send", async () => { if (await Shell.Act("feedback.send", [.. facts, ("kind", about), ("text", said), ("contact", reach), ("pictures", shots.ToArray()), ("facts", along)]) == null) return; said = ""; shots.Clear(); await Shell.Refresh(); Shell.Say("Sent. Thank you."); }, true).At(0, 4, 0, 8)]);
        if (a.List("sent") is { Length: > 0 } sent) all.AddRange([Head("What you sent"), Panel(Down(0, [.. sent.Select(x => Row(x.Text("text"), string.Join(". ", new[] { x.Text("state"), x.Text("reply") }.Where(y => y != "")), Ic.File, end: x.Flag("gone") ? null : Button("Take back", () => _ = Shell.Act("feedback.back", ("id", x.Text("id")))))) ]))]);
        all.Add(await Tested()); return Short(Down(0, [.. all]), 720);
    }
    static async Task<Control> Tested() { var at = (await Shell.Ask("service")).Text("address"); return Button("Test service", () => _ = Editors.TryService(at)).At(0, 16, 0, 0); }

    // MARK: Themes others made

    static J[] others = []; static string? next; static string looked = "\n", tag = "", light = "";
    public static void ToOthers() => part = "others";
    static string Asked => $"{wanted}\n{tag}\n{light}";
    static async Task<Control> Others()
    {
        void Again() => _ = Shell.Here!.Render(); var all = Down(0); var words = Cap((await Shell.Ask("community.words")).Texts("tags"));
        all.Children.Add(Cols("Auto,10,Auto,*,Auto", Pick("Style", [("", "Any style"), .. words], tag, t => { tag = t; Again(); }), null, Pick("Light or dark", [("", "All"), ("light", "Light"), ("dark", "Dark")], light, t => { light = t; Again(); }), null, Button("What you published", () => Shell.Into(Published), icon: Ic.Look)).At(0, 2, 0, 12));
        if (looked != Asked && !await Find(all.Children)) return all;
        if (others.Length == 0) { all.Children.Add(Nothing(Asked == "\n\n" ? "No themes here yet" : "Nothing like that here yet")); return all; }
        var tiles = new List<Control>(); void Flush() { if (tiles.Count > 0) all.Children.Add(Tiles(tiles)); tiles = []; }
        foreach (var t in others) { if (t.Maybe("head") is { } h) { Flush(); all.Children.Add(Head(h)); } var k = new Look(t); tiles.Add(Choice(k.Name, false, new Border { Height = 122, Child = Miniature(k) }, () => _ = Editors.Try(k, t), t.Has("by") ? "By " + t.Text("by") : "By a student")); }
        Flush(); if (next is { Length: > 0 }) all.Children.Add(Button("More", async () => { await Find(new Controls(), true); await Shell.Refresh(); }).At(0, 12)); return all;
    }
    static List<(string, string)> Cap(string[] l) => [.. l.Select(x => (x, char.ToUpperInvariant(x[0]) + x[1..]))];
    static async Task<bool> Find(Controls at, bool more = false)
    {
        (string, object?)[] q = [("text", wanted), ("tag", tag), ("base", light)]; var bad = new List<Control>(); var was = Asked; if (await Reach("community.themes", bad, more ? [.. q, ("after", next)] : q) is not { } a) { at.AddRange(bad); return false; }
        others = more ? [.. others, .. a.List("themes")] : a.List("themes"); next = a.Maybe("next"); looked = was; return true;
    }

    /// <summary>What was published from here and what became of it, the name on it, and the code that lets somebody back in on another computer.</summary>
    public static readonly Page Published = new("published", PublishedPage);
    static async Task<Control> PublishedPage()
    {
        var all = new List<Control> { Title("What you published") }; if (await Reach("community.me", all) is not { } a) return Short(Down(0, [.. all]), 720); var has = a.Flag("has"); var items = a.List("items");
        if (a.Maybe("problem") is { } p) all.Add(Text(p, 14, L.Danger, wrap: true).At(4, 0, 4, 12));
        if (items.Length == 0) all.Add(Text(has ? "Nothing published at the moment." : "Nothing yet. Publish one of your own themes, or your school’s schedule.", 14, L.Quiet, wrap: true).At(4, 0, 4, 12));
        else all.Add(Panel(Down(0, [.. items.Select(x => Row(x.Text("name"), string.Join(". ", new[] { x.Text("state"), x.Text("why"), x.Flag("asked") ? "You asked me to look again" : "" }.Where(t => t != "").Select(t => t.TrimEnd('.'))), x.Flag("theme") ? Ic.Look : Ic.School, end: x.Flag("down") ? x.Flag("asked") ? null : Button("That’s a mistake", () => _ = Editors.AskAgain(x)) : Button("Take back", () => _ = Shell.Sure($"Take “{x.Text("name")}” back?", "Nobody can find it anymore, but people who already have it keep it.", "Take back", () => Shell.Act("community.back", ("id", x.Text("id")), ("theme", x.Flag("theme")))))))])));
        var rows = new List<Control>(); if (has) { rows.Add(Row("Your creator name", a.Maybe("name") is { Length: > 0 } n ? n + (a.Flag("waits") ? ", I still have to look at it" : "") : a.Flag("denied") ? "I didn’t let that one through, so try another" : "None", Ic.Person, () => _ = Editors.CreatorName(a.Text("name")))); if (a.Texts("badges") is { Length: > 0 } b) rows.Add(Switch("Show badges on my themes", !a.Flag("quiet"), v => _ = Shell.Act("community.quiet", ("on", !v)), string.Join(", ", b))); rows.Add(Row("Your creator code", "To change your stuff from another device", Ic.Shield, () => _ = Editors.CreatorCode(a.Text("code")))); }
        rows.Add(Row(has ? "Use another creator code" : "I published from another device", null, Ic.Link, () => _ = Editors.UseCreator(items.Length > 0))); if (has) rows.Add(Row("Delete all of it", null, Ic.Trash, () => _ = Shell.Sure("Delete everything you published, and your creator name?", "This can’t be undone. People who already use a theme of yours keep it.", "Delete all of it", () => Shell.Act("community.leave"))));
        all.Add(Panel(Down(0, [.. rows])).At(0, 14, 0, 0)); return Short(Down(0, [.. all]), 720);
    }

    // MARK: Schools

    public static readonly Page Schools = new("schools", SchoolsPage); static string school = "";
    static async Task<Control> SchoolsPage()
    {
        var q = Field(school, "School or city"); q.Width = 260; q.KeyDown += (_, e) => { if (e.Key == Avalonia.Input.Key.Enter) { school = q.Text ?? ""; _ = Shell.Here!.Render(); } }; var all = new List<Control> { Title("Find your school", null, q) };
        if (await Reach("community.schools", all, ("text", school)) is not { } a) return Short(Down(0, [.. all]), 720); var l = a.List("schools");
        all.Add(l.Length == 0 ? Nothing("Nobody added that school yet", "Set yours up, then you can share it so others don’t have to.") : Panel(Down(0, [.. l.Select(s => Row(s.Text("name"), $"{s.Text("place")} · {s.Text("year")} · {s.Text("days")}", Ic.School, () => _ = Editors.UseSchool(s)))]))); return Short(Down(0, [.. all]), 720);
    }
}

static partial class Editors
{
    /// <summary>A question that follows another one: the first has to be gone.</summary>
    public static void After(Func<Task> next) => Avalonia.Threading.Dispatcher.UIThread.Post(() => _ = next(), Avalonia.Threading.DispatcherPriority.Background);
    static TextBlock? Instead(string? other) => other == null ? null : Text($"Your devices share through “{other}” now. This computer stops using it and uses the account instead.", wrap: true);
    static async Task Copy(string t) { if (Shell.Here!.Clipboard is { } c) { await Avalonia.Input.Platform.ClipboardExtensions.SetTextAsync(c, t); Shell.Say("Copied"); } }

    public static Task MakeAccount(string? other) => Shell.Question("Make a Nexus account", Down(12, Text("Your tasks, class times, looks and what you marked done stay the same on every device. You get a recovery code: keep it, because nobody else has it.", wrap: true), Instead(other)), "Make the account", async () => { if ((await Shell.Act("nexus.make"))?.Maybe("code") is not { } c) return false; After(() => Recovery(c)); return true; });
    public static Task Recovery(string code, Action? kept = null) => Shell.Question("Your recovery code", Down(12, Text("Write it down or save it where you keep passwords. You need it if you lose all your devices. We don’t have it and can’t send it to you again.", wrap: true), new Border { Background = L.Raised, CornerRadius = L.Corner, Padding = new Thickness(14, 12), Child = new SelectableTextBlock { Text = code, TextWrapping = TextWrapping.Wrap, FontFamily = new FontFamily("Consolas, monospace"), FontSize = 16 * L.Scale, Foreground = L.Ink }.Named("Recovery code") }, Button("Copy", () => _ = Copy(code), icon: Ic.File)), "I have saved it", () => { kept?.Invoke(); return System.Threading.Tasks.Task.FromResult(true); }, no: false);
    public static Task EnterAccount(string? other)
    {
        var t = Field("", "Link code or recovery code", true); return Shell.Question("I have an account", Down(12, Text("On a device that is in it: Nexus account, Add a device. Or enter your recovery code.", wrap: true), t, Instead(other)), "Continue", async () => !string.IsNullOrWhiteSpace(t.Text) && await Shell.Act("nexus.enter", ("code", t.Text.Trim())) != null);
    }
    public static async Task LinkCode()
    {
        await Proved("nexus.link", r => { if (r.Maybe("code") is { } c) After(() => Linked(c)); });
    }
    /// <summary>What the service only does for somebody who has the recovery code: it is asked for when it is needed.</summary>
    public static async Task Proved(string what, Action<J>? then = null, params (string, object?)[] more)
    {
        if (await Shell.Act(what, more) is not { } r) return; if (!r.Flag("prove")) { then?.Invoke(r); return; }
        After(() => { var t = Field("", "Recovery code", true); return Shell.Question("Your recovery code", Down(12, Text("Only somebody who has it may do this.", wrap: true), t), "Continue", async () => { if (string.IsNullOrWhiteSpace(t.Text) || await Shell.Act(what, [.. more, ("recovery", t.Text.Trim())]) is not { } x || x.Flag("prove")) return false; then?.Invoke(x); return true; }); });
    }
    public static Task NewKeys()
    {
        var t = Field("", "Recovery code", true); return Shell.Question("Change the keys of the account?", Down(12, Text("For a device that was lost or stolen. Every other device is taken off and needs a new code. The recovery code stays the same.", wrap: true), t), "Change the keys", async () => !string.IsNullOrWhiteSpace(t.Text) && await Shell.Act("nexus.keys", ("recovery", t.Text.Trim())) != null);
    }
    static async Task Linked(string code)
    {
        await Shell.Question("Add a device", Down(14, Text("In Nexus on the other device, choose “I have an account” and scan this, or paste it.", wrap: true), new Squares(code) { Width = 300, Height = 300, HorizontalAlignment = HorizontalAlignment.Center }, Small("For ten minutes, and for one device. Show it to nobody else.", wrap: true)), "Copy as text", async () => { await Copy(code); return false; }); await Shell.Refresh();
    }
    public static Task AccountDevice(J d)
    {
        var n = Field(d.Text("name"), "Name"); return Shell.Question("Device", Down(12, Labelled("Name", n), Small("The Nexus service can read this name.", wrap: true)), "Save", async () => await Shell.Act("nexus.rename", ("name", n.Text ?? "")) != null, also: d.Flag("me") ? null : "Remove this device", alsoGo: () => _ = Shell.Sure($"Remove “{d.Text("name")}”?", "It keeps what it has and hears nothing new.", "Remove", () => Proved("nexus.remove", null, ("id", d.Text("id")))));
    }

    /// <summary>Who made a theme from others, and what may be done with it.</summary>
    static Control By(J t) => Down(6, Text(t.Has("by") ? "By " + t.Text("by") : "By a student", 14), Small(string.Join(" · ", t.Texts("badges").Concat([t.Text("from"), t.Text("license")]).Where(x => x != "")), wrap: true), Button("Report", () => _ = Report(t.Text("id"), t.Int("rev", 1))));
    public static async Task Report(string id, int rev)
    {
        J w; try { w = await Shell.Ask("community.words"); } catch (Refused) { return; } var why = w.List("reasons")[0].Text("id"); var contact = Field("", "Email (optional)"); var whose = Labelled("If it’s your work, leave a way to reach you", contact);
        await Shell.Question("What is wrong with it?", Down(12, Pick("What is wrong with it?", w.List("reasons").Select(x => (x.Text("id"), x.Text("name"))).ToList(), why, x => { why = x; whose.IsVisible = x == "copied"; }), whose), "Report", async () => { if (await Shell.Act("community.report", ("id", id), ("rev", rev), ("reason", why), ("contact", contact.Text ?? "")) == null) return false; Shell.Say("Thanks, I’ll look at it."); return true; });
    }
    const string Freely = "I look at everything first. You don’t need an account, and you can take it back whenever.", Sent = "Sent! I look at it first, then it shows up for others.";
    /// <summary>Something new, or a newer version of one's own. Another choice opens the same form again, filled with what was sent last.</summary>
    static Control? SendAs(List<(string, string)> mine, string? again, Action<string> other) => mine.Count == 0 ? null : Labelled("Send it as", Pick("Send it as", [("", "Something new"), .. mine.Select(x => (x.Item1, $"A new version of “{x.Item2}”"))], again ?? "", other));
    static async Task<J?> Entry(string? id) { if (string.IsNullOrEmpty(id)) return null; try { return await Shell.Ask("community.entry", ("id", id)); } catch (Refused e) { Shell.Say(e.Message, bad: true); return null; } }
    public static async Task Publish(Look t, string? again = null)
    {
        J w; try { w = await Shell.Ask("community.words", ("id", t.Id)); } catch (Refused e) { Shell.Say(e.Message, bad: true); return; }
        again ??= w.Maybe("again"); var was = await Entry(again); if (was == null) again = "";
        var by = Field(w.Text("name"), "Make one up, not your real name"); var license = was?.Maybe("license") is { Length: > 0 } had ? had : w.Maybe("license") is { Length: > 0 } k ? k : "CC BY"; var on = new HashSet<string>(); var boxes = new List<CheckBox>(); var tags = new WrapPanel(); var mine = new CheckBox { Content = Text("I made this myself, or I’m allowed to share it"), MinHeight = 32 }.Named("I made this myself, or I’m allowed to share it");
        foreach (var x in w.Texts("tags")) { var c = new CheckBox { Content = Text(char.ToUpperInvariant(x[0]) + x[1..]), MinWidth = 104, MinHeight = 30 }.Named(x); c.IsCheckedChanged += (_, _) => { if (c.IsChecked == true) on.Add(x); else on.Remove(x); foreach (var o in boxes) o.IsEnabled = o.IsChecked == true || on.Count < 4; }; boxes.Add(c); tags.Children.Add(c); }
        foreach (var c in boxes) if (was?.Texts("tags").Contains(((TextBlock)c.Content!).Text!.ToLowerInvariant()) == true) c.IsChecked = true;
        await Shell.Question($"Publish “{t.Name}”", Down(12, SendAs(w.List("mine").Select(x => (x.Text("id"), x.Text("name"))).ToList(), again, x => _ = Publish(t, x)), w.Maybe("from") is { } f ? Text(f, wrap: true) : null, Labelled("Pick up to 4 that fit", tags), Labelled("Your creator name (optional)", by), Labelled("What can others do with it?", Pick("What can others do with it?", w.List("licenses").Select(x => (x.Text("id"), x.Text("name"))).ToList(), license, x => license = x)), mine, Small(Freely, wrap: true)), "Send it in", async () => { if (await Shell.Act("community.publish", ("id", t.Id), ("by", by.Text ?? ""), ("tags", on.ToArray()), ("license", license), ("again", again), ("own", mine.IsChecked == true)) == null) return false; Shell.Say(Sent); return true; });
    }
    public static Task AskAgain(J x) { var t = Field("", "A few words", true); return Shell.Question("Why should it come back?", t, "Send", async () => await Shell.Act("community.again", ("id", x.Text("id")), ("theme", x.Flag("theme")), ("text", t.Text ?? "")) != null); }
    public static Task CreatorName(string now) { var t = Field(now, "Empty means no name"); return Shell.Question("Your creator name", Down(12, Text("Others see it, so don’t use your real one. I look at it before it shows up.", wrap: true), t), "Save", async () => await Shell.Act("community.name", ("name", t.Text ?? "")) != null); }
    public static Task CreatorCode(string code) => Shell.Question("Your creator code", Down(12, Text("There’s no account, so this code is the only way to change your stuff from another device. Save it somewhere and don’t show anyone.", wrap: true), new SelectableTextBlock { Text = code, TextWrapping = TextWrapping.Wrap, FontFamily = new FontFamily("Consolas, monospace"), FontSize = 14 * L.Scale, Foreground = L.Ink }.Named("Your creator code")), "Copy", async () => { await Copy(code); return true; });
    public static Task UseCreator(bool had) { var t = Field("", "Creator code", true); return Shell.Question("Use a creator code", Down(12, had ? Text("Save your own code first, or you can’t change what you published here anymore.", wrap: true) : null, t), "Use it", async () => await Shell.Act("community.restore", ("code", t.Text ?? "")) != null); }

    public static Task UseSchool(J s)
    {
        // Class times of the same year are filled in, with the classes that are in them; another year's goes beside them.
        var into = s.Maybe("into"); var apart = new CheckBox { Content = Text("Add it separately instead"), MinHeight = 32 }.Named("Add it separately instead");
        return Shell.Question(s.Text("name"), Down(10, Text(string.Join(" · ", new[] { s.Text("place"), s.Text("year"), s.Maybe("updated") is { } on ? "last changed " + on : "", s.Int("used") > 0 ? $"used by {s.Int("used")} or more" : "" }.Where(x => x != "")), 14, L.Quiet), s.Flag("over") ? Text("This is from last school year. You get the days and bell times, but check the dates.", 14, wrap: true) : null, new ScrollViewer { MaxHeight = 300, Content = Down(10, [.. s.List("plan").Select(d => Down(2, [Text(d.Text("day"), 14, null, FontWeight.SemiBold), .. d.List("blocks").Select(b => Cols("*,Auto", Text(b.Text("name"), 13), Text(b.Text("time"), 13, L.Quiet)))]))]) }, s.Text("off") != "" ? Small("Days off: " + s.Text("off"), wrap: true) : null, Small("Another student typed this in, so compare it with what your school says.", wrap: true), into != null ? Down(4, Text($"This replaces the days, bell times and dates in “{into}”. Your classes and your own days off stay.", 14, wrap: true), apart) : null), "Use this schedule", async () => { if (await Shell.Act("community.school", ("id", s.Text("id")), ("beside", apart.IsChecked == true)) == null) return false; Shell.Go(Pages.Times); return true; }, also: "Report", alsoGo: () => _ = Report(s.Text("id"), s.Int("rev", 1)), calm: true);
    }
    public static async Task ShareSchool(string? again = null)
    {
        J a; try { a = await Shell.Ask("community.offer"); } catch (Refused e) { Shell.Say(e.Message, bad: true); return; }
        again ??= a.Maybe("again"); var was = await Entry(again); if (was == null) again = ""; string Had(string k) => was?.Maybe(k) ?? "";
        TextBox n = Field(Had("name"), "School"), p = Field(Had("part"), "Like Upper School (optional)"), c = Field(Had("city"), "City"), r = Field(Had("region"), "State"), u = Field(Had("source"), "https:// (optional)"); var off = a.List("off").Where(x => x.Flag("on")).Select(x => x.Text("id")).ToHashSet();
        var list = new StackPanel(); foreach (var d in a.List("off")) { var k = new CheckBox { Content = Text($"{d.Text("name")}, {d.Text("when")}"), IsChecked = d.Flag("on"), MinHeight = 30 }.Named(d.Text("name")); k.IsCheckedChanged += (_, _) => { if (k.IsChecked == true) off.Add(d.Text("id")); else off.Remove(d.Text("id")); }; list.Children.Add(k); }
        await Shell.Question("Share your school’s schedule", Down(12, Text("Only the day types, bell times and dates get shared. Your classes, rooms and teachers stay here, and nobody sees who sent it.", wrap: true), SendAs(a.List("mine").Select(x => (x.Text("id"), x.Text("name"))).ToList(), again, x => _ = ShareSchool(x)), Labelled("School", n), Labelled("Part of the school", p), Wrap(Labelled("City", c), Labelled("State", r)), Labelled("Page with your school’s bell times", u), list.Children.Count > 0 ? Labelled("Days the whole school is off", new ScrollViewer { MaxHeight = 160, Content = list }) : null, Small(Freely, wrap: true)), "Send it in",
            async () => { if (await Shell.Act("community.share", ("name", n.Text ?? ""), ("part", p.Text ?? ""), ("city", c.Text ?? ""), ("region", r.Text ?? ""), ("source", u.Text ?? ""), ("again", again), ("off", off.ToArray())) == null) return false; Shell.Say(Sent); return true; });
    }
    public static Task TryService(string now) { var t = Field(now == "" ? "https://" : now, "Address"); return Shell.Question("Test service", Down(12, Text("There is no public Nexus service yet. This is for trying one.", wrap: true), t), "Use", async () => await Shell.Act("service.try", ("address", t.Text == "https://" ? "" : t.Text ?? "")) != null, also: now == "" ? null : "Stop using it", alsoGo: () => _ = Shell.Act("service.try", ("address", "")), calm: true); }
}
