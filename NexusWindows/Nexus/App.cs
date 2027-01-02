using System.IO.Pipes;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Themes.Fluent;
using Avalonia.Threading;
namespace Nexus;

sealed class App : Application
{
    public static string Version => typeof(App).Assembly.GetName().Version is { } v ? $"{v.Major}.{v.Minor}.{v.Build} ({v.Revision})" : ""; public static string[] Args = [];
    public override void Initialize() { Name = "Nexus"; Styles.Add(new FluentTheme()); }
    public override void OnFrameworkInitializationCompleted()
    {
        var d = (IClassicDesktopStyleApplicationLifetime)ApplicationLifetime!; d.ShutdownMode = ShutdownMode.OnExplicitShutdown; if (!Args.Contains("--quiet")) d.MainWindow = new Shell(); else _ = new Shell(); _ = Begin(); base.OnFrameworkInitializationCompleted();
    }
    static async Task Begin()
    {
        try { await Engine.Begin(); await GoogleHere.Offer(); if (Args.Contains("--sample") && !(await Engine.Ask("state")).Has("account")) await Engine.Ask("account.sample"); if (Args.Contains("--start") && !(await Engine.Ask("state")).Has("account")) await Engine.Ask("account.local"); }
        catch (Exception e) when (e is Refused or DllNotFoundException) { Shell.Here!.Content = Ui.Nothing("Nexus could not open", e.Message); return; }
        await Shell.Refresh(); Tray.Show(); _ = Task.Run(System_.Settle); _ = Task.Run(SchoolWeb.Sweep); if (!Args.Contains("--pictures")) _ = Pages.LookForUpdate(); _ = Reminders.Plan(); foreach (var a in Args) if (a.StartsWith("nexus:")) await Follow(a); if (Args.Contains("--school-check")) await SchoolCheck.Run(Args[Array.IndexOf(Args, "--school-check") + 1]); if (Args.Contains("--pictures")) await Pictures.Take(Args[Array.IndexOf(Args, "--pictures") + 1]);
    }
    /// <summary>nexus:open?ref=…, nexus:done?ref=…, nexus:later?ref=…&id=…&in=60, nexus:add, nexus:focus, nexus:today. Only these, and only what the engine knows.</summary>
    public static async Task Follow(string link)
    {
        var i = link.IndexOf("ref=", StringComparison.Ordinal); var id = i < 0 ? null : Uri.UnescapeDataString(link[(i + 4)..].Split('&')[0]); var what = link["nexus:".Length..].TrimStart('/').Split('?', '/')[0];
        if (what == "done" && id != null) { await Shell.Act("done", ("ref", id), ("done", true)); return; }
        if (what == "later") { string? Part(string k) => link.Split('?', '&').FirstOrDefault(x => x.StartsWith(k + "=")) is { } p ? Uri.UnescapeDataString(p[(k.Length + 1)..]) : null; if (Part("id") is { } r && int.TryParse(Part("in"), out var m) && m is >= 0 and <= 1440) await Reminders.Later(r, id, m); return; }
        Open(); if (what == "open" && id != null) { Shell.Go(Pages.Today); if (Shell.Shown != id) Shell.Show(id); } else if (what == "add") _ = Editors.Add(); else if (what == "focus") Shell.Go(Pages.Focus); else if (what == "today") Shell.Go(Pages.Today); else if (what == "course" && (id ?? Shell.Courses.FirstOrDefault()?.Text("id")) is { } c && Shell.Courses.Any(x => x.Text("id") == c)) Shell.Go(Pages.Course(c));
    }
    public static void Open() { if (Shell.Here is not { } w) return; w.Show(); if (w.WindowState == WindowState.Minimized) w.WindowState = WindowState.Normal; w.Activate(); }
    public static void Quit() { Shell.Quitting = true; Tray.Hide(); (Current?.ApplicationLifetime as IClassicDesktopStyleApplicationLifetime)?.Shutdown(); }
}

