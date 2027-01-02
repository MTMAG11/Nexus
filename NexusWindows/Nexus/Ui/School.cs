using System.Text.Json.Nodes;
using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using static Nexus.Ui;
namespace Nexus;

// MARK: A window with the school's own page in it

/// <summary>A page of the school, signed in as this account: for signing in, and for what Nexus leaves to Schoology (handing in, tests, answers). The address stands on top, and nothing of Nexus lies over it.</summary>
sealed class WebWindow : Window
{
    readonly NativeWebView web; readonly TextBlock host = Small(""); readonly ContentControl body = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch }; readonly ProgressBar busy = new() { IsIndeterminate = true, Height = 2, MinHeight = 2, VerticalAlignment = VerticalAlignment.Bottom };
    readonly string start; readonly Action<string, string>? signed; bool asked; static readonly List<WebWindow> all = [];
    WebWindow(string session, string url, string title, Action<string, string>? signed)
    {
        this.signed = signed; start = SchoolWeb.Real(url); Title = title; var h = Shell.Here!; Width = Math.Min(1060, Math.Max(700, h.Bounds.Width - 60)); Height = Math.Max(560, h.Bounds.Height - 40); MinWidth = 420; MinHeight = 420; Background = L.Ground; WindowStartupLocation = WindowStartupLocation.CenterOwner; Icon = h.Icon; L.Dress(Application.Current!);
        web = SchoolWeb.View(session); var bar = Cols("Auto,Auto,*,Auto", Icon(Ic.Back, "Back", () => web.GoBack()), new Border { Child = Ic.Lock.Draw(14, L.Quiet), Margin = new Thickness(8, 0, 6, 0), VerticalAlignment = VerticalAlignment.Center }, host, signed != null ? null : Icon(Ic.Open, "Open in the browser", () => { _ = Browsers.Open(url); Close(); })); bar.Margin = new Thickness(8, 5);
        var top = new Grid { Background = L.Side, Children = { bar, busy } }; var g = new Grid { RowDefinitions = new RowDefinitions("Auto,*"), Children = { top, body } }; Grid.SetRow(body, 1); Content = g; body.Content = web;
        web.NavigationStarted += (_, e) =>
        {
            if (e.Request is not { } u) return; if (u.Scheme is not ("https" or "about" or "blob" or "data") && !(SchoolWeb.Testing && SchoolWeb.IsSchool(u))) { e.Cancel = true; return; }
            // From a page of the school, a link that leads elsewhere opens in the browser. While signing in, every service the school uses may have its turn here.
            if (signed == null && inside is { } from && SchoolWeb.IsSchool(from) && !SchoolWeb.IsSigningIn(from) && !SchoolWeb.IsSchool(u) && !SchoolWeb.IsSchoolsGoogle(u) && u.Scheme == "https" && pressed) { e.Cancel = true; pressed = false; _ = Browsers.Open(u.ToString()); return; }
            busy.IsVisible = true; host.Text = SchoolWeb.IsSchool(u) ? SchoolWeb.Host(u) : u.Host;
        };
        web.NavigationCompleted += async (_, e) =>
        {
            busy.IsVisible = false; if (!e.IsSuccess && inside == null) { await Task.Delay(1500); if (!busy.IsVisible && inside == null) body.Content = Problem("The school’s page did not open", "Check the connection and the school.", "Try again", () => { body.Content = web; web.Navigate(new Uri(start)); }); return; }
            string at; try { at = SchoolWeb.Plain(await web.InvokeScript("location.href")); } catch (Exception) { return; } if (!Uri.TryCreate(at, UriKind.Absolute, out var u)) return; inside = u; host.Text = SchoolWeb.IsSchool(u) ? SchoolWeb.Host(u) : u.Host;
            if (signed == null) { _ = web.InvokeScript("addEventListener('click', (e) => { if (e.isTrusted && e.target.closest && e.target.closest('a[href]')) { const t = 'press'; globalThis.invokeCSharpAction ? invokeCSharpAction(t) : chrome.webview.postMessage(t); } }, true); 0"); return; }
            if (u.Host == "accounts.google.com") { if (SchoolWeb.Plain(await web.InvokeScript("String(document.documentElement.innerText.includes('disallowed_useragent') || location.pathname.includes('/signin/rejected'))")) == "true") body.Content = Problem("Google doesn’t allow signing in here", "It wants its own browser for this account. There are other ways in.", "See other ways in", () => { Close(); Shell.Into(Pages.OtherWays); }); return; }
            // The page names whose it is. Asked only once the school has let someone in.
            if (!asked && SchoolWeb.IsSchool(u) && !SchoolWeb.IsSigningIn(u)) { var id = SchoolWeb.Plain(await web.InvokeScript($"(() => {{ {SchoolWeb.Source("scope")}\n;return String(NexusScope.detectUser(document) || ''); }})()")); if (id.Length > 0 && id.All(char.IsAsciiDigit)) { asked = true; signed(SchoolWeb.Host(u), id); Close(); } }
        };
        web.WebMessageReceived += (_, e) => { if (e.Body == "press") { pressed = true; DispatcherTimer.RunOnce(() => pressed = false, TimeSpan.FromSeconds(2)); } };
        // A sign-in service may open a window of its own, which Windows shows beside this one. Any other new window of a school's page opens here, and what leads elsewhere in the browser.
        web.NewWindowRequested += (_, e) => { if (signed != null || e.Request is not { } u) return; e.Handled = true; if (SchoolWeb.IsSchool(u) || SchoolWeb.IsSchoolsGoogle(u)) web.Navigate(u); else if (u.Scheme == "https") _ = Browsers.Open(u.ToString()); };
        KeyDown += (_, e) => { if (e.Key == Key.Escape) Close(); }; Opened += (_, _) => web.Navigate(new Uri(start)); all.Add(this); Closed += (_, _) => all.Remove(this);
    }
    Uri? inside; bool pressed;
    /// <summary>Tests only: a hand in the page.</summary>
    public static Func<Func<string, Task<string>>, Task>? Drive; public static void Shut() { foreach (var x in all.ToArray()) x.Close(); }
    static Control Problem(string title, string text, string yes, Action go) { var b = Button(yes, go, true); b.HorizontalAlignment = HorizontalAlignment.Center; var d = Down(14, Nothing(title, text), b); d.VerticalAlignment = VerticalAlignment.Center; return d; }
    public static async Task Show(string session, string url, string title, Action<string, string>? signed = null) { Shut(); var w = new WebWindow(session, url, title, signed); if (Drive is { } d) w.Opened += async (_, _) => { await Task.Delay(800); await d(async s => { try { return SchoolWeb.Plain(await w.web.InvokeScript(s)); } catch (Exception) { return ""; } }); }; await w.ShowDialog(Shell.Here!); }
}

