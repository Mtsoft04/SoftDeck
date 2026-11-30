using System;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using QRCoder;
using SoftDeck.Windows.Core;

namespace SoftDeck.Windows.App;

public partial class MobileConnection : Window
{
    private readonly WindowsLanStore _store;
    private readonly DesktopResources _resources;
    private readonly WindowsDecks _decks;
    private readonly AgentLifecycle _lifecycle;
    private WindowsLanServer? _server;
    private IPAddress? _address;
    private string? _invitation;
    private readonly DispatcherTimer _timer = new() { Interval = TimeSpan.FromSeconds(90) };

    internal MobileConnection(WindowsLanStore store, DesktopResources resources, WindowsDecks decks, AgentLifecycle lifecycle)
    {
        _store = store;
        _resources = resources;
        _decks = decks;
        _lifecycle = lifecycle;
        InitializeComponent();
        InterfaceLabel.Text = UiText.Choose("Private network interface", "Địa chỉ mạng nội bộ");
        StartButton.Content = UiText.Choose("Enable LAN", "Bật LAN");
        StopButton.Content = UiText.Choose("Disable LAN", "Tắt LAN");
        InviteButton.Content = UiText.Choose("Pair device", "Ghép đôi thiết bị");
        CopyButton.Content = UiText.Choose("Copy invitation", "Sao chép lời mời");
        TrustedLabel.Text = UiText.Choose("Trusted phones", "Điện thoại đã tin cậy");
        RevokeButton.Content = UiText.Choose("Revoke selected device", "Thu hồi thiết bị đã chọn");
        _timer.Tick += (_, _) => { ClearInvitation(); Refresh(); };
        Interface.ItemsSource = NetworkInterface.GetAllNetworkInterfaces()
            .Where(item => item.OperationalStatus == OperationalStatus.Up)
            .SelectMany(item => item.GetIPProperties().UnicastAddresses)
            .Select(item => item.Address).Where(WindowsLanServer.IsPrivate).Distinct().ToArray();
        Interface.SelectedIndex = 0;
        Refresh();
    }

    private void Start(object sender, RoutedEventArgs args)
    {
        if (_server is not null || _lifecycle.Status != AgentStatus.Running ||
            Interface.SelectedItem is not IPAddress address) return;
        try
        {
            _server = new WindowsLanServer(address, _store.Identity, _store.Find, Handle);
            _address = address;
            Refresh();
        }
        catch (Exception error) when (error is System.Net.Sockets.SocketException or
            System.Security.Cryptography.CryptographicException)
        {
            Status.Text = UiText.Choose("Could not start LAN. Check the selected IP and available ports.",
                "Không bật được LAN. Kiểm tra địa chỉ IP và cổng.");
        }
    }

    private void Stop(object sender, RoutedEventArgs args) => StopNetwork();

    internal void StopNetwork()
    {
        _server?.Dispose();
        _server = null;
        _address = null;
        ClearInvitation();
        Refresh();
    }

    private void Invite(object sender, RoutedEventArgs args)
    {
        if (_server is null) return;
        _invitation = _server.Invite(Approve, _store.CanTrust, SavePair);
        using var bytes = new MemoryStream(PngByteQRCodeHelper.GetQRCode(_invitation, QRCodeGenerator.ECCLevel.M, 6));
        PairingCode.Source = BitmapFrame.Create(bytes, BitmapCreateOptions.None, BitmapCacheOption.OnLoad);
        _timer.Stop();
        _timer.Start();
        Refresh();
    }

    private async Task<bool> Approve(LanPairingReview review, CancellationToken cancel) =>
        await Dispatcher.InvokeAsync(() => !cancel.IsCancellationRequested && _lifecycle.Status == AgentStatus.Running &&
            IsVisible && System.Windows.MessageBox.Show(this,
                UiText.Choose($"Allow {review.Peer.Name} to open shared resources only if the phone displays this code.\n\n{review.Code}",
                    $"Chỉ cho phép {review.Peer.Name} mở tài nguyên đã chia sẻ khi điện thoại hiện mã này.\n\n{review.Code}"),
                "SoftDeck Mobile", MessageBoxButton.YesNo, MessageBoxImage.Question, MessageBoxResult.No) ==
                    MessageBoxResult.Yes, DispatcherPriority.Normal, cancel);

