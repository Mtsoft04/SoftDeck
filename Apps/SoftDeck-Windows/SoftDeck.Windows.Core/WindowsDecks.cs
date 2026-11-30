using System.Globalization;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;

namespace SoftDeck.Windows.Core;

public sealed record WindowsDeckTile(Guid Id, Guid Binding, int Slot, string Title, Guid Resource, string Mode);
public sealed record WindowsDeck(Guid Id, string Name, int Rows, int Columns, WindowsDeckTile[] Tiles,
    DateTimeOffset Created, DateTimeOffset Updated);
public sealed record WindowsDeckPublication(int Schema, Guid Deck, int Revision, byte[] Document);
public sealed class WindowsDecks
{
    private const int MaximumDocumentBytes = 40 * 1024;
    private const int MaximumStoreBytes = 512 * 1024;
    private readonly string _path;
    private record Publication(WindowsDeckPublication Payload, string Name, Guid[] Resources);
    private record Archive(int Schema, Guid Profile, WindowsDeck[] Decks, Dictionary<Guid, int> Revisions,
        Publication? Published);
    private Archive _archive;

    public WindowsDecks(string path)
    {
        _path = path;
        if (!File.Exists(path))
        {
            _archive = new(1, Guid.NewGuid(), [], [], null);
            return;
        }
        if (new FileInfo(path).Length > MaximumStoreBytes) throw new InvalidDataException("Deck library is too large.");
        _archive = JsonSerializer.Deserialize<Archive>(File.ReadAllBytes(path), LanWire.Json)
            ?? throw new InvalidDataException("Invalid Deck library.");
        if (_archive.Schema != 1 || _archive.Profile == Guid.Empty || _archive.Decks.Length > 32 ||
            _archive.Decks.Select(deck => deck.Id).Distinct().Count() != _archive.Decks.Length)
            throw new InvalidDataException("Invalid Deck library.");
        foreach (var deck in _archive.Decks) Validate(deck);
    }

    public IReadOnlyList<WindowsDeck> Items => Array.AsReadOnly(_archive.Decks);
    public (Guid Deck, int Revision, string Name)? Published => _archive.Published is { } publication
        ? (publication.Payload.Deck, publication.Payload.Revision, publication.Name) : null;

    public WindowsDeck Create(string name)
    {
        var now = DateTimeOffset.UtcNow;
        var deck = new WindowsDeck(Guid.NewGuid(), name.Trim(), 3, 5, [], now, now);
        Validate(deck);
        Save(_archive with { Decks = [.. _archive.Decks, deck] });
        return deck;
    }

    public WindowsDeck Update(WindowsDeck updated)
    {
        var before = Items.SingleOrDefault(deck => deck.Id == updated.Id)
            ?? throw new InvalidDataException("Deck not found.");
        if (updated.Created != before.Created) throw new InvalidDataException("Invalid Deck identity.");
        updated = updated with { Updated = DateTimeOffset.UtcNow };
        Validate(updated);
        Save(_archive with { Decks = _archive.Decks.Select(deck => deck.Id == updated.Id ? updated : deck).ToArray() });
        return updated;
    }

    public void Delete(Guid id)
    {
        var revisions = new Dictionary<Guid, int>(_archive.Revisions);
        revisions.Remove(id);
        Save(_archive with
        {
            Decks = _archive.Decks.Where(deck => deck.Id != id).ToArray(),
            Revisions = revisions,
            Published = Published?.Deck == id ? null : _archive.Published
        });
    }