static partial class Pages
{
    // MARK: Signing in

    public static readonly Page SignIn = new("signin", SignInPage), OtherWays = new("otherways", OtherWaysPage);
    static J? S => Shell.School; static bool SignedIn => S?.Flag("signedIn") == true;
    /// <summary>The school first, then its own page. Nexus learns only whose account it was.</summary>
    static async Task<Control> SignInPage()
    {
        if (!SchoolWeb.Here) return Short(Down(14, Title("Sign in to Schoology"), Text("This Windows doesn’t have the web view that the sign-in page needs (Microsoft Edge WebView2). Windows 11 comes with it, and Microsoft has it for Windows 10. Until then there are other ways in.", 15, wrap: true), Button("See other ways in", () => Shell.Into(OtherWays), true)), 620);
        var recent = (await Shell.Ask("school.recent")).List("schools"); var find = Field("", "Your school’s name, or its address"); find.MinHeight = 44; find.FontSize = 16 * L.Scale; var list = new StackPanel(); var turn = 0;
        Control Line(J s) { var away = s.Has("elsewhere"); return Row(s.Text("name"), away ? "It uses an address of its own, which Nexus can’t open. The calendar link still brings your due dates." : s.Maybe("place") is { Length: > 0 } p ? p : s.Text("host"), Ic.School, away ? null : () => _ = Open(s)); }
        void Show(IEnumerable<Control> c) { list.Children.Clear(); list.Children.AddRange(c); }
        void Start() => Show([.. recent.Select(Line), Row("Pick it on Schoology’s own page", null, Ic.Open, () => _ = Open(J.Parse("""{"id":"","name":"","host":"app.schoology.com","start":"https://app.schoology.com/login"}"""))), Row("My school signs in with Google", "Other ways in, for when Google says no", Ic.Link, () => Shell.Into(OtherWays))]); Start();
        find.TextChanged += async (_, _) =>
        {
            var mine = ++turn; var t = (find.Text ?? "").Trim(); if (t.Length < 3) { Start(); return; } await Task.Delay(400); if (mine != turn) return;
            try { var f = t.Contains('.') ? [(await Engine.Ask("school.typed", ("text", t))).Obj("school")!] : (await Engine.Ask("school.find", [("text", t), .. SchoolWeb.Testing ? new (string, object?)[] { ("at", SchoolWeb.LabAt) } : []])).List("schools"); if (mine == turn) Show(f.Length > 0 ? f.Select(Line) : [Small("No school by that name. Its address works too, such as yourschool.schoology.com.", wrap: true).At(10, 8)]); }
            catch (Refused e) { if (mine == turn) Show([Text(e.Message, 13, L.Danger, wrap: true).At(10, 8)]); }
        };
        Dispatcher.UIThread.Post(() => find.Focus(), DispatcherPriority.Loaded);
        return Short(Down(0, Title("Sign in to Schoology"), Text("You sign in on your school’s own page. Nexus never sees your password.", 15, L.Quiet, wrap: true).At(4, 0, 0, 14), find, Panel(list).At(0, 14)), 620);
    }
    /// <summary>The same account signs in again: its session is kept, with what the school and its sign-in service remember.</summary>
    public static Task Again() => S?.Maybe("host") is { } h ? Open(J.Parse(new JsonObject { ["id"] = "", ["name"] = "", ["host"] = h, ["start"] = $"https://{h}/" }.ToJsonString()), S.Maybe("session")) : Task.Run(() => Dispatcher.UIThread.Post(() => Shell.Into(SignIn)));
    static async Task Open(J school, string? old = null)
    {
        var session = old ?? Guid.NewGuid().ToString().ToUpperInvariant(); (string Host, string User)? who = null; await WebWindow.Show(session, school.Text("start"), "Sign in to Schoology", (h, u) => who = (h, u));
        if (who is not { } w) { if (old == null) _ = SchoolWeb.Forget(session); return; } var was = S; var same = was?.Maybe("host") == w.Host && was?.Maybe("user") == w.User; var grades = true;
        if (same) grades = was!.Flag("grades");
        else
        {
            var yes = false; var other = was?.Has("user") == true && Shell.Account != null; var g = Switch("Read my grades too", true, v => grades = v);
            await Shell.Question(other ? "That’s a different account" : "You’re signed in", Down(10, other ? Text("What’s here stays as it is. This one opens beside it.", 14, L.Quiet, wrap: true) : null, g), other ? "Open it beside" : "Continue", () => { yes = true; return Task.FromResult(true); }); if (!yes) { if (old == null) _ = SchoolWeb.Forget(session); return; }
        }
        var more = new List<(string, object?)> { ("host", w.Host), ("user", w.User), ("session", session), ("grades", grades) }; if (school.Text("id") != "") { more.Add(("school", JsonNode.Parse(school.ToString()))); more.Add(("name", school.Text("name"))); }
        if (await Shell.Act("school.connect", [.. more]) == null) return; Shell.Go(Today); _ = Shell.ReadSchool();
    }
    /// <summary>Every way to have schoolwork here without signing in on this computer.</summary>
    static Task<Control> OtherWaysPage() => Task.FromResult(Short(Down(0, Title("Other ways in"), Text("Google often refuses its sign-in inside other programs, for your safety. Schools that use it can still be read.", 15, L.Quiet, wrap: true).At(4, 0, 0, 14), Panel(Down(0, Row("With the extension in Chrome or Edge", "Everything, grades too", Ic.Link, () => _ = Local(Browser)), Row("From another device", "It shares what it read, sealed", Ic.Devices, () => _ = Local(Devices)), Row("With your calendar link", "What’s due and when", Ic.Calendar, async () => { if (await Here()) await Editors.Feed(S?.Flag("feed") == true); })))), 620));
    static async Task<bool> Here() => Shell.Account != null || await Shell.Act("account.local") != null;
    static async Task Local(Page p) { if (await Here()) Shell.Into(p); }

