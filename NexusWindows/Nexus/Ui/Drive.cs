using System.Net;
using System.Net.Sockets;
using System.Text;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Media;
using static Nexus.Ui;
namespace Nexus;

// Syncing through the student's own Google Drive (docs/device-ring.md), and what was deleted lately. The engine does the work; nothing of it shows before there is a Google Cloud project.
static class GoogleHere
{
    /// <summary>The program's numbers at Google, put into the build and never into the repository. For a program on a computer Google does not count this "secret" as one.</summary>
    static string Built(string name) => typeof(App).Assembly.GetCustomAttributes(typeof(System.Reflection.AssemblyMetadataAttribute), false).OfType<System.Reflection.AssemblyMetadataAttribute>().FirstOrDefault(a => a.Key == name)?.Value ?? "";
    public static Task Offer() { var own = Built("GoogleClient") is not { Length: > 0 }; var (client, secret) = own ? Brought() : (Built("GoogleClient"), Built("GoogleSecret")); return Engine.Ask("drive.offer", ("client", client), ("secret", secret), ("calendars", own || Built("GoogleCalendar") == "YES")); }
    /// <summary>A test copy has no numbers in its build, because anybody can load those from GitHub. It takes the file Google gives the owner (client_secret….json) from Nexus's own folder on this computer, or from Downloads, where a browser puts it.</summary>
    static (string Client, string Secret) Brought()
    {
        try { var loads = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads"); foreach (var f in new[] { Engine.Root, loads }.Where(Directory.Exists).SelectMany(d => Directory.GetFiles(d, "client_secret*.json"))) if (new FileInfo(f).Length < 10_000 && J.Parse(File.ReadAllBytes(f)).Obj("installed") is { } g && g.Text("client_id").EndsWith(".apps.googleusercontent.com")) return (g.Text("client_id"), g.Text("client_secret")); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException or System.Text.Json.JsonException or InvalidOperationException) { }
        return ("", "");
    }
    static CancellationTokenSource? waiting;
    public static void Stop() { waiting?.Cancel(); waiting = null; }
    /// <summary>Google's own page in the student's own browser. The answer comes back to this computer alone, to a door that is open only meanwhile.</summary>
    public static async Task<J?> SignIn(bool other = false, string what = "drive")
    {
        Stop(); var stop = waiting = new CancellationTokenSource(TimeSpan.FromMinutes(5)); var door = new TcpListener(IPAddress.Loopback, 0);
        try
        {
            door.Start(1); var at = $"http://127.0.0.1:{((IPEndPoint)door.LocalEndpoint).Port}/"; var page = (await Shell.Ask(what + ".begin", ("redirect", at), ("other", other))).Text("page");
            if (!page.StartsWith("https://") && !page.StartsWith("http://127.0.0.1:") && !page.StartsWith("http://localhost:")) return null; Process(page);
            while (true)
            {
                using var c = await door.AcceptTcpClientAsync(stop.Token); using var s = c.GetStream(); var b = new byte[8192]; var n = 0;
                using (var soon = CancellationTokenSource.CreateLinkedTokenSource(stop.Token)) { soon.CancelAfter(5000); try { while (n < b.Length && !Encoding.ASCII.GetString(b, 0, n).Contains("\r\n\r\n")) { var r = await s.ReadAsync(b.AsMemory(n), soon.Token); if (r == 0) break; n += r; } } catch (Exception e) when (e is IOException || (e is OperationCanceledException && !stop.IsCancellationRequested)) { continue; } }
                var first = Encoding.ASCII.GetString(b, 0, n).Split("\r\n")[0].Split(' '); var mine = first.Length > 1 && first[0] == "GET" && (first[1].StartsWith("/?code=") || first[1].StartsWith("/?") && (first[1].Contains("state=") || first[1].Contains("error=")));
                var words = mine ? "You can close this page and go back to Nexus." : ""; var body = Encoding.UTF8.GetBytes($"<!doctype html><meta charset=utf-8><title>Nexus</title><p style='font:18px system-ui;margin:3em'>{words}");
                try { await s.WriteAsync(Encoding.ASCII.GetBytes($"HTTP/1.1 {(mine ? "200 OK" : "404 Not Found")}\r\nContent-Type: text/html; charset=utf-8\r\nReferrer-Policy: no-referrer\r\nCache-Control: no-store\r\nConnection: close\r\nContent-Length: {body.Length}\r\n\r\n"), stop.Token); await s.WriteAsync(body, stop.Token); } catch (IOException) { }
                if (mine) return await Shell.Act(what + ".finish", ("back", at.TrimEnd('/') + first[1]));
            }
        }
        catch (Refused e) { Shell.Say(e.Message, bad: true); return null; } catch (SocketException) { Shell.Say("The sign-in could not be started.", bad: true); return null; }
        catch (OperationCanceledException) { if (waiting == stop) Shell.Say("You didn’t finish signing in to Google. If Google said that your school blocks Nexus, use a personal account.", bad: true); return null; }
        finally { door.Stop(); if (waiting == stop) waiting = null; }
    }
    public static void Process(string page) { try { System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(page) { UseShellExecute = true }); } catch (System.ComponentModel.Win32Exception) { Shell.Say("Your browser could not be opened.", bad: true); } }
}

