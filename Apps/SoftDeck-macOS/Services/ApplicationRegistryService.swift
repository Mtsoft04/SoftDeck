import AppKit
import Foundation
import Observation

struct DesktopApplication: Identifiable, Sendable {
    let url: URL
    let bundleIdentifier: String?
    let name: String
    let version: String?
    let category: String?
    let architectures: [String]

    var id: URL {
        url
    }
}

struct DesktopApplicationSelection: Sendable {
    let bundleIdentifier: String
}

struct ApplicationCatalog: Sendable {
    let applications: [DesktopApplication]
    let unreadableRoots: Int

    func lookup(bundleIdentifier: String) -> DesktopApplication? {
        applications.first { $0.bundleIdentifier?.caseInsensitiveCompare(bundleIdentifier) == .orderedSame }
    }

    func search(_ query: String) -> [DesktopApplication] {
        let normalized = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = normalized.isEmpty ? applications : applications.filter {
            $0.name.localizedStandardContains(normalized) ||
                $0.bundleIdentifier?.localizedStandardContains(normalized) == true
        }
        return filtered.sorted {
            let comparison = $0.name.localizedStandardCompare($1.name)
            return comparison == .orderedSame ? $0.url.path < $1.url.path : comparison == .orderedAscending
        }
    }
}

actor ApplicationScanner {
    private let roots: [URL]

    init(roots: [URL]) {
        self.roots = roots
    }

    func scan() throws -> ApplicationCatalog {
        var applications: [DesktopApplication] = []
        var seen: Set<URL> = []
        var unreadable = 0
        for root in roots {
            try Task.checkCancellation()
            if let entries = children(of: root) {
                for url in entries {
                    try Task.checkCancellation()
                    let candidates = url.pathExtension.lowercased() == "app" ? [url] : children(of: url) ?? []
                    for candidate in candidates where candidate.pathExtension.lowercased() == "app" {
                        if let app = Self.metadata(candidate), seen.insert(app.id).inserted {
                            applications.append(app)
                        }
                    }
                }
            } else if FileManager.default.fileExists(atPath: root.path) {
                unreadable += 1
            }
        }
        return ApplicationCatalog(applications: applications, unreadableRoots: unreadable)
    }

    private func children(of url: URL) -> [URL]? {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey])
        guard values?.isDirectory == true, values?.isSymbolicLink != true, values?.isPackage != true else { return nil }
        let entries = try? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isPackageKey],
            options: [.skipsHiddenFiles]
        )
        return entries?.sorted { $0.path < $1.path }
    }

    private static func metadata(_ url: URL) -> DesktopApplication? {
        let resolved = url.resolvingSymlinksInPath().standardizedFileURL
        guard url.standardizedFileURL.path == resolved.path,
              let bundle = Bundle(url: resolved), let info = bundle.infoDictionary,
              (info["CFBundlePackageType"] as? String) == "APPL" else { return nil }
        let localized = bundle.localizedInfoDictionary ?? [:]
        let name = localized["CFBundleDisplayName"] as? String ?? info["CFBundleDisplayName"] as? String
            ?? localized["CFBundleName"] as? String ?? info["CFBundleName"] as? String
            ?? url.deletingPathExtension().lastPathComponent
        let architectures = bundle.executableArchitectures?.compactMap { cpu -> String? in
            switch cpu.intValue {
            case NSBundleExecutableArchitectureARM64: "arm64"
            case NSBundleExecutableArchitectureX86_64: "x86_64"
            default: nil
            }
        } ?? []
        return DesktopApplication(
            url: resolved, bundleIdentifier: bundle.bundleIdentifier, name: name,
            version: info["CFBundleShortVersionString"] as? String,
            category: info["LSApplicationCategoryType"] as? String, architectures: architectures
        )
    }
}

@MainActor
protocol RunningApplicationService: AnyObject {
    func start(_ changed: @escaping @MainActor (Set<URL>) -> Void)
    func stop()
}

@MainActor
final class WorkspaceApplicationMonitor: RunningApplicationService {
    private let workspace: NSWorkspace
    private var observers: [any NSObjectProtocol] = []

    init(workspace: NSWorkspace = .shared) {
        self.workspace = workspace
    }

    func start(_ changed: @escaping @MainActor (Set<URL>) -> Void) {
        stop()
        let update: @MainActor () -> Void = { [weak self] in
            guard let self else { return }
            let urls = workspace.runningApplications.compactMap {
                $0.bundleURL?.resolvingSymlinksInPath().standardizedFileURL
            }
            changed(Set(urls))
        }
        let names = [
            NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didActivateApplicationNotification,
        ]
        observers = names.map { name in
            workspace.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { update() }
            }
        }
        update()
    }

    func stop() {
        for observer in observers {
            workspace.notificationCenter.removeObserver(observer)
        }
        observers.removeAll()
    }
}

@MainActor
@Observable
final class ApplicationRegistryService: AgentService {
    private let scanner: ApplicationScanner
    private let monitor: any RunningApplicationService
    private var generation = 0
    private(set) var running: Set<URL> = []
    private(set) var catalog = ApplicationCatalog(applications: [], unreadableRoots: 0)
    private(set) var health = AgentServiceHealth.idle
    private(set) var isRefreshing = false

    init(scanner: ApplicationScanner, monitor: any RunningApplicationService) {
        self.scanner = scanner
        self.monitor = monitor
    }

    func initialize() async throws {
        try await refresh()
    }

    func start() async throws {
        try Task.checkCancellation()
        monitor.start { [weak self] in self?.running = $0 }
    }

    func stop() {
        generation += 1
        monitor.stop()
        running.removeAll()
        health = .idle
        isRefreshing = false
    }

    func refresh() async throws {
        guard !isRefreshing else { return }
        let attempt = generation
        isRefreshing = true
        defer {
            if attempt == generation {
                isRefreshing = false
            }
        }
        do {
            let result = try await scanner.scan()
            try Task.checkCancellation()
            guard attempt == generation else { throw CancellationError() }
            catalog = result
            health = result.unreadableRoots == 0 ? .healthy : .warning
        } catch {
            if attempt == generation, !(error is CancellationError) {
                health = .failed
            }
            throw error
        }
    }
}

@MainActor
final class ApplicationIcons {
    private let images = NSCache<NSURL, NSImage>()

    init() {
        images.countLimit = 96
    }

    func icon(for url: URL) -> NSImage {
        if let image = images.object(forKey: url as NSURL) {
            return image
        }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        images.setObject(image, forKey: url as NSURL)
        return image
    }
}