    /// <summary>One line where it matters, only when something is wrong or happening.</summary>
    static Control? SchoolStrip()
    {
        if (S is not { } s) return null; var gone = s.Flag("signedOut");
        if (s.Flag("reading")) return Across(10, new ProgressBar { IsIndeterminate = true, Width = 90, MinWidth = 60, VerticalAlignment = VerticalAlignment.Center }, Text("Reading Schoology…", 14, L.Quiet)).At(4, 0, 0, 12);
        return s.Has("problem") ? Panel(Row(s.Text("problem"), s.Maybe("problemText"), gone ? Ic.Person : Ic.Repeat, end: Button(gone ? "Sign in" : "Try again", () => _ = gone ? Again() : Shell.ReadSchool(), gone))).At(0, 0, 0, 14) : null;
    }

    // MARK: Schoology's pages

    /// <summary>Schoology's pages and the school's Google documents open signed in, in a window of Nexus; everything else in the browser.</summary>
    public static async Task Follow(string url, string title)
    {
        if (Shell.Account?.Text("kind") == "sample") { Shell.Say("This is the sample student. With your own account, this opens in Schoology."); return; }
        if (SignedIn && S?.Maybe("session") is { } s && SchoolWeb.Here && Uri.TryCreate(url, UriKind.Absolute, out var u) && (SchoolWeb.IsSchool(u) || SchoolWeb.IsSchoolsGoogle(u))) { await WebWindow.Show(s, url, title); Shell.Visited(); } else await Browsers.Open(url);
    }
    static void Go(string url, string title) => _ = Follow(url, title);
    static void Material(J m, string course)
    {
        string url = m.Text("url"), title = m.Text("title"), kind = m.Text("kind"); if (kind == "folder" && m.Maybe("folder") is { } f) Shell.Into(Folder(course, f, title)); else if (kind == "discussion" && SignedIn) Shell.Into(Talk(url, title));
        else if (url.Contains("/materials/link/view/") && SignedIn) _ = Led(); else Go(url, title);
        async Task Led() { string? to = null; try { to = (await Engine.Ask("school.page", ("kind", "target"), ("url", url))).Obj("page")?.Maybe("url"); } catch (Refused) { } await Follow(to?.StartsWith("http") == true ? to : url, title); }
    }

