using Avalonia;
using Avalonia.Media.Imaging;
namespace Nexus;

/// <summary>Signs in to the invented school (NexusMobile/lab/server.py) in the program's own sign-in window, reads it, and looks at every page a course has (`--lab --school-check folder`, scripts/windows-app.sh school).</summary>
static class SchoolCheck
{
    static readonly List<string> lines = []; static string to = ""; static bool bad;
    static void Is(bool ok, string what) { bad |= !ok; var l = (ok ? "ok   " : "FAIL ") + what; lines.Add(l); Console.WriteLine(l); File.WriteAllLines(Path.Combine(to, "result.txt"), lines); }
    static async Task<bool> Until(double seconds, Func<Task<bool>> what) { var end = Environment.TickCount64 + seconds * 1000; while (Environment.TickCount64 < end) { if (await what()) return true; await Task.Delay(200); } return await what(); }
    static async Task Picture(string name, int wait = 700) { await Task.Delay(wait); var h = Shell.Here!; using var b = new RenderTargetBitmap(new PixelSize((int)h.Bounds.Width, (int)h.Bounds.Height), new Vector(96, 96)); b.Render(h); b.Save(Path.Combine(to, name + ".png")); }
    static async Task Lab(string path) { using var c = new HttpClient(); await c.GetStringAsync(SchoolWeb.LabAt + "/lab/" + path); }
    static async Task Page(string name, Page p, Func<Task<J>>? read = null, string what = "") { Shell.Go(p); if (read != null) { J last = J.Empty; var ok = await Until(20, async () => { last = await read(); return last.Obj("page")?.List("items").Length > 0 || last.Obj("page")?.Has("text") == true; }); Is(ok, $"{what}: {last.Obj("page")?.List("items").Length ?? 0} {last.Text("problem")}"); } await Picture(name); }

    public static async Task Run(string folder)
    {
        to = folder; Directory.CreateDirectory(to); var h = Shell.Here!; h.Width = 1180; h.Height = 800; try { await Walk(); } catch (Exception e) { Is(false, e.ToString()); } Is(!bad, "DONE"); SchoolWeb.Stop(); Environment.ExitCode = bad ? 1 : 0; App.Quit();
    }
    static async Task Walk()
    {
        await Lab("reset"); await Picture("welcome"); Shell.Into(Pages.SignIn); await Picture("signin"); var session = Guid.NewGuid().ToString().ToUpperInvariant(); (string Host, string User)? who = null;
        WebWindow.Drive = async js =>
        {
            Is(await Until(20, async () => await js("String(!!document.querySelector('[name=pass]'))") == "true"), "the school's own sign-in page opens"); await js("document.querySelector('[name=user]').value='alice';document.querySelector('[name=pass]').value='x';document.forms[0].submit();0");
        };
        await WebWindow.Show(session, "https://lab.schoology.com/login", "Sign in to Schoology", (a, b) => who = (a, b)).WaitAsync(TimeSpan.FromSeconds(60)); WebWindow.Drive = null; Is(who is ("lab.schoology.com", "4242"), $"the page says who it is: {who}");
        await Shell.Act("school.connect", ("host", who!.Value.Host), ("user", who.Value.User), ("session", session), ("grades", true)); Shell.Go(Pages.Today); var reading = Shell.ReadSchool(); await Picture("reading", 1500); await reading.WaitAsync(TimeSpan.FromSeconds(200));
        var s = (await Engine.Ask("school")).Obj("school")!; Is(!s.Has("problem") && s.Has("last"), "read: " + s.Text("problem", s.Text("last")) + " " + s.Text("problemText")); var all = (await Engine.Ask("courses")).List("courses"); Is(all.Length > 0, $"{all.Length} courses"); await Picture("today");
        J? c = null; foreach (var x in all) { var r = await Engine.Ask("school.page", ("kind", "materials"), ("course", x.Text("id"))); if (r.Obj("page")?.List("items").Any(i => i.Text("kind") == "folder") == true) { c = x; break; } } Is(c != null, "a course with folders"); if (c == null) return; var id = c.Text("id"); Is(c.Has("percent") || c.Has("letter"), "its grade is shown");
        async Task<J> Of(string kind, params (string, object?)[] a) => await Engine.Ask("school.page", [("kind", kind), .. a]); Pages.CoursePart("materials"); await Page("materials", Pages.Course(id), () => Of("materials", ("course", id)), "materials");
        var items = (await Of("materials", ("course", id))).Obj("page")!.List("items"); var f = items.First(i => i.Text("kind") == "folder"); await Page("folder", Pages.Folder(id, f.Text("folder"), f.Text("title")), () => Of("materials", ("course", id), ("folder", f.Text("folder"))), "a folder");
        Pages.CoursePart("updates"); await Page("updates", Pages.Course(id), () => Of("feed", ("course", id)), "updates"); Pages.CoursePart("people"); await Page("people", Pages.Course(id), () => Of("members", ("course", id)), "people"); Pages.CoursePart("grades"); await Page("grades", Pages.Course(id)); Pages.CoursePart("work");
        if (items.FirstOrDefault(i => i.Text("url").EndsWith("/61001")) is { } d) await Page("discussion", Pages.Talk(d.Text("url"), d.Text("title")), () => Of("discussion", ("url", d.Text("url"))), "a discussion"); else Is(false, "a discussion");
        await Page("inbox", Pages.Inbox, () => Of("feed"), "the inbox"); Is((await Of("messages")).Obj("page")?.List("items").Length > 0, "messages"); Is((await Of("notifications")).Obj("page")?.List("items").Length > 0, "notifications");
        J? work = null; string? at = null; foreach (var w in (await Engine.Ask("tasks", ("filter", "all"))).List("sections").Concat((await Engine.Ask("tasks", ("filter", "done"))).List("sections")).SelectMany(x => x.List("items"))) { if (w.Flag("mine")) continue; var r = await Of("assignment", ("ref", w.Text("ref"))); if (r.Obj("page") is { } p && (work == null || p.List("criteria").Length > 0)) { work = p; at = w.Text("ref"); if (p.List("criteria").Length > 0) break; } }
        Is(work?.Has("submit") == true, $"an assignment: {work?.Text("text").Length} letters, {work?.List("mine").Length} handed in, {work?.List("criteria").Length} rubric rows"); if (at != null) { Shell.Go(Pages.Today); Shell.Show(at); await Picture("work", 2500); Shell.Show(null); }
        WebWindow.Drive = async js => { Is(await Until(15, async () => (await js("location.pathname")).Contains("submit") || (await js("document.readyState")) == "complete"), "handing in opens the school's page: " + await js("location.pathname")); await Task.Delay(400); WebWindow.Shut(); }; await Pages.Follow(work!.Text("submit"), "Hand in").WaitAsync(TimeSpan.FromSeconds(40)); WebWindow.Drive = null;
        await Lab("set?down=on"); var off = await Engine.Ask("school.page", ("kind", "materials"), ("course", id), ("force", true)); Is(off.Has("page") && off.Flag("signedOut") == false && off.Has("problem"), "offline: what was read stays, and it says " + off.Text("problem")); await Lab("set?down=off");
        await Shell.Act("school.signout"); Is(!Shell.School!.Flag("signedIn"), "signed out"); await Picture("signedout"); Is((await Engine.Ask("courses")).List("courses").Length == all.Length, "everything read is still here");
        if (OperatingSystem.IsWindows()) Is(await Until(15, () => Task.FromResult(!Directory.Exists(Path.Combine(Engine.Root, "Web", Guid.Parse(session).ToString("N"))))), "the sign-in's folder is gone");
    }
}
