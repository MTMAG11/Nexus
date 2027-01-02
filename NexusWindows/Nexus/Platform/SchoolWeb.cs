using System.Text.Json;
using System.Text.Json.Nodes;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Platform;
using Avalonia.Threading;
namespace Nexus;

/// <summary>Why a question to Schoology ended: login, offline, stopped, failed.</summary>
sealed class Ended(string why, string words = "") : Exception(why) { public string Why => why; public string Words => words; }

/// <summary>Schoology in a web session of the account's own. The student signs in on the school's page; the web view that Windows has (WebView2) keeps the cookies in a folder that belongs to this one
/// sign-in. Nexus does not read them, does not pass itself off as another browser, and hands them to nobody.</summary>
static class SchoolWeb
{
    const string Lab = "lab.schoology.com";          // an invented school on the computer that runs the tests (NexusMobile/lab/server.py), only where the program is started with --lab
    public static bool Testing => App.Args.Contains("--lab"); public static event Action? News;
    public static bool IsLab(string host) => Testing && host == Lab; public const string LabAt = "http://127.0.0.1:8765";
    public static string Base(string host) => IsLab(host) ? LabAt : "https://" + host;
    public static string Real(string url) => Uri.TryCreate(url, UriKind.Absolute, out var u) && IsLab(u.Host) ? LabAt + u.PathAndQuery : url;
    public static bool IsSchool(Uri? u) => u != null && (u.Scheme == "https" && u.Host.EndsWith(".schoology.com", StringComparison.OrdinalIgnoreCase) || Testing && u.ToString().StartsWith(LabAt + "/"));
    public static string Host(Uri u) => Testing && u.ToString().StartsWith(LabAt + "/") ? Lab : u.Host.ToLowerInvariant();
    /// <summary>A document the school keeps with Google: the session that signed in has the school's Google account.</summary>
    public static bool IsSchoolsGoogle(Uri u) => u.Scheme == "https" && u.Host.ToLowerInvariant() is "docs.google.com" or "drive.google.com" or "sites.google.com" or "forms.gle";
    public static bool IsSigningIn(Uri u) => u.AbsolutePath.StartsWith("/login") || u.AbsolutePath.StartsWith("/register");

    // MARK: Sessions

    static string Folder(string session) => Path.Combine(Engine.Root, "Web", Guid.Parse(session).ToString("N"));
    /// <summary>Windows 11 has the web view; an older Windows may lack it, and then the student is told, with the other ways in.</summary>
    public static bool Here { get { if (!OperatingSystem.IsWindows()) return true; try { return WebViewAdapterInfo.GetAdapterInfo(WebViewAdapterType.WebView2).IsInstalled; } catch (Exception) { return false; } } }
    public static NativeWebView View(string session)
    {
        var w = new NativeWebView(); w.EnvironmentRequested += (_, e) =>
        {
            if (e is WindowsWebView2EnvironmentRequestedEventArgs a) { Directory.CreateDirectory(Folder(session)); a.UserDataFolder = Folder(session); a.AdditionalBrowserArguments = "--disable-features=CalculateNativeWinOcclusion"; }        // a page that reads is never in sight, and is not to be slowed down for it
            else if (e is AppleWKWebViewEnvironmentRequestedEventArgs m) m.DataStoreIdentifier = Guid.Parse(session);
        }; return w;
    }
    /// <summary>Removes the cookies and everything else the session kept. Windows lets go of the files a moment after the last page closes; what is still held is removed at the next start.</summary>
    public static async Task Forget(string session)
    {
        await Dispatcher.UIThread.InvokeAsync(() => Stop(session)); var at = Folder(session); if (!Directory.Exists(at)) return; try { File.WriteAllText(at + ".gone", ""); } catch (IOException) { }
        for (var i = 0; i < 20; i++) { try { Directory.Delete(at, true); File.Delete(at + ".gone"); return; } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { await Task.Delay(500); } }
    }
    public static void Sweep() { try { foreach (var f in Directory.Exists(Path.Combine(Engine.Root, "Web")) ? Directory.GetFiles(Path.Combine(Engine.Root, "Web"), "*.gone") : []) try { var d = f[..^5]; if (Directory.Exists(d)) Directory.Delete(d, true); File.Delete(f); } catch (Exception e) when (e is IOException or UnauthorizedAccessException) { } } catch (IOException) { } }

    // MARK: What the core asks. Each is called from a thread that may wait.

    static readonly List<Reader> open = []; static Reader? desk; static CancellationTokenSource? rest;
    static JsonObject Failure(Exception e) => e switch { Ended x => new() { ["problem"] = x.Why, ["text"] = x.Words }, TimeoutException => new() { ["problem"] = "failed", ["text"] = "Schoology took too long to answer." }, _ => new() { ["problem"] = "failed", ["text"] = "Schoology did not answer." } };
    static byte[] Bytes(string s) => System.Text.Encoding.UTF8.GetBytes(s);