static partial class Pages
{
    public static readonly Page Drive = new("drive", DrivePage), GoogleDays = new("google-calendar", GoogleDaysPage);
    /// <summary>The student's Google Calendar beside the school's. Another sign-in than syncing, and only for reading.</summary>
    static async Task<Control> GoogleDaysPage()
    {
        var a = await Shell.Ask("calendar.google"); async Task In() { driveSaid = ""; await GoogleHere.SignIn(what: "calendar.google"); await Shell.Refresh(); }
        var into = a.Flag("offered") ? await ExportPart() : null;
        if (!a.Flag("offered")) return Short(Down(0, Title("Google Calendar"), Text("Google Calendar isn’t offered yet.", 15, L.Quiet, wrap: true)), 720);
        if (!a.Flag("on")) return Short(Down(0, Title("Google Calendar"), Panel(Down(12, Text("Your Google events beside your classes and deadlines. Nexus can only read them, and it can be a different Google account than the one you sync with.", 15, wrap: true), Button("Show my Google Calendar", () => _ = In(), true)).At(16, 14)), into), 720);
        return Short(Down(0, Title("Google Calendar", a.Text("email")), a.Maybe("words") is { } w ? Text(w, 13, L.Danger, wrap: true).At(4, 0, 4, 12) : null, a.Flag("again") ? Button("Sign in again", () => _ = In(), true).At(0, 0, 0, 14) : null,
            Panel(Down(0, [.. a.List("calendars").Select(c => Switch(c.Text("title"), c.Flag("on"), v => _ = Shell.Act("calendar.google.show", ("id", c.Text("id")), ("on", v))))])),
            Panel(Row("Stop showing Google Calendar", null, Ic.Close, () => _ = Shell.Sure("Stop showing Google Calendar?", "Nothing in your Google Calendar changes.", "Stop showing it", () => Shell.Act("calendar.google.leave")), ink: L.Danger)).At(0, 14, 0, 0),
            Text("Nexus can only read these. They stay on this computer, so your other devices have their own switch.", 13, L.Quiet, wrap: true).At(4, 14), into), 720);
    }
    static bool exportCourses;
    /// <summary>Schoolwork in the student's own Google Calendar: a third sign-in, for a calendar Nexus makes itself.</summary>
    static async Task<Control> ExportPart()
    {
        var a = await Shell.Ask("calendar.export"); async Task In() { await GoogleHere.SignIn(what: "calendar.export"); await Shell.Refresh(); } var head = Head("Nexus to Google Calendar");
        if (!a.Flag("offered")) return new Panel();
        if (!a.Flag("on")) return Down(0, head, Panel(Down(12, Text("Your deadlines show up in your own calendar and move when your teacher moves them. Nexus makes its own calendar for them, and Google only lets it change that one.", 15, wrap: true), Button("Add my schoolwork to Google Calendar", () => _ = In(), true)).At(16, 14)));
        var put = a.Text("standing") == "other" ? "Add from this device instead" : a.Text("standing") == "emptied" ? "Put it back" : a.Int("out") > 0 ? $"Put back {a.Int("out")} I deleted there" : null; var courses = a.List("courses"); var n = courses.Count(c => c.Flag("on"));
        var rows = a.List("kinds").Select(k => Switch(k.Text("label"), k.Flag("on"), v => _ = Shell.Act("calendar.export.kind", ("id", k.Text("id")), ("on", v)))).ToList(); rows.Add(Switch("Deadlines at the top of the day", a.Flag("allDay"), v => _ = Shell.Act("calendar.export.allDay", ("on", v))));
        if (courses.Length > 0) rows.Add(Row("Classes", n == courses.Length ? "All of them" : $"{n} of {courses.Length}", Ic.Calendar, () => { exportCourses = !exportCourses; _ = Shell.Here!.Render(); }));
        if (exportCourses) rows.AddRange(courses.Select(c => Switch(c.Text("title"), c.Flag("on"), v => _ = Shell.Act("calendar.export.course", ("id", c.Text("id")), ("on", v)))));
        rows.Add(Row("Stop and take my schoolwork out", null, Ic.Close, () => _ = Shell.Sure("Take your schoolwork out of Google Calendar?", "Your own events stay.", "Take it out", () => Shell.Act("calendar.export.leave", ("out", true))), ink: L.Danger)); rows.Add(Row("Stop and leave it there", null, Ic.Close, () => _ = Shell.Act("calendar.export.leave", ("out", false))));
        return Down(0, head, Text(a.Text("email"), 13, L.Quiet).At(4, 0, 4, 10), a.Maybe("words") is { } w ? Text(w, 13, L.Quiet, wrap: true).At(4, 0, 4, 12) : null, a.Flag("again") ? Button("Sign in again", () => _ = In(), true).At(0, 0, 0, 14) : null, put is { } p ? Button(p, () => _ = Shell.Act("calendar.export.take")).At(0, 0, 0, 14) : null, Panel(Down(0, [.. rows])));
    }
    static int driveTurn; static string driveSaid = ""; static bool typing;

