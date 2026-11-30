using System.Buffers.Binary;
using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace SoftDeck.Windows.Core;

public sealed record LanPeer(Guid Id, string Name, string Platform, string ApplicationVersion, int KeyVersion,
    byte[] PublicKey);
public sealed record LanPairingReview(LanPeer Peer, string Code);
internal sealed record LanInvitation(int Version, Guid Id, byte[] Pin, string Service, double Expires, byte[] Secret, string Host);

internal static class LanWire
{
    internal static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web)
    {
        PropertyNameCaseInsensitive = false,
        MaxDepth = 12
    };

    internal static void Shape(JsonElement element, params string[] permitted)
    {
        var names = new HashSet<string>(StringComparer.Ordinal);
        foreach (var property in element.EnumerateObject())
            if (!names.Add(property.Name) || !permitted.Contains(property.Name, StringComparer.Ordinal))
                throw new InvalidDataException("Malformed message.");
    }

    internal static Guid Id(JsonElement element)
    {
        if (!Guid.TryParseExact(element.GetString(), "D", out var id) || id == Guid.Empty)
            throw new InvalidDataException("Invalid identifier.");
        return id;
    }

    internal static byte[] Bytes(JsonElement element, int size)
    {
        var bytes = element.GetBytesFromBase64();
        return bytes.Length == size ? bytes : throw new InvalidDataException("Invalid field size.");
    }

    internal static void ValidatePeer(LanPeer peer)
    {
        if (peer.Id == Guid.Empty || peer.Platform is not ("ios" or "android") || peer.KeyVersion != 1 ||
            peer.Name is null || Encoding.UTF8.GetByteCount(peer.Name) is < 1 or > 120 ||
            !peer.Name.IsNormalized() || peer.Name.EnumerateRunes().Any(rune =>
                Rune.GetUnicodeCategory(rune) is UnicodeCategory.Control or UnicodeCategory.Format) ||
            peer.ApplicationVersion is null || peer.ApplicationVersion.Length is < 1 or > 48 ||
            !peer.ApplicationVersion.All(c => char.IsAsciiDigit(c) || c == '.'))
            throw new InvalidDataException("Invalid mobile identity.");
        using var key = ImportPoint(peer.PublicKey);
    }

    private static ECDsa ImportPoint(byte[] bytes)
    {
        if (bytes is not { Length: 65 } || bytes[0] != 4) throw new InvalidDataException("Invalid mobile key.");
        return ECDsa.Create(new ECParameters
        {
            Curve = ECCurve.NamedCurves.nistP256, Q = new ECPoint { X = bytes[1..33], Y = bytes[33..] }
        });
    }

    internal static void Verify(LanPeer peer, byte[] signature, byte[] proof)
    {
        using var key = ImportPoint(peer.PublicKey);
        if (!key.VerifyData(proof, signature, HashAlgorithmName.SHA256, DSASignatureFormat.IeeeP1363FixedFieldConcatenation))
            throw new InvalidDataException("Invalid signature.");
    }

    internal static byte[] Sign(byte[] privateKey, byte[] proof)
    {
        using var key = ECDsa.Create();
        key.ImportPkcs8PrivateKey(privateKey, out _);
        return key.SignData(proof, HashAlgorithmName.SHA256, DSASignatureFormat.IeeeP1363FixedFieldConcatenation);
    }

    internal static LanPeer Identify(LanIdentityBundle bundle)
    {
        using var key = ECDsa.Create();
        key.ImportPkcs8PrivateKey(bundle.SigningKey, out _);
        var parameters = key.ExportParameters(false);
        return new LanPeer(bundle.Id, "SoftDeck Windows", "windows", ProductVersion.Value, 1,
            [4, .. parameters.Q.X!, .. parameters.Q.Y!]);
    }
}