    // MARK: One page, read

    /// <summary>What a page said last and what it says now: the last reading at once, and the page built again when a new one has come.</summary>
    sealed class Live { public J? Answer; public bool Loading; public long Asked; public List<J> Older = []; public string? More; public J? Page => Answer?.Obj("page"); public J[] Items => [.. Page?.List("items") ?? [], .. Older]; public string? Url => Answer?.Maybe("url"); }
    static readonly Dictionary<string, Live> live = [];
    static async Task<Live> Read(string kind, params (string Key, object? Value)[] a)
    {
        var key = $"{Shell.Account?.Text("id")} {kind} {string.Join(" ", a.Select(x => x.Key + "=" + x.Value))}"; if (!live.TryGetValue(key, out var v)) live[key] = v = new();
        try { var r = await Engine.Ask("school.page", [("kind", kind), ("kept", true), .. a]); if (r.Has("page") || v.Answer == null) v.Answer = v.Answer is { } was && was.Has("problem") && r.Text("read") == was.Text("read") ? was : r; } catch (Refused) { }
        if (SignedIn && !v.Loading && Environment.TickCount64 - v.Asked > 300_000) Fetch(v, kind, false, a); return v;
    }
    static async void Fetch(Live v, string kind, bool force, params (string Key, object? Value)[] a)
    {
        v.Loading = true; v.Asked = Environment.TickCount64; try { v.Answer = await Engine.Ask("school.page", [("kind", kind), ("force", force), .. a]); v.Older = []; v.More = v.Page?.Maybe("more") is { Length: > 0 } m ? m : null; } catch (Refused) { } finally { v.Loading = false; } if (Shell.Here is { } h) await h.Live_();
    }
    static async void Older(Live v, string kind)
    {
        if (v.More is not { } u) return; v.More = null; v.Loading = true; try { var r = await Engine.Ask("school.page", ("kind", kind), ("url", u)); var had = v.Items.Select(x => x.Text("id")).ToHashSet(); v.Older.AddRange((r.Obj("page")?.List("items") ?? []).Where(x => !had.Contains(x.Text("id")))); v.More = r.Obj("page")?.Maybe("more") is { Length: > 0 } m && m != u ? m : null; } catch (Refused e) { Shell.Say(e.Message, bad: true); } finally { v.Loading = false; } if (Shell.Here is { } h) await h.Live_();
    }
    /// <summary>Under a page that is read: that it loads, or why it could not.</summary>
    static Control? State(Live v, string kind, params (string Key, object? Value)[] a)
    {
        if (v.Answer is { } r && r.Has("problem") && !v.Loading) return Panel(Row(r.Text("problem"), v.Page != null && r.Has("read") ? r.Text("read") : r.Maybe("problemText"), Ic.Repeat, end: Button(r.Flag("signedOut") ? "Sign in" : "Try again", () => { if (r.Flag("signedOut")) _ = Again(); else { Fetch(v, kind, true, a); _ = Shell.Here!.Render(); } }))).At(0, 8);
        return v.Page == null && (v.Loading || SignedIn) ? new ProgressBar { IsIndeterminate = true, Width = 160, HorizontalAlignment = HorizontalAlignment.Center }.At(0, 48) : null;
    }
    /// <summary>Rows in two columns where there is room for both, read down the first and then down the second.</summary>
    static Control Halves(IReadOnlyList<Control> rows, bool room) { if (!room || rows.Count < 6) return Down(0, [.. rows]); var n = (rows.Count + 1) / 2; return Cols("*,16,*", Down(0, [.. rows.Take(n)]), null, Down(0, [.. rows.Skip(n)])); }
    static Control? Unread(Live v, string title) => v.Page?.Int("unread") is > 0 and var k && v.Url is { } u ? Button($"{k} more on Schoology", () => Go(u, title), icon: Ic.Open).At(0, 12) : null;
    static Control? Earlier(Live v, string kind) => v.More == null ? null : Button("Show earlier", () => Older(v, kind)).At(0, 12);