    public static Control Digits(string d) => Text(d, 40, null, FontWeight.SemiBold).Named(string.Join(" ", d.Where(char.IsDigit)));
    /// <summary>A new device wants in: asked on every page. One press, and nothing is given before it.</summary>
    public static Control Knock(string name, string digits, Action shut)
    {
        var place = new Border { Background = L.Panel, CornerRadius = new CornerRadius(16), Padding = new Thickness(18), Margin = new Thickness(18), Width = 380, BoxShadow = BoxShadows.Parse("0 10 36 0 #60000000") };
        async Task Yes() { place.Child = Text("Letting it in…", 15); try { await Shell.Ask("drive.yes", ("digits", digits)); shut(); Shell.Say($"{name} can now sync with your devices."); await Shell.Refresh(); } catch (Refused e) { shut(); Shell.Say(e.Message, bad: true); } }
        async Task No() { shut(); Shell.Say("Nothing was shared. If that wasn’t you, somebody might be in your Google account, so check it.", bad: true); try { await Shell.Ask("drive.no", ("digits", digits)); } catch (Refused) { } }
        place.Child = Down(10, Text("Is this you?", 18, null, FontWeight.SemiBold), Text($"{name} wants to sync with your devices. It has to show this number:", 15, wrap: true), Digits(digits), Across(8, Button("Yes, let it in", () => _ = Yes(), true), Button("No", () => _ = No())));
        return place.Named("A new device wants to sync");
    }
    /// <summary>One question to the engine every two seconds while this page is open; `each` answers false to end it.</summary>
    static async Task Watch(int turn, Func<Task<bool>> each) { while (turn == driveTurn && Shell.At == "drive") { await Task.Delay(2000); if (turn != driveTurn || Shell.At != "drive") return; try { if (!await each()) return; } catch (Refused e) { Shell.Say(e.Message, bad: true); await Task.Delay(4000); } } }
    static void Kept() => _ = Shell.Ask("drive.kept");
    static async Task SignInGoogle(bool other = false) { if (await GoogleHere.SignIn(other) is { } r) { typing = false; await Shell.Refresh(); if (r.Maybe("moveTo") is { } to) { Editors.After(() => Move(to)); return; } if (r.Maybe("code") is { } c) Editors.After(() => Editors.Recovery(c, Kept)); } }

