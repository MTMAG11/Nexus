using System.Diagnostics;
namespace Nexus;

/// <summary>What a tester can send along: where in Nexus it ended, never what was on the screen. An exception's own words are left out, since they can quote what a student wrote. Nothing is sent by itself.</summary>
static class Trouble
{
    static string At => Path.Combine(Engine.Root, "ended.txt");
    public static void Watch() => AppDomain.CurrentDomain.UnhandledException += (_, e) => { if (e.ExceptionObject is Exception x) try { Directory.CreateDirectory(Engine.Root); File.WriteAllText(At, Words(x)); } catch (IOException) { } };
    public static string Words(Exception e)
    {
        for (var i = 0; i < 5 && e.InnerException != null; i++) e = e.InnerException;
        var at = new StackTrace(e).GetFrames().Select(f => DiagnosticMethodInfo.Create(f)).Where(m => m != null).Select(m => $"{m!.DeclaringTypeName?.Split('.', '+').Last()}.{m.Name}").Take(6); return $"Last crash: {e.GetType().Name} at {string.Join(", ", at)}";
    }
    public static string Words_() => Environment.OSVersion.VersionString;
    public static async Task<string> Text()
    {
        var more = new List<string>(); if (Shell.Here is { } w) more.Add($"Window: {w.Bounds.Width:0} by {w.Bounds.Height:0}, scale {w.RenderScaling:0.##}, screens {w.Screens.ScreenCount}"); using (var p = Process.GetCurrentProcess()) more.Add($"Memory: {p.PrivateMemorySize64 / 1048576} MB, running {(DateTime.Now - p.StartTime).TotalMinutes:0} min");
        if (System_.Here) more.Add($"Tray {Prefs.Flag("tray", true)}, starts with Windows {System_.Autostart}, browser chosen {Prefs.Text("browser") != null}"); try { more.Add(File.ReadAllText(At)); } catch (IOException) { }
        return (await Engine.Ask("trouble", ("app", "for Windows " + App.Version), ("system", Environment.OSVersion.VersionString), ("more", more))).Text("text");
    }
}
