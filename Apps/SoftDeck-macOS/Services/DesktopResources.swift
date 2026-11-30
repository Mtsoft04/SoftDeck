import AppKit
import CryptoKit
import Observation
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckStorage
import UniformTypeIdentifiers

struct DesktopResource: Identifiable, Codable, Sendable {
    let id: ResourceID
    let agentID: DeviceID
    let kind: ResourceKind
    var name: String
    var shared: Bool
    let createdAt: Date
    var updatedAt: Date
    let locator: URL
    let identity: FileIdentity?

    var modes: [ResourceLaunchMode] {
        switch kind {
        case .application: [.open, .activate, .reveal]
        case .file, .folder: [.open, .reveal]
        case .website: [.open]
        }
    }

    var icon: String {
        switch kind {
        case .application: "app"
        case .file: "doc"
        case .folder: "folder"
        case .website: "globe"
        }
    }

    struct FileIdentity: Codable, Equatable, Sendable {
        let volume: UInt64
        let node: UInt64
        let bundleID: String?
        let executableDate: Date?
    }
}

@MainActor
@Observable
final class DesktopResources {
    private struct Archive: Codable {
        let schema: Int
        let entries: [DesktopResource]
    }

    private static let storageKey = "softdeck.agent.resources.v1"
    typealias Open = @MainActor (DesktopResource, URL, ResourceLaunchMode) async throws -> Void
    private let defaults: UserDefaults
    private let open: Open
    private(set) var entries: [DesktopResource] = []
    private(set) var persistenceFailed = false
    private(set) var statuses: [ResourceID: String] = [:]

    init(defaults: UserDefaults, open: @escaping Open = DesktopResources.openInWorkspace) {
        self.defaults = defaults
        self.open = open
        if let bytes = defaults.data(forKey: Self.storageKey) {
            if bytes.count <= 512 * 1024, let archive = try? JSONDecoder().decode(Archive.self, from: bytes),
               archive.schema == 1, archive.entries.count <= 128,
               Set(archive.entries.map(\.id)).count == archive.entries.count {
                entries = archive.entries
            } else {
                persistenceFailed = true
            }
        }
    }

    func register(_ locations: [URL], owner: DeviceID) throws -> [DesktopResource] {
        var updated = entries
        let registered = try locations.map { url in
            let record = try make(url, owner: owner)
            if let existing = updated.first(where: { $0.locator == record.locator && $0.agentID == owner }) {
                guard existing.identity == record.identity, existing.kind == record.kind else {
                    throw ControlFailure.resourceChanged
                }
                return existing
            }
            updated.append(record)
            return record
        }
        try persist(updated)
        return registered
    }

    func relink(_ resource: DesktopResource, to url: URL) throws {
        let target = try make(url, owner: resource.agentID)
        guard target.kind == resource.kind, !entries.contains(where: {
            $0.id != resource.id && $0.agentID == resource.agentID && $0.locator == target.locator
        }) else { throw ControlFailure.resourceUnsupported }
        let updated = DesktopResource(id: resource.id, agentID: resource.agentID, kind: target.kind,
                                      name: resource.name, shared: false, createdAt: resource.createdAt,
                                      updatedAt: Date(), locator: target.locator, identity: target.identity)
        try persist(entries.map { $0.id == resource.id ? updated : $0 })
        statuses[resource.id] = nil
    }

    func update(_ resource: DesktopResource, name: String, shared: Bool) throws {
        guard var item = entries.first(where: { $0.id == resource.id }),
              let label = Self.validName(name) else { throw DomainError.invalidBindings }
        item.name = label
        item.shared = shared
        item.updatedAt = Date()
        try persist(entries.map { $0.id == item.id ? item : $0 })
    }

    func remove(_ ids: Set<ResourceID>) throws {
        try persist(entries.filter { !ids.contains($0.id) })
        for id in ids { statuses[id] = nil }
    }