    static Task Move(string to) => Shell.Sure("Move your devices to this account?", $"Everything your devices keep goes to {to}, and the copy in the old account is deleted. Your other devices ask you to sign in to it once. Your recovery code stays the same.", "Move to " + to, async () => { if (await Shell.Act("drive.move") is { } r) { driveSaid = r.Flag("all") ? $"Your devices sync through {to} now. Sign in to it on the others too." : $"This computer syncs through {to} now. Sign in to it on your others, and they bring what they have."; await Shell.Refresh(); } });

    static async Task<Control> DrivePage()
    {
        var turn = ++driveTurn; if (!(await Shell.Ask("drive")).Flag("offered")) await GoogleHere.Offer();      // the sign-in file may have come since Nexus was opened
        var a = await Shell.Ask("drive", ("full", true)); var all = new List<Control> { Title("Google Drive") };
        if (!a.Flag("offered")) { all.Add(Text("Google Drive isn’t offered yet.", 14, L.Quiet)); return Short(Down(0, [.. all]), 720); }
        if (driveSaid != "") { all.Add(Text(driveSaid, 13, L.Quiet, wrap: true).At(4, 0, 4, 12)); driveSaid = ""; }
        if (a.Flag("in")) DriveInside(a, all, turn); else if (a.Flag("signed")) DriveJoining(all, turn);
        else
        {
            if (a.Maybe("words") is { } w) all.Add(Text(w, 13, L.Danger, wrap: true).At(4, 0, 4, 12));
            all.Add(Panel(Down(12, Text("Nexus only gets a hidden folder of its own. It can’t see your files, and Google can’t read what’s in it. Use a personal Google account you’ll keep, because schools often block this. If a parent manages your account, they might have to approve it.", 14, wrap: true), Across(8, Button("Sign in with Google", () => _ = SignInGoogle(), true))).At(16, 14)));
            all.Add(Text("Your browser opens for it. Nexus never sees your Google password.", 13, L.Quiet, wrap: true).At(4, 14));
        }
        return Short(Down(0, [.. all]), 720);
    }
    static void DriveJoining(List<Control> all, int turn)
    {
        all.Add(Text("You already sync through this Google Drive.", 15, wrap: true).At(4, 0, 4, 12)); var cancel = Button("Cancel", () => { driveTurn++; typing = false; _ = Shell.Act("drive.back"); });
        if (typing)
        {
            var code = Field("", "Recovery code", true); all.Add(Panel(Down(12, Labelled("Recovery code", code), Across(8, Button("Use this code", async () => { if (await Shell.Act("drive.recover", ("code", code.Text ?? "")) != null) typing = false; }, true), Button("Back", () => { typing = false; _ = Shell.Here!.Render(); }))).At(16, 14)));
            all.Add(Panel(Row("I don’t have the code either", "Start over with this computer", Ic.Trash, () => _ = Shell.Sure("Start over?", "This deletes what’s in your Google Drive and starts with this computer. Do this only if you don’t have your other devices or the code any more.", "Delete it and start over", async () => { if ((await Shell.Act("drive.over"))?.Maybe("code") is { } c) { typing = false; Editors.After(() => Editors.Recovery(c, Kept)); } }), ink: L.Danger)).At(0, 14)); all.Add(cancel); return;
        }
        var place = new Border(); var agreed = ""; var last = "";
        void Show(J r)
        {
            var step = r.Text("step"); var l = r.List("numbers"); var now = step + agreed + string.Join(" ", l.Select(x => x.Text("digits"))); if (now == last) return; last = now; var yes = step == "agreed" || agreed != "";
            place.Child = step is "compare" or "agreed" ? Down(10, [Text(yes ? "Now press Yes on your other device. It has to show this number." : "Press Yes here if your other device shows the same number, and then there too.", 15, wrap: true),
                .. l.SelectMany(x => new Control?[] { l.Length > 1 ? Text(x.Text("with"), 13, L.Quiet) : null, Digits(x.Text("digits")), yes ? null : Across(8, Button("Yes, it’s the same", () => { agreed = x.Text("digits"); _ = Shell.Ask("drive.agree", ("digits", agreed)); Show(r); }, true), Button("It’s different", () => { driveTurn++; _ = Shell.Ask("drive.stop"); Over("This computer was not let in."); })) })]).At(16, 14)
                : step == "waiting" ? Text("Open Nexus on a device you already use. It asks you there if this is you.", 15, wrap: true).At(16, 14) : null;
            if (step is "refused" or "elsewhere" or "over") Over(step == "over" ? "That took too long." : "This computer was not let in.");
        }
        void Over(string words) => place.Child = Down(10, Text(words, 15, wrap: true), Across(8, Button("Try again", () => _ = Shell.Here!.Render(), true))).At(16, 14);
        all.Add(Panel(place)); all.Add(Across(8, Button("I don’t have another device", () => { typing = true; driveTurn++; _ = Shell.Act("drive.stop"); }), cancel).At(0, 14));
        _ = Begin(); async Task Begin() { try { await Shell.Ask("drive.join"); Show(J.Parse("{\"step\":\"waiting\"}"u8.ToArray())); } catch (Refused e) { Over(e.Message); return; }
            await Watch(turn, async () => { var r = await Shell.Ask("drive.step"); if (r.Flag("in")) { driveTurn++; await Shell.Refresh(); return false; } Show(r); return r.Text("step") is "waiting" or "compare" or "agreed"; }); }
    }
    static void DriveInside(J a, List<Control> all, int turn)
    {
        var trouble = a.Text("trouble");
        if (a.Maybe("words") is { } w) all.Add(Text(w, 13, L.Danger, wrap: true).At(4, 0, 4, 12));
        if (a.Maybe("code") is { } unseen) all.Add(Panel(Row("You have a new recovery code", "The old one doesn’t work any more", Ic.Shield, () => _ = Editors.Recovery(unseen, Kept))).At(0, 0, 0, 14));
        if (trouble is "signIn" or "school" or "moved") all.Add(Button("Sign in with Google", () => _ = SignInGoogle(), true).At(0, 0, 0, 14)); if (trouble == "emptied") all.Add(Button("Put it back", () => _ = Shell.Act("drive.restore"), true).At(0, 0, 0, 14));
        if (a.Texts("joined") is { Length: > 0 } came) all.Add(Panel(Row($"{string.Join(", ", came)} can now sync with your devices", null, Ic.Check, end: Button("OK", () => _ = Shell.Act("drive.seen")))).At(0, 0, 0, 14));
        all.Add(Panel(Down(0, [.. a.List("members").Select(m => Row(m.Text("name", "A device"), m.Flag("me") ? "This computer" : m.Maybe("seen") is { Length: > 0 } s ? "Last here " + s : null, Ic.Devices, () => _ = m.Flag("me") ? Editors.DriveName(m) : Shell.Sure($"Remove {m.Text("name")}?", "It gets nothing new from then on, and your other devices keep working. What it already has stays on it. You get a new recovery code, because it might know the old one. If you lost it, also sign it out of your Google account.", "Remove", async () => { if ((await Shell.Act("drive.remove", ("id", m.Text("id"))))?.Maybe("code") is { } c) Editors.After(() => Editors.Recovery(c, Kept)); }))), Row("Sync now", null, Ic.Repeat, () => _ = Shell.Act(a.Flag("on") ? "sharing.now" : "drive.enter"))])));
        all.Add(Text($"To add a device, open Nexus on it, choose Google Drive and sign in to {a.Maybe("email") ?? "the same Google account"}. This one asks you then if it’s you.", 13, L.Quiet, wrap: true).At(4, 10));
        all.Add(Head("Which account is which")); all.Add(Panel(Down(0, Row("This computer syncs with", a.Maybe("email") ?? "Google Drive", Ic.Devices), Row("Schoology", a.Maybe("school") ?? "Not connected", Ic.School), Row("Google Calendar", a.Maybe("calendar") ?? "Off", Ic.Calendar))));
        all.Add(Text("Your devices all have to use the same Google account to sync. Schoology and your calendar can be different ones.", 13, L.Quiet, wrap: true).At(4, 10));
        if (a.List("schools") is { Length: > 0 } others) { all.Add(Head("Your other Schoology accounts")); all.Add(Panel(Down(0, [.. others.Select(x => Row("Open " + x.Text("name"), null, Ic.School, () => _ = Shell.Act("drive.open", ("id", x.Text("id")))))]))); all.Add(Text("Your tasks, notes and grades from there are still yours, even if you left that school.", 13, L.Quiet, wrap: true).At(4, 10)); }
        all.Add(Panel(Down(0, Row("Use another Google account", "For when you leave a school", Ic.Devices, () => _ = SignInGoogle(true)), Row("New recovery code", "The old one stops working", Ic.Shield, () => _ = Shell.Sure("Make a new recovery code?", "The one you have now stops working.", "Make a new one", async () => { if ((await Shell.Act("drive.code"))?.Maybe("code") is { } c) Editors.After(() => Editors.Recovery(c, Kept)); })),
            Row("Stop on this computer", null, Ic.Close, () => _ = Shell.Sure("Stop syncing on this computer?", "Everything here stays, and your other devices keep syncing.", "Stop", () => Shell.Act("drive.leave")), ink: L.Danger),
            Row("Delete it from Google Drive", null, Ic.Trash, () => _ = Shell.Sure("Delete syncing for all your devices?", "This deletes the copy in your Google Drive. Everything already on your devices stays there.", "Delete", () => Shell.Act("drive.erase")), ink: L.Danger))).At(0, 14, 0, 0));
        if (trouble == "") _ = Watch(turn, async () =>
        {
            var v = await Shell.Ask("drive"); if (v.Texts("joined").Length == a.Texts("joined").Length) return true; driveTurn++; await Shell.Refresh(); return false;
        });
    }

    public static readonly Page Deleted = new("deleted", DeletedPage);
    static async Task<Control> DeletedPage()
    {
        var l = (await Shell.Ask("deleted")).List("items");
        return Short(Down(0, Title("Recently deleted"), l.Length == 0 ? Nothing("Nothing was deleted lately", "What you delete stays here for 60 days.") : Panel(Down(0, [.. l.Select(x => Row(x.Text("title"), "Deleted " + x.Text("when"), Ic.Trash, end: Button("Put back", () => _ = Shell.Act("deleted.restore", ("id", x.Text("id"))))))]))), 720);
    }
}
static partial class Editors
{
    public static Task DriveName(J m) { var t = Field(m.Text("name"), "Name"); return Shell.Question("Name this computer", Down(12, t, Small("Only your own devices can read it.", wrap: true)), "Save", async () => await Shell.Act("drive.rename", ("name", t.Text ?? "")) != null); }
}
