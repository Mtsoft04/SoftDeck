import SoftDeckModels

/// UI-safe failure information. Underlying errors and inputs remain outside presentation and logs.
public struct ApplicationProblem: Equatable, Sendable {
    public let code: String
    public let message: String
    public let isRetryable: Bool

    public init?(_ error: any Error) {
        switch error {
        case is CancellationError:
            return nil
        case let error as DomainError:
            self.init(code: error.rawValue, message: "Check the information and try again.", isRetryable: false)
        case let error as RepositoryFailure:
            self.init(code: error.rawValue, message: Self.repositoryMessage(error), isRetryable: error.isRetryable)
        case let error as ConnectionFailure:
            self.init(
                code: error.rawValue, message: "Could not establish a connection.", isRetryable: error.isRetryable
            )
        default:
            self.init(code: "application.unknown", message: "Something went wrong.", isRetryable: false)
        }
    }

    private static func repositoryMessage(_ error: RepositoryFailure) -> String {
        switch error {
        case .notFound: "This item is no longer available."
        case .ownedRecordsExist: "Remove the items it contains first."
        case .positionOccupied: "That grid position is occupied."
        case .positionOutsideGrid: "That position is outside the deck."
        case .conflict: "This item changed. Refresh and try again."
        default: "The change could not be saved."
        }
    }

    private init(code: String, message: String, isRetryable: Bool) {
        self.code = code
        self.message = message
        self.isRetryable = isRetryable
    }
}
