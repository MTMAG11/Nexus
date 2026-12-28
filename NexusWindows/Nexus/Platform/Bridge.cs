using System.Text.Json;
namespace Nexus;

/// <summary>The browser extension's way in. Chrome and Edge start this same program with the extension's address and speak over its input and output; no window is opened, and no database is changed:
/// what the extension says waits in the account's inbox until Nexus takes it in.</summary>
static class Bridge
{
    public const string Name = "com.nexusdesk.bridge", Origin = "chrome-extension://dnbacdgjknkfkiokddeebkfkaeeblbdd/";
    public static string? Home()
    {
        try { using var d = JsonDocument.Parse(File.ReadAllBytes(Path.Combine(Engine.Root, "accounts.json"))); return d.RootElement.TryGetProperty("currentID", out var id) && Guid.TryParse(id.GetString(), out var g) ? Path.Combine(Engine.Root, "Accounts", g.ToString().ToUpperInvariant()) : null; }
        catch (Exception e) when (e is IOException or JsonException or UnauthorizedAccessException) { return null; }
    }
    public static int Run(string origin, Stream input, Stream output)
    {
        if (origin != Origin) return 2;
        Span<byte> head = stackalloc byte[4];
        while (true)
        {
            try { input.ReadExactly(head); } catch (EndOfStreamException) { return 0; }
            var n = BitConverter.ToInt32(head); if (n is <= 0 or > 64 * 1024 * 1024) return 3;
            var m = new byte[n]; try { input.ReadExactly(m); } catch (EndOfStreamException) { return 3; }
            var home = Home(); var a = home == null ? "{\"ok\":false,\"error\":\"Nexus has no account on this computer yet.\"}"u8.ToArray() : Engine.Bridge(home, m);
            output.Write(BitConverter.GetBytes(a.Length)); output.Write(a); output.Flush();
        }
    }
}