internal sealed class LanPairing(LanIdentityBundle bundle, LanInvitation invitation,
    Func<LanPairingReview, CancellationToken, Task<bool>> approve, Func<LanPeer, bool> canTrust,
    Action<LanPeer> persist)
{
    private int _claimed;

    internal async Task Run(Stream stream, byte[] exporter, CancellationToken cancel)
    {
        var hello = await Receive(stream, "hello", cancel);
        LanWire.Shape(hello, "version", "invitation", "proof", "peer");
        CheckExpiry();
        byte[] binding = [.. Encoding.UTF8.GetBytes($"SoftDeck invitation v1{invitation.Id:D}"), .. exporter];
        var expected = HMACSHA256.HashData(invitation.Secret, binding);
        if (hello.GetProperty("version").GetInt32() != 1 ||
            LanWire.Id(hello.GetProperty("invitation")) != invitation.Id ||
            !CryptographicOperations.FixedTimeEquals(expected, LanWire.Bytes(hello.GetProperty("proof"), 32)))
            throw new InvalidDataException("Invalid invitation.");

        var peerPayload = hello.GetProperty("peer");
        LanWire.Shape(peerPayload, "id", "name", "platform", "applicationVersion", "keyVersion", "publicKey");
        var mobile = peerPayload.Deserialize<LanPeer>(LanWire.Json) ?? throw new InvalidDataException();
        LanWire.ValidatePeer(mobile);
        if (!canTrust(mobile)) throw new InvalidDataException("Unknown or changed trust.");
        var desktop = LanWire.Identify(bundle);
        var nonce = RandomNumberGenerator.GetBytes(32);
        var transcript = Transcript(invitation.Id, exporter, nonce, mobile, desktop);
        byte[] Message(string tag) => [.. Encoding.UTF8.GetBytes(tag + "\0"), .. transcript];
        byte[] Sign(string tag) => LanWire.Sign(bundle.SigningKey, Message(tag));
        async Task Verify(string frame, string purpose)
        {
            var message = await Receive(stream, frame, cancel);
            LanWire.Shape(message, "signature");
            LanWire.Verify(mobile, LanWire.Bytes(message.GetProperty("signature"), 64), Message(purpose));
        }

        await Send(stream, "challenge", new { nonce, peer = desktop, signature = Sign("macChallenge") }, cancel);
        await Verify("proof", "mobileProof");
        if (Interlocked.Exchange(ref _claimed, 1) != 0) throw new InvalidDataException("Invitation already used.");
        var rawCode = SHA256.HashData([.. "SoftDeck comparison v1"u8, .. transcript]);
        var code = (BinaryPrimitives.ReadUInt32BigEndian(rawCode) % 1_000_000).ToString("D6", CultureInfo.InvariantCulture);
        if (!await approve(new LanPairingReview(mobile, code), cancel))
        {
            await Send(stream, "rejected", new { }, cancel);
            return;
        }

        CheckExpiry();
        await Send(stream, "approval", new { signature = Sign("macApproval") }, cancel);
        await Verify("confirmation", "mobileConfirmation");
        CheckExpiry();
        cancel.ThrowIfCancellationRequested();
        persist(mobile);
        await Send(stream, "acknowledgement", new { signature = Sign("macAcknowledgement") }, cancel);
        await Verify("receipt", "mobileReceipt");
    }

    private void CheckExpiry()
    {
        if ((DateTimeOffset.UtcNow - ControlProtocol.AppleEpoch).TotalSeconds >= invitation.Expires)
            throw new InvalidDataException("Invitation expired.");
    }

    private static byte[] Transcript(Guid id, byte[] exporter, byte[] nonce, LanPeer mobile, LanPeer desktop)
    {
        using var data = new MemoryStream();
        data.Write("SoftDeck TLS pairing transcript v1"u8);
        static byte[][] Fields(LanPeer peer) => [
            Encoding.UTF8.GetBytes(peer.Id.ToString("D")), Encoding.UTF8.GetBytes(peer.Name),
            Encoding.UTF8.GetBytes(peer.Platform), Encoding.UTF8.GetBytes(peer.ApplicationVersion), [1], peer.PublicKey
        ];
        byte[][] fields = [[1], Encoding.UTF8.GetBytes(id.ToString("D")), exporter, nonce,
            .. Fields(mobile), .. Fields(desktop)];
        Span<byte> length = stackalloc byte[4];
        foreach (var field in fields)
        {
            BinaryPrimitives.WriteInt32BigEndian(length, field.Length);
            data.Write(length);
            data.Write(field);
        }
        return data.ToArray();
    }

    private static async Task<JsonElement> Receive(Stream stream, string expected, CancellationToken cancel)
    {
        var prefix = new byte[4];
        await stream.ReadExactlyAsync(prefix, cancel);
        var length = BinaryPrimitives.ReadInt32BigEndian(prefix);
        if (length is < 1 or > 4096) throw new InvalidDataException("Invalid pairing frame.");
        var bytes = new byte[length];
        await stream.ReadExactlyAsync(bytes, cancel);
        using var json = JsonDocument.Parse(bytes, new JsonDocumentOptions { MaxDepth = 8 });
        LanWire.Shape(json.RootElement, expected);
        return json.RootElement.GetProperty(expected).Clone();
    }

    private static async Task Send(Stream stream, string tag, object payload, CancellationToken cancel)
    {
        var bytes = JsonSerializer.SerializeToUtf8Bytes(new Dictionary<string, object> { [tag] = payload }, LanWire.Json);
        var prefix = new byte[4];
        BinaryPrimitives.WriteInt32BigEndian(prefix, bytes.Length);
        await stream.WriteAsync(prefix, cancel);
        await stream.WriteAsync(bytes, cancel);
        await stream.FlushAsync(cancel);
    }
}