    private void SavePair(LanPeer peer)
    {
        try { _store.Trust(peer); }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or
            System.Security.Cryptography.CryptographicException)
        {
            _ = Dispatcher.InvokeAsync(() =>
            {
                ClearInvitation();
                Refresh();
                Status.Text = UiText.Choose("Could not save the paired phone. Create a new invitation and retry.",
                    "Không lưu được điện thoại. Hãy tạo lời mời mới rồi thử lại.");
            });
            throw;
        }
        _ = Dispatcher.InvokeAsync(() => { ClearInvitation(); Refresh(); });
    }

    private void Copy(object sender, RoutedEventArgs args)
    {
        if (_invitation is null) return;
        try { System.Windows.Clipboard.SetText(_invitation); }
        catch (System.Runtime.InteropServices.ExternalException)
        {
            Status.Text = UiText.Choose("Could not copy the invitation. Scan the QR or try again.",
                "Không sao chép được lời mời. Hãy quét QR hoặc thử lại.");
        }
    }

    private void Revoke(object sender, RoutedEventArgs args)
    {
        if (Devices.SelectedItem is not LanPeer peer) return;
        try { _store.Revoke(peer.Id); Refresh(); }
        catch (IOException) { Status.Text = UiText.Choose("Could not revoke the device.", "Không thu hồi được thiết bị."); }
        catch (System.Security.Cryptography.CryptographicException)
        { Status.Text = UiText.Choose("Could not save device revocation.", "Không lưu được quyền thu hồi thiết bị."); }
    }

    private void ClearInvitation()
    {
        _timer.Stop();
        _invitation = null;
        PairingCode.Source = null;
    }

    internal void RefreshState() => Refresh();

    private void Refresh()
    {
        StartButton.IsEnabled = _server is null && _lifecycle.Status == AgentStatus.Running && Interface.Items.Count > 0;
        StopButton.IsEnabled = _server is not null;
        InviteButton.IsEnabled = _server is not null;
        Interface.IsEnabled = _server is null;
        var visibility = _invitation is null ? Visibility.Collapsed : Visibility.Visible;
        CopyButton.Visibility = visibility;
        PairingCode.Visibility = visibility;
        Devices.ItemsSource = _store.Trusted;
        Status.Text = _address is null ? UiText.Choose("LAN disabled.", "LAN đang tắt.") :
            UiText.Choose($"On your phone, enter {_address} with pairing port {WindowsLanServer.PairPort} and control port {WindowsLanServer.ControlPort}.",
                $"Trên điện thoại, nhập {_address}, cổng ghép đôi {WindowsLanServer.PairPort} và cổng điều khiển {WindowsLanServer.ControlPort}.");
    }

    private async Task<LanControlOutcome> Handle(LanControlSession session, LanControlRequest request,
        CancellationToken cancel) => await Dispatcher.InvokeAsync(() =>
    {
        if (cancel.IsCancellationRequested || _lifecycle.Status != AgentStatus.Running ||
            _store.Find(session.Peer.Id) is null)
            return LanControlOutcome.Failure("unauthorized");

        if (request.Method == "config.deck.get")
        {
            var published = _decks.Download(id => _resources.Items.Any(resource => resource.Id == id && resource.AllowRemote));
            return published is null ? LanControlOutcome.Failure("unauthorized") : new("studioDeck", published);
        }

        if (request.Method == "resource.list")
            return new("resources", _resources.Items.Where(item => item.AllowRemote).Select(item => new
            {
                item.Id, agentID = _store.Identity.Id, item.Name, kind = item.Kind.ToString().ToLowerInvariant(),
                modes = item.Kind == DesktopResourceKind.Website ? new[] { "open" } : new[] { "open", "reveal" },
                availability = _resources.Validate(item.Id).ToString().ToLowerInvariant()
            }).ToArray());
        if (request.Method != "resource.open" || request.ResourceId is not { } id)
            return LanControlOutcome.Failure("methodNotSupported");
        var resource = _resources.Items.FirstOrDefault(item => item.Id == id && item.AllowRemote);
        if (resource is null) return LanControlOutcome.Failure("resourceNotFound");
        if (request.Mode == "reveal" && resource.Kind == DesktopResourceKind.Website)
            return LanControlOutcome.Failure("resourceUnsupported");
        try
        {
            var availability = _resources.Validate(id);
            if (availability != ResourceAvailability.Available)
                return LanControlOutcome.Failure(availability switch {
                    ResourceAvailability.Missing => "resourceNotFound",
                    ResourceAvailability.Changed => "resourceChanged",
                    _ => "resourceUnsupported"
                });
            cancel.ThrowIfCancellationRequested();
            ResourceLibrary.OpenNative(resource, request.Mode == "reveal");
            return LanControlOutcome.Success;
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException or
            System.ComponentModel.Win32Exception or System.Runtime.InteropServices.COMException or JsonException)
        {
            return LanControlOutcome.Failure("resourceLaunchFailed");
        }
    }, DispatcherPriority.Normal, cancel);
}
