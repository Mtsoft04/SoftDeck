import Foundation
import SoftDeckModels
import SoftDeckSecurity

do {
    let arguments = Array(CommandLine.arguments.dropFirst())
    if arguments.count == 2, arguments[0] == "example" {
        let version = try PluginVersion("1.0.0")
        let manifest = try PluginManifest(
            id: PluginKey("com.example.softdeck-note"), version: version, name: "Example Note",
            summary: "Display a message.", publisher: "Example", category: .productivity,
            minimumHost: PluginVersion("0.0.0"), platforms: [.iOS], permissions: [.display],
            actions: [.init(id: "show", name: "Show note", operation: .showMessage, message: "Hello")]
        )
        let payload = try PluginPackageVerifier.build(manifest)
        try payload.write(to: URL(fileURLWithPath: arguments[1]), options: .withoutOverwriting)
        print("Created unsigned display example.")
    } else if (2 ... 3).contains(arguments.count), arguments[0] == "validate" {
        let allowUnsigned = arguments.count == 3 && arguments[2] == "--allow-unsigned"
        guard arguments.count == 2 || allowUnsigned else { throw PluginFailure.invalidPackage }
        let handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: arguments[1]))
        defer { try? handle.close() }
        let payload = try handle.read(upToCount: PluginPackageVerifier.maximumBytes + 1) ?? Data()
        let item = try PluginPackageVerifier.inspect(payload, allowUnsigned: allowUnsigned)
        print("\(item.manifest.id.rawValue) \(item.manifest.version) \(item.source.rawValue)")
        if let fingerprint = item.fingerprint {
            print("Verified signature, publisher trust requires separate approval. SHA-256 \(fingerprint)")
        }
    } else {
        print("Usage: softdeck-plugin example <new file>")
        print("       softdeck-plugin validate <package> [--allow-unsigned]")
        exit(2)
    }
} catch {
    let code = (error as? PluginFailure)?.rawValue ?? "fileOperationFailed"
    print("Plugin tool: \(code)")
    exit(1)
}
