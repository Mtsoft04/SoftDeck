using System.Net.WebSockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace SoftDeck.Windows.Core;

public sealed record LanControlSession(Guid Id, LanPeer Peer);

public sealed record LanControlRequest(string Method, Guid? ResourceId, string? Mode, LocalAudioAction? Audio);

public sealed record LanControlOutcome(string Tag, object? Value = null)
{
    public static LanControlOutcome Success { get; } = new("success");
    public static LanControlOutcome Failure(string code) => new("failure", code);
}

internal sealed class LanControl(LanIdentityBundle identity, Func<Guid, LanPeer?> trusted,
    Func<LanControlSession, LanControlRequest, CancellationToken, Task<LanControlOutcome>> handle)
{
    internal async Task Run(Stream stream, byte[] exporter, Action abort, CancellationToken cancel)
    {
        using var admission = CancellationTokenSource.CreateLinkedTokenSource(cancel);
        using var admissionAbort = admission.Token.Register(abort);
        admission.CancelAfter(TimeSpan.FromSeconds(8));
        await Upgrade(stream, admission.Token);
        using var socket = WebSocket.CreateFromStream(stream, new WebSocketCreationOptions
        {
            IsServer = true, SubProtocol = "softdeck-control.v1", KeepAliveInterval = TimeSpan.FromSeconds(15)
        });
        var session = await Authenticate(socket, exporter, admission.Token);
        admissionAbort.Dispose();
        admission.CancelAfter(Timeout.InfiniteTimeSpan);

        var acted = new Dictionary<Guid, DateTimeOffset>();
        var recentRequests = new Queue<DateTimeOffset>();
        var subscription = Guid.Empty;
        var nextAction = DateTimeOffset.MinValue;
        while (!cancel.IsCancellationRequested)
        {
            var frame = await Receive(socket, cancel);
            Recheck(session.Peer);
            if (frame.Session != session.Id) throw new InvalidDataException("Wrong control session.");
            LanWire.Shape(frame.Payload, "request");
            var payload = frame.Payload.GetProperty("request");
            var method = payload.GetProperty("method").GetString();
            var now = DateTimeOffset.UtcNow;
            if (Math.Abs((now - frame.Timestamp).TotalSeconds) > 120)
                throw new InvalidDataException("Expired control request.");
            while (recentRequests.TryPeek(out var previous) && now - previous >= TimeSpan.FromSeconds(1))
                recentRequests.Dequeue();
            if (recentRequests.Count >= 20) throw new InvalidDataException("Control request limit exceeded.");
            recentRequests.Enqueue(now);

            LanControlOutcome result;
            if (method is "resource.open" or "action.execute")
            {
                foreach (var key in acted.Where(entry => entry.Value < now).Select(entry => entry.Key).ToArray())
                    acted.Remove(key);
                if (acted.ContainsKey(frame.Id)) throw new InvalidDataException("Duplicate command.");
                if (now < nextAction) result = LanControlOutcome.Failure("rateLimited");
                else
                {
                    if (acted.Count >= 1024) throw new InvalidDataException("Control command limit exceeded.");
                    acted.Add(frame.Id, frame.Timestamp.AddSeconds(120));
                    nextAction = now.AddMilliseconds(350);
                    var action = ParseAction(payload, method);
                    cancel.ThrowIfCancellationRequested();
                    Recheck(session.Peer);
                    result = action == null ? LanControlOutcome.Failure("unauthorized")
                        : await handle(session, action, cancel);
                }
            }
            else
            {
                result = method switch
                {
                    "system.ping" or "session.disconnect" => WithoutArguments(payload, LanControlOutcome.Success),
                    "system.info" => WithoutArguments(payload, new("version", ProductVersion.Value)),
                    "agent.status" => WithoutArguments(payload, new("status", "running")),
                    "device.info" => WithoutArguments(payload, new("status", "SoftDeck Windows")),
                    "session.info" => WithoutArguments(payload, new("session", session.Id)),
                    "sync.snapshot" => WithoutArguments(payload, new("snapshot", new
                    {
                        revision = 1, time = (now - ControlProtocol.AppleEpoch).TotalSeconds,
                        snapshot = new
                        {
                            name = "SoftDeck Windows", appVersion = ProductVersion.Value, lifecycle = "running",
                            capabilities = Array.Empty<object>()
                        }
                    })),
                    "events.subscribe" => Subscribe(payload, ref subscription),
                    "events.unsubscribe" => Unsubscribe(payload, ref subscription),
                    "resource.list" or "config.deck.get" => await ReadShared(method),
                    _ => LanControlOutcome.Failure("methodNotSupported")
                };
            }

            Recheck(session.Peer);
            var response = new Dictionary<string, object> { [result.Tag] =
                result.Value is null ? new { } : new Dictionary<string, object> { ["_0"] = result.Value } };
            await Send(socket, "response", new { _0 = response }, session.Id, frame.Id, cancel);
            if (method == "session.disconnect") return;

            async Task<LanControlOutcome> ReadShared(string requested)
            {
                LanWire.Shape(payload, "method");
                return await handle(session, new LanControlRequest(requested, null, null, null), cancel);
            }
        }
    }

    private async Task<LanControlSession> Authenticate(WebSocket socket, byte[] exporter, CancellationToken cancel)
    {
        var hello = await Receive(socket, cancel);
        if (hello.Session != null) throw new InvalidDataException("Unexpected session.");
        LanWire.Shape(hello.Payload, "hello");
        var helloBody = hello.Payload.GetProperty("hello");
        LanWire.Shape(helloBody, "device");
        var device = LanWire.Id(helloBody.GetProperty("device"));
        var mobile = trusted(device) ?? throw new InvalidDataException("Pairing required.");
        LanWire.ValidatePeer(mobile);
        var session = Guid.NewGuid();
        var agent = identity.Id;
        var nonce = RandomNumberGenerator.GetBytes(32);
        byte[] Proof(ProofRole role) => ControlProtocol.Proof(role, session, device, agent, exporter, nonce);
        await Send(socket, "challenge", new
        {
            agent, nonce, signature = LanWire.Sign(identity.SigningKey, Proof(ProofRole.Challenge))
        }, session, null, cancel);
        var proof = await Receive(socket, cancel);
        if (proof.Session != session) throw new InvalidDataException("Wrong proof session.");
        LanWire.Shape(proof.Payload, "proof");
        var body = proof.Payload.GetProperty("proof");
        LanWire.Shape(body, "signature");
        LanWire.Verify(mobile, LanWire.Bytes(body.GetProperty("signature"), 64), Proof(ProofRole.Client));
        Recheck(mobile);
        await Send(socket, "authenticated", new { signature = LanWire.Sign(identity.SigningKey, Proof(ProofRole.Server)) },
            session, null, cancel);
        return new(session, mobile);
    }

    private void Recheck(LanPeer peer)
    {
        var current = trusted(peer.Id);
        if (current is null || !CryptographicOperations.FixedTimeEquals(peer.PublicKey, current.PublicKey))
            throw new InvalidDataException("Trust was revoked.");
    }

    private LanControlRequest? ParseAction(JsonElement payload, string method)
    {
        if (method == "action.execute")
        {
            LanWire.Shape(payload, "method", "audio");
            var audio = payload.GetProperty("audio").GetString() switch
            {
                "volume-up" => LocalAudioAction.VolumeUp, "volume-down" => LocalAudioAction.VolumeDown,
                "mute" => LocalAudioAction.Mute, "unmute" => LocalAudioAction.Unmute,
                _ => throw new InvalidDataException("Unsupported audio operation.")
            };
            return new(method, null, null, audio);
        }
        LanWire.Shape(payload, "method", "resource");
        var resource = payload.GetProperty("resource");
        LanWire.Shape(resource, "agentID", "resourceID", "mode");
        var target = LanWire.Id(resource.GetProperty("agentID"));
        var id = LanWire.Id(resource.GetProperty("resourceID"));
        var mode = resource.GetProperty("mode").GetString();
        return target == identity.Id && mode is ("open" or "reveal") ? new(method, id, mode, null) : null;
    }

    private static LanControlOutcome WithoutArguments(JsonElement payload, LanControlOutcome outcome)
    {
        LanWire.Shape(payload, "method");
        return outcome;
    }

    private static LanControlOutcome Subscribe(JsonElement request, ref Guid subscription)
    {
        LanWire.Shape(request, "method", "event");
        if (subscription != Guid.Empty || request.GetProperty("event").GetString() != "sync.updated")
            return LanControlOutcome.Failure("unauthorized");
        subscription = Guid.NewGuid();
        return new("subscription", subscription);
    }

    private static LanControlOutcome Unsubscribe(JsonElement request, ref Guid subscription)
    {
        LanWire.Shape(request, "method", "subscription");
        if (LanWire.Id(request.GetProperty("subscription")) != subscription)
            return LanControlOutcome.Failure("unauthorized");
        subscription = Guid.Empty;
        return LanControlOutcome.Success;
    }

    private sealed record Frame(Guid Id, Guid? Session, DateTimeOffset Timestamp, JsonElement Payload);

    private static async Task<Frame> Receive(WebSocket socket, CancellationToken cancel)
    {
        var buffer = new byte[ControlProtocol.FrameLimit];
        var offset = 0;
        ValueWebSocketReceiveResult received;
        do
        {
            if (offset == buffer.Length) throw new InvalidDataException("Control frame too large.");
            received = await socket.ReceiveAsync(buffer.AsMemory(offset), cancel);
            if (received.MessageType is not (WebSocketMessageType.Text or WebSocketMessageType.Binary))
                throw new EndOfStreamException();
            offset += received.Count;
        } while (!received.EndOfMessage);
        using var json = JsonDocument.Parse(buffer.AsMemory(0, offset), new JsonDocumentOptions { MaxDepth = 12 });
        var root = json.RootElement;
        LanWire.Shape(root, "version", "id", "session", "timestamp", "payload");
        var version = root.GetProperty("version");
        LanWire.Shape(version, "major", "minor");
        if (version.GetProperty("major").GetInt32() != 1 || version.GetProperty("minor").GetInt32() != 0)
            throw new InvalidDataException("Unsupported protocol version.");
        var seconds = root.GetProperty("timestamp").GetDouble();
        if (!double.IsFinite(seconds) || seconds is < -978307200 or > 252423993598)
            throw new InvalidDataException("Invalid timestamp.");
        return new(LanWire.Id(root.GetProperty("id")), root.TryGetProperty("session", out var session)
            ? LanWire.Id(session) : null, ControlProtocol.AppleEpoch.AddSeconds(seconds),
            root.GetProperty("payload").Clone());
    }

    private static async Task Send(WebSocket socket, string tag, object body, Guid session, Guid? correlation,
        CancellationToken cancel)
    {
        var root = new Dictionary<string, object>
        {
            ["version"] = new { major = 1, minor = 0 }, ["id"] = Guid.NewGuid(), ["session"] = session,
            ["timestamp"] = (DateTimeOffset.UtcNow - ControlProtocol.AppleEpoch).TotalSeconds,
            ["payload"] = new Dictionary<string, object> { [tag] = body }
        };
        if (correlation.HasValue) root["correlationID"] = correlation.Value;
        var frame = JsonSerializer.SerializeToUtf8Bytes(root, LanWire.Json);
        if (frame.Length > ControlProtocol.FrameLimit) throw new InvalidDataException("Response too large.");
        await socket.SendAsync(frame.AsMemory(), WebSocketMessageType.Text, true, cancel);
    }

    private static async Task Upgrade(Stream stream, CancellationToken cancel)
    {
        var bytes = new byte[8192];
        var length = 0;
        for (; length < bytes.Length; length++)
        {
            await stream.ReadExactlyAsync(bytes.AsMemory(length, 1), cancel);
            if (length >= 3 && bytes.AsSpan(length - 3, 4).SequenceEqual("\r\n\r\n"u8)) break;
        }
        if (length == bytes.Length) throw new InvalidDataException("Invalid upgrade request.");
        var rows = Encoding.ASCII.GetString(bytes, 0, length + 1).Split("\r\n", StringSplitOptions.RemoveEmptyEntries);
        if (rows.Length == 0 || rows[0] != "GET / HTTP/1.1") throw new InvalidDataException("Invalid upgrade.");
        var fields = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var line in rows.Skip(1))
        {
            var boundary = line.IndexOf(':');
            if (boundary <= 0 || !fields.TryAdd(line[..boundary], line[(boundary + 1)..].Trim()))
                throw new InvalidDataException("Invalid upgrade headers.");
        }
        bool Includes(string name, string token) => fields.TryGetValue(name, out var value) &&
            value.Split(',').Any(entry => entry.Trim().Equals(token, StringComparison.OrdinalIgnoreCase));

        if (!Includes("Upgrade", "websocket") || !Includes("Connection", "upgrade") ||
            !Includes("Sec-WebSocket-Protocol", "softdeck-control.v1") ||
            fields.GetValueOrDefault("Sec-WebSocket-Version") != "13" ||
            !fields.TryGetValue("Sec-WebSocket-Key", out var key) || Convert.FromBase64String(key).Length != 16)
            throw new InvalidDataException("Invalid WebSocket upgrade.");

        // RFC 6455 mandates SHA-1 for the public HTTP upgrade nonce. TLS and peer authentication are separate.
        var accept = Convert.ToBase64String(SHA1.HashData(Encoding.ASCII.GetBytes(
            key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")));
        var response = "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n" +
            $"Sec-WebSocket-Accept: {accept}\r\nSec-WebSocket-Protocol: softdeck-control.v1\r\n\r\n";
        await stream.WriteAsync(Encoding.ASCII.GetBytes(response), cancel);
        await stream.FlushAsync(cancel);
    }
}
