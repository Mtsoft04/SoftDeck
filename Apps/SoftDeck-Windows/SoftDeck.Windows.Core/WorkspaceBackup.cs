using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace SoftDeck.Windows.Core;

/// Offline reader for the Phase 15 encrypted workspace envelope. It never imports or sends data.
public static class WorkspaceBackup
{
    public const int MaximumFile = 3 * 1024 * 1024;
    public const int MaximumPayload = 2 * 1024 * 1024;

    public static byte[] Open(ReadOnlyMemory<byte> file, string recoveryCode, Guid expectedWorkspace)
    {
        if (file.Length is 0 or > MaximumFile) throw new InvalidDataException("Invalid backup size.");
        var envelope = Decode(file);
        if (envelope.Workspace != expectedWorkspace) throw new InvalidDataException("Unexpected backup workspace.");

        var key = ParseRecoveryCode(recoveryCode);
        var derived = new byte[32];
        var plaintext = new byte[envelope.Combined.Length - 28];
        try
        {
            HKDF.DeriveKey(HashAlgorithmName.SHA256, key, derived, salt: default, info: "SoftDeck.Cloud.v1.backup"u8);
            var bytes = envelope.Combined.AsSpan();
            using var cipher = new AesGcm(derived, tagSizeInBytes: 16);
            cipher.Decrypt(bytes[..12], bytes[12..^16], bytes[^16..], plaintext, Metadata(envelope));
            return plaintext;
        }
        catch (CryptographicException)
        {
            CryptographicOperations.ZeroMemory(plaintext);
            throw;
        }
        finally
        {
            CryptographicOperations.ZeroMemory(key);
            CryptographicOperations.ZeroMemory(derived);
        }
    }

    private static byte[] Metadata(Envelope value)
    {
        var workspace = value.Workspace.ToString("D").ToUpperInvariant();
        var transaction = value.Transaction.ToString("D").ToUpperInvariant();
        return Encoding.UTF8.GetBytes(FormattableString.Invariant(
            $"SoftDeck|1|1|{workspace}|{transaction}|{value.Revision}|backup"));
    }

    private static byte[] ParseRecoveryCode(string code)
    {
        var trimmed = code.Trim();
        if (trimmed.Length != 44) throw new InvalidDataException("Invalid recovery key.");
        var key = new byte[32];
        if (Convert.TryFromBase64String(trimmed, key, out var count) && count == 32 && Convert.ToBase64String(key) == trimmed)
            return key;

        CryptographicOperations.ZeroMemory(key);
        throw new InvalidDataException("Invalid recovery key.");
    }

    private static Envelope Decode(ReadOnlyMemory<byte> file)
    {
        try
        {
            using var document = JsonDocument.Parse(file, new JsonDocumentOptions { MaxDepth = 4 });
            var root = document.RootElement;
            var names = new HashSet<string>(StringComparer.Ordinal)
                { "schema", "keyVersion", "workspace", "transaction", "revision", "purpose", "ciphertext" };
            foreach (var entry in root.EnumerateObject())
                if (!names.Remove(entry.Name)) throw new InvalidDataException("Unexpected backup field.");
            var revision = root.GetProperty("revision").GetInt64();
            if (names.Count != 0 || revision < 0 || root.GetProperty("schema").GetInt32() != 1 ||
                root.GetProperty("keyVersion").GetInt32() != 1 || root.GetProperty("purpose").GetString() != "backup")
                throw new InvalidDataException("Unsupported backup envelope.");

            var combined = root.GetProperty("ciphertext").GetBytesFromBase64();
            if (combined.Length < 28 || combined.Length > MaximumPayload + 28)
                throw new InvalidDataException("Invalid ciphertext size.");
            return new(root.GetProperty("workspace").GetGuid(), root.GetProperty("transaction").GetGuid(),
                revision, combined);
        }
        catch (Exception ex) when (ex is JsonException or InvalidOperationException or KeyNotFoundException or FormatException)
        {
            throw new InvalidDataException("Invalid backup envelope.", ex);
        }
    }

    private sealed record Envelope(Guid Workspace, Guid Transaction, long Revision, byte[] Combined);
}
