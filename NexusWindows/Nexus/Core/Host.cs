using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
namespace Nexus;

/// <summary>What the core asks of Windows: a safe place for the key of the exchange. Folders it opens by itself.</summary>
static unsafe partial class Host
{
    static string Place(string name) => Path.Combine(Engine.Root, "Secrets", Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(name)))[..32].ToLowerInvariant());
    /// <summary>Null: not there. An exception: it failed.</summary>
    public static byte[]? Ask(string op, string name, ReadOnlySpan<byte> data)
    {
        switch (op)
        {
            case "secret.get": return File.Exists(Place(name)) ? Guard(File.ReadAllBytes(Place(name)), name, false) : null;
            case "secret.set": Directory.CreateDirectory(Path.GetDirectoryName(Place(name))!); File.WriteAllBytes(Place(name) + ".new", Guard(data.ToArray(), name, true)); File.Move(Place(name) + ".new", Place(name), true); return [];
            case "secret.drop": File.Delete(Place(name)); return [];
            // Schoology, read in the student's own sign-in (Platform/SchoolWeb.cs). The name holds the session and the school.
            case "school.run": return SchoolWeb.Run(name.Split('\n')[0], name.Split('\n')[1], data.ToArray());
            case "school.page": return SchoolWeb.Page(name.Split('\n')[0], name.Split('\n')[1], data.ToArray());
            case "school.forget": _ = SchoolWeb.Forget(name); return [];
            default: throw new NotSupportedException("Not on Windows: " + op);
        }
    }

    [StructLayout(LayoutKind.Sequential)] struct Blob { public int Count; public byte* Data; }
    [LibraryImport("crypt32", SetLastError = true)] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool CryptProtectData(Blob* a, char* words, Blob* salt, void* r, void* prompt, uint flags, Blob* b);
    [LibraryImport("crypt32", SetLastError = true)] [return: MarshalAs(UnmanagedType.Bool)] private static partial bool CryptUnprotectData(Blob* a, char** words, Blob* salt, void* r, void* prompt, uint flags, Blob* b);
    [LibraryImport("kernel32")] private static partial void* LocalFree(void* p);
    /// <summary>Sealed by Windows for this person on this computer (DPAPI), and to its own name, so one secret cannot be passed off as another.</summary>
    static byte[] Guard(byte[] d, string name, bool seal)
    {
        if (!OperatingSystem.IsWindows()) return d;         // only a look at the interface on another system, with invented data (scripts/windows-app.sh)
        var salt = Encoding.UTF8.GetBytes("Nexus/" + name); Blob b;
        fixed (byte* p = d) fixed (byte* s = salt)
        {
            Blob a = new() { Count = d.Length, Data = p }, e = new() { Count = salt.Length, Data = s };
            if (!(seal ? CryptProtectData(&a, null, &e, null, null, 1, &b) : CryptUnprotectData(&a, null, &e, null, null, 1, &b))) throw new InvalidOperationException("Windows could not open what it keeps safe for Nexus.");
        }
        var r = new ReadOnlySpan<byte>(b.Data, b.Count).ToArray(); LocalFree(b.Data); return r;
    }
}