    static Control MaterialRow(J m, string course)
    {
        if (m.Obj("row") is { } row) return Work(row, false); var kind = m.Text("kind"); var shut = m.Flag("locked"); var icon = kind switch { "folder" => Ic.Folder, "link" => Ic.Link, "discussion" => Ic.Talk, "assignment" or "test" or "assessment" => Ic.Tasks, _ => Ic.File };
        var sub = string.Join(" · ", new[] { shut ? "Locked" : "", m.Text("note"), m.Text("about") }.Where(x => !string.IsNullOrWhiteSpace(x))); var line = Row(m.Text("title"), sub, icon, shut ? null : () => Material(m, course), m.Flag("done") ? Ic.Check.Draw(16, L.Positive) : kind == "folder" ? Ic.Next.Draw(15, L.Quiet) : null, null); if (kind == "folder" && m.Has("color")) { line = Row(m.Text("title"), sub, icon, shut ? null : () => Material(m, course), Ic.Next.Draw(15, L.Quiet), null, Look.Brush(m.Text("color"))); }
        var files = m.List("files"); return files.Length == 0 || kind == "file" && files.Length == 1 ? line : Down(0, line, Down(0, files.Select(File).ToArray()).At(28, 0, 0, 0));
    }
    /// <summary>The head of a page that belongs to a course: its picture, low, with the way back to it over the title.</summary>
    static Control Banner(J? c, string title, Control? end)
    {
        if (c == null) return Title(title, null, end); var w = Brushes.White; var g = new Grid { Height = 116 }; g.Children.Add(new Art(c.Obj("cover") ?? c, moves: false)); g.Children.Add(new Border { Background = Down_(.25, .76) });
        var line = Cols("*,Auto", Down(2, new Tap(L, Text(c.Text("name"), 13, w, FontWeight.Medium), () => Shell.Into(Course(c.Text("id"))), c.Text("name")) { HorizontalAlignment = HorizontalAlignment.Left, Padding = new Thickness(4, 1), Margin = new Thickness(-4, 0, 0, 0) }, Text(title, 24, w, head: true, lines: 1).Role()), end).At(20, 0, 16, 14); line.VerticalAlignment = VerticalAlignment.Bottom; g.Children.Add(line);
        return Panel(new Border { CornerRadius = L.Corner, ClipToBounds = true, Child = Down(0, g, new Border { Height = 3, Background = Look.Brush(c.Text("ink")) }) }, new Thickness(0)).At(0, 4, 0, 0);
    }
    public static Page Folder(string course, string folder, string title) => new($"folder {course} {folder}", async () =>
    {
        var v = await Read("materials", ("course", course), ("folder", folder)); var c = (await Shell.Ask("course", ("id", course))).Obj("course");
        var list = Down(0, v.Items.Length > 0 ? Panel(Down(0, v.Items.Select(m => MaterialRow(m, course)).ToArray())) : v.Page != null ? Nothing("This folder is empty") : null, State(v, "materials", ("course", course), ("folder", folder)), Unread(v, title)); var soon = c?.List("soon") ?? [];
        return Down(0, Banner(c, title, v.Url is { } u ? Icon(Ic.Open, "Open in Schoology", () => Go(u, title), Brushes.White) : null), Room >= 760 && soon.Length > 0 ? Cols("1.78*,32,*", list.At(0, 14, 0, 0), null, Down(0, Head("To do"), Works(soon, false))) : list.At(0, 14, 0, 0));
    });

