using System; using System.IO; using System.Linq; using Avalonia; using Avalonia.Controls; using Avalonia.Controls.ApplicationLifetimes; using Avalonia.Themes.Fluent;
class A : Application { public static string To; public override void Initialize() => Styles.Add(new FluentTheme());
  public override void OnFrameworkInitializationCompleted() {
    var list = new ListBox { ItemsSource = Enumerable.Range(1, 400).Select(i => $"Assignment {i}\nBiology 2 · Tomorrow").ToList() };
    var dock = new DockPanel(); var b = new Button { Content = "Add a task", Margin = new Thickness(12) }; DockPanel.SetDock(b, Dock.Bottom); dock.Children.Add(b); dock.Children.Add(list);
    var w = new Window { Title = "try-avalonia", Width = 900, Height = 640, Content = dock };
    w.Opened += (_, _) => w.RequestAnimationFrame(_ => w.RequestAnimationFrame(_ => File.WriteAllText(To, DateTimeOffset.UtcNow.ToUnixTimeMilliseconds().ToString())));
    ((IClassicDesktopStyleApplicationLifetime)ApplicationLifetime).MainWindow = w; base.OnFrameworkInitializationCompleted(); } }
static class P { [STAThread] static void Main(string[] a) { A.To = a[0]; AppBuilder.Configure<A>().UsePlatformDetect().StartWithClassicDesktopLifetime(a); } }