    public WindowsDeckPublication Publish(Guid id, Guid agent, Func<Guid, DesktopResource?> shared,
        Func<DesktopResource, byte[]?> icon)
    {
        var deck = Items.SingleOrDefault(item => item.Id == id) ?? throw new InvalidDataException("Deck not found.");
        if (agent == Guid.Empty) throw new InvalidDataException("Invalid Agent.");
        var images = new Dictionary<string, byte[]>();
        var resourceIds = new HashSet<Guid>();
        var buttons = deck.Tiles.OrderBy(tile => tile.Slot).Select(tile =>
        {
            var resource = shared(tile.Resource);
            if (resource?.AllowRemote != true || (tile.Mode == "reveal" && resource.Kind == DesktopResourceKind.Website))
                throw new InvalidDataException("Share every assigned resource before publishing.");
            resourceIds.Add(resource.Id);
            string? iconReference = null;
            if (images.Count < 24 && icon(resource) is { Length: >= 4 and <= 1024 } jpeg)
            {
                iconReference = "asset." + Convert.ToHexString(SHA256.HashData(jpeg)).ToLowerInvariant();
                images.TryAdd(iconReference, jpeg);
            }
            return new
            {
                id = tile.Id, owner = deck.Id, title = tile.Title, row = tile.Slot / deck.Columns,
                column = tile.Slot % deck.Columns, enabled = true, icon = iconReference,
                bindings = new[] { new { id = tile.Binding, type = "softdeck.resource.open", trigger = "press",
                    configuration = new { schema = 1, agentID = agent, resourceID = tile.Resource, mode = tile.Mode },
                    order = 0, enabled = true } }
            };
        }).ToArray();
        var document = JsonSerializer.SerializeToUtf8Bytes(new
        {
            format = 1, deck = new { id = deck.Id, owner = _archive.Profile, deck.Name, deck.Rows, deck.Columns,
                order = 0, created = (deck.Created - ControlProtocol.AppleEpoch).TotalSeconds,
                updated = (deck.Updated - ControlProtocol.AppleEpoch).TotalSeconds },
            buttons, images
        }, LanWire.Json);
        if (document.Length > MaximumDocumentBytes) throw new InvalidDataException("Published Deck is too large.");
        var revision = checked(_archive.Revisions.GetValueOrDefault(id) + 1);
        var payload = new WindowsDeckPublication(1, id, revision, document);
        var revisions = new Dictionary<Guid, int>(_archive.Revisions) { [id] = revision };
        Save(_archive with { Revisions = revisions, Published = new(payload, deck.Name, resourceIds.ToArray()) });
        return payload;
    }

    public void Withdraw() => Save(_archive with { Published = null });
    public WindowsDeckPublication? Download(Func<Guid, bool> isShared) =>
        _archive.Published is { } published && published.Resources.All(isShared) ? published.Payload : null;

    public static void ValidateName(string name)
    {
        if (string.IsNullOrWhiteSpace(name) || name != name.Trim() || Encoding.UTF8.GetByteCount(name) > 96 ||
            name.EnumerateRunes().Any(rune =>
                Rune.GetUnicodeCategory(rune) is UnicodeCategory.Control or UnicodeCategory.Format)) throw new InvalidDataException("Use a name up to 96 UTF-8 bytes.");
    }

    private static void Validate(WindowsDeck deck)
    {
        ValidateName(deck.Name);
        if (deck.Id == Guid.Empty || deck.Rows is < 1 or > 8 || deck.Columns is < 1 or > 8 ||
            deck.Tiles.Length > deck.Rows * deck.Columns ||
            deck.Tiles.Select(tile => tile.Slot).Distinct().Count() != deck.Tiles.Length ||
            deck.Tiles.Select(tile => tile.Id).Distinct().Count() != deck.Tiles.Length ||
            deck.Tiles.Select(tile => tile.Binding).Distinct().Count() != deck.Tiles.Length)
            throw new InvalidDataException("Invalid Deck layout.");
        foreach (var tile in deck.Tiles)
        {
            ValidateName(tile.Title);
            if (tile.Id == Guid.Empty || tile.Binding == Guid.Empty || tile.Resource == Guid.Empty ||
                tile.Slot < 0 || tile.Slot >= deck.Rows * deck.Columns || tile.Mode is not ("open" or "reveal"))
                throw new InvalidDataException("Invalid Deck button.");
        }
    }

    private void Save(Archive archive)
    {
        var bytes = JsonSerializer.SerializeToUtf8Bytes(archive, LanWire.Json);
        if (archive.Decks.Length > 32 || bytes.Length > MaximumStoreBytes)
            throw new InvalidDataException("Deck library limit reached.");
        Directory.CreateDirectory(Path.GetDirectoryName(_path)!);
        var temporary = _path + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            File.WriteAllBytes(temporary, bytes);
            File.Move(temporary, _path, overwrite: true);
            _archive = archive;
        }
        finally { if (File.Exists(temporary)) File.Delete(temporary); }
    }
}
