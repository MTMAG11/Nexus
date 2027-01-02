using Avalonia;
using Avalonia.Controls;
using Avalonia.Media;
using Avalonia.Media.Imaging;
using Avalonia.Platform;
using Avalonia.Threading;
using SkiaSharp;
namespace Nexus;

/// <summary>One picture of the library, a pixel scene or a picture of the student's own, filling its place. It moves only where it is the one large picture, and only while the window is looked at.</summary>
sealed class Art : Control
{
    static readonly Dictionary<string, WeakReference<Bitmap>> kept = []; static readonly Dictionary<string, (Bitmap[] Frames, int[] Ms)> scenes = [];
    static string Place(string f) => Path.Combine(AppContext.BaseDirectory, "Art", f);
    static Bitmap? Load(string path, int width = 0)
    {
        var key = path + "|" + width; if (kept.TryGetValue(key, out var w) && w.TryGetTarget(out var b)) return b;
        try { using var s = File.OpenRead(path); b = width > 0 ? Bitmap.DecodeToWidth(s, width) : new Bitmap(s); kept[key] = new(b); return b; } catch (Exception e) when (e is IOException or ArgumentException or InvalidOperationException) { return null; }
    }
    public static bool Still => !Prefs.Flag("moving", true) || (OperatingSystem.IsWindows() && !Motion.Wanted);

    readonly J j; readonly bool moves, wide; readonly int width; readonly IBrush under; Bitmap? image; CancellationTokenSource? playing; static int films; static event Action? Freed; bool near;
    public Art(J j, bool moves = false, bool wide = false, int width = 0)
    {
        this.j = j; this.moves = moves; this.wide = wide; this.width = width; under = Look.Brush(j.Text("color"), "#30323a"); ClipToBounds = true; var pixel = j.Flag("pixel");
        RenderOptions.SetBitmapInterpolationMode(this, pixel ? BitmapInterpolationMode.None : BitmapInterpolationMode.HighQuality); Avalonia.Automation.AutomationProperties.SetAccessibilityView(this, Avalonia.Automation.AccessibilityView.Raw);
        var f = j.Text("file");
        switch (j.Text("kind")) { case "art": image = Load(Place(f + (wide ? "-wide.jpg" : "-still.jpg")), width); break; case "scene": image = Load(Place(f + ".png")); break; case "picture": _ = Own(j.Text("id")); break; }
    }
    async Task Own(string id) { try { var p = await Engine.Ask("picture", ("id", id)); if (p.Maybe("path") is { } at) image = Load(at, width); else if (p.Maybe("data") is { } d) image = await Task.Run(() => new Bitmap(new MemoryStream(Convert.FromBase64String(d)))); InvalidateVisual(); } catch (Exception e) when (e is Refused or FormatException or ArgumentException) { } }
    public override void Render(DrawingContext c)
    {
        var to = new Rect(Bounds.Size); c.FillRectangle(under, to); if (image == null || to.Width < 1 || to.Height < 1) return;
        var s = image.Size; var k = Math.Max(to.Width / s.Width, to.Height / s.Height) * Math.Max(1, j.Num("zoom", 1)); double w = to.Width / k, h = to.Height / k;
        c.DrawImage(image, new Rect((s.Width - w) * Math.Clamp(j.Num("x", .5), 0, 1), (s.Height - h) * Math.Clamp(j.Num("y", .5), 0, 1), w, h), to);
    }
    protected override void OnAttachedToVisualTree(VisualTreeAttachmentEventArgs e) { base.OnAttachedToVisualTree(e); if (!moves) return; Shell.Awake += Turn; Freed += Turn; EffectiveViewportChanged += Scrolled; Turn(); }
    protected override void OnDetachedFromVisualTree(VisualTreeAttachmentEventArgs e) { base.OnDetachedFromVisualTree(e); if (!moves) return; Shell.Awake -= Turn; Freed -= Turn; EffectiveViewportChanged -= Scrolled; near = false; Stop(); }
    /// <summary>A picture that is scrolled out of sight stands still: each film costs a thread and its pictures.</summary>
    void Scrolled(object? s, Avalonia.Layout.EffectiveViewportChangedEventArgs e) { var on = e.EffectiveViewport.Intersects(new Rect(Bounds.Size)); if (on == near) return; near = on; Turn(); }
    void Stop() { playing?.Cancel(); playing = null; }
    void Turn()
    {
        if (!Shell.IsAwake || Still || !near) { Stop(); return; }
        if (playing != null) return; if (j.Text("kind") == "art" && films >= 4) return; playing = new(); var t = playing.Token; var f = j.Text("file");
        if (j.Text("kind") == "scene") _ = Scene(Place(f + ".gif"), t); else if (j.Text("kind") == "art" && OperatingSystem.IsWindows() && File.Exists(Place(f + ".mp4"))) new Thread(() => Play(Place(f + ".mp4"), t)) { IsBackground = true, Name = "film", Priority = ThreadPriority.BelowNormal }.Start();
    }
    void Show(Bitmap b, CancellationToken t) { if (t.IsCancellationRequested) return; image = b; InvalidateVisual(); }

