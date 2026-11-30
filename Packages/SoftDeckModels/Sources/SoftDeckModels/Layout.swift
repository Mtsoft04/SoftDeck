public struct GridLayout: Equatable, Sendable {
    public let rows: Int
    public let columns: Int

    public init(rows: Int, columns: Int) throws {
        guard (1 ... 32).contains(rows), (1 ... 32).contains(columns) else { throw DomainError.invalidGrid }
        self.rows = rows
        self.columns = columns
    }

    public func contains(_ position: GridPosition) -> Bool {
        position.row < rows && position.column < columns
    }
}

public struct GridPosition: Hashable, Sendable {
    public let row: Int
    public let column: Int

    public init(row: Int, column: Int) throws {
        guard (0 ..< 32).contains(row), (0 ..< 32).contains(column) else { throw DomainError.invalidPosition }
        self.row = row
        self.column = column
    }
}

public struct IconReference: RawRepresentable, Hashable, Sendable {
    public let rawValue: String

    public init?(rawValue: String) {
        let allowed = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-"
        guard (1 ... 120).contains(rawValue.utf8.count),
              rawValue.first?.isLetter == true,
              rawValue.allSatisfy(allowed.contains)
        else { return nil }
        self.rawValue = rawValue
    }
}

public struct ButtonAppearance: Equatable, Sendable {
    public let icon: IconReference?
    public let tint: UInt32?

    public init(icon: IconReference? = nil, tint: UInt32? = nil) throws {
        guard tint.map({ $0 <= 0xFFFFFF }) ?? true else { throw DomainError.invalidAppearance }
        self.icon = icon
        self.tint = tint
    }
}
