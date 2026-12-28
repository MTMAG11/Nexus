// Stands for every shell around a web page, Tauri among them: the page's processes are the same, only this window around them differs.
using System; using System.IO; using System.Linq; using System.Windows.Forms; using Microsoft.Web.WebView2.WinForms; using Microsoft.Web.WebView2.Core;
static class P { [STAThread] static void Main(string[] a) { var f = new Form { Text = "try-webview", Width = 900, Height = 640 }; var v = new WebView2 { Dock = DockStyle.Fill }; f.Controls.Add(v);
  f.Shown += async (_, _) => { var env = await CoreWebView2Environment.CreateAsync(null, Path.Combine(Path.GetTempPath(), "try-webview")); await v.EnsureCoreWebView2Async(env);
    v.CoreWebView2.WebMessageReceived += (_, _) => File.WriteAllText(a[0], DateTimeOffset.UtcNow.ToUnixTimeMilliseconds().ToString());
    v.CoreWebView2.NavigateToString("<body style='font:14px Segoe UI'>" + string.Concat(Enumerable.Range(1, 400).Select(i => $"<p>Assignment {i}<br>Biology 2 · Tomorrow</p>")) + "<button>Add a task</button><script>requestAnimationFrame(()=>requestAnimationFrame(()=>chrome.webview.postMessage('x')))</script>"); };
  Application.Run(f); } }
