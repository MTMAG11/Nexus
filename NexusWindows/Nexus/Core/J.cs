using System.Text.Json;
using System.Text.Json.Nodes;
namespace Nexus;

/// <summary>An answer of the engine, read by name. What is not there reads as empty, so an older engine never breaks a screen.</summary>
public sealed class J(JsonElement e)
{
    static readonly JsonElement none = JsonDocument.Parse("{}").RootElement;
    public static readonly J Empty = new(none);
    public static J Parse(string s) => new(JsonDocument.Parse(s).RootElement);
    public static J Parse(ReadOnlyMemory<byte> b) => new(JsonDocument.Parse(b).RootElement);
    JsonElement? At(string k) => e.ValueKind == JsonValueKind.Object && e.TryGetProperty(k, out var v) && v.ValueKind != JsonValueKind.Null ? v : null;
    public bool Has(string k) => At(k) != null;
    public string Text(string k, string d = "") => Maybe(k) ?? d;
    public string? Maybe(string k) => At(k) is { ValueKind: JsonValueKind.String } v ? v.GetString() : null;
    public bool Flag(string k) => At(k) is { ValueKind: JsonValueKind.True };
    public double Num(string k, double d = 0) => At(k) is { ValueKind: JsonValueKind.Number } v ? v.GetDouble() : d;
    public int Int(string k, int d = 0) => (int)Num(k, d);
    public J? Obj(string k) => At(k) is { ValueKind: JsonValueKind.Object } v ? new J(v) : null;
    public J[] List(string k) => At(k) is { ValueKind: JsonValueKind.Array } v ? v.EnumerateArray().Where(x => x.ValueKind == JsonValueKind.Object).Select(x => new J(x)).ToArray() : [];
    public string[] Texts(string k) => At(k) is { ValueKind: JsonValueKind.Array } v ? v.EnumerateArray().Where(x => x.ValueKind == JsonValueKind.String).Select(x => x.GetString()!).ToArray() : [];
    public double[] Numbers(string k) => At(k) is { ValueKind: JsonValueKind.Array } v ? v.EnumerateArray().Where(x => x.ValueKind == JsonValueKind.Number).Select(x => x.GetDouble()).ToArray() : [];
    public double[][] Pairs(string k) => At(k) is { ValueKind: JsonValueKind.Array } v ? v.EnumerateArray().Where(x => x.ValueKind == JsonValueKind.Array).Select(x => x.EnumerateArray().Select(y => y.GetDouble()).ToArray()).ToArray() : [];
    public override string ToString() => e.GetRawText();

    public static JsonNode? Node(object? v) => v switch
    {
        null => null, string s => JsonValue.Create(s), bool b => JsonValue.Create(b), int i => JsonValue.Create(i), long l => JsonValue.Create(l), double d => JsonValue.Create(d),
        JsonNode n => n.DeepClone(), IEnumerable<string> l => new JsonArray(l.Select(x => (JsonNode?)JsonValue.Create(x)).ToArray()), _ => throw new ArgumentException(v.GetType().Name)
    };
}
/// <summary>The engine said no, in words for the student.</summary>
public sealed class Refused(string words) : Exception(words);
