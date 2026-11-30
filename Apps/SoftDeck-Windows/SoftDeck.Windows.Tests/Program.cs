using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using SoftDeck.Windows.Core;

if (args is ["--lan-fixture", var host, var directory])
{
    await LanFixture.Run(host, directory);
    return;
}

var tests = new (string Name, Action Check)[]
{
    ("Windows Deck drafts and approved publication persist independently", () =>
    {
        var dir = ResourceTestDirectory();
        try
        {
            var path = Path.Combine(dir.FullName, "decks.json");
            var store = new WindowsDecks(path);
            var draft = store.Create("Work");
            var resource = new DesktopResource(Guid.NewGuid(), DesktopResourceKind.Website,
                "Example", "https://example.invalid", null, DateTimeOffset.UtcNow, DateTimeOffset.UtcNow, true);
            var tile = new WindowsDeckTile(Guid.NewGuid(), Guid.NewGuid(), 2, "Open Example", resource.Id, "open");
            var agent = Guid.NewGuid();
            draft = store.Update(draft with { Tiles = [tile] });
            Reject(() => store.Publish(draft.Id, agent, _ => resource with { AllowRemote = false }, _ => null));
            var initial = store.Publish(draft.Id, agent, _ => resource, _ => null);
            Require(initial.Revision == 1);
            using var document = JsonDocument.Parse(initial.Document);
            var button = document.RootElement.GetProperty("buttons")[0];
            Require(button.GetProperty("id").GetGuid() == tile.Id);
            var binding = button.GetProperty("bindings")[0].GetProperty("configuration");
            Require(binding.GetProperty("agentID").GetGuid() == agent &&
                binding.GetProperty("resourceID").GetGuid() == resource.Id);
            Require(!Encoding.UTF8.GetString(initial.Document).Contains(resource.Locator, StringComparison.Ordinal));
            _ = store.Update(draft with { Name = "Edited Draft" });
            var restored = new WindowsDecks(path);
            Require(restored.Items.Single().Name == "Edited Draft");
            Require(restored.Download(_ => false) is null);
            Require(restored.Download(_ => true)!.Document.SequenceEqual(initial.Document));
            var next = restored.Publish(draft.Id, agent, _ => resource, _ => null);
            Require(next.Revision == 2);
            restored.Withdraw();
            Require(new WindowsDecks(path).Download(_ => true) is null);
        }
        finally { dir.Delete(recursive: true); }
    }),
    ("Resource registry preserves the ID through relink and reload", () =>
    {
        var dir = ResourceTestDirectory();
        try
        {
            var archive = Path.Combine(dir.FullName, "resources.json");
            var first = Path.Combine(dir.FullName, "first.pdf");
            var second = Path.Combine(dir.FullName, "second.pdf");
            File.WriteAllText(first, "%PDF-test");
            File.WriteAllText(second, "%PDF-test");
            var library = new DesktopResources(archive);
            library.Register([first, first]);
            var id = library.Items.Single().Id;
            Require(!library.Items.Single().AllowRemote);
            library.SetRemoteAccess(id, true);
            Require(new DesktopResources(archive).Items.Single().AllowRemote);
            File.Delete(first);
            Require(library.Validate(id) == ResourceAvailability.Missing);
            library.Relink(id, second);
            var reopened = new DesktopResources(archive);
            Require(reopened.Items.Single().Id == id && !reopened.Items.Single().AllowRemote && reopened.ApprovedForLocalOpen(id).Locator == second);
            Reject(() => reopened.Register(["javascript:invalid"]));
        }
        finally { dir.Delete(recursive: true); }
    }),
    ("A changed executable requires explicit local relink", () =>
    {
        var dir = ResourceTestDirectory();
        try
        {
            var executable = Path.Combine(dir.FullName, "tool.exe");
            File.WriteAllText(executable, "old fixture");
            var library = new DesktopResources(Path.Combine(dir.FullName, "resources.json"));
            library.Register([executable]);
            var id = library.Items.Single().Id;
            File.WriteAllText(executable, "new fixture");
            Require(library.Validate(id) == ResourceAvailability.Changed);
            Reject(() => library.ApprovedForLocalOpen(id));
            library.Relink(id, executable);
            Require(library.Validate(id) == ResourceAvailability.Available);
        }
        finally { dir.Delete(recursive: true); }
    }),
    ("Initial stop denies execution", () =>
    {
        var agent = new AgentLifecycle(_ => throw new Exception("Unexpected effect"));
        Require(agent.Status == AgentStatus.Stopped && !agent.TryExecute(LocalAudioAction.Mute));
    }),
    ("Emergency stop denies until explicitly resumed", () =>
    {
        var calls = 0;
        var agent = new AgentLifecycle(_ => calls++);
        Require(agent.Start() && !agent.Start());
        Require(agent.TryExecute(LocalAudioAction.VolumeDown) && calls == 1);
        Require(agent.EmergencyStop() && !agent.Start() && !agent.TryExecute(LocalAudioAction.Mute));
        Require(agent.Resume() && agent.TryExecute(LocalAudioAction.Unmute) && calls == 2);
        agent.Stop();
        Require(!agent.TryExecute(LocalAudioAction.Mute));
    }),
    ("Unknown local action cannot invoke adapter", () =>
    {
        var agent = new AgentLifecycle(_ => throw new Exception("Unexpected effect"));
        agent.Start();
        Require(!agent.TryExecute((LocalAudioAction)200));
    }),
    ("Swift request uses the Foundation epoch and audio wire value", () =>
    {
        var frame = ControlProtocol.ReadRequest(Fixture("windows-control-request.json"));
        Require(frame.Id == Guid.Parse("40000000-0000-0000-0000-000000000004"));
        Require(frame.Session == Guid.Parse("10000000-0000-0000-0000-000000000001"));
        Require(frame.Time == ControlProtocol.AppleEpoch.AddSeconds(800000000.5));
        Require(frame.Method == "action.execute" && frame.Audio == LocalAudioAction.VolumeDown);
    }),
    ("Swift proof bytes match the C# implementation", () =>
    {
        var frame = ControlProtocol.ReadRequest(Fixture("windows-control-request.json"));
        var proof = ControlProtocol.Proof(ProofRole.Client, frame.Session,
            Guid.Parse("20000000-0000-0000-0000-000000000002"), Guid.Parse("30000000-0000-0000-0000-000000000003"),
            Enumerable.Range(0, 32).Select(n => (byte)n).ToArray(),
            Enumerable.Range(32, 32).Select(n => (byte)n).ToArray());
        var expected = Convert.FromHexString(Encoding.ASCII.GetString(Fixture("windows-control-proof.hex")).Trim());
        Require(proof.SequenceEqual(expected));
    }),
    ("Non-v1, duplicate, missing-session and unknown-audio frames are denied", () =>
    {
        var wire = Encoding.UTF8.GetString(Fixture("windows-control-request.json"));
        Reject(() => ControlProtocol.ReadRequest(Encoding.UTF8.GetBytes(wire.Replace("\"major\":1", "\"major\":2"))));
        Reject(() => ControlProtocol.ReadRequest(Encoding.UTF8.GetBytes(wire.Replace("\"major\":1", "\"major\":1,\"major\":1"))));
        Reject(() => ControlProtocol.ReadRequest(Encoding.UTF8.GetBytes(wire.Replace("\"session\"", "\"unknown\""))));
        Reject(() => ControlProtocol.ReadRequest(Encoding.UTF8.GetBytes(wire.Replace("volume-down", "unknown-action"))));
    }),
    ("Oversized or empty frames are denied", () =>
    {
        Reject(() => ControlProtocol.ReadRequest(Array.Empty<byte>()));
        Reject(() => ControlProtocol.ReadRequest(new byte[ControlProtocol.FrameLimit + 1]));
    }),
    ("Unsupported methods and out-of-range timestamps are denied", () =>
    {
        var wire = Encoding.UTF8.GetString(Fixture("windows-control-request.json"));
        Reject(() => ControlProtocol.ReadRequest(Encoding.UTF8.GetBytes(wire.Replace("action.execute", "ping"))));
        Reject(() => ControlProtocol.ReadRequest(Encoding.UTF8.GetBytes(wire.Replace("800000000.5", "1e200"))));
        Reject(() => ControlProtocol.ReadRequest(Encoding.UTF8.GetBytes(wire.Replace("10000000-0000-0000-0000-000000000001",
            "00000000-0000-0000-0000-000000000000"))));
    }),
    ("Apple encrypted backup opens offline", () =>
    {
        var plaintext = WorkspaceBackup.Open(Fixture("windows-backup.json"), FixtureRecoveryCode(), FixtureWorkspace());
        Require(Encoding.UTF8.GetString(plaintext) == "SoftDeck cross-platform backup fixture v1");
    }),
    ("Backup reader rejects wrong workspace, key, revision and size", () =>
    {
        var bytes = Fixture("windows-backup.json");
        Reject(() => WorkspaceBackup.Open(bytes, FixtureRecoveryCode(), Guid.Empty));
        Reject(() => WorkspaceBackup.Open(bytes, "invalid", FixtureWorkspace()));
        Reject(() => WorkspaceBackup.Open(new byte[WorkspaceBackup.MaximumFile + 1], FixtureRecoveryCode(), FixtureWorkspace()));
        var tampered = Encoding.UTF8.GetBytes(Encoding.UTF8.GetString(bytes).Replace("\"revision\":7", "\"revision\":8"));
        RejectAuthentication(() => WorkspaceBackup.Open(tampered, FixtureRecoveryCode(), FixtureWorkspace()));
        RejectAuthentication(() => WorkspaceBackup.Open(bytes, Convert.ToBase64String(new byte[32]), FixtureWorkspace()));
    })
};