/// <summary>Beside the clock: what is on, what is due, a new task, without opening the window.</summary>
static class Tray
{
    static TrayIcon? icon; static NativeMenu? menu;
    public static void Show()
    {
        if (icon != null || !System_.Here && !App.Args.Contains("--tray")) return; menu = new NativeMenu(); try { icon = new TrayIcon { Icon = new WindowIcon(Path.Combine(AppContext.BaseDirectory, "nexus.ico")), ToolTipText = "Nexus", Menu = menu }; } catch (Exception e) when (e is IOException or ArgumentException) { return; } icon.Clicked += (_, _) => App.Open(); TrayIcon.SetIcons(Application.Current!, [icon]); Update();
    }
    public static void Hide() { if (icon != null) icon.IsVisible = false; }
    public static async void Update()
    {
        if (icon == null || menu == null) return; var m = new List<NativeMenuItemBase>(); void Add(string t, Action? go) { var i = new NativeMenuItem(t) { IsEnabled = go != null }; if (go != null) i.Click += (_, _) => go(); m.Add(i); }
        try
        {
            if (Shell.Account != null)
            {
                var t = await Engine.Ask("today"); var s = t.Obj("line")?.List("stops").FirstOrDefault(x => !x.Flag("past")); if (s != null) Add(s.Flag("now") ? $"{s.Text("title")} until {s.Text("until")}" : $"{s.Text("time")}  {s.Text("title")}", null);
                foreach (var w in t.List("lists").SelectMany(x => x.List("items")).Where(x => !x.Flag("done")).DistinctBy(x => x.Text("ref")).Take(5)) { var id = w.Text("ref"); Add($"{w.Text("title")}   {w.Text("due")}", () => _ = App.Follow("nexus:open?ref=" + Uri.EscapeDataString(id))); } if (m.Count > 0) m.Add(new NativeMenuItemSeparator()); Add("New task…", () => _ = App.Follow("nexus:add")); icon.ToolTipText = Shell.Due == 0 ? "Nexus" : $"Nexus: {Shell.Due} due";
            }
        }
        catch (Refused) { }
        Add("Open Nexus", App.Open); Add("Quit", App.Quit); menu.Items.Clear(); foreach (var i in m) menu.Items.Add(i);
    }
}

static class Program
{
    static string Place() { var i = Array.IndexOf(App.Args, "--home"); return i >= 0 && i + 1 < App.Args.Length ? Path.GetFullPath(App.Args[i + 1]) : Environment.GetEnvironmentVariable("NEXUS_HOME") is { Length: > 0 } e ? e : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Nexus"); }
    /// <summary>On a Mac the core works on the main queue, so somebody has to serve it. On Windows it has a queue of its own.</summary>
    [System.Runtime.InteropServices.DllImport("libSystem.dylib", EntryPoint = "dispatch_main")] static extern void Served();
    [STAThread] static int Main(string[] args)
    {
        App.Args = args; Engine.Root = Place(); Trouble.Watch(); var n = Array.IndexOf(args, "--now"); if (n >= 0) Engine.StoppedAt = double.Parse(args[n + 1], System.Globalization.CultureInfo.InvariantCulture);
        if (args.FirstOrDefault(a => a.StartsWith("chrome-extension://")) is { } from) return Bridge.Run(from, Console.OpenStandardInput(), Console.OpenStandardOutput());
        if (args.Contains("--leave")) { System_.Leave(); return 0; }
        if (args.Contains("--check") || args.Contains("--meet")) { if (!OperatingSystem.IsMacOS()) return Check.Run().GetAwaiter().GetResult(); _ = Task.Run(async () => { try { Environment.Exit(await Check.Run()); } catch (Exception e) { Console.WriteLine(e); Environment.Exit(9); } }); Served(); }
        // One Nexus for each place it keeps things in. A second start hands its words to the first and ends.
        var name = "Nexus-" + Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(Engine.Root)))[..16]; using var one = new Mutex(true, name, out var first);
        if (!first) { try { using var p = new NamedPipeClientStream(".", name, PipeDirection.Out, PipeOptions.CurrentUserOnly); p.Connect(2000); using var w = new StreamWriter(p); w.Write(args.Contains("--quit") ? "quit" : args.FirstOrDefault(a => a.StartsWith("nexus:")) ?? "nexus:show"); w.Flush(); if (args.Contains("--quit")) try { one.WaitOne(8000); } catch (AbandonedMutexException) { } } catch (Exception e) when (e is TimeoutException or IOException or UnauthorizedAccessException) { } return 0; }
        if (args.Contains("--quit")) return 0;
        _ = Task.Run(async () => { while (true) try { using var p = new NamedPipeServerStream(name, PipeDirection.In, 1, PipeTransmissionMode.Byte, PipeOptions.Asynchronous | PipeOptions.CurrentUserOnly); await p.WaitForConnectionAsync(); using var r = new StreamReader(p); var buffer = new char[2000]; var got = await r.ReadBlockAsync(buffer); var s = new string(buffer, 0, got); Dispatcher.UIThread.Post(() => { if (s == "quit") App.Quit(); else _ = App.Follow(s); }); } catch (IOException) { await Task.Delay(500); } });
        return Build().StartWithClassicDesktopLifetime(args, ShutdownMode.OnExplicitShutdown);
    }
    public static AppBuilder Build() => AppBuilder.Configure<App>().UsePlatformDetect();
}
