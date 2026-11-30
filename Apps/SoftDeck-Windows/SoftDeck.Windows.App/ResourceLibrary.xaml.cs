using System;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using SoftDeck.Windows.Core;

namespace SoftDeck.Windows.App;

public partial class ResourceLibrary : Window
{
    private readonly DesktopResources _resources;
    private readonly AgentLifecycle _lifecycle;
    private sealed record Row(DesktopResource Resource, ImageSource? Icon);

    internal ResourceLibrary(DesktopResources resources, AgentLifecycle lifecycle)
    {
        _resources = resources;
        _lifecycle = lifecycle;
        InitializeComponent();
        Files.Content = UiText.Choose("Add files or applications", "Thêm tệp hoặc ứng dụng");
        Folders.Content = UiText.Choose("Add folder", "Thêm thư mục");
        Website.Content = UiText.Choose("Add website", "Thêm trang web");
        SearchLabel.Text = UiText.Choose("Search", "Tìm kiếm");
        Open.Content = UiText.Choose("Open", "Mở");
        Reveal.Content = UiText.Choose("Reveal location", "Hiện vị trí");
        Rename.Content = UiText.Choose("Rename", "Đổi tên");
        Validate.Content = UiText.Choose("Validate", "Kiểm tra");
        Relink.Content = UiText.Choose("Relink", "Liên kết lại");
        Remove.Content = UiText.Choose("Remove", "Xóa đăng ký");
        Filter.ItemsSource = new[] { UiText.Choose("All resources", "Mọi tài nguyên") }
            .Concat(Enum.GetNames<DesktopResourceKind>());
        Filter.SelectedIndex = 0;
        Share.Content = UiText.Choose("Share with paired phones", "Chia sẻ với điện thoại đã ghép đôi");
        Share.IsEnabled = false;
        Refresh();
    }

    private DesktopResource? Current => (Entries.SelectedItem as Row)?.Resource;

    private void Refresh()
    {
        if (Entries is null || Filter is null || Search is null) return;
        var selected = Current?.Id;
        var rows = _resources.Items.Where(item => (Filter.SelectedIndex <= 0 ||
                (int)item.Kind == Filter.SelectedIndex - 1)
                && item.Name.Contains(Search.Text, StringComparison.CurrentCultureIgnoreCase))
            .OrderBy(item => item.Name, StringComparer.CurrentCultureIgnoreCase)
            .Select(item => new Row(item, IconOf(item))).ToArray();
        Entries.ItemsSource = rows;
        Entries.SelectedItem = rows.FirstOrDefault(row => row.Resource.Id == selected);
    }

    internal static ImageSource? IconOf(DesktopResource item)
    {
        if (item.Kind is DesktopResourceKind.Website or DesktopResourceKind.Folder || !File.Exists(item.Locator))
            return null;
        try
        {
            using var icon = System.Drawing.Icon.ExtractAssociatedIcon(item.Locator);
            return icon is null ? null : Imaging.CreateBitmapSourceFromHIcon(icon.Handle,
                Int32Rect.Empty, BitmapSizeOptions.FromWidthAndHeight(22, 22));
        }
        catch (ArgumentException) { return null; }
        catch (System.ComponentModel.Win32Exception) { return null; }
    }

    private void SearchChanged(object sender, TextChangedEventArgs args) => Refresh();
    private void FilterChanged(object sender, SelectionChangedEventArgs args) => Refresh();
    private void Selected(object sender, SelectionChangedEventArgs args)
    {
        if (NameInput is not null) NameInput.Text = Current?.Name ?? "";
        if (Share is null) return;
        Share.IsEnabled = Current is not null;
        Share.Content = Current?.AllowRemote == true ? UiText.Choose("Stop sharing", "Dừng chia sẻ") :
            UiText.Choose("Share with paired phones", "Chia sẻ với điện thoại đã ghép đôi");
    }

    private void AddFiles(object sender, RoutedEventArgs args)
    {
        var picker = new Microsoft.Win32.OpenFileDialog { Multiselect = true };
        if (picker.ShowDialog(this) == true) Run(() => _resources.Register(picker.FileNames));
    }

    private void AddFolder(object sender, RoutedEventArgs args)
    {
        var picker = new Microsoft.Win32.OpenFolderDialog();
        if (picker.ShowDialog(this) == true) Run(() => _resources.Register([picker.FolderName]));
    }

    private void DropResources(object sender, System.Windows.DragEventArgs args)
    {
        if (args.Data.GetData(System.Windows.DataFormats.FileDrop) is string[] paths && paths.Length <= 32)
            Run(() => _resources.Register(paths));
    }