    func validate(_ resource: DesktopResource) {
        do {
            let target = try resolve(resource)
            if resource.kind == .application, let bundle = resource.identity?.bundleID {
                let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundle)
                    .contains { $0.bundleURL?.standardizedFileURL == target && !$0.isTerminated }
                statuses[resource.id] = running ? "Running" : "Not running"
            } else {
                statuses[resource.id] = "Available"
            }
        } catch {
            statuses[resource.id] = (error as? ControlFailure)?.rawValue ?? "Unavailable"
        }
    }

    func summaries(owner: DeviceID) -> [ResourceSummary] {
        entries.filter { $0.agentID == owner && $0.shared }.map { resource in
            let state: ResourceAvailability
            switch statuses[resource.id] {
            case "Available": state = .available
            case "Running": state = .running
            case "Not running": state = .notRunning
            case ControlFailure.resourceNotFound.rawValue: state = .missing
            case ControlFailure.resourceChanged.rawValue: state = .changed
            case ControlFailure.resourceUnsupported.rawValue: state = .unsupported
            default: state = .unknown
            }
            return ResourceSummary(id: resource.id, agentID: owner, name: resource.name, kind: resource.kind,
                                   modes: resource.modes, availability: state)
        }
    }

    func run(_ binding: ResourceBinding) async throws {
        guard !persistenceFailed, let record = entries.first(where: { $0.id == binding.resourceID
            && $0.agentID == binding.agentID }) else { throw ControlFailure.resourceNotFound }
        guard record.shared else { throw ControlFailure.resourceApprovalRequired }
        guard record.modes.contains(binding.mode) else { throw ControlFailure.resourceUnsupported }
        do { _ = try resolve(record) }
        catch {
            statuses[record.id] = (error as? ControlFailure)?.rawValue
            throw error
        }
        let target = record.locator
        try Task.checkCancellation()

        do {
            try await open(record, target, binding.mode)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ControlFailure.resourceLaunchFailed
        }
    }

    private static func openInWorkspace(
        _ record: DesktopResource, _ target: URL, _ mode: ResourceLaunchMode
    ) async throws {
        switch mode {
        case .open:
            let options = NSWorkspace.OpenConfiguration()
            options.addsToRecentItems = false
            if record.kind == .application {
                options.allowsRunningApplicationSubstitution = false
                _ = try await NSWorkspace.shared.openApplication(at: target, configuration: options)
            } else {
                _ = try await NSWorkspace.shared.open(target, configuration: options)
            }
        case .reveal:
            NSWorkspace.shared.activateFileViewerSelecting([target])
        case .activate:
            guard let id = record.identity?.bundleID,
                  let running = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: {
                      $0.bundleURL?.standardizedFileURL == target && !$0.isTerminated
                  }), running.isActive || running.activate() else { throw ControlFailure.resourceLaunchFailed }
        }
    }

    func image(for item: DesktopResource) -> Data? {
        guard item.kind != .website, (try? resolve(item)) != nil else { return nil }
        let image = NSWorkspace.shared.icon(forFile: item.locator.path)
        let target = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
            NSColor.windowBackgroundColor.setFill()
            rect.fill()
            image.draw(in: rect)
            return true
        }
        guard let tiff = target.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.72])
    }

    func asset(for resource: DesktopResource) -> (IconReference?, Data?) {
        let image = image(for: resource)
        let asset = image.map { data in
            "asset." + SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        }
        return (IconReference(rawValue: asset ?? resource.icon), image)
    }

    func assign(
        _ resources: [DesktopResource], startingAt position: GridPosition, replacing: Bool,
        editor: DeckEditorModel
    ) throws {
        let occupied = Dictionary(uniqueKeysWithValues: editor.document.buttons.map { ($0.position, $0) })
        guard replacing || occupied[position] == nil else { throw DomainError.invalidBindings }
        let layout = editor.document.deck.layout
        var positions = [position]
        for row in position.row..<layout.rows {
            for column in 0..<layout.columns {
                guard (row, column) > (position.row, position.column),
                      let current = try? GridPosition(row: row, column: column), occupied[current] == nil else { continue }
                positions.append(current)
            }
        }
        guard resources.count <= positions.count else { throw DomainError.invalidBindings }
        let additions = try zip(resources, positions).map { resource, position -> (DeckButton, Data?) in
            let (icon, image) = asset(for: resource)
            let old = occupied[position]
            let appearance = try ButtonAppearance(icon: icon, tint: old?.appearance.tint)
            let binding = try ResourceBinding(agentID: resource.agentID, resourceID: resource.id, mode: .open).action()
            let button = try DeckButton(id: old?.id ?? ButtonID(), deckID: editor.document.deck.id,
                                        title: resource.name, position: position, appearance: appearance,
                                        isEnabled: old?.isEnabled ?? true, bindings: [binding])
            return (button, image)
        }
        guard editor.putBatch(additions) else { throw DomainError.invalidBindings }
    }

    private func persist(_ updated: [DesktopResource]) throws {
        guard !persistenceFailed, updated.count <= 128 else { throw ControlFailure.internalError }
        let bytes = try JSONEncoder().encode(Archive(schema: 1, entries: updated))
        guard bytes.count <= 512 * 1024 else { throw ControlFailure.messageTooLarge }
        defaults.set(bytes, forKey: Self.storageKey)
        entries = updated
    }

    private func make(_ url: URL, owner: DeviceID) throws -> DesktopResource {
        let location = url.isFileURL ? url.standardizedFileURL : url
        let kind = try Self.kind(location)
        let display = location.isFileURL ? FileManager.default.displayName(atPath: location.path)
            : location.host ?? "Website"
        var name = String(display.prefix(48))
        while name.utf8.count > 64 { name.removeLast() }
        name = Self.validName(name) ?? kind.rawValue.capitalized
        let identity = try location.isFileURL ? Self.identity(location, kind: kind) : nil
        return DesktopResource(id: .init(), agentID: owner, kind: kind, name: name, shared: false,
                               createdAt: Date(), updatedAt: Date(), locator: location, identity: identity)
    }

    private static func validName(_ raw: String) -> String? {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1 ... 64).contains(value.utf8.count),
              !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
        return value
    }

    private func resolve(_ resource: DesktopResource) throws -> URL {
        let url = resource.locator
        guard try Self.kind(url) == resource.kind else { throw ControlFailure.resourceChanged }
        if url.isFileURL, try Self.identity(url, kind: resource.kind) != resource.identity {
            throw ControlFailure.resourceChanged
        }
        return url
    }

    private static func kind(_ url: URL) throws -> ResourceKind {
        if !url.isFileURL {
            guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
                  let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
                  url.absoluteString.utf8.count <= 2048 else { throw ControlFailure.resourceUnsupported }
            return .website
        }

        guard FileManager.default.fileExists(atPath: url.path) else { throw ControlFailure.resourceNotFound }
        guard url.path == url.resolvingSymlinksInPath().standardizedFileURL.path,
              let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey, .isPackageKey,
                                                            .isAliasFileKey, .contentTypeKey]),
              values.isAliasFile != true else { throw ControlFailure.resourceUnsupported }
        if values.isDirectory == true {
            let ext = url.pathExtension.lowercased()
            if ext == "app", let bundle = Bundle(url: url),
               bundle.infoDictionary?["CFBundlePackageType"] as? String == "APPL",
               let id = bundle.bundleIdentifier, id != Bundle.main.bundleIdentifier {
                return .application
            }
            if ["xcodeproj", "xcworkspace"].contains(ext), values.isPackage == true { return .file }
            guard values.isPackage != true else { throw ControlFailure.resourceUnsupported }
            return .folder
        }
        let supported = ["pdf", "txt", "md", "rtf", "doc", "docx", "odt", "csv", "xls", "xlsx", "ods",
                         "ppt", "pptx", "odp", "pages", "numbers", "key", "jpg", "jpeg", "png", "heic",
                         "gif", "tiff", "webp", "mp3", "m4a", "wav", "flac", "mp4", "mov", "mkv",
                         "zip", "code-workspace"]
        guard values.isRegularFile == true, supported.contains(url.pathExtension.lowercased()),
              !FileManager.default.isExecutableFile(atPath: url.path),
              values.contentType?.conforms(to: .executable) != true else { throw ControlFailure.resourceUnsupported }
        return .file
    }

    private static func identity(_ url: URL, kind: ResourceKind) throws -> DesktopResource.FileIdentity {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let volume = attributes[.systemNumber] as? NSNumber,
              let inode = attributes[.systemFileNumber] as? NSNumber else { throw ControlFailure.resourceNotFound }
        var bundleID: String?
        var executableDate: Date?
        if kind == .application {
            guard let bundle = Bundle(url: url), let executable = bundle.executableURL,
                  let identifier = bundle.bundleIdentifier,
                  let lastModified = try executable.resourceValues(forKeys: [.contentModificationDateKey])
                    .contentModificationDate else { throw ControlFailure.resourceChanged }
            bundleID = identifier
            executableDate = lastModified
        }
        return .init(volume: volume.uint64Value, node: inode.uint64Value,
                     bundleID: bundleID, executableDate: executableDate)
    }
}
