import Foundation
import SoftDeckModels

indirect enum IntegrationJSON: Decodable {
    case object([String: Self]), array([Self]), string(String), integer(Int64), number(Double), bool(Bool), null

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int64.self) {
            self = .integer(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([String: Self].self) {
            self = .object(value)
        } else {
            self = try .array(container.decode([Self].self))
        }
    }

    func at(_ path: String) throws -> Self {
        let fields = path.split(separator: ".", omittingEmptySubsequences: false)
        guard fields.count <= 12, !fields.contains(where: \.isEmpty) else {
            throw IntegrationFailure.invalidConfiguration
        }
        return try fields.reduce(self) { value, field in
            switch value {
            case let .object(fields):
                if let child = fields[String(field)] {
                    return child
                }
            case let .array(fields):
                if let index = Int(field), fields.indices.contains(index) {
                    return fields[index]
                }
            default: break
            }
            throw IntegrationFailure.invalidResponse
        }
    }

    func scalarString() throws -> String {
        switch self {
        case let .string(value): value
        case let .bool(value): String(value)
        case let .number(value): String(value)
        case .null: "null"
        default: throw IntegrationFailure.invalidResponse
        }
    }

    var typedScalar: ConfigurationValue? {
        switch self {
        case let .bool(value): .boolean(value)
        case let .integer(value): .integer(value)
        case let .string(value) where value.utf8.count <= 4096: .string(value)
        default: nil
        }
    }
}

actor IntegrationBody {
    private let kind: IntegrationKind
    private let progress: @Sendable (String) async -> Void
    private var data = Data()
    private var eventData = Data()
    private var total = 0
    private var stream = ProviderStream()

    init(kind: IntegrationKind, progress: @escaping @Sendable (String) async -> Void) {
        self.kind = kind
        self.progress = progress
    }

    func consume(_ bytes: Data) async throws {
        try Task.checkCancellation()
        total += bytes.count
        guard total <= 524_288 else { throw IntegrationFailure.responseTooLarge }
        data.append(bytes)
        guard kind.isAI else { return }
        while let newline = data.firstIndex(of: 10) {
            let line = Data(data[..<newline])
            data.removeSubrange(...newline)
            try await consumeLine(line)
        }
        guard data.count <= 65536 else { throw IntegrationFailure.responseTooLarge }
    }

    private func consumeLine(_ bytes: Data) async throws {
        guard var line = String(data: bytes, encoding: .utf8) else { throw IntegrationFailure.invalidResponse }
        if line.last == "\r" {
            line.removeLast()
        }
        if line.isEmpty, !eventData.isEmpty {
            let event = eventData
            eventData.removeAll(keepingCapacity: true)
            let delta: String
            do {
                delta = try stream.receive(event, for: kind)
            } catch let known as IntegrationFailure {
                throw known
            } catch {
                throw IntegrationFailure.invalidResponse
            }
            if !delta.isEmpty {
                await progress(stream.text)
            }
        } else if line.hasPrefix("data:") {
            try appendEventField(line.dropFirst(5))
        }
    }

    private func appendEventField(_ value: Substring) throws {
        var field = value
        if field.first == " " {
            field = field.dropFirst()
        }
        if field == "[DONE]" {
            return
        }
        if !eventData.isEmpty {
            eventData.append(10)
        }
        eventData.append(contentsOf: field.utf8)
        guard eventData.count <= 65536 else { throw IntegrationFailure.responseTooLarge }
    }

    func outcome(status: Int, path: String) async throws -> IntegrationOutcome {
        if kind.isAI {
            if !data.isEmpty {
                try await consumeLine(data)
            }
            try await consumeLine(Data())
            try stream.end(kind)
            let result = try Self.map(Data(stream.text.utf8), at: path)
            return IntegrationOutcome(status: status, text: result.text,
                                      inputTokens: stream.inputTokens, outputTokens: stream.outputTokens,
                                      value: result.value)
        }
        let result = try Self.map(data, at: path)
        return IntegrationOutcome(status: status, text: result.text, value: result.value)
    }

    private static func map(_ data: Data, at path: String) throws -> (text: String, value: ConfigurationValue?) {
        if path.isEmpty {
            guard let decoded = String(data: data, encoding: .utf8) else {
                throw IntegrationFailure.invalidResponse
            }
            return (String(decoded.prefix(32768)), data.count <= 4096 ? .string(decoded) : nil)
        }
        do {
            let value = try JSONDecoder().decode(IntegrationJSON.self, from: data).at(path)
            return try (String(value.scalarString().prefix(32768)), value.typedScalar)
        } catch {
            throw IntegrationFailure.invalidResponse
        }
    }
}