    /// <summary>A whole reading, in a page that is never shown.</summary>
    public static byte[] Run(string session, string host, byte[] data)
    {
        var args = (JsonObject)JsonNode.Parse(data)!; var seconds = (int?)args["seconds"] ?? 120;
        try
        {
            return Bytes(Dispatcher.UIThread.InvokeAsync(async () =>
            {
                var r = new Reader(session, host, t => _ = Task.Run(async () => { try { await Engine.Ask("school.part", ("session", session), ("reading", t)); Dispatcher.UIThread.Post(() => News?.Invoke()); } catch (Refused) { } })); open.Add(r);
                try { return await Work().WaitAsync(TimeSpan.FromSeconds(seconds + (seconds < 30 ? 6 : 60))); } finally { open.Remove(r); r.Close(); }
                async Task<string> Work() { await r.Arrive(); return await r.Script("reader", args); }
            }).GetAwaiter().GetResult());
        }
        catch (Exception e) { if (Testing) Console.WriteLine("run: " + e); return Bytes(Failure(e).ToJsonString()); }
    }
    /// <summary>One page. The page that asks stays ready for the next question for a while.</summary>
    public static byte[] Page(string session, string host, byte[] data)
    {
        string text = "";
        foreach (var again in new[] { false, true })
        {
            string? why;
            try
            {
                text = Dispatcher.UIThread.InvokeAsync(async () =>
                {
                    if (desk is not { } r || r.Session != session || r.Host != host) { LeaveDesk(); r = desk = new Reader(session, host); open.Add(r); }
                    rest?.Cancel(); var t = (rest = new()).Token; _ = Task.Delay(120_000, t).ContinueWith(_ => Dispatcher.UIThread.Post(() => { if (!t.IsCancellationRequested) LeaveDesk(); }), TaskContinuationOptions.OnlyOnRanToCompletion);
                    async Task<string> Work() { await r.Arrive(); return await r.Script("page", (JsonObject)JsonNode.Parse(data)!); } return await Work().WaitAsync(TimeSpan.FromSeconds(50));
                }).GetAwaiter().GetResult(); why = J.Parse(text).Maybe("problem");
            }
            catch (Exception e) { var f = Failure(e); text = f.ToJsonString(); why = (string?)f["problem"]; }
            if (why is not ("login" or "failed")) break; Dispatcher.UIThread.InvokeAsync(LeaveDesk).GetAwaiter().GetResult();                  // the session may only have moved on: asked once more from the start
        }
        return Bytes(text);
    }
    static void LeaveDesk() { if (desk is { } d) { open.Remove(d); d.Close(); } desk = null; rest?.Cancel(); }
    public static void Stop(string? session = null) { foreach (var r in open.ToArray()) if (session == null || r.Session == session) { if (r == desk) LeaveDesk(); else r.End(new Ended("stopped")); } }
    public static void RefuseGrades() { foreach (var r in open) r.RefuseGrades(); }

    /// <summary>What a script answered: one system gives the text, another the text written as JSON.</summary>
    public static string Plain(string? r) { r ??= ""; if (r.StartsWith('"') && r.EndsWith('"') && r.Length > 1) try { using var d = JsonDocument.Parse(r); return d.RootElement.GetString() ?? ""; } catch (JsonException) { } return r; }
    public static string Source(string name) => File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "Extension", "src", name is "parser" or "scanner" or "shared" ? "" : "core", name + ".js"));
}

/// <summary>A page that is never shown. It first opens the school's own first page, so that a sign-in service that knows the student lets them in as it would in any browser. Then the readers run in a plain
/// text page of the same address: the school's scripts cannot see them there, and they can ask the school for what the student may open, and for nothing else.</summary>
sealed class Reader
{
    public readonly string Session, Host; readonly string at; readonly Action<string>? part; readonly NativeWebView web; readonly Dictionary<string, TaskCompletionSource<string>> waiting = []; bool ready, loading, failed; long moved; Ended? trouble;
    static Window? nest; static readonly Panel room = new();
    static long Now => Environment.TickCount64;

