using System;
using System.Globalization;
using System.IO;
using System.Text.Json;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Automation.Peers;
using SoftDeck.Windows.Core;

namespace SoftDeck.Windows.App;

internal static class UiText
{
    public static string Choose(string english, string vietnamese) =>
        CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "vi" ? vietnamese : english;
}

public partial class Dashboard : Window
{
    private readonly AgentLifecycle _lifecycle;
    private DesktopResources? _resources;
    private MobileConnection? _mobile;
    private WindowsDecks? _decks;
    private WindowsLanStore? _trust;
    private WindowsDecks DeckLibrary => _decks ??= new WindowsDecks(StorePath("decks.v1.json"));
    private WindowsLanStore Trust => _trust ??= new WindowsLanStore(StorePath("lan-trust.v1.dpapi"));
    private static string StorePath(string file) => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "SoftDeck", file);
    private DesktopResources ResourceRegistry => _resources ??= new DesktopResources(StorePath("resources.v1.json"));

    public Dashboard(AgentLifecycle lifecycle)
    {
        _lifecycle = lifecycle;
        InitializeComponent();
        VersionLabel.Text = $"{ProductVersion.Value} · {RuntimeInformation.ProcessArchitecture}";
        ConnectionLabel.Text = UiText.Choose("Pair a phone on your private network to open shared resources.",
            "Ghép đôi điện thoại trong mạng nội bộ để mở tài nguyên đã chia sẻ.");
        MobileButton.Content = UiText.Choose("Mobile connection", "Kết nối điện thoại");
        StartButton.Content = UiText.Choose("Start", "Bắt đầu");
        StopButton.Content = UiText.Choose("Stop", "Dừng");
        EmergencyButton.Content = UiText.Choose("Emergency Stop", "Dừng khẩn cấp");
        ResumeButton.Content = UiText.Choose("Resume", "Tiếp tục");
        AudioLabel.Text = UiText.Choose("Default output device", "Thiết bị đầu ra mặc định");
        UpButton.Content = UiText.Choose("Volume up", "Tăng âm lượng");
        DownButton.Content = UiText.Choose("Volume down", "Giảm âm lượng");
        MuteButton.Content = UiText.Choose("Mute", "Tắt tiếng");
        UnmuteButton.Content = UiText.Choose("Unmute", "Bật tiếng");
        DeckButton.Content = UiText.Choose("Deck Editor", "Trình sửa Deck");
        ResourcesButton.Content = UiText.Choose("Resource Library", "Thư viện tài nguyên");
        Refresh();
    }

    private void ShowDeckEditor(object sender, RoutedEventArgs args)
    {
        try { new DeckEditor(DeckLibrary, ResourceRegistry, () => Trust.Identity.Id) { Owner = this }.ShowDialog(); }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or JsonException)
        {
            ResultLabel.Text = UiText.Choose("Could not open Deck Editor.", "Không mở được trình sửa Deck.");
        }
    }

    private void ShowResources(object sender, RoutedEventArgs args)
    {
        try
        {
            var library = new ResourceLibrary(ResourceRegistry, _lifecycle) { Owner = this };
            library.ShowDialog();
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or JsonException)
        {
            ResultLabel.Text = UiText.Choose("Could not open the resource library.", "Không thể mở thư viện tài nguyên.");
            Announce(ResultLabel);
        }
    }

    private void ShowMobile(object sender, RoutedEventArgs args)
    {
        try
        {
            if (_mobile is null)
            {
                _mobile = new MobileConnection(Trust, ResourceRegistry, DeckLibrary, _lifecycle)
                    { Owner = this };
                _mobile.Closing += (_, args) =>
                {
                    args.Cancel = true;
                    _mobile.Hide();
                };
            }
            _mobile.RefreshState();
            _mobile.Show();
            _mobile.Activate();
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or JsonException or
            System.Security.Cryptography.CryptographicException or System.Net.NetworkInformation.NetworkInformationException)
        {
            ResultLabel.Text = UiText.Choose("Could not load mobile connection settings.",
                "Không tải được cài đặt kết nối điện thoại.");
            Announce(ResultLabel);
        }
    }

    internal void StopNetwork()
    {
        _mobile?.StopNetwork();
    }

    private void Start(object sender, RoutedEventArgs args) { _lifecycle.Start(); Refresh(); }
    private void Stop(object sender, RoutedEventArgs args) { _lifecycle.Stop(); StopNetwork(); Refresh(); }
    private void Emergency(object sender, RoutedEventArgs args) => StopImmediately();
    private void Resume(object sender, RoutedEventArgs args) { _lifecycle.Resume(); Refresh(); }
    private void VolumeUp(object sender, RoutedEventArgs args) => Run(LocalAudioAction.VolumeUp);
    private void VolumeDown(object sender, RoutedEventArgs args) => Run(LocalAudioAction.VolumeDown);
    private void Mute(object sender, RoutedEventArgs args) => Run(LocalAudioAction.Mute);
    private void Unmute(object sender, RoutedEventArgs args) => Run(LocalAudioAction.Unmute);

    internal void StopImmediately()
    {
        _lifecycle.EmergencyStop();
        StopNetwork();
        Refresh();
    }

    private void Run(LocalAudioAction action)
    {
        try
        {
            if (!_lifecycle.TryExecute(action)) return;
            ResultLabel.Text = UiText.Choose("Audio updated.", "Đã cập nhật âm thanh.");
        }
        catch (COMException)
        {
            ResultLabel.Text = UiText.Choose("Could not change the default audio device.",
                "Không thể thay đổi âm thanh trên thiết bị mặc định.");
        }
        Announce(ResultLabel);
    }

    private void Refresh()
    {
        var state = _lifecycle.Status;
        StatusLabel.Text = state switch
        {
            AgentStatus.Running => UiText.Choose("Running locally", "Đang chạy cục bộ"),
            AgentStatus.EmergencyStopped => UiText.Choose("Emergency stop active", "Đã dừng khẩn cấp"),
            _ => UiText.Choose("Stopped", "Đã dừng")
        };
        ResultLabel.Text = "";
        StartButton.IsEnabled = state == AgentStatus.Stopped;
        StopButton.IsEnabled = state == AgentStatus.Running;
        EmergencyButton.IsEnabled = state == AgentStatus.Running;
        ResumeButton.IsEnabled = state == AgentStatus.EmergencyStopped;
        AudioPanel.IsEnabled = state == AgentStatus.Running;
        _mobile?.RefreshState();
        Announce(StatusLabel);
    }

    private static void Announce(UIElement element) =>
        UIElementAutomationPeer.FromElement(element)?.RaiseAutomationEvent(AutomationEvents.LiveRegionChanged);
}
