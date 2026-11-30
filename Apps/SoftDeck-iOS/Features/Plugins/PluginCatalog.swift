import Foundation
import SoftDeckModels

enum PluginCatalog {
    static func available() -> [PluginRelease] {
        [
            entry("notes", "Quick Note", .productivity,
                  [.init(id: "note", name: "Show a note", operation: .showMessage, message: "SoftDeck is ready.")]),
            entry("counter", "Action Counter", .utilities, [
                .init(id: "count", name: "Increase counter", operation: .incrementCounter),
                .init(id: "read", name: "Read counter", operation: .readCounter),
            ]),
            entry("http", "Saved API Request", .integrations,
                  [.init(id: "review", name: "Review saved request", operation: .reviewHTTP)]),
            entry("ai", "AI Toolkit", .integrations,
                  [.init(id: "prompt", name: "Review saved AI prompt", operation: .reviewAI)]),
            entry("audio", "Mac Audio", .media,
                  [.init(id: "volume-down", name: "Volume Down", operation: .volumeDown)]),
        ].compactMap(\.self)
    }

    private static func entry(
        _ suffix: String, _ name: String, _ category: PluginCategory, _ actions: [PluginActionDefinition]
    ) -> PluginRelease? {
        guard let id = try? PluginKey("com.softdeck.\(suffix)"), let version = try? PluginVersion("1.0.0"),
              let host = try? PluginVersion("0.0.0") else { return nil }
        let manifest = PluginManifest(id: id, version: version, name: name, summary: name, publisher: "SoftDeck",
                                      category: category, minimumHost: host, platforms: [.iOS],
                                      permissions: actions.map(\.operation.permission), actions: actions)
        return PluginRelease(manifest: manifest, source: .builtIn, fingerprint: nil, package: nil)
    }
}