    private void AddWebsite(object sender, RoutedEventArgs args) =>
        Run(() => { _resources.Register([Address.Text.Trim()]); Address.Clear(); });

    private void RenameItem(object sender, RoutedEventArgs args)
    {
        if (Current is { } item) Run(() => _resources.Rename(item.Id, NameInput.Text));
    }

    private void CheckItem(object sender, RoutedEventArgs args)
    {
        if (Current is { } item) Run(() => Result.Text = _resources.Validate(item.Id).ToString());
    }

    private void RelinkItem(object sender, RoutedEventArgs args)
    {
        if (Current is not { } item) return;
        switch (item.Kind)
        {
            case DesktopResourceKind.Website:
                Run(() => _resources.Relink(item.Id, Address.Text.Trim()));
                break;
            case DesktopResourceKind.Folder:
                var folder = new Microsoft.Win32.OpenFolderDialog();
                if (folder.ShowDialog(this) == true) Run(() => _resources.Relink(item.Id, folder.FolderName));
                break;
            default:
                var file = new Microsoft.Win32.OpenFileDialog();
                if (file.ShowDialog(this) == true) Run(() => _resources.Relink(item.Id, file.FileName));
                break;
        }
    }

    private void RemoveItem(object sender, RoutedEventArgs args)
    {
        if (Current is { } item) Run(() => _resources.Remove(item.Id));
    }

    private void ToggleSharing(object sender, RoutedEventArgs args)
    {
        if (Current is not { } item) return;
        if (!item.AllowRemote && System.Windows.MessageBox.Show(this,
            UiText.Choose($"Allow paired phones to open {item.Name}?", $"Cho phép điện thoại đã ghép đôi mở {item.Name}?"),
            "SoftDeck", MessageBoxButton.YesNo, MessageBoxImage.Question, MessageBoxResult.No) != MessageBoxResult.Yes)
            return;
        Run(() => _resources.SetRemoteAccess(item.Id, !item.AllowRemote));
    }

    private void OpenItem(object sender, RoutedEventArgs args) => Launch(reveal: false);
    private void RevealItem(object sender, RoutedEventArgs args) => Launch(reveal: true);

    private void Launch(bool reveal)
    {
        if (Current is not { } item) return;
        Run(() =>
        {
            if (_lifecycle.Status != AgentStatus.Running)
                throw new InvalidDataException("Start the Agent and release Emergency Stop before opening a resource.");
            var target = _resources.ApprovedForLocalOpen(item.Id);
            OpenNative(target, reveal);
            Result.Text = UiText.Choose("Open request sent to Windows.", "Đã gửi yêu cầu mở tới Windows.");
        });
    }

    internal static void OpenNative(DesktopResource target, bool reveal)
    {
        if (reveal)
        {
            if (target.Kind == DesktopResourceKind.Website) throw new InvalidDataException("No local location.");
            if (Path.GetDirectoryName(target.Locator) is not null)
            {
                RevealInExplorer(target.Locator);
                return;
            }
        }
        using var process = Process.Start(new ProcessStartInfo(target.Locator) { UseShellExecute = true });
    }

    private static void RevealInExplorer(string location)
    {
        var result = SHParseDisplayName(location, IntPtr.Zero, out var item, 0, IntPtr.Zero);
        try
        {
            Marshal.ThrowExceptionForHR(result);
            Marshal.ThrowExceptionForHR(SHOpenFolderAndSelectItems(item, 0, IntPtr.Zero, 0));
        }
        finally { Marshal.FreeCoTaskMem(item); }
    }

    [DllImport("shell32.dll", ExactSpelling = true, CharSet = CharSet.Unicode)]
    private static extern int SHParseDisplayName(string name, IntPtr bind, out IntPtr item, uint flags,
        IntPtr attributes);

    [DllImport("shell32.dll", ExactSpelling = true)]
    private static extern int SHOpenFolderAndSelectItems(IntPtr item, uint count, IntPtr children, uint flags);

    private void Run(Action operation)
    {
        try { Result.Text = ""; operation(); Refresh(); }
        catch (Exception error) when (error is IOException or ArgumentException or UnauthorizedAccessException
            or System.ComponentModel.Win32Exception or COMException)
        {
            Result.Text = UiText.Choose("Could not complete the resource operation. Check availability and permissions.",
                "Không thể hoàn tất thao tác. Kiểm tra tài nguyên và quyền truy cập.");
        }
    }
}
