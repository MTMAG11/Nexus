using System.Diagnostics;
using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.Win32;
#if WINDOWS
using Windows.Data.Xml.Dom;
using Windows.UI.Notifications;
#endif
namespace Nexus;
#pragma warning disable CA1416   // every way in here asks for Windows first

/// <summary>Nexus's places in Windows, all of them this person's own (HKEY_CURRENT_USER), so nothing asks for an administrator and removing the program removes them.</summary>
static class System_
{
    public const string AppId = "Nexus.Student"; static string Exe => Environment.ProcessPath!;
    public static bool Here => OperatingSystem.IsWindows();
    /// <summary>nexus: links (a reminder that was pressed), the name reminders go by, and the extension's way in for Chrome and Edge.</summary>
    public static void Settle()
    {
        if (!Here || Prefs.Flag("untouched")) return;
        try
        {
            using (var k = Registry.CurrentUser.CreateSubKey(@"Software\Classes\nexus")) { k.SetValue("", "URL:Nexus"); k.SetValue("URL Protocol", ""); using var c = k.CreateSubKey(@"shell\open\command"); c.SetValue("", $"\"{Exe}\" \"%1\""); }
            using (var k = Registry.CurrentUser.CreateSubKey(@"Software\Classes\AppUserModelId\" + AppId)) { k.SetValue("DisplayName", "Nexus"); k.SetValue("IconUri", Path.Combine(AppContext.BaseDirectory, "nexus.png")); }
            var m = Path.Combine(Engine.Root, "browser.json");
            File.WriteAllText(m, new JsonObject { ["name"] = Bridge.Name, ["description"] = "Nexus", ["path"] = Exe, ["type"] = "stdio", ["allowed_origins"] = new JsonArray(Bridge.Origin) }.ToJsonString());
            foreach (var b in new[] { @"Software\Google\Chrome", @"Software\Microsoft\Edge" }) { using var k = Registry.CurrentUser.CreateSubKey(b + @"\NativeMessagingHosts\" + Bridge.Name); k.SetValue("", m); }
        }
        catch (Exception e) when (e is UnauthorizedAccessException or IOException) { }          // a managed computer: Nexus works without
    }
    /// <summary>Called by the uninstaller. The student's work stays where it is.</summary>
    public static void Leave()
    {
        if (!Here) return; Autostart = false;
        foreach (var k in new[] { @"Software\Classes\nexus", @"Software\Classes\AppUserModelId\" + AppId, @"Software\Google\Chrome\NativeMessagingHosts\" + Bridge.Name, @"Software\Microsoft\Edge\NativeMessagingHosts\" + Bridge.Name }) Registry.CurrentUser.DeleteSubKeyTree(k, false);
    }
    const string Run = @"Software\Microsoft\Windows\CurrentVersion\Run";
    public static bool Autostart
    {
        get { if (!Here) return false; using var k = Registry.CurrentUser.OpenSubKey(Run); return k?.GetValue("Nexus") != null; }
        set { if (!Here) return; using var k = Registry.CurrentUser.CreateSubKey(Run); if (value) k.SetValue("Nexus", $"\"{Exe}\" --quiet"); else k.DeleteValue("Nexus", false); }
    }
}

/// <summary>Reminders, given to Windows ahead of time: they come even when Nexus is closed. Pressing one, or its Done, opens nexus:, so no service has to run.</summary>
static class Reminders
{
    public static async Task Plan()
    {
        if (!System_.Here) return;
        J[] all; try { all = (await Engine.Ask("reminders")).List("reminders"); } catch (Refused) { return; }
#if WINDOWS
        try
        {
            var n = ToastNotificationManager.CreateToastNotifier(System_.AppId);
            foreach (var old in n.GetScheduledToastNotifications()) if (old.Group is "nexus" or "focus") n.RemoveFromSchedule(old);
            foreach (var r in all.Take(400)) { var at = DateTimeOffset.FromUnixTimeMilliseconds((long)(r.Num("at") * 1000)); if (at > DateTimeOffset.Now.AddSeconds(5)) n.AddToSchedule(new ScheduledToastNotification(Words(r), at) { Tag = Tag(r.Text("id")), Group = "nexus" }); }
            // The end of a focus session, given to Windows as well: it rings when the window is closed.
            if ((await Engine.Ask("focus")).Obj("focus")?.Obj("on") is { } f && !f.Flag("paused") && !f.Flag("over")) { var at = DateTimeOffset.FromUnixTimeMilliseconds((long)(f.Num("end") * 1000)); if (at > DateTimeOffset.Now.AddSeconds(2)) n.AddToSchedule(new ScheduledToastNotification(Alarm(f.Text("alertTitle"), f.Text("alertText")), at) { Tag = "focus", Group = "focus" }); }
        }
        catch (Exception e) { Trace.WriteLine("reminders: " + e.Message); }             // notifications are switched off for this person
#endif
    }
#if WINDOWS
    static string Tag(string s) => Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(System.Text.Encoding.UTF8.GetBytes(s)))[..16];
    static XmlDocument Alarm(string title, string text) { static string X(string s) => System.Security.SecurityElement.Escape(s); var x = new XmlDocument(); x.LoadXml($"<toast activationType=\"protocol\" launch=\"nexus:focus\"><visual><binding template=\"ToastGeneric\"><text>{X(title)}</text><text>{X(text)}</text></binding></visual></toast>"); return x; }
    static XmlDocument Words(J r)
    {
        static string X(string s) => System.Security.SecurityElement.Escape(s); var x = new XmlDocument(); var go = r.Maybe("ref") is { } f ? Uri.EscapeDataString(f) : null;
        x.LoadXml($"<toast activationType=\"protocol\" launch=\"nexus:{(go == null ? "today" : "open?ref=" + go)}\"><visual><binding template=\"ToastGeneric\"><text>{X(r.Text("title"))}</text><text>{X(r.Text("body"))}</text></binding></visual>" +
            (go == null ? "" : $"<actions><action content=\"Done\" activationType=\"protocol\" arguments=\"nexus:done?ref={go}\"/><action content=\"In an hour\" activationType=\"protocol\" arguments=\"nexus:later?ref={go}&amp;id={Uri.EscapeDataString(r.Text("id"))}&amp;in=60\"/><action content=\"Tomorrow\" activationType=\"protocol\" arguments=\"nexus:later?ref={go}&amp;id={Uri.EscapeDataString(r.Text("id"))}&amp;in=0\"/></actions>") + (r.Flag("silent") ? "<audio silent=\"true\"/>" : "") + "</toast>"); return x;
    }
    /// <summary>The same reminder once more: in some minutes, or tomorrow at eight. Marking the work done takes it away (`Forget`).</summary>
    public static async Task Later(string id, string? work, int minutes)
    {
        try
        {
            var w = work == null ? null : (await Engine.Ask("work", ("ref", work))).Obj("work"); if (w?.Flag("done") == true) return; var now = DateTimeOffset.Now; var at = minutes > 0 ? now.AddMinutes(minutes) : new DateTimeOffset(DateTime.Today.AddDays(1).AddHours(8)); var n = ToastNotificationManager.CreateToastNotifier(System_.AppId); var tag = Tag(work ?? id);
            foreach (var old in n.GetScheduledToastNotifications()) if (old.Group == "later" && old.Tag == tag) n.RemoveFromSchedule(old); n.AddToSchedule(new ScheduledToastNotification(Words(J.Parse(System.Text.Encoding.UTF8.GetBytes(new JsonObject { ["id"] = id, ["ref"] = work, ["title"] = w?.Text("title") ?? "Reminder", ["body"] = w?.Text("dueLong") ?? "" }.ToJsonString()))), at) { Tag = tag, Group = "later" });
        }
        catch (Exception e) when (e is Refused or System.Runtime.InteropServices.COMException or ArgumentException) { Trace.WriteLine("later: " + e.Message); }
    }
    /// <summary>Work that is done is not brought up again.</summary>
    public static void Forget(string work) { try { var n = ToastNotificationManager.CreateToastNotifier(System_.AppId); foreach (var old in n.GetScheduledToastNotifications()) if (old.Group == "later" && old.Tag == Tag(work)) n.RemoveFromSchedule(old); } catch { } }
    public static int Snoozed() { try { return ToastNotificationManager.CreateToastNotifier(System_.AppId).GetScheduledToastNotifications().Count(x => x.Group == "later"); } catch { return -1; } }
    public static int Waiting() { try { return ToastNotificationManager.CreateToastNotifier(System_.AppId).GetScheduledToastNotifications().Count; } catch { return -1; } }
#else
    public static Task Later(string id, string? work, int minutes) => Task.CompletedTask; public static void Forget(string work) { }
#endif
}

/// <summary>School links open in the browser profile that is signed in to school, not in whichever window was used last.</summary>
static class Browsers
{
    public sealed record Profile(string Browser, string Directory, string Name, string? Detail, string? Account) { public string Label => $"{Browser} · {Name}" + (Detail == null ? "" : $" ({Detail})"); }
    static readonly (string Name, string Data, string Exe)[] known = [("Chrome", @"Google\Chrome\User Data", "chrome.exe"), ("Edge", @"Microsoft\Edge\User Data", "msedge.exe")];
    static string Local => Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
    public static async Task<List<Profile>> All()
    {
        var r = new List<Profile>(); if (!System_.Here) return r;
        foreach (var b in known)
        {
            var f = Path.Combine(Local, b.Data, "Local State"); if (!File.Exists(f) || Program_(b.Exe) == null) continue;
            try { foreach (var p in (await Engine.Ask("profiles", ("path", f))).List("profiles")) r.Add(new(b.Name, p.Text("directory"), p.Text("name"), p.Maybe("detail"), p.Maybe("account"))); } catch (Refused) { }
        }
        return r;
    }
    static string? Program_(string exe) { using var k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\App Paths\" + exe) ?? Registry.LocalMachine.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\App Paths\" + exe); return k?.GetValue("") as string is { } p && File.Exists(p) ? p : null; }
    /// <summary>Profiles are folders, and a folder can be given to somebody else. Only the profile that was chosen is opened; otherwise the usual browser.</summary>
    public static async Task<ProcessStartInfo> Way(Uri u)
    {
        if (System_.Here && Prefs.Text("browser") is { } b && Prefs.Text("profile") is { } d && (await All()).Any(x => x.Browser == b && x.Directory == d && x.Account == Prefs.Text("profileAccount")) && Program_(known.First(x => x.Name == b).Exe) is { } exe)
        { var s = new ProcessStartInfo(exe) { UseShellExecute = false }; s.ArgumentList.Add("--profile-directory=" + d); s.ArgumentList.Add(u.AbsoluteUri); return s; }
        return new ProcessStartInfo(u.AbsoluteUri) { UseShellExecute = true };
    }
    /// <summary>Only web addresses, whatever a document said.</summary>
    public static async Task Open(string url)
    {
        if (!Uri.TryCreate(url, UriKind.Absolute, out var u) || u.Scheme is not ("https" or "http")) return;
        Process.Start(await Way(u));
    }
}
