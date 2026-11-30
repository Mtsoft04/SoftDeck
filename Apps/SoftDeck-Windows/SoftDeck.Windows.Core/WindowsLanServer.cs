using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text.Json;
using Org.BouncyCastle.Tls;

namespace SoftDeck.Windows.Core;

public sealed class WindowsLanServer : IDisposable
{
    public const int PairPort = 8270;
    public const int ControlPort = 8271;
    private readonly TcpListener _pair;
    private readonly TcpListener _control;
    private readonly CancellationTokenSource _stop = new();
    private readonly LanIdentityBundle _identity;
    private readonly LanControl _session;
    private readonly object _gate = new();
    private readonly Task _listening;
    private LanPairing? _invitation;
    private CancellationTokenSource? _window;
    private int _attempts;
    private readonly Dictionary<IPAddress, int> _pairAttemptsByHost = new();
    private bool _disposed;

    public WindowsLanServer(IPAddress address, LanIdentityBundle identity, Func<Guid, LanPeer?> trusted,
        Func<LanControlSession, LanControlRequest, CancellationToken, Task<LanControlOutcome>> handle)
    {
        if (!IsPrivate(address)) throw new ArgumentException("Select a private IPv4 interface.", nameof(address));
        _identity = identity;
        _session = new LanControl(identity, trusted, handle);
        using var certificate = X509CertificateLoader.LoadCertificate(identity.Certificate);
        if (DateTime.UtcNow < certificate.NotBefore.ToUniversalTime() || DateTime.UtcNow >= certificate.NotAfter.ToUniversalTime())
            throw new CryptographicException("Invalid certificate validity period.");
        _pair = new TcpListener(address, PairPort);
        _control = new TcpListener(address, ControlPort);
        try
        {
            _pair.Start(4);
            _control.Start(8);
            _listening = Task.WhenAll(Listen(_pair, true, 3), Listen(_control, false, 6));
        }
        catch
        {
            _pair.Stop();
            _control.Stop();
            _stop.Dispose();
            throw;
        }
    }

    public static bool IsPrivate(IPAddress address)
    {
        if (address.AddressFamily != AddressFamily.InterNetwork) return false;
        var bytes = address.GetAddressBytes();
        return bytes[0] == 10 || (bytes[0] == 172 && bytes[1] is >= 16 and <= 31) ||
            (bytes[0] == 192 && bytes[1] == 168);
    }

    public string Invite(Func<LanPairingReview, CancellationToken, Task<bool>> approve,
        Func<LanPeer, bool> canTrust, Action<LanPeer> persist)
    {
        lock (_gate)
        {
            ObjectDisposedException.ThrowIf(_disposed, this);
            _window?.Cancel();
            _window?.Dispose();
            _window = CancellationTokenSource.CreateLinkedTokenSource(_stop.Token);
            _window.CancelAfter(TimeSpan.FromSeconds(90));
            var entry = new LanInvitation(1, Guid.NewGuid(), SHA256.HashData(_identity.Certificate),
                $"SoftDeck-{_identity.Id:N}"[..17],
                (DateTimeOffset.UtcNow.AddSeconds(90) - ControlProtocol.AppleEpoch).TotalSeconds,
                RandomNumberGenerator.GetBytes(32), ((IPEndPoint)_pair.LocalEndpoint).Address.ToString());
            _invitation = new LanPairing(_identity, entry, approve, canTrust, persist);
            _attempts = 0;
            _pairAttemptsByHost.Clear();
            return "softdeck-pair:" + Convert.ToBase64String(JsonSerializer.SerializeToUtf8Bytes(entry, LanWire.Json));
        }
    }

    private async Task Listen(TcpListener listener, bool pairing, int limit)
    {
        var current = new HashSet<Task>();
        try
        {
            while (!_stop.IsCancellationRequested)
            {
                var socket = await listener.AcceptTcpClientAsync(_stop.Token);
                current.RemoveWhere(task => task.IsCompleted);
                if (current.Count >= limit || socket.Client.RemoteEndPoint is not IPEndPoint remote ||
                    !IsPrivate(remote.Address))
                {
                    socket.Dispose();
                    continue;
                }
                if (pairing)
                {
                    lock (_gate)
                    {
                        var hostAttempts = _pairAttemptsByHost.GetValueOrDefault(remote.Address);
                        if (_window is null || _window.IsCancellationRequested || _attempts >= 12 || hostAttempts >= 4)
                        {
                            socket.Dispose();
                            continue;
                        }
                        _attempts++;
                        _pairAttemptsByHost[remote.Address] = hostAttempts + 1;
                        var invitation = _invitation!;
                        var token = _window.Token;
                        current.Add(Task.Run(() => Run(socket, invitation, token)));
                    }
                }
                else current.Add(Task.Run(() => Run(socket, null, _stop.Token)));
            }
        }
        catch (OperationCanceledException) when (_stop.IsCancellationRequested) { }
        catch (SocketException) when (_stop.IsCancellationRequested) { }
        finally { await Task.WhenAll(current); }
    }

    private async Task Run(TcpClient client, LanPairing? pairing, CancellationToken stop)
    {
        using (client)
        using (var handshake = CancellationTokenSource.CreateLinkedTokenSource(stop))
        using (handshake.Token.Register(client.Dispose))
        {
            handshake.CancelAfter(TimeSpan.FromSeconds(8));
            try
            {
                var tls = pairing is null
                    ? new AgentTls(_identity, "http/1.1", "EXPORTER-SoftDeck-Control-v1")
                    : new AgentTls(_identity, "softdeck-pairing/1", "EXPORTER-SoftDeck-Pairing-v1");
                var protocol = new TlsServerProtocol(client.GetStream());
                protocol.Accept(tls);
                handshake.CancelAfter(pairing is null ? TimeSpan.FromMinutes(30) : TimeSpan.FromSeconds(90));
                var exporter = tls.Exporter ?? throw new CryptographicException();
                try
                {
                    if (pairing is not null) await pairing.Run(protocol.Stream, exporter, handshake.Token);
                    else await _session.Run(protocol.Stream, exporter, client.Dispose, handshake.Token);
                }
                finally { CryptographicOperations.ZeroMemory(exporter); }
            }
            catch (Exception error) when (error is IOException or SocketException or OperationCanceledException or
                ObjectDisposedException or InvalidOperationException or System.Net.WebSockets.WebSocketException or
                ArgumentException or CryptographicException or JsonException or KeyNotFoundException or FormatException or
                UnauthorizedAccessException)
            {
                // Malformed or closed sessions are isolated to their connection.
            }
        }
    }

    public void Dispose()
    {
        lock (_gate)
        {
            if (_disposed) return;
            _disposed = true;
            _stop.Cancel();
            _pair.Stop();
            _control.Stop();
            _window?.Dispose();
        }
        _ = _listening.ContinueWith(task =>
        {
            _ = task.Exception;
            _stop.Dispose();
        }, TaskScheduler.Default);
    }
}
