using System.Text.Json.Nodes;
namespace Nexus;

/// <summary>What belongs to this computer and not to the student's work: the window, the tray, the browser. Everything else is the engine's, so it is backed up and shared.</summary>
static class Prefs
{
    static JsonObject? all; static string At => Path.Combine(Engine.Root, "computer.json");
    static JsonObject All { get { if (all == null) try { all = JsonNode.Parse(File.ReadAllText(At)) as JsonObject; } catch { } return all ??= []; } }
    public static string? Text(string k) => (All[k] as JsonValue)?.TryGetValue<string>(out var s) == true ? s : null;
    public static bool Flag(string k, bool d = false) => (All[k] as JsonValue)?.TryGetValue<bool>(out var s) == true ? s : d;
    public static double Num(string k, double d) => (All[k] as JsonValue)?.TryGetValue<double>(out var s) == true ? s : d;
    public static void Set(string k, object? v) { All[k] = J.Node(v); try { Directory.CreateDirectory(Engine.Root); File.WriteAllText(At + ".new", All.ToJsonString()); File.Move(At + ".new", At, true); } catch (IOException) { } }
}
