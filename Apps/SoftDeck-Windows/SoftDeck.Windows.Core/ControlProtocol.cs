using System.Text;
using System.Text.Json;

namespace SoftDeck.Windows.Core;

public enum ProofRole : byte { Challenge = 1, Client = 2, Server = 3 }

public sealed record ControlRequest(Guid Id, Guid Session, DateTimeOffset Time, LocalAudioAction Audio)
{
    public string Method => "action.execute";
}

public static class ControlProtocol
{
    public const int FrameLimit = 65_536;
    public static DateTimeOffset AppleEpoch { get; } = new(2001, 1, 1, 0, 0, 0, TimeSpan.Zero);

    public static byte[] Proof(ProofRole role, Guid session, Guid mobile, Guid agent, ReadOnlySpan<byte> exporter,
        ReadOnlySpan<byte> nonce)
    {
        if (!Enum.IsDefined(role) || exporter.Length != 32 || nonce.Length != 32)
            throw new ArgumentException("Invalid proof inputs.");

        ReadOnlySpan<byte> domain = "SoftDeck authenticated control"u8;
        var result = new byte[1 + domain.Length + 2 + 32 + 32 + 108];
        result[0] = (byte)role;
        domain.CopyTo(result.AsSpan(1));
        var body = result.AsSpan(1 + domain.Length);
        body[0] = 1;
        exporter.CopyTo(body[2..34]);
        nonce.CopyTo(body[34..66]);
        Encoding.ASCII.GetBytes($"{session:D}{mobile:D}{agent:D}", body[66..]);
        return result;
    }

    public static ControlRequest ReadRequest(ReadOnlyMemory<byte> frame)
    {
        if (frame.Length is 0 or > FrameLimit) throw new InvalidDataException("Invalid frame size.");
        try
        {
            using var document = JsonDocument.Parse(frame, new JsonDocumentOptions { MaxDepth = 12 });
            var root = document.RootElement;
            CheckKeys(root, "id", "session", "timestamp", "version", "payload");
            var version = root.GetProperty("version");
            CheckKeys(version, "major", "minor");
            if (version.GetProperty("major").GetInt32() != 1 || version.GetProperty("minor").GetInt32() != 0)
                throw new InvalidDataException("Unsupported protocol version.");

            var id = Identify(root.GetProperty("id"));
            var session = Identify(root.GetProperty("session"));
            var timestamp = root.GetProperty("timestamp").GetDouble();
            if (!double.IsFinite(timestamp)
                || timestamp < (DateTimeOffset.UnixEpoch - AppleEpoch).TotalSeconds
                || timestamp > (DateTimeOffset.MaxValue - AppleEpoch).TotalSeconds - 1)
                throw new InvalidDataException("Invalid control timestamp.");

            var payload = root.GetProperty("payload");
            CheckKeys(payload, "request");
            var request = payload.GetProperty("request");
            CheckKeys(request, "method", "audio");
            if (request.GetProperty("method").GetString() != "action.execute")
                throw new InvalidDataException("Unsupported control method.");
            var action = request.GetProperty("audio").GetString() switch
            {
                "volume-up" => LocalAudioAction.VolumeUp,
                "volume-down" => LocalAudioAction.VolumeDown,
                "mute" => LocalAudioAction.Mute,
                "unmute" => LocalAudioAction.Unmute,
                _ => throw new InvalidDataException("Unsupported audio action.")
            };
            return new(id, session, AppleEpoch.AddSeconds(timestamp), action);
        }
        catch (Exception ex) when (ex is JsonException or InvalidOperationException or KeyNotFoundException
            or FormatException or ArgumentOutOfRangeException)
        {
            throw new InvalidDataException("Invalid control request.", ex);
        }
    }

    private static Guid Identify(JsonElement value)
    {
        if (!Guid.TryParseExact(value.GetString(), "D", out var id) || id == Guid.Empty)
            throw new InvalidDataException("Invalid identifier.");
        return id;
    }

    private static void CheckKeys(JsonElement value, params string[] permitted)
    {
        var seen = new HashSet<string>(StringComparer.Ordinal);
        foreach (var entry in value.EnumerateObject())
            if (!permitted.Contains(entry.Name, StringComparer.Ordinal) || !seen.Add(entry.Name))
                throw new InvalidDataException("Unexpected or duplicate property.");
    }
}