    public Reader(string session, string host, Action<string>? part = null)
    {
        Session = session; Host = host; at = SchoolWeb.Base(host); this.part = part; web = SchoolWeb.View(session); web.Width = 1200; web.Height = 900;
        web.NavigationStarted += (_, e) => { if (e.Request is { } u && u.Scheme is not ("https" or "about" or "data") && !SchoolWeb.IsLab(host)) { e.Cancel = true; return; } loading = true; failed = false; moved = Now; };
        web.NavigationCompleted += (_, e) => { loading = false; failed = !e.IsSuccess; moved = Now; };
        web.NewWindowRequested += (_, e) => e.Handled = true; web.WebMessageReceived += (_, e) => Hear(e.Body ?? ""); web.ProcessTerminated += (_, _) => End(new Ended("failed", "The page stopped. Try again."));
        // A window of its own, far outside every screen: a page needs one to live in.
        if (nest == null) { nest = new Window { Width = 1200, Height = 900, WindowDecorations = WindowDecorations.None, ShowInTaskbar = false, ShowActivated = false, CanResize = false, Opacity = 0, IsHitTestVisible = false, Focusable = false, WindowStartupLocation = WindowStartupLocation.Manual, Position = new PixelPoint(-30000, -30000), Content = room, Title = "Nexus" }; nest.Show(); nest.Position = new PixelPoint(-30000, -30000); }
        room.Children.Add(web);
    }
    async Task<string> Js(string s) => SchoolWeb.Plain(await web.InvokeScript(s));
    async Task<string> Ask(string s) { try { return await Js(s).WaitAsync(TimeSpan.FromSeconds(4)); } catch (Exception e) when (e is not Ended) { return ""; } }
    /// <summary>Only the readers' own page is heard. The school's page, which stood here before, could speak as well.</summary>
    void Hear(string t)
    {
        if (!ready) return; J o; try { o = J.Parse(t); } catch (JsonException) { return; }
        if (o.Maybe("part") is { } p) part?.Invoke(p); else if (waiting.Remove(o.Text("id"), out var w)) { if (o.Maybe("text") is { } x) w.TrySetResult(x); else { if (SchoolWeb.Testing) Console.WriteLine("reader: " + o.Text("error")); w.TrySetException(new Ended(o.Flag("net") ? "offline" : "failed", "Schoology did not answer.")); } }
    }
    public async Task Arrive()
    {
        if (trouble != null) throw trouble; if (ready) return; loading = true; moved = Now; web.Navigate(new Uri(at + "/home")); var until = Now + 30_000;
        while (true)
        {
            if (trouble != null) throw trouble; var still = Now - moved;
            if (!loading && failed && still > 2500) throw new Ended("offline");
            if (!loading && !failed && Uri.TryCreate(await Ask("location.href"), UriKind.Absolute, out var u) && SchoolWeb.IsSchool(u) && SchoolWeb.Host(u) == Host && !SchoolWeb.IsSigningIn(u)) break;
            // A school that signs in elsewhere may pass through several pages by itself, each of which looks finished for a moment: only one that stays, or asks for something, means nobody is signed in.
            if (Now > until || !loading && !failed && still > 4000) throw new Ended("login");
            if (!loading && !failed && still > 1000 && await Ask("String([...document.querySelectorAll('input')].some((i) => !['hidden','submit','button'].includes(i.type) && i.offsetParent))") == "true") throw new Ended("login");
            await Task.Delay(150);
        }
        web.Navigate(new Uri(at + "/robots.txt")); loading = true; moved = Now; until = Now + 15_000; while (await Ask("location.pathname + ' ' + document.contentType + ' ' + document.readyState") != "/robots.txt text/plain complete") { if (trouble != null) throw trouble; if (Now > until) throw new Ended(failed ? "offline" : "failed", "Schoology did not answer."); await Task.Delay(100); }
        foreach (var f in new[] { "util", "grades", "gpa", "gradebook", "report", "scope", "assignments", "parser", "scanner", "shared" }) await Js(SchoolWeb.Source(f) + "\n;0"); await Js(Read("course") + "\n;0"); ready = true;
    }
    static string Read(string name) => File.ReadAllText(Path.Combine(AppContext.BaseDirectory, "Readers", name + ".js"));
    /// <summary>Runs reader.js or page.js, which answer with JSON. The page whose student is asked for is the school's first page, asked for anew.</summary>
    public async Task<string> Script(string name, JsonObject more)
    {
        var id = Guid.NewGuid().ToString(); var w = new TaskCompletionSource<string>(TaskCreationOptions.RunContinuationsAsynchronously); waiting[id] = w; more["origin"] = "https://" + Host; more["local"] = SchoolWeb.IsLab(Host);
        await Js($$"""
            (() => { (async () => { const back = (o) => { const t = JSON.stringify(o); globalThis.invokeCSharpAction ? invokeCSharpAction(t) : chrome.webview.postMessage(t); }, id = '{{id}}'; try {
              const args = {{more.ToJsonString()}}, webkit = { messageHandlers: { part: { postMessage: (t) => back({ part: t }) } } };
              let document = globalThis.document;
              if ('{{name}}' === 'reader') { const r = await fetch('/home', { credentials: 'same-origin' }); if (/\/login|\/register/.test(new URL(r.url).pathname)) return back({ id, text: '{"problem":"login"}' }); document = new DOMParser().parseFromString(await r.text(), 'text/html'); }
              const text = await (async () => { {{Read(name)}}
              })();
              back({ id, text });
            } catch (e) { back({ id, net: e instanceof TypeError, error: String(e).slice(0, 200) }); } })(); return 0; })()
            """);
        try { return await w.Task; } finally { waiting.Remove(id); }
    }
    public void RefuseGrades() { if (ready) _ = Ask("globalThis.nexusNoGrades = true; 0"); }
    public void End(Ended e) { trouble = e; foreach (var w in waiting.Values.ToArray()) w.TrySetException(e); waiting.Clear(); }
    public void Close() { End(new Ended("stopped")); room.Children.Remove(web); if (room.Children.Count == 0) { nest!.Content = null; nest.Close(); nest = null; } }
}
