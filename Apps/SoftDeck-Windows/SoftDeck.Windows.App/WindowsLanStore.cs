using System;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text.Json;
using SoftDeck.Windows.Core;

namespace SoftDeck.Windows.App;

internal sealed class WindowsLanStore
{
    private readonly object _gate = new();
    private readonly string _path;
    private Archive _current;
    private sealed record Archive(int Schema, LanIdentityBundle Identity, LanPeer[] Trusted, Guid[] Revoked);

    internal WindowsLanStore(string path)
    {
        _path = path;
        if (!File.Exists(path))
        {
            _current = new(1, LanIdentityBundle.Create(), [], []);
            Save(_current);
            return;
        }
        if (new FileInfo(path).Length > 256 * 1024) throw new InvalidDataException("Trust store exceeds its limit.");
        var plaintext = ProtectedData.Unprotect(File.ReadAllBytes(path), null, DataProtectionScope.CurrentUser);
        try
        {
            _current = JsonSerializer.Deserialize<Archive>(plaintext) ?? throw new InvalidDataException();
            if (_current.Schema != 1 || _current.Trusted.Length > 32 || _current.Revoked.Length > 256)
                throw new InvalidDataException("Invalid trust store.");
        }
        finally { CryptographicOperations.ZeroMemory(plaintext); }
    }

    internal LanIdentityBundle Identity => _current.Identity;
    internal LanPeer[] Trusted { get { lock (_gate) return [.. _current.Trusted]; } }
    internal LanPeer? Find(Guid id)
    {
        lock (_gate) return Array.Find(_current.Trusted, peer => peer.Id == id);
    }

    internal bool CanTrust(LanPeer peer)
    {
        lock (_gate)
        {
            var current = Find(peer.Id);
            return !_current.Revoked.Contains(peer.Id) &&
                (current is null ? _current.Trusted.Length < 32 :
                    CryptographicOperations.FixedTimeEquals(current.PublicKey, peer.PublicKey));
        }
    }

    internal void Trust(LanPeer peer)
    {
        lock (_gate)
        {
            if (!CanTrust(peer)) throw new InvalidDataException("Pairing has been revoked or changed.");
            Save(_current with { Trusted = [.. _current.Trusted.Where(item => item.Id != peer.Id), peer] });
        }
    }

    internal void Revoke(Guid id)
    {
        lock (_gate)
        {
            if (Find(id) is null) return;
            if (_current.Revoked.Length >= 256) throw new InvalidDataException("Revocation limit reached.");
            Save(_current with { Trusted = _current.Trusted.Where(peer => peer.Id != id).ToArray(),
                Revoked = [.. _current.Revoked, id] });
        }
    }

    private void Save(Archive archive)
    {
        var plain = JsonSerializer.SerializeToUtf8Bytes(archive);
        byte[] encrypted;
        try { encrypted = ProtectedData.Protect(plain, null, DataProtectionScope.CurrentUser); }
        finally { CryptographicOperations.ZeroMemory(plain); }
        var temp = _path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        Directory.CreateDirectory(Path.GetDirectoryName(_path)!);
        try
        {
            File.WriteAllBytes(temp, encrypted);
            File.Move(temp, _path, overwrite: true);
            _current = archive;
        }
        finally { if (File.Exists(temp)) File.Delete(temp); }
    }
}
