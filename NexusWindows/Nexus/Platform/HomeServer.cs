using System.Buffers;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
namespace Nexus;

/// <summary>This computer as the place the student's devices share: the folder of sealed files, given out over the home network as the shared core asks for one (WebDAV, the seven words it uses).
/// Only while the student has it on, only to addresses of a home network, and only files with the exchange's own kind of name. There is no https between two devices at home, so the password in the setup code is never sent: this computer proves itself for a number the other one makes up, every request is signed with what it asks for and what it carries and holds once, and every answer is signed. The files themselves are sealed. The other half is HomeTransport in Shared/; the checks of both hold the same example.</summary>
sealed class HomeServer : IDisposable
{
    public const int Port = 47615; const int Most = 40_000_000, Files = 400; const long Room = 600_000_000;
    readonly TcpListener listener; readonly CancellationTokenSource end = new(); readonly SemaphoreSlim places = new(8); readonly string root, user; readonly byte[] key, own = RandomNumberGenerator.GetBytes(32); readonly System.Collections.Concurrent.ConcurrentDictionary<string, long> used = new();
    public int At => ((IPEndPoint)listener.LocalEndpoint).Port;
    HomeServer(string root, string user, string password, int port)
    {
        this.root = root; this.user = user; key = Key(user, password);
        listener = new TcpListener(IPAddress.Any, port); listener.Start(64); _ = Task.Run(Listen);
    }
    static byte[] Key(string user, string password) => SHA256.HashData(Encoding.UTF8.GetBytes($"Nexus home 2\n{user}\n{password}"));
    static string Mac(byte[] key, params string[] parts) => Convert.ToHexStringLower(HMACSHA256.HashData(key, Encoding.UTF8.GetBytes(string.Join('\n', parts))));
    static bool Alike(string a, string b) => CryptographicOperations.FixedTimeEquals(Encoding.UTF8.GetBytes(a), Encoding.UTF8.GetBytes(b));
    static string Sum(byte[] b) => Convert.ToHexStringLower(SHA256.HashData(b));
    const int Visit = 600;
    /// <summary>A visit says itself until when it holds, so one that is asked for and never used costs nothing here.</summary>
    string Begin() { var v = $"{DateTimeOffset.UtcNow.ToUnixTimeSeconds() + Visit}.{Convert.ToHexStringLower(RandomNumberGenerator.GetBytes(8))}"; return v + "." + Mac(own, v)[..32]; }
    bool Holds(string visit) { var p = visit.Split('.'); return p.Length == 3 && Alike(p[2], Mac(own, p[0] + "." + p[1])[..32]) && long.TryParse(p[0], out var ends) && ends >= DateTimeOffset.UtcNow.ToUnixTimeSeconds(); }
    /// <summary>Signed by a device that has the password, for just this request, and not seen before.</summary>
    string[]? Signed(string head, string what, string path, string to)
    {
        var p = head.Split(' '); if (p.Length != 5 || p[0] != "Nexus" || p[2].Length > 9 || p[3].Length != 64 || !Holds(p[1]) || !Alike(p[4], Mac(key, "ask", p[1], p[2], what, path, to, p[3]))) return null;
        var now = DateTimeOffset.UtcNow.ToUnixTimeSeconds(); if (!used.TryAdd(p[1] + " " + p[2], now + Visit)) return null; if (used.Count > 2000) foreach (var x in used) if (x.Value < now) used.TryRemove(x.Key, out _); return p;
    }
    /// <summary>For the checks: the same example is in the tests of the shared core.</summary>
    public static (string Place, string Ask, string Answer) Example(string user, string password, string mine, string visit, string number, string what, string path, string to, byte[] body, string code) { var k = Key(user, password); return (Mac(k, "place", mine, visit), Mac(k, "ask", visit, number, what, path, to, Sum(body)), Mac(k, "answer", visit, number, code, Sum(body))); }
    public void Dispose() { end.Cancel(); listener.Stop(); }
    async Task Listen()
    {
        while (!end.IsCancellationRequested)
        {
            TcpClient c; try { c = await listener.AcceptTcpClientAsync(end.Token); } catch (Exception e) when (e is OperationCanceledException or ObjectDisposedException or InvalidOperationException) { return; } catch (SocketException) { await Task.Delay(300); continue; }
            if (c.Client.RemoteEndPoint is not IPEndPoint { Address: var a } || !Near(a) || !await places.WaitAsync(2000)) { c.Dispose(); continue; }
            _ = Task.Run(async () => { try { using (c) { using var limit = CancellationTokenSource.CreateLinkedTokenSource(end.Token); limit.CancelAfter(TimeSpan.FromSeconds(90)); c.NoDelay = true; await Answer(c.GetStream(), limit.Token); } } catch (Exception e) when (e is IOException or OperationCanceledException or SocketException or ObjectDisposedException) { } finally { places.Release(); } });
        }
    }
    public static bool Near(IPAddress a) { if (a.IsIPv4MappedToIPv6) a = a.MapToIPv4(); if (IPAddress.IsLoopback(a)) return true; var b = a.GetAddressBytes(); return b.Length == 4 && (b[0] == 10 || b[0] == 192 && b[1] == 168 || b[0] == 172 && b[1] is >= 16 and <= 31); }
    /// <summary>The exchange's files and the ones a setup is made with: letters, numbers, dots, hyphens. Nothing that Windows takes for a device or a way out of the folder.</summary>
    static bool Good(string n) => n.Length is > 0 and <= 160 && n.All(c => char.IsAsciiLetterOrDigit(c) || c is '.' or '-' or '_') && n[^1] != '.' && !n.Contains("..") && n.Trim('.').Split('.')[0].ToUpperInvariant() is var s && s is not ("CON" or "PRN" or "AUX" or "NUL") && !(s.Length == 4 && s[..3] is "COM" or "LPT");
    static async Task Say(Stream s, int code, byte[]? body = null, string more = "", CancellationToken t = default)
    {
        body ??= []; await s.WriteAsync(Encoding.ASCII.GetBytes($"HTTP/1.1 {code} {(code < 300 ? "OK" : "No")}\r\nContent-Length: {body.Length}\r\nConnection: close\r\nCache-Control: no-store\r\n{more}\r\n"), t); await s.WriteAsync(body, t); await s.FlushAsync(t);
    }
    async Task Answer(Stream s, CancellationToken t)
    {
        // The head, at most 16 KB, then exactly as much as was promised.
        var b = new byte[16384]; int n = 0, cut; while ((cut = b.AsSpan(0, n).IndexOf("\r\n\r\n"u8)) < 0) { if (n == b.Length) { await Say(s, 431, t: t); return; } var got = await s.ReadAsync(b.AsMemory(n), t); if (got == 0) return; n += got; }
        var lines = Encoding.ASCII.GetString(b, 0, cut).Split("\r\n"); var first = lines[0].Split(' '); if (first.Length != 3) { await Say(s, 400, t: t); return; }
        var h = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase); foreach (var l in lines.Skip(1)) { var i = l.IndexOf(':'); if (i <= 0 || !h.TryAdd(l[..i], l[(i + 1)..].Trim())) { await Say(s, 400, t: t); return; } }
        var (what, path) = (first[0], first[1]); var q = path.IndexOf('?'); if (what == "GET" && q > 0 && path[..q] == Base + ".nexus-place" && path[(q + 1)..] is { Length: 32 } mine && mine.All(char.IsAsciiHexDigitLower)) { var v = Begin(); await Say(s, 200, Encoding.ASCII.GetBytes(v + " " + Mac(key, "place", mine, v)), t: t); return; }
        var toward = h.TryGetValue("Destination", out var dest) && Uri.TryCreate(dest, UriKind.Absolute, out var du) ? du.AbsolutePath : ""; var by = Signed(h.GetValueOrDefault("Authorization", ""), what, path, toward);
        if (by == null) { await Task.Delay(400, t); await Say(s, 401, t: t); return; }
        async Task Reply(Stream s, int code, byte[]? body = null, string more = "", CancellationToken t = default) => await HomeServer.Say(s, code, body, more + $"X-Nexus-Proof: {Mac(key, "answer", by[1], by[2], code.ToString(System.Globalization.CultureInfo.InvariantCulture), Sum(body ?? []))}\r\n", t);
        if (h.ContainsKey("Transfer-Encoding")) { await Reply(s, 411, t: t); return; } var length = 0; if (h.TryGetValue("Content-Length", out var cl) && (!int.TryParse(cl, System.Globalization.NumberStyles.None, null, out length) || length > Most)) { await Reply(s, 413, t: t); return; }
        if (h.GetValueOrDefault("Expect", "").Equals("100-continue", StringComparison.OrdinalIgnoreCase)) await s.WriteAsync("HTTP/1.1 100 Continue\r\n\r\n"u8.ToArray(), t);
        if (!Mine(path)) { await Reply(s, 404, t: t); return; }
        var name = Last(path); var body = new byte[length]; var have = Math.Min(length, n - cut - 4); b.AsSpan(cut + 4, have).CopyTo(body); await s.ReadExactlyAsync(body.AsMemory(have), t); if (!Alike(Sum(body), by[3])) { await Reply(s, 400, t: t); return; }
        if (name == "" ? what is not ("PROPFIND" or "MKCOL") : !Good(name)) { await Reply(s, 403, t: t); return; }
        try
        {
            var f = Path.Combine(root, name); switch (what)
            {
                case "MKCOL": await Reply(s, 405, t: t); break;
                case "PROPFIND": await Reply(s, 207, Encoding.UTF8.GetBytes(List(path)), "Content-Type: application/xml; charset=utf-8\r\n", t); break;
                case "GET": if (File.Exists(f)) await Reply(s, 200, await Read(f, t), "Content-Type: application/octet-stream\r\n", t); else await Reply(s, 404, t: t); break;
                case "PUT": var all = new DirectoryInfo(root).GetFiles(); if (all.Length >= Files || all.Sum(Size) + length > Room) { await Reply(s, 507, t: t); break; } await Write(f, body, t); await Reply(s, 201, t: t); break;
                case "MOVE": var to = Mine(toward) ? Last(toward) : ""; if (!Good(to)) { await Reply(s, 403, t: t); break; } if (!File.Exists(f)) { await Reply(s, 404, t: t); break; } await Patient(() => File.Move(f, Path.Combine(root, to), true)); await Reply(s, 201, t: t); break;
                case "DELETE": if (!File.Exists(f)) { await Reply(s, 404, t: t); break; } await Patient(() => File.Delete(f)); await Reply(s, 204, t: t); break;
                default: await Reply(s, 405, t: t); break;
            }
        }
        catch (Exception e) when (e is UnauthorizedAccessException or IOException && !t.IsCancellationRequested) { await Reply(s, (e.HResult & 0xFFFF) is 112 or 28 ? 507 : 500, t: t); }
    }
    string Base => "/" + user + "/"; bool Mine(string p) => p.StartsWith(Base, StringComparison.Ordinal) && !p[Base.Length..].Contains('/'); static string Last(string p) => Uri.UnescapeDataString(p[(p.LastIndexOf('/') + 1)..]);
    /// <summary>A file may be gone again between being listed and being looked at.</summary>
    static long Size(FileInfo f) { try { return f.Length; } catch (IOException) { return -1; } }
    string List(string at)
    {
        var x = new StringBuilder("<?xml version=\"1.0\"?><D:multistatus xmlns:D=\"DAV:\">"); void One(string href, string tag, long size) => x.Append($"<D:response><D:href>{href}</D:href><D:propstat><D:prop><D:getetag>\"{tag}\"</D:getetag><D:getcontentlength>{size}</D:getcontentlength></D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat></D:response>");
        One(at, "0", 0); foreach (var f in new DirectoryInfo(root).GetFiles()) if (Good(f.Name) && Size(f) is >= 0 and var z) One(at + f.Name, $"{f.LastWriteTimeUtc.Ticks:x}-{z:x}", z); return x.Append("</D:multistatus>").ToString();
    }
    static async Task<byte[]> Read(string f, CancellationToken t) { await using var s = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete); var m = new MemoryStream(); await s.CopyToAsync(m, t); return m.ToArray(); }
    static async Task Write(string f, byte[] d, CancellationToken t) { var part = Path.Combine(Path.GetDirectoryName(f)!, "in-" + Guid.NewGuid().ToString("n")); try { await File.WriteAllBytesAsync(part, d, t); await Patient(() => File.Move(part, f, true)); } finally { File.Delete(part); } }
    /// <summary>Windows does not replace a file somebody is reading at that moment.</summary>
    static async Task Patient(Action a) { for (var i = 0; ; i++) try { a(); return; } catch (Exception e) when (i < 12 && e is IOException or UnauthorizedAccessException && i < 12) { await Task.Delay(40); } }

    // MARK: Which account it is on for

    static HomeServer? running; static string? where; static string Folder(string id) => Path.Combine(Engine.Root, "Home", id); static string Secret(string id) => "home-" + id;
    public static string? Problem; public static bool Running => running != null;
    public static bool IsHome(string id) => Host.Ask("secret.get", Secret(id), default) != null;
    static string Word(string id) => Encoding.UTF8.GetString(Host.Ask("secret.get", Secret(id), default) ?? throw new Refused("This computer no longer keeps the folder."));
    /// <summary>The folder to share through, made now, and the password the others get inside the setup code.</summary>
    public static string Make(string id) { Directory.CreateDirectory(Folder(id)); if (!IsHome(id)) Host.Ask("secret.set", Secret(id), Encoding.ASCII.GetBytes(Convert.ToHexStringLower(RandomNumberGenerator.GetBytes(20)))); return Folder(id); }
    public static void Drop(string id) { if (where == id) Stop(); if (!IsHome(id)) return; Host.Ask("secret.drop", Secret(id), default); if (Directory.Exists(Folder(id))) Directory.Delete(Folder(id), true); }
    public static void Stop() { running?.Dispose(); running = null; where = null; }
    /// <summary>Called whenever an account is opened: on for the one that shares from here, off for every other.</summary>
    public static void Settle(string? id)
    {
        if (id != null && where == id && running != null) return; Stop(); Problem = null; if (id == null || !IsHome(id)) return;
        for (var i = 0; i < 2 && running == null; i++) try { Directory.CreateDirectory(Folder(id)); running = new HomeServer(Folder(id), id.ToLowerInvariant(), Word(id), i == 0 ? Port : Port + 1); where = id; } catch (SocketException) { Problem = "Another program uses the way in that Nexus needs."; } catch (Exception e) when (e is IOException or UnauthorizedAccessException or InvalidOperationException) { Problem = "The shared folder could not be opened."; }
        if (running != null) Problem = null;
    }
    /// <summary>What the setup code carries: every address this computer has in a home network, and its name there.</summary>
    public static (string Address, string User, string Password) Way(string id)
    {
        if (running == null || where != id) throw new Refused(Problem ?? "This computer does not keep the folder."); var all = NetworkInterface.GetAllNetworkInterfaces().Where(x => x.OperationalStatus == OperationalStatus.Up && x.NetworkInterfaceType != NetworkInterfaceType.Loopback).OrderByDescending(x => x.GetIPProperties().GatewayAddresses.Any(g => g.Address.AddressFamily == AddressFamily.InterNetwork && !g.Address.Equals(IPAddress.Any)))
            .SelectMany(x => x.GetIPProperties().UnicastAddresses).Select(x => x.Address).Where(x => x.AddressFamily == AddressFamily.InterNetwork && Near(x)).Select(x => x.ToString()).Distinct().Take(3).ToList();
        if (all.Count == 0) throw new Refused("This computer is in no home network right now."); var name = new string(Dns.GetHostName().Split('.')[0].Where(c => char.IsAsciiLetterOrDigit(c) || c == '-').ToArray()); if (name != "") all.Add(name + ".local"); if (all.Count == 1) all.Add(all[0]);      // two at least: that is how the other side knows it is a Nexus and not some server
        var u = id.ToLowerInvariant();
        return (string.Join(" ", all.Select(a => $"http://{a}:{running.At}/{u}/")), u, Word(id));
    }
    /// <summary>For the checks: one on a free port with a folder of its own.</summary>
    public static HomeServer Try(string folder, string user, string password) { Directory.CreateDirectory(folder); return new(folder, user, password, 0); }
}