    // MARK: What people wrote

    static Control Face(string name) { var p = name.Split(' ', StringSplitOptions.RemoveEmptyEntries); return new Border { Width = 34, Height = 34, CornerRadius = new CornerRadius(17), Background = L.Raised, VerticalAlignment = VerticalAlignment.Top, Child = Text((p.FirstOrDefault()?[..1] ?? "") + (p.Length > 1 ? p[^1][..1] : ""), 12, L.Quiet, FontWeight.SemiBold).Centre(true) }; }
    static readonly HashSet<string> unfolded = []; static readonly Dictionary<string, J> whole = [];
    static Control Said(string t) { var b = new SelectableTextBlock { Text = t, TextWrapping = TextWrapping.Wrap, FontFamily = L.Font, FontSize = 14 * L.Scale, Foreground = L.Ink, LineHeight = 21 * L.Scale }; var links = System.Text.RegularExpressions.Regex.Matches(t, "https?://[^\\s<>\"”’)]+").Select(m => m.Value.TrimEnd('.', ',', ';', ':', '!', '?')).Distinct().Take(6).ToArray(); return links.Length == 0 ? b : Down(4, [b, .. links.Select(u => (Control)Row(Cut(u), null, Ic.Link, () => Go(u, "Link")))]); }
    static Control Post(J p)
    {
        var id = p.Text("id") + p.Text("url"); var w = whole.GetValueOrDefault(id); var t = w?.Text("text") ?? p.Text("text"); var open = unfolded.Contains(id); var cut = !open && (t.Length > 700 || p.Has("whole")); if (cut && t.Length > 700) t = t[..700].TrimEnd() + "…";
        async Task All() { unfolded.Add(id); if (p.Maybe("whole") is { } u && w == null) try { var r = await Engine.Ask("school.page", ("kind", "whole"), ("url", u)); if (r.Obj("page") is { } page) whole[id] = page; else Shell.Say(r.Text("problem", "Schoology did not answer."), bad: true); } catch (Refused e) { Shell.Say(e.Message, bad: true); } await Shell.Here!.Render(); }
        var rest = new List<string>(); if (p.Flag("poll")) rest.Add("A poll"); if (p.Int("pictures") is > 0 and var n) rest.Add(n == 1 ? "1 picture" : $"{n} pictures"); if (p.Int("comments") is > 0 and var c) rest.Add(c == 1 ? "1 comment" : $"{c} comments"); var files = p.List("files").Concat(w?.List("links") ?? []).ToArray();
        return Panel(Cols("Auto,*", Face(p.Text("who")), Down(6, Down(1, Text(p.Text("who"), 14, null, FontWeight.SemiBold), Small(string.Join(" · ", new[] { p.Text("place"), p.Text("when") }.Where(x => x != "")))), t != "" ? Said(t) : null, cut ? Button("Show all", () => _ = All()) : null, files.Length > 0 ? Down(0, files.Select(File).ToArray()).At(-10, 0) : null, rest.Count > 0 && p.Maybe("url") is { } u ? Button(string.Join(" · ", rest) + " on Schoology", () => Go(u, "Update"), icon: Ic.Open) : null).At(12, 0, 0, 0)), new Thickness(16, 14)).At(0, 0, 0, 12);
    }
    static Control Posts(Live v, string kind, string none, params (string, object?)[] a) => Down(0, [State(v, kind, a), v.Page != null && v.Items.Length == 0 && !v.Loading ? Nothing(none) : null, .. v.Items.Select(Post), Earlier(v, kind)]);
    static Control TalkList(J[] all) => Panel(Down(0, all.Select(t => (Control)Down(3, Across(8, Text(t.Text("who"), 13, null, FontWeight.SemiBold), t.Flag("admin") ? Small("Teacher", L.Accent) : null, Small(t.Text("when"))), Said(t.Text("text")), Down(0, t.List("files").Select(File).ToArray()).At(-10, 0)).At(10 + 20 * Math.Clamp(t.Int("depth"), 0, 4), 8, 10, 8)).ToArray()));
    static Control TalkBody(J d, string url, string title)
    {
        var posts = d.List("posts"); var files = d.List("links").Concat(d.List("files")).ToArray(); return Down(0, string.IsNullOrWhiteSpace(d.Text("text")) && files.Length == 0 ? null : Panel(Down(6, Said(d.Text("text")), Down(0, files.Select(File).ToArray()).At(-10, 0)), new Thickness(16, 12)), posts.Length > 0 ? Head("Posts", posts.Length) : null, posts.Length > 0 ? TalkList(posts) : d.Flag("hidden") ? Small("Others’ posts appear once you have posted.").At(4, 14) : null, Button(d.Flag("canPost") ? "Post or reply" : "Open on Schoology", () => Go(url, title), true, Ic.Open).At(0, 14));
    }
    public static Page Talk(string url, string title) => new("talk " + url, async () => { var v = await Read("discussion", ("url", url)); return Short(Down(0, Title(title), v.Page is { } d ? TalkBody(d, url, title) : null, State(v, "discussion", ("url", url))), 860); });

