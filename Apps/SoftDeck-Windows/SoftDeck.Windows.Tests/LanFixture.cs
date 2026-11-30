using System.Net;
using SoftDeck.Windows.Core;

internal static class LanFixture
{
    internal static async Task Run(string host, string directory)
    {
        if (!Directory.Exists(directory)) throw new DirectoryNotFoundException();
        var address = IPAddress.Parse(host);
        var identity = LanIdentityBundle.Create();
        var resource = Guid.NewGuid();
        var another = Guid.NewGuid();
        var now = DateTimeOffset.UtcNow;
        var registry = new[]
        {
            new DesktopResource(resource, DesktopResourceKind.File, "LAN test document", "local-fixture", null, now, now, true),
            new DesktopResource(another, DesktopResourceKind.File, "LAN test document 2", "local-fixture-2", null, now, now, true)
        };
        var decks = new WindowsDecks(Path.Combine(directory, "fixture-decks.json"));
        var deck = decks.Create("Windows LAN Fixture");
        decks.Update(deck with
        {
            Tiles = registry.Select((item, slot) =>
                new WindowsDeckTile(Guid.NewGuid(), Guid.NewGuid(), slot, item.Name, item.Id, "open")).ToArray()
        });
        var publication = decks.Publish(deck.Id, identity.Id, id => registry.SingleOrDefault(item => item.Id == id), _ => null);
        LanPeer? paired = null;
        var gate = new object();
        LanPeer? Find(Guid id)
        {
            lock (gate) return paired?.Id == id ? paired : null;
        }
        using var server = new WindowsLanServer(address, identity, Find, (session, request, _) =>
        {
            if (request.Method == "config.deck.get")
                return Task.FromResult(new LanControlOutcome("studioDeck", publication));
            if (request.Method == "resource.list")
                return Task.FromResult(new LanControlOutcome("resources", registry.Select(item => new
                {
                    item.Id, agentID = identity.Id, item.Name, kind = "file", modes = new[] { "open" },
                    availability = "available"
                }).ToArray()));
            if (request.Method == "resource.open" && (request.ResourceId == resource || request.ResourceId == another))
            {
                File.AppendAllLines(Path.Combine(directory, "launch-order"), [request.ResourceId == resource ? "first" : "second"]);
                File.WriteAllText(Path.Combine(directory, "opened"), $"{session.Peer.Platform}");
                return Task.FromResult(LanControlOutcome.Success);
            }
            return Task.FromResult(LanControlOutcome.Failure("resourceNotFound"));
        });
        var invitation = server.Invite((review, _) =>
        {
            File.WriteAllText(Path.Combine(directory, "code"), review.Code);
            return Task.FromResult(true);
        }, _ => true, peer =>
        {
            lock (gate) paired = peer;
        });
        var invitationPath = Path.Combine(directory, "invitation");
        File.WriteAllText(invitationPath, invitation);
        try
        {
            var end = DateTime.UtcNow.AddSeconds(110);
            while (!File.Exists(Path.Combine(directory, "finished")) && DateTime.UtcNow < end)
            {
                if (File.Exists(Path.Combine(directory, "revoke")))
                {
                    lock (gate) paired = null;
                }
                await Task.Delay(100);
            }
        }
        finally { File.Delete(invitationPath); }
    }
}
