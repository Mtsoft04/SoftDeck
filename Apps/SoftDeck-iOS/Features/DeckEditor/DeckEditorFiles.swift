import CoreTransferable
import Foundation
import SoftDeckModels
import SoftDeckNetworking
import SoftDeckStorage
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let softDeckDocument = UTType(exportedAs: "com.softmanh.softdeck.deck", conformingTo: .json)
}

struct DeckExport: FileDocument {
    static var readableContentTypes: [UTType] {
        [.softDeckDocument]
    }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents, data.count <= DeckDocument.byteLimit else {
            throw DeckDocumentError.exceedsLimit
        }
        self.data = data
    }

    func fileWrapper(configuration _: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct EditorPhoto: Transferable {
    let jpeg: Data

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { file in
            let bytes = try EditorFiles.read(file.file, limit: 25 * 1024 * 1024)
            return try Self(jpeg: EditorFiles.thumbnail(bytes))
        }
    }
}

extension DeckDrafts {
    func export(_ document: DeckDocument, allowing types: Set<ActionTypeID>) throws -> Data {
        try document.exported(allowing: types)
    }

    func importFile(_ url: URL, allowing types: Set<ActionTypeID>) throws -> DeckDocument {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let data = try EditorFiles.read(url, limit: DeckDocument.byteLimit)
        return try DeckDocument.importing(data, allowing: types)
    }
}

struct ProfileImport: Identifiable {
    let document: ProfileDocument
    var id: ProfileID {
        document.profile.id
    }
}

extension UTType {
    static let softDeckProfile = UTType(exportedAs: "com.softmanh.softdeck.profile", conformingTo: .json)
}

struct ProfileFile: FileDocument {
    static var readableContentTypes: [UTType] {
        [.softDeckProfile]
    }

    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents, data.count <= ProfileDocument.byteLimit else {
            throw DeckDocumentError.exceedsLimit
        }
        self.data = data
    }

    func fileWrapper(configuration _: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

actor ProfileFileReader {
    private let audio = Set(ControlAudioAction.allCases.compactMap { ActionTypeID(rawValue: $0.bindingID) })

    func read(_ url: URL) throws -> ProfileDocument {
        let access = url.startAccessingSecurityScopedResource()
        defer {
            if access {
                url.stopAccessingSecurityScopedResource()
            }
        }
        return try ProfileDocument.decodePortable(EditorFiles.read(url, limit: ProfileDocument.byteLimit),
                                                  allowing: audio)
    }

    func export(_ document: ProfileDocument) throws -> ProfileFile {
        try ProfileFile(data: document.encodePortable(allowing: audio))
    }
}
