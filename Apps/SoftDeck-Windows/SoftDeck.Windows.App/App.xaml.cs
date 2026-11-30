using System.Drawing;
using System.Threading;
using System.Windows;
using SoftDeck.Windows.Core;
using Tray = System.Windows.Forms;

namespace SoftDeck.Windows.App;

public partial class AgentApplication : System.Windows.Application
{
    private Mutex? _instance;
    private Tray.NotifyIcon? _tray;
    private bool _ownsInstance;
    private bool _quitting;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);
        _instance = new Mutex(false, @"Local\SoftDeck.Windows.Agent");
        try { _ownsInstance = _instance.WaitOne(0); }
        catch (AbandonedMutexException) { _ownsInstance = true; }
        if (!_ownsInstance)
        {
            System.Windows.MessageBox.Show(UiText.Choose("SoftDeck is already in the notification area.",
                "SoftDeck đang chạy trong vùng thông báo."), "SoftDeck");
            Shutdown();
            return;
        }

        var lifecycle = new AgentLifecycle(WindowsAudio.Execute);
        var window = new Dashboard(lifecycle);
        MainWindow = window;
        window.Closing += (_, args) =>
        {
            if (_quitting) return;
            args.Cancel = true;
            window.Hide();
        };

        var menu = new Tray.ContextMenuStrip();
        menu.Items.Add(UiText.Choose("Open Dashboard", "Mở bảng điều khiển"), null, (_, _) => ShowDashboard(window));
        menu.Items.Add(UiText.Choose("Emergency Stop", "Dừng khẩn cấp"), null, (_, _) => window.StopImmediately());
        menu.Items.Add(new Tray.ToolStripSeparator());
        menu.Items.Add(UiText.Choose("Quit", "Thoát"), null, (_, _) =>
        {
            lifecycle.Stop();
            window.StopNetwork();
            _quitting = true;
            Shutdown();
        });
        _tray = new Tray.NotifyIcon
        {
            Icon = SystemIcons.Application,
            ContextMenuStrip = menu,
            Text = "SoftDeck Agent",
            Visible = true
        };
        _tray.DoubleClick += (_, _) => ShowDashboard(window);
        ShowDashboard(window);
    }

    private static void ShowDashboard(Window window)
    {
        window.Show();
        if (window.WindowState == WindowState.Minimized) window.WindowState = WindowState.Normal;
        window.Activate();
    }

    protected override void OnExit(ExitEventArgs e)
    {
        (MainWindow as Dashboard)?.StopNetwork();
        if (_tray is not null)
        {
            _tray.Visible = false;
            _tray.ContextMenuStrip?.Dispose();
            _tray.Dispose();
        }
        if (_ownsInstance) _instance?.ReleaseMutex();
        _instance?.Dispose();
        base.OnExit(e);
    }
}
