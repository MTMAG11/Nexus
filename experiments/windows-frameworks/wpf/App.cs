using System; using System.IO; using System.Linq; using System.Windows; using System.Windows.Controls;
static class P { [STAThread] static void Main(string[] a) {
  var app = new Application { ThemeMode = ThemeMode.System };
  var list = new ListView { ItemsSource = Enumerable.Range(1, 400).Select(i => $"Assignment {i}\nBiology 2 · Tomorrow").ToList() };
  var dock = new DockPanel(); var b = new Button { Content = "Add a task", Margin = new Thickness(12) }; DockPanel.SetDock(b, Dock.Bottom); dock.Children.Add(b); dock.Children.Add(list);
  var w = new Window { Title = "try-wpf", Width = 900, Height = 640, Content = dock };
  w.ContentRendered += (_, _) => File.WriteAllText(a[0], DateTimeOffset.UtcNow.ToUnixTimeMilliseconds().ToString()); app.Run(w); } }
