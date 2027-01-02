using Avalonia;
using Avalonia.Automation;
using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Threading;
using static Nexus.Ui;
namespace Nexus;

/// <summary>A page: its name, how it is built from what the engine says now, and what it is called when its scroll position is kept.</summary>
sealed record Page(string Key, Func<Task<Control>> Build, bool Fixed = false);

/// <summary>The window: places at the left, search on top, the page, and beside it the piece of work that was chosen.</summary>
sealed class Shell : Window
{
    public static Shell? Here; public static Look Look = new(J.Empty); public static J? Account; public static string Today = DateTime.Now.ToString("yyyy-MM-dd"); public static int Due; public static J? Timer; public static J? Studio; public static J? School; public static bool Held;
    public static string? Shown; public static bool IsAwake, Comparing; public static event Action? Awake; public static bool Quitting;
    static Page page = Pages.Today; static readonly Stack<Page> before = []; static int turn; static readonly Dictionary<string, Vector> scrolls = [];
    readonly Grid root = new(), body = new(); readonly ContentControl side = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch }, main = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch }, beside = new() { HorizontalContentAlignment = HorizontalAlignment.Stretch, VerticalContentAlignment = VerticalAlignment.Stretch }, notices = new(), back = new();
    readonly Panel over = new(); readonly TextBox find = new() { PlaceholderText = "Search", MaxWidth = 440, MinWidth = 180, HorizontalAlignment = HorizontalAlignment.Stretch }; readonly ContentControl add = new(); readonly Border top = new(), shade = new() { HorizontalAlignment = HorizontalAlignment.Left }; string? dressed; DispatcherTimer? fades; CancellationTokenSource? sharing;
    static bool Narrow => Here!.Bounds.Width < 1080; static bool Thin => Here!.Bounds.Width < 900; public static J[] Courses = [];
    /// <summary>The side bar, and the same margin round every page.</summary>
    public static double SideWide => Thin ? 66 : 224; public static double Inset => Here!.Bounds.Width - SideWide < 740 ? 22 : 36;

    public Shell()
    {
        Here = this; Title = "Nexus"; MinWidth = 640; MinHeight = 480; Width = Prefs.Num("width", 1180); Height = Prefs.Num("height", 780); WindowStartupLocation = Placed() ? WindowStartupLocation.Manual : WindowStartupLocation.CenterScreen; Content = root; ExtendClientAreaToDecorationsHint = true; ExtendClientAreaTitleBarHeightHint = 48;
        // The name stands in our own bar already, and Windows programs have no button for the full screen.
        Avalonia.Controls.Chrome.WindowDrawnDecorations.SetTitleBarDecorations(this, Avalonia.Controls.Chrome.TitleBarDecorations.MinimizeButton | Avalonia.Controls.Chrome.TitleBarDecorations.MaximizeButton | Avalonia.Controls.Chrome.TitleBarDecorations.CloseButton);
        try { Icon = new WindowIcon(Path.Combine(AppContext.BaseDirectory, "nexus.ico")); } catch (Exception) { }
        root.RowDefinitions = new RowDefinitions("48,*"); body.ColumnDefinitions = new ColumnDefinitions("Auto,*,Auto"); Grid.SetRow(body, 1); Grid.SetRowSpan(back, 2); Grid.SetRowSpan(over, 2); Grid.SetRowSpan(notices, 2);
        Grid.SetColumn(main, 1); Grid.SetColumn(beside, 2); body.Children.AddRange([side, main, beside]); notices.VerticalAlignment = VerticalAlignment.Bottom; notices.HorizontalAlignment = HorizontalAlignment.Center;
        Grid.SetRowSpan(shade, 2); root.Children.AddRange([back, shade, top, body, notices, over]); over.IsVisible = false;
        find.TextChanged += (_, _) => { var t = find.Text ?? ""; if (t.Trim().Length > 0) { if (page.Key != "search") { before.Push(page); page = Pages.Search(() => find.Text ?? ""); } _ = Render(); } else if (page.Key == "search") Back(); };
        find.KeyDown += (_, e) => { if (e.Key == Key.Escape) { find.Text = ""; e.Handled = true; } };
        Activated += (_, _) => Wake(true); Deactivated += (_, _) => Wake(false); PropertyChanged += (_, e) => { if (e.Property == WindowStateProperty) Wake(IsActive && WindowState != WindowState.Minimized); };
        // Never larger than the screen it opens on, whatever was remembered from another one.
        if (((WindowStartupLocation == WindowStartupLocation.Manual ? Screens.ScreenFromPoint(Position + new PixelPoint(60, 20)) : null) ?? Screens.Primary ?? Screens.All.FirstOrDefault()) is { } screen) { Width = Math.Max(MinWidth, Math.Min(Width, screen.WorkingArea.Width / screen.Scaling - 24)); Height = Math.Max(MinHeight, Math.Min(Height, screen.WorkingArea.Height / screen.Scaling - 24)); }
        // Pages are laid out for the width they have: again when it has settled, at once where the form changes.
        var was = (false, false); var width = 0.0; var settle = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(90) }; settle.Tick += (_, _) => { settle.Stop(); if (Math.Abs(width - Bounds.Width) >= 1) { width = Bounds.Width; _ = Render(); } };
        SizeChanged += (_, _) => { if ((Narrow, Thin) != was) { was = (Narrow, Thin); width = Bounds.Width; Frame(); _ = Render(); } else { settle.Stop(); settle.Start(); } };
        if (Prefs.Flag("large")) WindowState = WindowState.Maximized;
        Closing += (_, e) => { Prefs.Set("large", WindowState == WindowState.Maximized); if (WindowState == WindowState.Normal) { Prefs.Set("width", Bounds.Width); Prefs.Set("height", Bounds.Height); Prefs.Set("x", (double)Position.X); Prefs.Set("y", (double)Position.Y); } if (!Quitting && e.CloseReason is not (WindowCloseReason.OSShutdown or WindowCloseReason.ApplicationShutdown) && Prefs.Flag("tray", true) && System_.Here) { e.Cancel = true; Hide(); } };
        // Held down to see what it was before Studio: let go anywhere, and the page is back.
        AddHandler(PointerReleasedEvent, (_, _) => { if (Comparing) { Comparing = false; _ = Compare(false); } }, Avalonia.Interactivity.RoutingStrategies.Tunnel | Avalonia.Interactivity.RoutingStrategies.Bubble, true);
        AddHandler(KeyDownEvent, Keys, Avalonia.Interactivity.RoutingStrategies.Tunnel);
        var minute = new DispatcherTimer { Interval = TimeSpan.FromSeconds(15) }; minute.Tick += (_, _) => _ = Live(); minute.Start();
        knock.VerticalAlignment = VerticalAlignment.Bottom; knock.HorizontalAlignment = HorizontalAlignment.Right; Grid.SetRowSpan(knock, 2); root.Children.Insert(root.Children.IndexOf(over), knock); Grid.SetRowSpan(Paper, 2); root.Children.Add(Paper);
        var door = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2) }; door.Tick += (_, _) => _ = Tend(); door.Start();
    }
    /// <summary>Where it was, if that is still on a screen: one may have been unplugged since.</summary>
    bool Placed()
    {
        if (!System_.Here || double.IsNaN(Prefs.Num("x", double.NaN)) || App.Args.Contains("--pictures")) return false; var p = new PixelPoint((int)Prefs.Num("x", 0), (int)Prefs.Num("y", 0));
        if (!Screens.All.Any(s => s.WorkingArea.Contains(p + new PixelPoint(60, 20)))) return false; Position = p; return true;
    }
    void Wake(bool on) { if (on == IsAwake) return; IsAwake = on; Awake?.Invoke(); if (on) _ = Live(true); }

    // MARK: Asking and doing

    static int revision = -1;
    public static async Task<J> Ask(string what, params (string, object?)[] more)
    {
        var r = await Engine.Ask(what, [.. more, ("dark", Application.Current?.PlatformSettings?.GetColorValues().ThemeVariant == Avalonia.Platform.PlatformThemeVariant.Dark)]);
        if (r.Obj("notice") is { } n) Say(n.Text("text"), n.Flag("undo")); return r;
    }
    /// <summary>Does something, then shows what is true now. Null when the engine refused; the reason has been said.</summary>
    public static async Task<J?> Act(string what, params (string, object?)[] more)
    {
        try { var r = await Ask(what, more); if (what == "done" && more.Any(m => m is ("done", true)) && more.FirstOrDefault(m => m.Item1 == "ref").Item2 is string w) Reminders.Forget(w); await Refresh(); _ = Reminders.Plan(); if (!what.StartsWith("sharing")) Here?.Soon(); return r; } catch (Refused e) { Say(e.Message, bad: true); return null; }
    }
    /// <summary>Something only tried in Studio: nothing is shared, no reminder moves.</summary>
    public static async Task Try(string what, params (string, object?)[] more) { try { await Ask(what, more); await Refresh(); } catch (Refused e) { Say(e.Message, bad: true); } }
    public static async Task OpenStudio() { Shown = null; if (page.Key is not ("courses" or "today")) Go(Pages.Today); await Try("studio.open"); }
    /// <summary>While it is held, the page shows what it was.</summary>
    public static Task Compare(bool on) => Try("studio.compare", ("on", on));
    public static Task EndStudio(bool keep) => Act("studio.close", ("keep", keep));
    public static readonly Confetti Paper = new();
    public static async Task Refresh()
    {
        var s = await Ask("state"); Look = new Look(s.Obj("look") ?? J.Empty); Account = s.Obj("account"); Today = s.Text("today"); Due = s.Int("due"); HomeServer.Settle(Account?.Text("id")); School = s.Obj("school"); Courses = s.List("courses"); Timer = s.Obj("focus"); Studio = s.Obj("studio"); revision = s.Int("revision"); Tray.Update(); if (Here is { } h) { h.Frame(); await h.Render(); }
    }
    static long readAt = -700_000, visited = -400_000;
    /// <summary>Reads the school. Several minutes the first time; what is found shows as it comes.</summary>
    public static async Task ReadSchool()
    {
        if (School?.Flag("reading") == true) return; readAt = Environment.TickCount64; void More() { if (Here is { } h) _ = h.Live_(); } SchoolWeb.News += More;
        try { var r = Engine.Ask("school.read"); await Task.Delay(300); More(); await r; } catch (Refused e) { Say(e.Message, bad: true); } finally { SchoolWeb.News -= More; } if (Here is { } w) { await w.Live_(); _ = Reminders.Plan(); w.Soon(); }
    }
    /// <summary>Something may have been handed in on that page: read again, but not every time a page is glanced at.</summary>
    public static void Visited() { if (School?.Flag("signedIn") == true && Environment.TickCount64 - visited > 300_000) { visited = Environment.TickCount64; _ = ReadSchool(); } }
    bool again; public async Task Live_() { if (Occupied) { if (again) return; again = true; while (Occupied) await Task.Delay(1000); again = false; } await Refresh(); }
    void Soon() { sharing?.Cancel(); sharing = new(); var t = sharing.Token; _ = Task.Delay(3000, t).ContinueWith(_ => Dispatcher.UIThread.Post(() => _ = Share()), t, TaskContinuationOptions.OnlyOnRanToCompletion, TaskScheduler.Default); }
    static async Task Share() { try { if ((await Engine.Ask("sharing")).Flag("on")) { await Engine.Ask("sharing.now"); await Refresh(); } } catch (Refused) { } }
    /// <summary>Every few seconds while the program runs: the browser may have said something, the minute has turned, another device may have left something.</summary>
    /// <summary>Whether a new device of the student's wants in. Asked on whatever page they are on.</summary>
    readonly ContentControl knock = new(); int rest; bool tending; string knocked = "";
    async Task Tend()
    {
        if (tending || !IsVisible || Account == null || rest-- > 0) return; tending = true;
        try
        {
            var r = await Engine.Ask("drive.tend"); rest = Math.Max(0, r.Int("wait") / 2 - 1); var a = r.Obj("ask"); var now = a?.Text("digits") ?? ""; if (now == knocked) return; knocked = now;
            knock.Content = a == null ? null : Pages.Knock(a.Text("name"), now, () => { knock.Content = null; });
        }
        catch (Refused) { rest = 10; } finally { tending = false; }
    }
    public async Task Live(bool back = false)
    {
        try
        {
            if (Account == null) return; if (Directory.Exists(Path.Combine(Bridge.Home() ?? "", "Inbox"))) await Engine.Ask("inbox");
            var s = await Engine.Ask("state"); if (s.Int("revision") != revision && !Occupied) { await Refresh(); _ = Reminders.Plan(); }
            if (School is { } sc && sc.Flag("due") && !sc.Flag("signedOut") && Environment.TickCount64 - readAt > 600_000) _ = ReadSchool();
            if ((await Engine.Ask("sharing.look", ("again", back))).Flag("news")) await Share();
        }
        catch (Refused) { }
    }

    /// <summary>Somebody is writing, choosing or dragging: the page waits with being built anew, or their words would go with it.</summary>
    bool Occupied => Held || over.IsVisible || FocusManager?.GetFocusedElement() is { } f && (f is TextBox t && t != find || f is ComboBox { IsDropDownOpen: true });
    public static bool Before => before.Count > 0;

    // MARK: Moving about

    public static void Go(Page p) { before.Clear(); page = p; if (Here is { } h) { if (p.Key != "search" && h.find.Text is { Length: > 0 }) h.find.Text = ""; h.Frame(); _ = h.Render(); } }
    public static void Into(Page p) { if (p.Key == page.Key) return; before.Push(page); page = p; if (Here is { } h) { h.Frame(); _ = h.Render(); } }
    public static void Back() { if (before.Count == 0) return; page = before.Pop(); if (Here is { } h) { if (h.find.Text is { Length: > 0 } && page.Key != "search") h.find.Text = ""; h.Frame(); _ = h.Render(); } }
    public static void Show(string? id) { Shown = id == Shown ? null : id; _ = Here?.Render(); }
    public static string At => page.Key;
    void Keys(object? _, KeyEventArgs e)
    {
        var ctrl = e.KeyModifiers.HasFlag(KeyModifiers.Control) || e.KeyModifiers.HasFlag(KeyModifiers.Meta);
        if (e.Key == Key.Escape) { if (over.IsVisible) Close_(); else if (Studio != null) _ = EndStudio(false); else if (Shown != null) Show(null); else if (before.Count > 0 && FocusManager?.GetFocusedElement() is not TextBox) Back(); else return; e.Handled = true; return; }
        if (Account == null || over.IsVisible) return;
        if (e.Key == Key.F5) { _ = Act("sharing.now"); e.Handled = true; return; }
        if (e.KeyModifiers == KeyModifiers.Alt && e.Key == Key.Left) { Back(); e.Handled = true; return; }
        if (!ctrl) return; var typing = FocusManager?.GetFocusedElement() is TextBox; var p = e.Key switch { Key.D1 => Pages.Today, Key.D2 => Pages.Tasks, Key.D3 => Pages.Calendar, Key.D4 => Pages.Courses, Key.D5 => Pages.Projects, Key.D6 => Pages.Focus, Key.D7 => Pages.GPA, Key.D8 when Pages.HasInbox => Pages.Inbox, Key.OemComma => Pages.Settings, _ => null };
        if (p != null) Go(p); else if (e.Key == Key.N) _ = e.KeyModifiers.HasFlag(KeyModifiers.Shift) ? Editors.Event(null, "", Today, 960) : Editors.Add(); else if (e.Key is Key.F or Key.K) find.Focus(); else if (e.Key == Key.Z && !typing) _ = Studio != null ? Try("studio.undo") : Act("undo"); else return;
        e.Handled = true;
    }

    // MARK: Drawing

    /// <summary>What stays while pages change.</summary>
    void Frame()
    {
        var l = Look; var id = l.J.ToString(); if (dressed != id) { dressed = id; l.Dress(Application.Current!); Background = l.Ground; back.Content = Ground(l); }
        var welcome = Account == null; body.IsVisible = true; side.IsVisible = !welcome; find.IsVisible = !welcome; find.FontFamily = l.Font;
        find.MinHeight = find.Height = 32; find.VerticalAlignment = VerticalAlignment.Center; find.VerticalContentAlignment = VerticalAlignment.Center;
        if (top.Child == null)
        {
            add.VerticalAlignment = VerticalAlignment.Center; add.Margin = new Thickness(8, 0, 0, 0); var mid = Cols("*,Auto", find, add); mid.MaxWidth = 500; var g = Cols("224,*,150", null, mid); mid.Margin = new Thickness(12, 0); top.Child = g; Avalonia.Controls.Chrome.WindowDecorationProperties.SetElementRole(top, Avalonia.Input.WindowDecorationsElementRole.TitleBar);
        }
        var bar = (Grid)top.Child; if (bar.Children.Count > 1) bar.Children.RemoveAt(1); bar.ColumnDefinitions[0].Width = new GridLength(Thin ? 108 : SideWide); find.CornerRadius = l.Pill; find.InnerLeftContent = new Border { Child = Ic.Search.Draw(15, l.Quiet), Margin = new Thickness(11, 0, 2, 0) }; add.Content = welcome ? null : Ui.Button("New", () => _ = Editors.Add(), icon: Ic.Plus).Tip("New task (Ctrl+N)").Named("New task");
        var brand = Across(4, before.Count > 0 ? Ui.Icon(Ic.Back, "Back", Back, keys: "Alt+Left") : new Border { Width = 34, Height = 34, Child = Mark(20, l, l.SideInk).Centre() }, welcome || Thin ? null : Text(l.Title("Nexus"), 15, l.SideInk, head: true)).At(System_.Here ? 10 : 78); brand.VerticalAlignment = VerticalAlignment.Center; if (!welcome) bar.Children.Add(brand);
        shade.IsVisible = !welcome; if (welcome) return;
        shade.Width = SideWide; shade.Background = l.Back == null ? l.Side : Look.Fade(l.Side, .72); var thin = Thin; var root_ = before.Count > 0 && page.Key != "search" ? before.Last().Key : page.Key;
        Tap Line(Control icon, string name, string? key, bool on, Action go, int count = 0, double high = 36, Control? end = null)
        {
            var ink = on ? (l.Selection == "inverse" ? l.Side : l.Ink) : l.SideInk;
            var c = Cols("Auto,*,Auto", new Border { Width = 34, Child = icon }, thin ? null : Text(name, 14, ink, on ? FontWeight.SemiBold : null).At(4), thin ? null : end ?? (count > 0 ? Text($"{count}", 12, on && l.Selection != "inverse" ? l.Accent : ink, FontWeight.SemiBold).At(6, 0, 2) : null));
            var b = new Tap(l, c, go, count > 0 ? $"{name}, {count} due" : name) { MinHeight = high, Padding = new Thickness(5, 0, 8, 0), CornerRadius = l.Pill }; if (key != null || thin) b.Tip(key == null ? name : $"{name} ({key})");
            if (on) b.With(l.Selection == "inverse" ? l.SideInk : Look.Fade(l.SideInk, .13), l.Selection == "inverse" ? l.SideInk : Look.Fade(l.SideInk, .18)); AutomationProperties.SetItemStatus(b, on ? "current" : ""); return b;
        }
        Control Place(Page p, Ic i, string name, string key, int count = 0, Control? end = null) { var on = root_ == p.Key; return Line(i.Draw(19, on ? l.Selection == "inverse" ? l.Side : l.Accent : l.SideInk), name, key, on, () => Go(p), count, end: end); }
        Control? Name(string s) => thin ? new Border { Height = 12 } : Text(l.Title(s), 12, l.SideInk, FontWeight.Medium).At(13, 16, 0, 4);
        var folded = Prefs.Flag("coursesFolded"); var fold = Courses.Length == 0 || thin ? null : new Tap(l, new Border { Width = 24, Height = 24, Child = (folded ? Ic.Next : Ic.Down).Draw(13, l.SideInk).Centre(true) }, () => { Prefs.Set("coursesFolded", !folded); Frame(); }, folded ? "Show the courses" : "Hide the courses") { CornerRadius = l.Pill };
        var places = Down(2, Place(Pages.Today, Ic.Today, "Today", "Ctrl+1"), Place(Pages.Calendar, Ic.Calendar, "Calendar", "Ctrl+3"),
            Name("To do"), Place(Pages.Tasks, Ic.Tasks, "Tasks", "Ctrl+2", Due), Place(Pages.Projects, Ic.Folder, "Projects", "Ctrl+5"), Place(Pages.Focus, Ic.Play, "Focus", "Ctrl+6"),
            Name("School"), Pages.HasInbox ? Place(Pages.Inbox, Ic.Mail, "Inbox", "Ctrl+8") : null, Place(Pages.GPA, Ic.Chart, "Grades", "Ctrl+7"), Place(Pages.Courses, Ic.Courses, "Courses", "Ctrl+4", end: fold));
        if (!folded || thin) foreach (var c in Courses) { var cid = c.Text("id"); places.Children.Add(Line(new Border { Width = 26, Height = 20, CornerRadius = l.Pill == default ? default : new CornerRadius(5), ClipToBounds = true, Child = new Art(c.Obj("cover") ?? c, width: 120), HorizontalAlignment = HorizontalAlignment.Center }, c.Text("name"), null, page.Key == "course " + cid, () => Go(Pages.Course(cid)), high: 32)); }
        var cust = Studio != null; var low = Down(2, Running(), Line(Ic.Look.Draw(19, cust ? l.Accent : l.SideInk), "Customize", null, cust, () => _ = cust ? EndStudio(false) : OpenStudio()), Place(Pages.Settings, Ic.Settings, "Settings", "Ctrl+,")).At(0, 8);
        var g2 = new Grid { RowDefinitions = new RowDefinitions("*,Auto"), Width = SideWide - 16, Margin = new Thickness(8, 4, 8, 10) }; var list = new ScrollViewer { Content = places, HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Disabled, Offset = rolled }; list.ScrollChanged += (_, _) => rolled = list.Offset; Grid.SetRow(low, 1); g2.Children.AddRange([list, low]); side.Content = g2; side.VerticalContentAlignment = VerticalAlignment.Stretch;
    }
    Vector rolled;
    /// <summary>What is left of the focus session, wherever one is.</summary>
    static Control? Running()
    {
        if (Timer is not { } t || page.Key == "focus") return null; var l = Look; var time = new Countdown(t, 0, false, l.Accent); var name = t.Flag("rest") ? "Break" : t.Text("title") is { Length: > 0 } n ? n : "Focus";
        return new Tap(l, Thin ? time : Cols("*,Auto", Text(name, 13, l.SideInk), time.At(8, 0, 0)), () => Go(Pages.Focus), "Focus session: " + name) { MinHeight = 40, Padding = new Thickness(Thin ? 2 : 12, 6), Margin = new Thickness(0, 8, 0, 0) }.With(Look.Fade(l.Accent, .16), Look.Fade(l.Accent, .26));
    }
    public static Control Mark(double s, Look l, IBrush ink) => new Viewbox { Width = s, Height = s, Child = new Canvas { Width = 24, Height = 24, Children = { new Avalonia.Controls.Shapes.Path { Data = Geometry.Parse("M2.38 1.94L7.10 1.94L21.62 22.06L16.90 22.06z"), Fill = Look.Fade(ink, .55) }, new Avalonia.Controls.Shapes.Path { Data = Geometry.Parse("M2.74 1.94h2.85a1.51 1.51 0 0 1 1.51 1.51v17.10a1.51 1.51 0 0 1 -1.51 1.51h-2.85a1.51 1.51 0 0 1 -1.51 -1.51v-17.10a1.51 1.51 0 0 1 1.51 -1.51zM18.41 10.04h2.85a1.51 1.51 0 0 1 1.51 1.51v9.00a1.51 1.51 0 0 1 -1.51 1.51h-2.85a1.51 1.51 0 0 1 -1.51 -1.51v-9.00a1.51 1.51 0 0 1 1.51 -1.51z"), Fill = ink }, new Avalonia.Controls.Shapes.Path { Data = Geometry.Parse("M16.19 4.52a3.65 3.65 0 1 0 7.30 0a3.65 3.65 0 1 0 -7.30 0z"), Fill = l.Accent } } } };
    /// <summary>What lies under everything: the theme's colour, and its picture or gradient if it has one.</summary>
    public static Control Ground(Look l, bool small = false)
    {
        var p = new Panel { Background = l.Ground }; if (l.Back is not { } b) return p; var a = Math.Clamp(b.Num("opacity", .3), 0, 1);
        if (b.Obj("art") is { } art) { var c = new Art(art, wide: !small, width: small ? 400 : 0) { Opacity = a }; if (b.Num("blur") > 0 && !small) c.Effect = new BlurEffect { Radius = b.Num("blur") }; p.Children.Add(c); }
        else if (b.Text("kind") == "gradient") { var r = b.Num("angle", 180) * Math.PI / 180; double x = Math.Sin(r) / 2, y = -Math.Cos(r) / 2; p.Children.Add(new Border { Opacity = a, Background = new LinearGradientBrush { StartPoint = new RelativePoint(.5 - x, .5 - y, RelativeUnit.Relative), EndPoint = new RelativePoint(.5 + x, .5 + y, RelativeUnit.Relative), GradientStops = { new GradientStop(Look.Hex(b.Text("color")), 0), new GradientStop(Look.Hex(b.Text("color2")), 1) } } }); }
        else if (b.Text("color") is { Length: > 0 } col) p.Children.Add(new Border { Opacity = a, Background = Look.Brush(col) }); return p;
    }
    /// <summary>Builds the page again from what the engine says now. Whatever was built for an earlier question is thrown away.</summary>
    public async Task Render()
    {
        var t = ++turn; var p = page;
        try
        {
            if (Account == null && p.Key is not ("signin" or "otherways")) { main.Content = await Pages.Welcome(); beside.Content = null; return; }
            var made = await p.Build(); var studio = Studio != null; var pane = studio ? await Pages.StudioPanel() : Shown == null ? null : await Pages.Pane(Shown); if (t != turn) return; if (!studio && Shown != null && pane == null) Shown = null;
            if (main.Content is Control { Tag: string key } old && Find(old) is { } s) scrolls[key] = s.Offset;
            Control c = p.Fixed ? made : new ScrollViewer { Content = new Border { Child = made, Padding = new Thickness(Inset, 12, Inset, 36) }, HorizontalScrollBarVisibility = Avalonia.Controls.Primitives.ScrollBarVisibility.Disabled };
            c.Tag = p.Key; main.Content = c; if (scrolls.TryGetValue(p.Key, out var at) && Find(c) is { } v) { v.Offset = at; Dispatcher.UIThread.Post(() => v.Offset = at, DispatcherPriority.Loaded); }
            if (Studied(beside.Content as Control) is { Tag: string studied } was) scrolls[studied] = was.Offset; if (studio && Studied(pane) is { Tag: string here } shelf && scrolls.TryGetValue(here, out var then)) Dispatcher.UIThread.Post(() => shelf.Offset = then, DispatcherPriority.Loaded);
            // Beside the page where there is room, over it where there is not.
            beside.Content = pane == null ? null : new Border { Width = Narrow ? 392 : Studio != null ? 430 : 400, Margin = new Thickness(0, 6, 12, 12), Child = pane }; Grid.SetColumn(beside, Narrow ? 1 : 2); beside.HorizontalAlignment = HorizontalAlignment.Right; beside.IsVisible = pane != null;
        }
        catch (Refused e) { if (t == turn) main.Content = Nothing("This cannot be shown", e.Message); }
    }
    static ScrollViewer? Studied(Control? c) => c is Border { Child: Border { Child: Grid g } } ? g.Children.OfType<ScrollViewer>().FirstOrDefault(s => s.Tag is string) : null;
    static ScrollViewer? Find(Control c) => c as ScrollViewer ?? (c is Panel p ? p.Children.OfType<ScrollViewer>().FirstOrDefault() : null);

    // MARK: Notices and questions

    public static void Say(string text, bool undo = false, bool bad = false)
    {
        if (Here is not { } h || text.Length == 0) return; var l = Look; var box = new Border { Background = l.Ink, CornerRadius = l.Control, Padding = new Thickness(16, 6, undo ? 6 : 16, 6), MinHeight = 44, Margin = new Thickness(24), BoxShadow = BoxShadows.Parse("0 4 16 0 #40000000"), Child = Across(12, Text(text, 14, l.Ground, wrap: true).Wide(520), undo ? new Tap(l, Text("Undo", 14, l.Ground, FontWeight.SemiBold), () => _ = Act("undo"), "Undo") { Padding = new Thickness(12, 0), MinHeight = 32 }.With(Look.Fade(l.Ground, .14), Look.Fade(l.Ground, .24)) : null) };
        AutomationProperties.SetLiveSetting(box, AutomationLiveSetting.Polite); AutomationProperties.SetName(box, text); h.notices.Content = box; h.fades?.Stop(); h.fades = new DispatcherTimer { Interval = TimeSpan.FromSeconds(undo || bad ? 8 : 4) }; h.fades.Tick += (_, _) => { h.fades!.Stop(); h.notices.Content = null; }; h.fades.Start();
    }
    public void Clear() => notices.Content = null;
    static Action? closed;
    /// <summary>A question in front of the page. `go` returns true when it is answered.</summary>
    public static Task Question(string title, Control inside, string yes, Func<Task<bool>> go, bool danger = false, double width = 460, string? also = null, Action? alsoGo = null, bool no = true, bool calm = false)
    {
        var h = Here!; var l = Look; var done = new TaskCompletionSource(); Close_(); var busy = false;
        async void Yes() { if (busy) return; busy = true; try { if (await go()) Close_(); } finally { busy = false; } }
        var strong = Ui.Button(yes, Yes, true); if (danger) strong.With(l.Danger, Look.Fade(l.Danger, .85)); strong.IsDefault = true; if (danger) ((StackPanel)strong.Content!).Children.OfType<TextBlock>().First().Foreground = l.Ground;
        var row = Cols("Auto,*,Auto", also == null ? null : Ui.Button(also, () => { Close_(); alsoGo!(); }, ink: calm ? null : l.Danger), null, Across(8, no ? Ui.Button("Cancel", Close_) : null, strong)).At(0, 20);
        var box = new Border { Background = l.Panel, CornerRadius = l.Corner, BorderBrush = l.Panels == "window" ? l.Ink : l.Line, BorderThickness = new Thickness(1), Padding = new Thickness(24, 20, 24, 20), Width = width, MaxHeight = h.Bounds.Height - 60, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, BoxShadow = BoxShadows.Parse("0 12 40 0 #59000000"), Child = new ScrollViewer { Content = Down(14, Text(title, 20, head: true).Role(), inside, row) } }.Named(title);
        KeyboardNavigation.SetTabNavigation(box, KeyboardNavigationMode.Cycle); var dim = new Border { Background = Look.Fade(Brushes.Black, .38) }; dim.PointerPressed += (_, _) => Close_(); h.over.Children.Clear(); h.over.Children.AddRange([dim, box]); h.over.IsVisible = true; closed = () => done.TrySetResult();
        Dispatcher.UIThread.Post(() => { var f = Deep(box).OfType<TextBox>().FirstOrDefault() as Control ?? strong; f.Focus(); if (f is TextBox t) t.CaretIndex = t.Text?.Length ?? 0; }, DispatcherPriority.Loaded); return done.Task;
    }
    static IEnumerable<Avalonia.Visual> Deep(Avalonia.Visual v) => Avalonia.VisualTree.VisualExtensions.GetVisualDescendants(v);
    public static void Close_() { if (Here is not { } h || !h.over.IsVisible) return; h.over.IsVisible = false; h.over.Children.Clear(); var c = closed; closed = null; c?.Invoke(); }
    public static Task Sure(string title, string text, string yes, Func<Task> go) => Question(title, Text(text, 14, wrap: true), yes, async () => { await go(); return true; }, true);
}
static class Sizes { public static T Wide<T>(this T c, double w) where T : Layoutable { c.MaxWidth = w; return c; } }