    // MARK: Inbox

    static string box = "feed"; public static readonly Page Inbox = new("inbox", InboxPage); public static bool HasInbox => SignedIn;
    static async Task<Control> InboxPage()
    {
        var v = await Read(box); var all = Down(0, Title("Inbox", null, Icon(Ic.Repeat, "Look again", () => { Fetch(v, box, true); _ = Shell.Here!.Render(); })), Tabs([("feed", "Updates"), ("messages", "Messages"), ("notifications", "Notifications")], box, b => { box = b; _ = Shell.Here!.Render(); }).At(0, 0, 0, 10));
        if (!SignedIn && v.Page == null) { all.Children.Add(Nothing("Sign in to read this here", "Updates, messages and notifications come straight from Schoology.")); var b = Button("Sign in to Schoology", () => Shell.Into(SignIn), true); b.HorizontalAlignment = HorizontalAlignment.Center; if (S?.Flag("canSignIn") == true) all.Children.Add(b); return Short(all, 860); }
        if (box == "feed") { all.Children.Add(Posts(v, "feed", "No updates")); return Short(all, 860); } if (State(v, box) is { } st) all.Children.Add(st); if (v.Page != null && v.Items.Length == 0) all.Children.Add(Nothing(box == "messages" ? "No messages" : "No notifications"));
        if (box == "messages")
        {
            if (v.Items.Length > 0) all.Children.Add(Panel(Down(0, v.Items.Select(m => (Control)new Tap(L, Cols("Auto,*,Auto", Face(m.Text("who")), Down(1, Text(m.Text("who"), 14, null, m.Flag("isNew") ? FontWeight.Bold : null), Text(m.Text("title"), 14, null, m.Flag("isNew") ? FontWeight.SemiBold : null), Small(m.Text("text"))).At(12, 0), Small(m.Text("when"))), () => Go(m.Text("url"), m.Text("title")), $"{m.Text("who")}, {m.Text("title")}") { Padding = new Thickness(10, 8) }).ToArray())));
            if (v.Page != null && v.Url is { } u) all.Children.Add(Button("Write a message on Schoology", () => Go(u, "Messages"), icon: Ic.Edit).At(0, 12));
        }
        else foreach (var g in v.Items.GroupBy(x => x.Text("day"))) { if (g.Key != "") all.Children.Add(Head(g.Key)); all.Children.Add(Panel(Down(0, g.Select(x => Row(x.Maybe("title") ?? x.Text("text"), x.Has("title") ? x.Text("text") : x.Text("when"), x.Text("kind") switch { "grade" => Ic.Star, "discussion" or "comment" or "post" => Ic.Talk, "assignment" => Ic.Tasks, _ => Ic.Bell }, () => Go(x.Text("url"), x.Text("title", "Schoology")))).ToArray()))); }
        if (Earlier(v, box) is { } e) all.Children.Add(e); return Short(all, 860);
    }

    // MARK: A course's parts, and what the page of a piece of work adds

