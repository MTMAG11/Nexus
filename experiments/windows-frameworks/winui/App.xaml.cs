using System; using System.IO; using System.Linq; using Microsoft.UI.Xaml; using Microsoft.UI.Xaml.Controls; using Microsoft.UI.Xaml.Media;
namespace TryWinUI;
public partial class App : Application { Window w; public App() { UnhandledException += (_, e) => File.WriteAllText(Environment.GetCommandLineArgs()[1] + ".error", e.Exception?.ToString() ?? e.Message); InitializeComponent(); }
  protected override void OnLaunched(LaunchActivatedEventArgs e) {
    var list = new ListView { ItemsSource = Enumerable.Range(1, 400).Select(i => $"Assignment {i}\nBiology 2 · Tomorrow").ToList() };
    var grid = new Grid(); grid.RowDefinitions.Add(new RowDefinition()); grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto }); var b = new Button { Content = "Add a task", Margin = new Thickness(12) }; Grid.SetRow(b, 1); grid.Children.Add(list); grid.Children.Add(b);
    w = new Window { Title = "try-winui", Content = grid, SystemBackdrop = new MicaBackdrop() }; int n = 0; EventHandler<object> h = null;
    h = (_, _) => { if (++n == 3) { CompositionTarget.Rendering -= h; File.WriteAllText(Environment.GetCommandLineArgs()[1], DateTimeOffset.UtcNow.ToUnixTimeMilliseconds().ToString()); } };
    list.Loaded += (_, _) => CompositionTarget.Rendering += h; w.AppWindow.Resize(new(900, 640)); w.Activate(); } }
