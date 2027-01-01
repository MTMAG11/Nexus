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
    /// <summary>A test copy has no numbers in its build, because anybody can load those from GitHub. It takes the file Google gives the owner (client_secret….json) from Nexus's own folder on this computer.</summary>
    static (string Client, string Secret) Brought()
    {
        try { foreach (var f in Directory.Exists(Engine.Root) ? Directory.GetFiles(Engine.Root, "client_secret*.json") : []) if (new FileInfo(f).Length < 10_000 && J.Parse(File.ReadAllBytes(f)).Obj("installed") is { } g && g.Text("client_id").EndsWith(".apps.googleusercontent.com")) return (g.Text("client_id"), g.Text("client_secret")); }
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
        if (!a.Flag("offered")) return Short(Down(0, Title("Google Calendar"), Text("Google Calendar isn’t offered yet.", 15, L.Quiet, wrap: true)), 720);
        if (!a.Flag("on")) return Short(Down(0, Title("Google Calendar"), Panel(Down(12, Text("Your Google events beside your classes and deadlines. Nexus can only read them, and it can be a different Google account than the one you sync with.", 15, wrap: true), Button("Show my Google Calendar", () => _ = In(), true)).At(16, 14))), 720);
        return Short(Down(0, Title("Google Calendar", a.Text("email")), a.Maybe("words") is { } w ? Text(w, 13, L.Danger, wrap: true).At(4, 0, 4, 12) : null, a.Flag("again") ? Button("Sign in again", () => _ = In(), true).At(0, 0, 0, 14) : null,
            Panel(Down(0, [.. a.List("calendars").Select(c => Switch(c.Text("title"), c.Flag("on"), v => _ = Shell.Act("calendar.google.show", ("id", c.Text("id")), ("on", v))))])),
            Panel(Row("Stop showing Google Calendar", null, Ic.Close, () => _ = Shell.Sure("Stop showing Google Calendar?", "Nothing in your Google Calendar changes.", "Stop showing it", () => Shell.Act("calendar.google.leave")), ink: L.Danger)).At(0, 14, 0, 0),
            Text("Nexus can only read these. They stay on this computer, so your other devices have their own switch.", 13, L.Quiet, wrap: true).At(4, 14)), 720);
    }
    static int driveTurn; static string driveSaid = ""; static bool typing;

    static Control Digits(J r, Action yes, Action no) => Down(10, Text(r.Text("step") == "agreed" ? $"Now press “It matches” on {r.Text("with")}." : $"Does {r.Text("with")} show the same number?", 15, wrap: true), Text(r.Text("digits"), 40, null, FontWeight.SemiBold).Named(string.Join(" ", r.Text("digits").Where(char.IsDigit))),
        Across(8, r.Text("step") == "agreed" ? null : Button("It matches", yes, true), Button(r.Text("step") == "agreed" ? "Cancel" : "It doesn’t", no))).At(16, 14);
    /// <summary>One question to the engine every two seconds while this page is open; `each` answers false to end it.</summary>
    static async Task Watch(int turn, Func<Task<bool>> each) { while (turn == driveTurn && Shell.At == "drive") { await Task.Delay(2000); if (turn != driveTurn || Shell.At != "drive") return; try { if (!await each()) return; } catch (Refused e) { Shell.Say(e.Message, bad: true); await Task.Delay(4000); } } }
    static void Kept() => _ = Shell.Ask("drive.kept");
    static async Task SignInGoogle(bool other = false) { if (await GoogleHere.SignIn(other) is { } r) { typing = false; await Shell.Refresh(); if (r.Maybe("moveTo") is { } to) { Editors.After(() => Move(to)); return; } if (r.Maybe("code") is { } c) Editors.After(() => Editors.Recovery(c, Kept)); } }

    static Task Move(string to) => Shell.Sure("Move your devices to this account?", $"Everything your devices keep goes to {to}, and the copy in the old account is deleted. Your other devices ask you to sign in to it once. Your recovery code stays the same.", "Move to " + to, async () => { if (await Shell.Act("drive.move") is { } r) { driveSaid = r.Flag("all") ? $"Your devices sync through {to} now. Sign in to it on the others too." : $"This computer syncs through {to} now. Sign in to it on your others, and they bring what they have."; await Shell.Refresh(); } });

    static async Task<Control> DrivePage()
    {
        var turn = ++driveTurn; var a = await Shell.Ask("drive", ("full", true)); var all = new List<Control> { Title("Google Drive") };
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
        var place = new Border(); var agreed = false; var last = "";
        void Show(J r)
        {
            var step = r.Text("step"); if (agreed && step == "compare") return; if (step + r.Text("digits") == last) return; last = step + r.Text("digits");
            place.Child = step is "compare" or "agreed" ? Digits(r, () => { agreed = true; _ = Shell.Ask("drive.agree"); place.Child = Text($"Now press “It matches” on {r.Text("with")}.", 15, wrap: true).At(16, 14); }, () => { driveTurn++; _ = Shell.Ask("drive.stop"); Over("This computer was not let in."); })
                : step == "waiting" ? Text("Open Nexus on a device you already use. Go to Settings, then Devices, and press “Let it in”.", 15, wrap: true).At(16, 14) : null;
            if (step is "refused" or "elsewhere" or "over") Over(step == "over" ? "That took too long." : "This computer was not let in.");
        }
        void Over(string words) => place.Child = Down(10, Text(words, 15, wrap: true), Across(8, Button("Try again", () => _ = Shell.Here!.Render(), true))).At(16, 14);
        all.Add(Panel(place)); all.Add(Across(8, Button("I don’t have another device", () => { typing = true; driveTurn++; _ = Shell.Act("drive.stop"); }), cancel).At(0, 14));
        _ = Begin(); async Task Begin() { try { await Shell.Ask("drive.join"); Show(J.Parse("{\"step\":\"waiting\"}"u8.ToArray())); } catch (Refused e) { Over(e.Message); return; }
            await Watch(turn, async () => { var r = await Shell.Ask("drive.step"); if (r.Flag("in")) { driveTurn++; await Shell.Refresh(); return false; } Show(r); return r.Text("step") is "waiting" or "compare" or "agreed"; }); }
    }
    static void DriveInside(J a, List<Control> all, int turn)
    {
        var asks = new StackPanel(); all.Add(asks); string answering = "", last = ""; var agreed = false; var fresh = a.List("members").Length;
        void Callers(J[] l)
        {
            var now = string.Join(" ", l.Select(x => x.Text("id"))); if (now == last) return; last = now; asks.Children.Clear();
            foreach (var x in l) asks.Children.Add(Panel(Down(10, Text($"{x.Text("name")} wants to sync with your devices.", 15, wrap: true), Across(8, Button("Let it in", async () => { try { await Shell.Ask("drive.answer", ("id", x.Text("id"))); } catch (Refused e) { Shell.Say(e.Message, bad: true); return; } answering = x.Text("name"); agreed = false; last = ""; asks.Children.Clear(); asks.Children.Add(Panel(Down(10, Text($"Waiting for {answering}…", 15), Across(8, Button("Cancel", () => { answering = ""; last = ""; asks.Children.Clear(); _ = Shell.Ask("drive.unanswer"); }))).At(16, 14)).At(0, 0, 0, 14)); }, true),
                Button("That’s not mine", async () => { driveSaid = "Nothing was shared. Somebody else may be signed in to your Google account, so check it."; await Shell.Act("drive.refuse", ("id", x.Text("id"))); }))).At(16, 14)).At(0, 0, 0, 14));
        }
        void Meet(J r)
        {
            if (agreed || r.Text("step") is not ("compare" or "agreed") || last == r.Text("digits")) return; last = r.Text("digits"); asks.Children.Clear();
            asks.Children.Add(Panel(Digits(r, () => { agreed = true; _ = Shell.Ask("drive.agree"); asks.Children.Clear(); asks.Children.Add(Panel(Text($"Now press “It matches” on {r.Text("with")}.", 15, wrap: true).At(16, 14)).At(0, 0, 0, 14)); }, () => { answering = ""; last = ""; asks.Children.Clear(); _ = Shell.Ask("drive.unanswer"); })).At(0, 0, 0, 14));
        }
        Callers(a.List("callers")); var trouble = a.Text("trouble");
        if (a.Maybe("words") is { } w) all.Add(Text(w, 13, L.Danger, wrap: true).At(4, 0, 4, 12));
        if (a.Maybe("code") is { } unseen) all.Add(Panel(Row("You have a new recovery code", "The old one doesn’t work any more", Ic.Shield, () => _ = Editors.Recovery(unseen, Kept))).At(0, 0, 0, 14));
        if (trouble is "signIn" or "school" or "moved") all.Add(Button("Sign in with Google", () => _ = SignInGoogle(), true).At(0, 0, 0, 14)); if (trouble == "emptied") all.Add(Button("Put it back", () => _ = Shell.Act("drive.restore"), true).At(0, 0, 0, 14));
        if (a.Texts("joined") is { Length: > 0 } came) all.Add(Panel(Row($"{string.Join(", ", came)} can now sync with your devices", null, Ic.Check, end: Button("OK", () => _ = Shell.Act("drive.seen")))).At(0, 0, 0, 14));
        all.Add(Panel(Down(0, [.. a.List("members").Select(m => Row(m.Text("name", "A device"), m.Flag("me") ? "This computer" : m.Maybe("seen") is { Length: > 0 } s ? "Last here " + s : null, Ic.Devices, () => _ = m.Flag("me") ? Editors.DriveName(m) : Shell.Sure($"Remove {m.Text("name")}?", "It gets nothing new from then on, and your other devices keep working. What it already has stays on it. You get a new recovery code, because it might know the old one. If you lost it, also sign it out of your Google account.", "Remove", async () => { if ((await Shell.Act("drive.remove", ("id", m.Text("id"))))?.Maybe("code") is { } c) Editors.After(() => Editors.Recovery(c, Kept)); }))), Row("Sync now", null, Ic.Repeat, () => _ = Shell.Act(a.Flag("on") ? "sharing.now" : "drive.enter"))])));
        all.Add(Text($"To add a device, open Nexus on it, choose Google Drive and sign in to {a.Maybe("email") ?? "the same Google account"}. It shows up here.", 13, L.Quiet, wrap: true).At(4, 10));
        if (a.List("schools") is { Length: > 0 } others) { all.Add(Head("Your other Schoology accounts")); all.Add(Panel(Down(0, [.. others.Select(x => Row("Open " + x.Text("name"), null, Ic.School, () => _ = Shell.Act("drive.open", ("id", x.Text("id")))))]))); all.Add(Text("Your tasks, notes and grades from there are still yours, even if you left that school.", 13, L.Quiet, wrap: true).At(4, 10)); }
        all.Add(Panel(Down(0, Row("Use another Google account", "For when you leave a school", Ic.Devices, () => _ = SignInGoogle(true)), Row("New recovery code", "The old one stops working", Ic.Shield, () => _ = Shell.Sure("Make a new recovery code?", "The one you have now stops working.", "Make a new one", async () => { if ((await Shell.Act("drive.code"))?.Maybe("code") is { } c) Editors.After(() => Editors.Recovery(c, Kept)); })),
            Row("Stop on this computer", null, Ic.Close, () => _ = Shell.Sure("Stop syncing on this computer?", "Everything here stays, and your other devices keep syncing.", "Stop", () => Shell.Act("drive.leave")), ink: L.Danger),
            Row("Delete it from Google Drive", null, Ic.Trash, () => _ = Shell.Sure("Delete syncing for all your devices?", "This deletes the copy in your Google Drive. Everything already on your devices stays there.", "Delete", () => Shell.Act("drive.erase")), ink: L.Danger))).At(0, 14, 0, 0));
        if (trouble == "") _ = Watch(turn, async () =>
        {
            if (answering == "") { var v = await Shell.Ask("drive.look"); Callers(v.List("callers")); if (v.Texts("joined").Length != a.Texts("joined").Length) { driveTurn++; await Shell.Refresh(); return false; } return true; }
            var r = await Shell.Ask("drive.answering"); if (answering == "") return true; if (r.Flag("done")) { driveTurn++; driveSaid = $"{answering} can now sync with your devices."; await Task.Delay(1500); await Shell.Refresh(); return false; }
            if (r.Text("step") is "refused" or "elsewhere" or "over") { answering = ""; last = ""; asks.Children.Clear(); Shell.Say("That device was not let in. Nothing was shared.", bad: true); return true; } Meet(r); return true;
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
