using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json.Nodes;
namespace Nexus;

/// <summary>Nexus itself: the shared core in Swift, asked over a plain C interface (Shared/Sources/CNexusJNI/include/nexus.h). Everything a screen shows is worked out there.</summary>
static unsafe partial class Engine
{
    [LibraryImport("NexusHost")] private static partial void nexus_begin(delegate* unmanaged[Cdecl]<void*, byte*, byte*, byte*, int, void*, int> asked, void* context);
    [LibraryImport("NexusHost")] private static partial void nexus_give(void* sink, byte* data, int count);
    [LibraryImport("NexusHost")] private static partial byte* nexus_call(byte* message, int length, out int count);
    [LibraryImport("NexusHost")] private static partial byte* nexus_bridge(byte* home, byte* message, int length, out int count);
    [LibraryImport("NexusHost")] private static partial void nexus_free(byte* p);

    public static string Root = "";
    /// <summary>Stops the clock, for tests and pictures.</summary>
    public static double? StoppedAt;

    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    static int Asked(void* context, byte* op, byte* name, byte* data, int count, void* sink)
    {
        try
        {
            var r = Host.Ask(Marshal.PtrToStringUTF8((nint)op) ?? "", Marshal.PtrToStringUTF8((nint)name) ?? "", new ReadOnlySpan<byte>(data, count));
            if (r == null) return 1;
            fixed (byte* p = r) nexus_give(sink, p, r.Length); return 0;
        }
        catch (Exception e) { var w = Encoding.UTF8.GetBytes(e.Message); fixed (byte* p = w) nexus_give(sink, p, w.Length); return 2; }
    }
    static byte[] Take(byte* p, int n) { if (p == null) return []; var b = new ReadOnlySpan<byte>(p, n).ToArray(); nexus_free(p); return b; }

    static J Send(string what, (string, object?)[] more)
    {
        var o = new JsonObject { ["do"] = what }; foreach (var (k, v) in more) o[k] = J.Node(v);
        var m = Encoding.UTF8.GetBytes(o.ToJsonString()); byte[] a; fixed (byte* p = m) { var r = nexus_call(p, m.Length, out var n); a = Take(r, n); }
        var j = J.Parse(a); return j.Flag("ok") ? j : throw new Refused(j.Text("error", "Something went wrong."));
    }
    public static Task Begin() => Task.Run(() =>
    {
        Directory.CreateDirectory(Root); nexus_begin(&Asked, null);
        var zone = TimeZoneInfo.Local.Id; if (TimeZoneInfo.TryConvertWindowsIdToIanaId(zone, out var iana)) zone = iana;
        Send("start", [("root", Root), ("device", Environment.MachineName), ("prefix", "win"), ("zone", zone), ("locale", System.Globalization.CultureInfo.CurrentCulture.Name.Replace('-', '_')), .. StoppedAt is { } t ? new (string, object?)[] { ("now", t) } : []]);
        // The sums (letters, weights, GPA, what if, timetables) are the extension's own files, so every Nexus counts alike.
        var sums = new JsonObject(); foreach (var f in new[] { "util", "grades", "gpa", "gradebook", "report", "whatif", "timetable" }) { var at = Path.Combine(AppContext.BaseDirectory, "Extension", "src", "core", f + ".js"); if (File.Exists(at)) sums[f] = File.ReadAllText(at); } Send("scripts", [("files", sums)]);
    });
    /// <summary>Always on another thread: the engine may look into a folder on a slow drive.</summary>
    public static Task<J> Ask(string what, params (string, object?)[] more) => Task.Run(() => Send(what, more));

    /// <summary>One question of the browser extension, answered by a process of its own (Platform/Bridge.cs).</summary>
    public static byte[] Bridge(string home, byte[] message) { fixed (byte* h = Encoding.UTF8.GetBytes(home + "\0")) fixed (byte* p = message) { var r = nexus_bridge(h, p, message.Length, out var n); return Take(r, n); } }
}