    public static void CoursePart(string p) => shows = p;
    static async Task<Control> MaterialsPart(string id, string title)
    {
        var v = await Read("materials", ("course", id)); var tools = v.Page?.List("sections").Where(x => x.Flag("tool")).ToArray() ?? [];
        return Down(0, v.Items.Length > 0 ? Panel(Down(0, v.Items.Select(m => MaterialRow(m, id)).ToArray())) : v.Page != null ? Nothing("Nothing here yet") : null, State(v, "materials", ("course", id)), Unread(v, title), tools.Length > 0 ? Head("Also in this course") : null, tools.Length > 0 ? Panel(Down(0, tools.Select(x => Row(x.Text("title"), null, Ic.Link, () => Go(x.Text("url"), x.Text("title")))).ToArray())) : null);
    }
    static async Task<Control> PeoplePart(string id, bool narrow)
    {
        var v = await Read("members", ("course", id)); Control One(J p) => Row(p.Text("name"), null, Ic.Person, p.Maybe("message") is { } m ? () => Go(m, "Message to " + p.Text("name")) : null, p.Has("message") ? Ic.Edit.Draw(15, L.Quiet) : null);
        Control? Group(string title, bool lead) { var l = v.Items.Where(p => p.Flag("admin") == lead).Select(One).ToArray(); return l.Length == 0 ? null : Down(0, Head(title, l.Length), Panel(Halves(l, (narrow ? Room * .6 : Room) >= 560))); }
        return Down(0, State(v, "members", ("course", id)), Group("Teachers", true), Group("Students", false), Earlier(v, "members"));
    }
    static async Task<Control> UpdatesPart(string id) => Posts(await Read("feed", ("course", id)), "feed", "No updates", ("course", id));
    /// <summary>The whole text, the files, what was handed in, what the teacher said, the rubric and the comments.</summary>
    static async Task<(Control? Body, string? Submit, bool Handed, bool Whole)> WorkPage(J w, string id)
    {
        var url = w.Maybe("url"); if (!SignedIn || w.Flag("mine") || url == null) return default; if (url.Contains("/discussion/")) { var t = await Read("discussion", ("url", url)); return (Down(0, t.Page is { } d ? TalkBody(d, url, w.Text("title")) : null, State(t, "discussion", ("url", url))), null, false, true); }
        var v = await Read("assignment", ("ref", id)); var p = v.Page; var mine = p?.List("mine") ?? []; static int Revision(J x) { var m = System.Text.RegularExpressions.Regex.Match(x.Text("url"), "[?&]revision=(\\d+)"); return m.Success ? int.Parse(m.Groups[1].Value) : 0; }
        var said = mine.Length > 0 && S!.Flag("grades") ? await Read("submission", ("url", mine.MaxBy(Revision)!.Text("url"))) : null; var full = p?.Text("text") ?? ""; var shown = w.Text("text"); var use = (w.Flag("preview") || string.IsNullOrWhiteSpace(shown)) && full.Length >= shown.Length ? full : shown; var files = w.List("files").Concat(p?.List("links") ?? []).DistinctBy(x => x.Text("url")).ToArray(); var pics = p?.Int("pictures") ?? 0;
        J[] feedback = said?.Items ?? [], rubric = p?.List("criteria") ?? [], talked = p?.List("talk") ?? []; Control List(J[] f) => Down(0, f.Select(File).ToArray()).At(-10, 0);
        return (Down(0, string.IsNullOrWhiteSpace(use) ? null : Said(use).At(0, 8), pics > 0 ? Button(pics == 1 ? "1 picture on Schoology" : $"{pics} pictures on Schoology", () => Go(url, w.Text("title")), icon: Ic.Open) : null, files.Length > 0 ? Head("Attachments", files.Length) : null, files.Length > 0 ? List(files) : null, mine.Length > 0 ? Head("Handed in", mine.Length) : null, mine.Length > 0 ? List(mine) : null, feedback.Length > 0 ? Head("Feedback") : null, feedback.Length > 0 ? TalkList(feedback) : null,
            rubric.Length > 0 ? Head("Rubric") : null, rubric.Length > 0 ? Down(10, rubric.Select(r => (Control)Down(3, [Text(r.Text("title"), 14, null, FontWeight.SemiBold, true), r.Text("about") != "" ? Small(r.Text("about"), wrap: true) : null, .. r.List("levels").Select(x => Text(string.Join(": ", new[] { x.Text("title"), x.Text("about") }.Where(y => y != "")), 13, L.Quiet, wrap: true))])).ToArray()) : null, talked.Length > 0 ? Head("Comments", talked.Length) : null, talked.Length > 0 ? TalkList(talked) : null, State(v, "assignment", ("ref", id))), p?.Maybe("submit") is { Length: > 0 } h ? h : null, mine.Length > 0, p != null);
    }
}