foreach (var (name, check) in tests)
{
    check();
    Console.WriteLine($"PASS {name}");
}
Console.WriteLine($"Passed {tests.Length} portable tests.");

static byte[] Fixture(string name) => File.ReadAllBytes(Path.Combine(AppContext.BaseDirectory, "Fixtures", name));
static Guid FixtureWorkspace() => Guid.Parse("CA110000-0000-0000-0000-000000000001");
static string FixtureRecoveryCode() => Convert.ToBase64String(Enumerable.Range(0, 32).Select(n => (byte)n).ToArray());

static void Require(bool condition)
{
    if (!condition) throw new InvalidOperationException("Assertion failed.");
}

static DirectoryInfo ResourceTestDirectory() => OperatingSystem.IsMacOS()
    ? Directory.CreateDirectory(Path.Combine("/private/tmp", "softdeck-resource-" + Guid.NewGuid().ToString("N")))
    : Directory.CreateTempSubdirectory("softdeck-resource-");

static void Reject(Action attempt)
{
    try { attempt(); }
    catch (InvalidDataException) { return; }
    throw new InvalidOperationException("Expected invalid data to be rejected.");
}

static void RejectAuthentication(Action attempt)
{
    try { attempt(); }
    catch (CryptographicException) { return; }
    throw new InvalidOperationException("Expected backup authentication to fail.");
}
