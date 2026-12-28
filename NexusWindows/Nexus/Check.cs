using Avalonia;
using Avalonia.Media.Imaging;
using Avalonia.Threading;
namespace Nexus;

/// <summary>The program tests itself where it runs: what the unit tests of the core cannot reach (the library, Windows' own safe, the bridge, reminders). `Nexus --check --home folder`; run by CI and by hand.</summary>
static class Check
{
    static int bad; static void Is(bool ok, string what) { Console.WriteLine((ok ? "ok    " : "FAILS ") + what); if (!ok) bad++; }
    public static async Task<int> Run()
    {
        Engine.StoppedAt ??= 1794939600; await Engine.Begin(); Task<J> Ask(string w, params (string, object?)[] m) => Engine.Ask(w, m); async Task<bool> No(string w, params (string, object?)[] m) { try { await Engine.Ask(w, m); return false; } catch (Refused) { return true; } }
        async Task<string[]> Titles() => (await Ask("tasks")).List("sections").SelectMany(s => s.List("items")).Select(w => w.Text("title")).ToArray();
        await Ask("account.sample"); var t = await Ask("today"); Is(t.Text("title") == "Tuesday" && t.Obj("line")!.List("stops").Any(s => s.Flag("now")), "the engine answers: a Tuesday, in a lesson"); Is((await Titles()).Length > 5, "the sample student has work");
        await Ask("capture", ("text", "Größe 日本語 👩‍🔬 friday 4pm !high")); Is((await Titles()).Any(x => x.Contains("Größe 日本語 👩‍🔬")), "words in every script come back as they were");
        var zone = (await Ask("settings")).Text("zone"); Is(zone.Contains('/'), "a time zone with a name: " + zone); Is(await No("nothing"), "an unknown question is refused, not fatal");
        var many = await Task.WhenAll(Enumerable.Range(0, 24).Select(i => Ask(i % 2 == 0 ? "today" : "courses"))); Is(many.All(x => x.Flag("ok")), "asked from many threads at once");
        Host.Ask("secret.set", "a", "quiet words"u8); Is(Host.Ask("secret.get", "a", default) is { } b && b.AsSpan().SequenceEqual("quiet words"u8), "a secret comes back"); Is(Host.Ask("secret.get", "b", default) == null, "one that is not there is not there");
        var files = Directory.GetFiles(Path.Combine(Engine.Root, "Secrets")); if (OperatingSystem.IsWindows()) Is(files.All(f => File.ReadAllBytes(f).AsSpan().IndexOf("quiet words"u8) < 0), "Windows sealed it"); File.Copy(files[0], Path.Combine(Path.GetDirectoryName(files[0])!, Convert.ToHexString(System.Security.Cryptography.SHA256.HashData("b"u8))[..32].ToLowerInvariant()), true); var fooled = false; try { fooled = Host.Ask("secret.get", "b", default) != null; } catch (InvalidOperationException) { } if (OperatingSystem.IsWindows()) Is(!fooled, "a secret does not open under another name"); Host.Ask("secret.drop", "a", default); Host.Ask("secret.drop", "b", default);
        var at = Path.Combine(Engine.Root, "t é.nexusbackup"); await Ask("backup", ("path", at), ("password", "a long one")); await Ask("account.local", ("name", "Second")); Is((await Titles()).Length == 0, "a second account knows nothing of the first"); Is(await No("restore", ("path", at), ("password", "wrong")), "a wrong password opens nothing"); await Ask("restore", ("path", at), ("password", "a long one")); Is((await Titles()).Any(x => x.Contains("Größe")), "a backup gives everything back"); File.Delete(at);
        // The bridge as the browser speaks to it, in a process of its own.
        async Task<J?> Say(string from, string m) { using var p = System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(Environment.ProcessPath!, OperatingSystem.IsWindows() || !Environment.ProcessPath!.EndsWith("dotnet") ? [from, "--home", Engine.Root] : [typeof(Check).Assembly.Location, from, "--home", Engine.Root]) { RedirectStandardInput = true, RedirectStandardOutput = true, UseShellExecute = false })!; var d = System.Text.Encoding.UTF8.GetBytes(m); var i = p.StandardInput.BaseStream; try { i.Write(BitConverter.GetBytes(d.Length)); i.Write(d); i.Close(); } catch (IOException) { } var o = new MemoryStream(); await p.StandardOutput.BaseStream.CopyToAsync(o); await p.WaitForExitAsync(); var a = o.ToArray(); return a.Length < 5 || BitConverter.ToInt32(a) != a.Length - 4 ? null : J.Parse(a.AsMemory(4)); }
        var r = await Say(Bridge.Origin, "{\"type\":\"ping\"}"); Is(r != null, "the browser is answered: " + (r?.ToString() is { } s ? s[..Math.Min(90, s.Length)] : "nothing")); Is(await Say("chrome-extension://aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/", "{\"type\":\"ping\"}") == null, "another extension is not");
        await Ask("account.local", ("name", "School")); var sent = await Say(Bridge.Origin, """{"type":"import","payload":{"format":"nexusdesk-import","formatVersion":1,"parserVersion":"1.2","complete":false,"warnings":[],"courses":[{"id":"7100","name":"World History","section":"HIST1-S1-A","complete":false,"scannedAt":"2026-11-17T12:00:00Z","warnings":[]}],"assignments":[{"schoologyId":"8000001","title":"Map quiz ü","courseName":"World History","due":"DAYT13:30","url":"https://school.schoology.com/assignment/8000001","resources":[],"kind":"assignment","courseId":"7100","host":"school.schoology.com","checkedAt":"2026-11-17T12:00:00Z"}]}}""".Replace("DAY", DateTime.Now.AddDays(1).ToString("yyyy-MM-dd")));      // the importer goes by the real clock: work long past is filed away
        Is(sent?.Flag("ok") == true, "the extension hands over schoolwork"); await Ask("inbox"); await Ask("inbox"); Is((await Titles()).Count(x => x == "Map quiz ü") == 1, "and it arrives once");
        Is(Editors.Minute("4") == 960 && Editors.Minute("4pm") == 960 && Editors.Minute("16:30") == 990 && Editors.Minute("8:05 am") == 485 && Editors.Minute("12am") == 0 && Editors.Minute("x") == null && Editors.Minute("25") == null, "times as people type them");
        if (OperatingSystem.IsWindows())
        {
            unsafe { try { using var f = new Film(Path.Combine(AppContext.BaseDirectory, "Art", "hanami.mp4")); var d = new byte[f.Width * f.Height * 4]; var n = 0; fixed (byte* p = d) { while (f.Next(p, f.Width * 4)) n++; f.Again(); Is(f.Width == 800 && n == 60 && f.Next(p, f.Width * 4), $"Windows plays the artwork: {n} frames of {f.Width}×{f.Height}"); } } catch (Exception e) { Is(false, "Windows plays the artwork: " + e.Message); } }
            System_.Settle(); using (var k = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Google\Chrome\NativeMessagingHosts\" + Bridge.Name)) Is(k?.GetValue("") is string m && File.Exists(m), "Chrome is told where the bridge is");
            await Ask("account.sample"); await Ask("setting", ("key", "notifications"), ("value", true)); await Reminders.Plan();
#if WINDOWS
            Console.WriteLine($"note  reminders waiting in Windows: {Reminders.Waiting()} of {(await Ask("reminders")).List("reminders").Length} (all lie in the past or future of the stopped clock)");
#endif
            System_.Leave(); Is(Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\Classes\nexus") == null, "and leaves nothing behind in the registry");
        }
        Console.WriteLine(bad == 0 ? "ALL OK" : $"{bad} FAILED"); return bad == 0 ? 0 : 1;
    }
}
/// <summary>Takes a picture of every page, for looking at (`--pictures folder`).</summary>
static class Pictures
{
    public static async Task Take(string to)
    {
        Directory.CreateDirectory(to); var h = Shell.Here!; h.Width = 1180; h.Height = 780; var only = Environment.GetEnvironmentVariable("NEXUS_ONLY")?.Split(',');
        async Task One(string name, int wait = 500) { await Task.Delay(wait); if (only != null && !only.Contains(name)) return; var s = new PixelSize((int)h.Bounds.Width, (int)h.Bounds.Height); using var b = new RenderTargetBitmap(s, new Vector(96, 96)); b.Render(h); b.Save(Path.Combine(to, name + ".png")); }
        async Task On(string name, Page p) { Shell.Shown = null; Shell.Go(p); await One(name); }
        if (Shell.Account == null) { await One("welcome"); App.Quit(); return; }
        await On("today", Pages.Today); var id = (await Engine.Ask("tasks")).List("sections").SelectMany(s => s.List("items")).First(w => w.Text("title").StartsWith("Cell")).Text("ref"); await On("tasks", Pages.Tasks); Shell.Show(id); await One("work"); await On("calendar", Pages.Calendar); await On("courses", Pages.Courses); await On("course", Pages.Course((await Engine.Ask("courses")).List("courses")[0].Text("id"))); await On("settings", Pages.Settings); await On("devices", Pages.Devices); await On("appearance", Pages.Appearance);
        _ = Editors.Add("Print poem friday 4pm !high"); await One("add", 900); Shell.Close_(); _ = Editors.Event(null, "Choir", Shell.Today, 960); await One("event", 700); Shell.Close_(); _ = Editors.Tune(); await One("adjust"); Shell.Close_(); _ = Editors.Course((await Engine.Ask("courses")).List("courses")[0]); await One("coursecard", 700); Shell.Close_(); _ = Editors.Zone(); await One("zone", 700); Shell.Close_(); foreach (var (t, n) in new[] { ("neon-alley", "neon"), ("brutalist", "brutalist"), ("nexus-light", "light"), ("nexus-dark", "dark") }) { await Shell.Act("wear", ("theme", t), ("dress", true)); h.Clear(); await On(n, Pages.Today); }
        h.Width = 800; await On("narrow", Pages.Today); h.Width = 1010; await On("resized", Pages.Today); var w = h.Bounds.Width; Console.WriteLine($"laid out for {w}"); App.Quit();
    }
}