    async Task Scene(string path, CancellationToken t)
    {
        if (!scenes.TryGetValue(path, out var s)) { try { s = await Task.Run(() => Frames(path)); } catch (Exception e) when (e is IOException or InvalidDataException) { return; } scenes[path] = s; }
        try { for (var i = 0; !t.IsCancellationRequested && s.Frames.Length > 1; i = (i + 1) % s.Frames.Length) { Show(s.Frames[i], t); await Task.Delay(s.Ms[i], t); } } catch (OperationCanceledException) { }
    }
    static unsafe (Bitmap[], int[]) Frames(string path)
    {
        using var c = SKCodec.Create(path) ?? throw new InvalidDataException(); var info = new SKImageInfo(c.Info.Width, c.Info.Height, SKColorType.Bgra8888, SKAlphaType.Premul); var n = Math.Max(1, c.FrameCount); var all = new Bitmap[n]; var ms = new int[n]; using var one = new SKBitmap(info);
        for (var i = 0; i < n; i++)
        {
            c.GetPixels(info, one.GetPixels(), new SKCodecOptions(i, i > 0 ? i - 1 : -1)); all[i] = new Bitmap(PixelFormat.Bgra8888, AlphaFormat.Premul, one.GetPixels(), new PixelSize(info.Width, info.Height), new Vector(96, 96), info.RowBytes);
            ms[i] = c.FrameCount > 0 ? Math.Max(40, c.FrameInfo[i].Duration) : 1000;
        }
        return (all, ms);
    }
    /// <summary>Three pictures take turns, so the one being written is never the one being drawn.</summary>
    unsafe void Play(string path, CancellationToken t)
    {
        Interlocked.Increment(ref films);          // each film is decoded on a thread of its own: at most four at a time, the others stand still
        try
        {
            using var f = new Film(path); var ring = Enumerable.Range(0, 3).Select(_ => new WriteableBitmap(new PixelSize(f.Width, f.Height), new Vector(96, 96), PixelFormat.Bgra8888, AlphaFormat.Opaque)).ToArray(); var i = 0; var clock = System.Diagnostics.Stopwatch.StartNew();
            while (!t.IsCancellationRequested)
            {
                var b = ring[i++ % 3]; bool more; using (var l = b.Lock()) more = f.Next((byte*)l.Address, l.RowBytes);
                if (!more) { f.Again(); clock.Restart(); continue; }
                var wait = f.At / 10000 - clock.ElapsedMilliseconds; if (wait > 0) t.WaitHandle.WaitOne((int)Math.Min(wait, 500));
                Dispatcher.UIThread.Post(() => Show(b, t), DispatcherPriority.Background);
            }
        }
        catch (Exception e) { System.Diagnostics.Trace.WriteLine("film: " + e.Message); if (Prefs.Text("log") is { } at) try { File.AppendAllText(at, $"film {e.Message}\n"); } catch (IOException) { } }        // an edition of Windows without its media parts: the still picture stays
        finally { Interlocked.Decrement(ref films); Dispatcher.UIThread.Post(() => Freed?.Invoke()); }
    }
}
/// <summary>Windows' own setting "Animation effects".</summary>
static partial class Motion
{
    [System.Runtime.InteropServices.LibraryImport("user32", EntryPoint = "SystemParametersInfoW")] [return: System.Runtime.InteropServices.MarshalAs(System.Runtime.InteropServices.UnmanagedType.Bool)] private static partial bool Ask(uint what, uint a, out int on, uint b);
    public static bool Wanted => Prefs.Flag("move anyway") || !Ask(0x1042, 0, out var on, 0) || on != 0;
}
