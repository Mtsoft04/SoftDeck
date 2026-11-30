import Foundation
import ImageIO
import SoftDeckModels
import UniformTypeIdentifiers

public enum EditorFiles {
    public nonisolated static func read(_ url: URL, limit: Int) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink == false,
              let size = values.fileSize, size <= limit
        else { throw DeckDocumentError.exceedsLimit }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let data = try handle.read(upToCount: limit + 1) ?? Data()
        guard data.count <= limit else { throw DeckDocumentError.exceedsLimit }
        return data
    }

    public nonisolated static func thumbnail(_ bytes: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int, (1 ... 16000).contains(width),
              let height = properties[kCGImagePropertyPixelHeight] as? Int, (1 ... 16000).contains(height),
              width * height <= 80_000_000,
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 512,
              ] as CFDictionary)
        else { throw DeckDocumentError.invalidAsset }
        let data = NSMutableData()
        let type = UTType.jpeg.identifier as CFString
        guard let destination = CGImageDestinationCreateWithData(data, type, 1, nil) else {
            throw DeckDocumentError.invalidAsset
        }
        let options = [kCGImageDestinationLossyCompressionQuality: 0.72] as CFDictionary
        CGImageDestinationAddImage(destination, image, options)
        guard CGImageDestinationFinalize(destination), data.length <= DeckDocument.imageByteLimit else {
            throw DeckDocumentError.invalidAsset
        }
        return data as Data
    }
}

public actor DeckDrafts {
    private let directory: URL
    private var savedRevision = -1
    private var finished = false

    public init(directory: URL) {
        self.directory = directory
    }

    public func load(for base: DeckDocument) throws -> DeckDocument? {
        guard let draft = try readDraft(for: base.deck.id) else { return nil }
        let expected = try DeckDocument.decode(draft.base)
        guard expected == base else { throw RepositoryFailure.conflict }
        return try document(from: draft, ownedBy: base.deck)
    }

    /// The caller may clone this draft under a fresh Deck ID after a revision conflict.
    public func loadForCopy(of deck: Deck) throws -> DeckDocument? {
        guard let draft = try readDraft(for: deck.id) else { return nil }
        return try document(from: draft, ownedBy: deck)
    }

    private func readDraft(for id: DeckID) throws -> Draft? {
        let url = file(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let bytes = try EditorFiles.read(url, limit: DeckDocument.byteLimit * 3)
        return try JSONDecoder().decode(Draft.self, from: bytes)
    }

    private func document(from draft: Draft, ownedBy deck: Deck) throws -> DeckDocument {
        let document = try DeckDocument.decode(draft.document)
        guard document.deck.id == deck.id, document.deck.profileID == deck.profileID else {
            throw RepositoryFailure.invalidOwner
        }
        return document
    }

    public func save(_ document: DeckDocument, replacing base: DeckDocument, revision: Int) throws {
        try Task.checkCancellation()
        guard !finished, revision >= savedRevision else { return }
        guard document != base else {
            try remove(base.deck.id)
            savedRevision = revision
            return
        }
        let draft = try Draft(base: base.encoded(), document: document.encoded())
        let bytes = try JSONEncoder().encode(draft)
        try Task.checkCancellation()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #if os(iOS)
            let options: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        #else
            let options: Data.WritingOptions = .atomic
        #endif
        try bytes.write(to: file(for: base.deck.id), options: options)
        savedRevision = revision
    }

    public func finish(_ id: DeckID) throws {
        try remove(id)
        finished = true
    }

    public func remove(_ id: DeckID) throws {
        let url = file(for: id)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    private func file(for id: DeckID) -> URL {
        directory.appending(path: id.rawValue.uuidString).appendingPathExtension("json")
    }

    private struct Draft: Codable {
        let base: Data
        let document: Data
    }
}
