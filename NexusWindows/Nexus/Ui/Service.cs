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
            if (a.List("published") is { Length: > 0 } own) all.AddRange([Head("What you published"), Panel(Down(0, [.. own.Select(x => Row(x.Text("name"), x.Text("state"), x.Flag("theme") ? Ic.Look : Ic.School, end: x.Flag("down") ? null : Button("Take down", () => _ = Shell.Sure($"Take down “{x.Text("name")}”?", "Nobody finds it any more. Whoever has it keeps it.", "Take down", () => Shell.Act("nexus.withdraw", ("id", x.Text("id")), ("theme", x.Flag("theme"))))))) ]))]);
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

    static J[] others = []; static string? next; static string looked = "\n";
    static async Task Others(List<Control> tiles, StackPanel all, bool more = false)
    {
        var bad = new List<Control>(); if (looked != wanted || more) { if (await Reach("community.themes", bad, more ? [("text", wanted), ("after", next)] : [("text", wanted)]) is not { } a) { all.Children.AddRange(bad); return; } others = more ? [.. others, .. a.List("themes")] : a.List("themes"); next = a.Maybe("next"); looked = wanted; }
        foreach (var t in others) { var k = new Look(t); tiles.Add(Choice(k.Name, false, new Border { Height = 122, Child = Miniature(k) }, () => _ = Editors.Try(k, t))); }
        if (next is { Length: > 0 }) tiles.Add(new Tap(L, Text("More", 14, L.Accent).Centre(true), async () => { await Others([], new StackPanel(), true); await Shell.Refresh(); }, "More themes") { MinHeight = 122 });
    }

    // MARK: Schools

    public static readonly Page Schools = new("schools", SchoolsPage); static string school = "";
    static async Task<Control> SchoolsPage()
    {
        var q = Field(school, "School or city"); q.Width = 260; q.KeyDown += (_, e) => { if (e.Key == Avalonia.Input.Key.Enter) { school = q.Text ?? ""; _ = Shell.Here!.Render(); } }; var all = new List<Control> { Title("Find your school", null, q) };
        if (await Reach("community.schools", all, ("text", school)) is not { } a) return Short(Down(0, [.. all]), 720); var l = a.List("schools");
        all.Add(l.Length == 0 ? Nothing("Nobody has shared this school yet", "Add your class times here, then share the schedule with others.") : Panel(Down(0, [.. l.Select(s => Row(s.Text("name"), $"{s.Text("place")} · {s.Text("year")} · {s.Text("days")}", Ic.School, () => _ = Editors.UseSchool(s)))]))); return Short(Down(0, [.. all]), 720);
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
    static Control By(J t) => Down(6, Small(string.Join(" · ", new[] { t.Has("by") ? "By " + t.Text("by") : "", t.Text("license") }.Where(x => x != ""))), Button("Report", () => _ = Report(t.Text("id"), t.Int("rev", 1))));
    public static async Task Report(string id, int rev)
    {
        J w; try { w = await Shell.Ask("community.words"); } catch (Refused) { return; } var why = w.List("reasons")[0].Text("id");
        await Shell.Question("What is wrong with it?", Pick("What is wrong with it?", w.List("reasons").Select(x => (x.Text("id"), x.Text("name"))).ToList(), why, x => why = x), "Report", async () => { if (await Shell.Act("community.report", ("id", id), ("rev", rev), ("reason", why)) == null) return false; Shell.Say("Reported. Thank you."); return true; });
    }
    public static async Task Publish(Look t)
    {
        J w; try { w = await Shell.Ask("community.words"); } catch (Refused) { return; } if (!w.Flag("account")) { Shell.Say("Publishing needs a Nexus account, so you can change it or take it down later.", bad: true); Shell.Into(Pages.Account); return; }
        var by = Field("", "Name to show (optional)"); var tags = Field("", "calm, green, night"); var license = w.List("licenses")[0].Text("id");
        await Shell.Question($"Publish “{t.Name}”", Down(12, Text("Somebody looks at it before others see it. Publish only what you made.", wrap: true), Labelled("By", by), Labelled("Words to find it by", tags), Labelled("What others may do with it", Pick("License", w.List("licenses").Select(x => (x.Text("id"), x.Text("name"))).ToList(), license, x => license = x))), "Publish", async () => { if (await Shell.Act("community.publish", ("id", t.Id), ("by", by.Text ?? ""), ("tags", tags.Text ?? ""), ("license", license)) == null) return false; Shell.Say("Sent. Somebody looks at it first."); return true; });
    }

    public static Task UseSchool(J s) => Shell.Question(s.Text("name"), Down(6, Text($"{s.Text("place")} · {s.Text("year")}"), Text(s.Text("days"), 14, L.Quiet), Text("You add your own classes and rooms next.", 14, L.Quiet, wrap: true)), "Use this schedule", async () => { if (await Shell.Act("community.school", ("id", s.Text("id"))) == null) return false; Shell.Go(Pages.Times); return true; }, also: "Report", alsoGo: () => _ = Report(s.Text("id"), s.Int("rev", 1)), calm: true);
    public static async Task ShareSchool()
    {
        J a; try { a = await Shell.Ask("community.offer"); } catch (Refused e) { Shell.Say(e.Message, bad: true); return; } if (!a.Flag("account")) { Shell.Say("Sharing needs a Nexus account, so you can change it or take it down later.", bad: true); Shell.Into(Pages.Account); return; }
        TextBox n = Field("", "School"), p = Field("", "High school, grades 9 to 12 (optional)"), c = Field("", "City"), r = Field("", "State or country"), u = Field("https://", "Where the school publishes it"); var off = a.List("off").Where(x => x.Flag("on")).Select(x => x.Text("id")).ToHashSet();
        var list = new StackPanel(); foreach (var d in a.List("off")) { var k = new CheckBox { Content = Text($"{d.Text("name")}, {d.Text("when")}"), IsChecked = d.Flag("on"), MinHeight = 30 }.Named(d.Text("name")); k.IsCheckedChanged += (_, _) => { if (k.IsChecked == true) off.Add(d.Text("id")); else off.Remove(d.Text("id")); }; list.Children.Add(k); }
        await Shell.Question("Share your school’s schedule", Down(12, Text("Only the bells, the order of days and the days off below. Never your classes, rooms or teachers. Somebody checks it before others see it.", wrap: true), Labelled("School", n), Labelled("Part of the school", p), Wrap(Labelled("City", c), Labelled("State or country", r)), Labelled("Web page to check it against", u), list.Children.Count > 0 ? Labelled("Days off for everybody", new ScrollViewer { MaxHeight = 160, Content = list }) : null), "Share",
            async () => { if (await Shell.Act("community.share", ("name", n.Text ?? ""), ("part", p.Text ?? ""), ("city", c.Text ?? ""), ("region", r.Text ?? ""), ("source", u.Text ?? ""), ("off", off.ToArray())) == null) return false; Shell.Say("Sent. Somebody checks it first."); return true; });
    }
    public static Task TryService(string now) { var t = Field(now == "" ? "https://" : now, "Address"); return Shell.Question("Test service", Down(12, Text("There is no public Nexus service yet. This is for trying one.", wrap: true), t), "Use", async () => await Shell.Act("service.try", ("address", t.Text == "https://" ? "" : t.Text ?? "")) != null, also: now == "" ? null : "Stop using it", alsoGo: () => _ = Shell.Act("service.try", ("address", "")), calm: true); }
}
