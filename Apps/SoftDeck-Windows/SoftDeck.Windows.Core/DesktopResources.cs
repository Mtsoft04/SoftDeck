using System.Security.Cryptography;
using System.Text.Json;

namespace SoftDeck.Windows.Core;

public enum DesktopResourceKind { Application, File, Folder, Website }
public enum ResourceAvailability { Available, Missing, Changed, Unsupported }

public sealed record DesktopResource(Guid Id, DesktopResourceKind Kind, string Name, string Locator,
    string? ExecutableDigest, DateTimeOffset Created, DateTimeOffset Updated, bool AllowRemote = false);

/// Local Windows registry. Its locators and approval records are never sent to mobile clients.
public sealed class DesktopResources
{
    private static readonly HashSet<string> Documents = new(StringComparer.OrdinalIgnoreCase)
    {
        ".pdf", ".txt", ".md", ".rtf", ".doc", ".docx", ".odt", ".csv", ".xls", ".xlsx", ".ods",
        ".ppt", ".pptx", ".odp", ".jpg", ".jpeg", ".png", ".heic", ".gif", ".tiff", ".webp",
        ".mp3", ".wav", ".m4a", ".flac", ".mp4", ".mov", ".mkv", ".zip", ".sln", ".slnx", ".code-workspace",
    };

    private readonly string _store;
    private List<DesktopResource> _entries;
    public IReadOnlyList<DesktopResource> Items => _entries.AsReadOnly();

    private sealed record Archive(int Schema, List<DesktopResource> Entries);

    public DesktopResources(string store)
    {
        _store = store;
        if (File.Exists(store))
        {
            var info = new FileInfo(store);
            if (info.Length > 512 * 1024) throw new InvalidDataException("Resource registry exceeds its limit.");
            var archive = JsonSerializer.Deserialize<Archive>(File.ReadAllBytes(store));
            if (archive is not { Schema: 1, Entries.Count: <= 128 } ||
                archive.Entries.Select(entry => entry.Id).Distinct().Count() != archive.Entries.Count)
                throw new InvalidDataException("Invalid resource registry.");
            _entries = archive.Entries;
        }
        else _entries = [];
    }

    public void Register(IEnumerable<string> locators)
    {
        var updated = new List<DesktopResource>(_entries);
        foreach (var locator in locators)
        {
            var item = Describe(locator);
            var existing = updated.FirstOrDefault(entry => SameLocator(entry, item));
            if (existing is null) updated.Add(item);
            else if (existing.Kind != item.Kind || existing.ExecutableDigest != item.ExecutableDigest)
                throw new InvalidDataException("Changed resource. Relink it to approve the new identity.");
        }
        Save(updated);
    }

    public void Relink(Guid id, string locator)
    {
        var current = Get(id);
        var next = Describe(locator);
        if (next.Kind != current.Kind || _entries.Any(entry => entry.Id != id && SameLocator(entry, next)))
            throw new InvalidDataException("Select a resource of the same type that has not already been registered.");
        Save(_entries.Select(entry => entry.Id == id
            ? next with { Id = id, Name = current.Name, Created = current.Created }
            : entry).ToList());
    }

    public void SetRemoteAccess(Guid id, bool allowed)
    {
        _ = Get(id);
        Save(_entries.Select(entry => entry.Id == id
            ? entry with { AllowRemote = allowed, Updated = DateTimeOffset.UtcNow }
            : entry).ToList());
    }

    public void Remove(Guid id) => Save(_entries.Where(item => item.Id != id).ToList());

    public void Rename(Guid id, string name)
    {
        name = name.Trim();
        if (name.Length is < 1 or > 96 || name.Any(char.IsControl))
            throw new InvalidDataException("Invalid resource name.");
        Save(_entries.Select(entry => entry.Id == id ? entry with { Name = name, Updated = DateTimeOffset.UtcNow }
            : entry).ToList());
    }

    public ResourceAvailability Validate(Guid id)
    {
        var item = Get(id);
        try
        {
            var current = Describe(item.Locator);
            return current.Kind == item.Kind && current.ExecutableDigest == item.ExecutableDigest
                ? ResourceAvailability.Available : ResourceAvailability.Changed;
        }
        catch (FileNotFoundException) { return ResourceAvailability.Missing; }
        catch (InvalidDataException) { return ResourceAvailability.Unsupported; }
        catch (UnauthorizedAccessException) { return ResourceAvailability.Unsupported; }
    }

    public DesktopResource ApprovedForLocalOpen(Guid id) => Validate(id) == ResourceAvailability.Available
        ? Get(id) : throw new InvalidDataException("Resource is missing, changed, or unsupported.");

    private DesktopResource Get(Guid id) => _entries.Find(entry => entry.Id == id)
        ?? throw new FileNotFoundException("Resource does not exist.");

    private static bool SameLocator(DesktopResource lhs, DesktopResource rhs) =>
        string.Equals(lhs.Locator, rhs.Locator, lhs.Kind == DesktopResourceKind.Website
            ? StringComparison.Ordinal : StringComparison.OrdinalIgnoreCase);

    private static DesktopResource Describe(string value)
    {
        if (string.IsNullOrWhiteSpace(value) || value.Length > 2048)
            throw new InvalidDataException("Invalid resource locator.");
        var now = DateTimeOffset.UtcNow;
        if (Uri.TryCreate(value, UriKind.Absolute, out var uri) && uri.Scheme is "https" or "http" &&
            !string.IsNullOrEmpty(uri.Host) && string.IsNullOrEmpty(uri.UserInfo))
            return new(Guid.NewGuid(), DesktopResourceKind.Website, uri.Host, uri.AbsoluteUri, null, now, now);

        if (!Path.IsPathFullyQualified(value)) throw new InvalidDataException("Use a selected local path or HTTP(S) URL.");
        var path = Path.TrimEndingDirectorySeparator(Path.GetFullPath(value));
        if (!Directory.Exists(path) && !File.Exists(path)) throw new FileNotFoundException("Resource is missing.");
        for (string? component = path; component is not null; component = Path.GetDirectoryName(component))
        {
            if (File.GetAttributes(component).HasFlag(FileAttributes.ReparsePoint))
                throw new InvalidDataException("Choose the actual target rather than a reparse point.");
        }
        var display = Path.GetFileName(path);
        if (display.Length == 0) display = path;
        if (Directory.Exists(path)) return new(Guid.NewGuid(), DesktopResourceKind.Folder, display, path, null, now, now);
        var ext = Path.GetExtension(path);
        if (ext.Equals(".exe", StringComparison.OrdinalIgnoreCase))
        {
            using var stream = File.OpenRead(path);
            return new(Guid.NewGuid(), DesktopResourceKind.Application, display, path,
                Convert.ToHexString(SHA256.HashData(stream)), now, now);
        }
        if (!Documents.Contains(ext)) throw new InvalidDataException("Unsupported file type.");
        return new(Guid.NewGuid(), DesktopResourceKind.File, display, path, null, now, now);
    }

    private void Save(List<DesktopResource> entries)
    {
        var bytes = JsonSerializer.SerializeToUtf8Bytes(new Archive(1, entries));
        if (entries.Count > 128 || bytes.Length > 512 * 1024) throw new InvalidDataException("Resource limit reached.");
        Directory.CreateDirectory(Path.GetDirectoryName(_store)!);
        var temporary = _store + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            File.WriteAllBytes(temporary, bytes);
            File.Move(temporary, _store, overwrite: true);
            _entries = entries;
        }
        finally { if (File.Exists(temporary)) File.Delete(temporary); }
    }
}
