import SoftDeckCore
import SoftDeckModels
import SoftDeckSecurity

public enum ActionFailure: String, Error, Sendable {
    case duplicateRegistration = "action.duplicate_registration"
    case unsupportedType = "action.unsupported_type"
    case unsupportedSchema = "action.unsupported_schema"
    case unsupportedPlatform = "action.unsupported_platform"
    case invalidConfiguration = "action.invalid_configuration"
}

public struct ActionExecutionContext: Sendable {
    public let session: AuthenticatedSession?
    public let executionPlatform: DevicePlatform

    public init(session: AuthenticatedSession?, executionPlatform: DevicePlatform) {
        self.session = session
        self.executionPlatform = executionPlatform
    }
}

public typealias ActionExecutionResult = ExecutionResult

public protocol ActionHandler: Sendable {
    var definition: SoftDeckModels.ActionDefinition { get }

    func validate(_ configuration: ActionConfiguration) -> ActionValidationResult
    func execute(
        _ configuration: ActionConfiguration, context: ActionExecutionContext
    ) async throws -> ActionConfiguration?
}

public extension ActionHandler {
    func validate(_: ActionConfiguration) -> ActionValidationResult {
        ActionValidationResult()
    }
}

public actor ActionRegistry {
    private struct Registration {
        let definition: SoftDeckModels.ActionDefinition
        let handler: any ActionHandler
    }

    private var registrations: [ActionTypeID: Registration] = [:]
    private let authorization: any ActionAuthorizing
    private let permissions: any PermissionChecking
    private let capabilities: any CapabilityChecking
    private let context: MutationContext

    public init(
        context: MutationContext, authorization: any ActionAuthorizing = DenyActionAuthorization(),
        permissions: any PermissionChecking = DenyActionRequirements(),
        capabilities: any CapabilityChecking = DenyActionRequirements()
    ) {
        self.context = context
        self.authorization = authorization
        self.permissions = permissions
        self.capabilities = capabilities
    }

    public func register(_ handler: any ActionHandler) throws {
        let definition = handler.definition
        guard registrations[definition.typeID] == nil else { throw ActionFailure.duplicateRegistration }
        registrations[definition.typeID] = Registration(definition: definition, handler: handler)
    }

    public func definition(for id: ActionTypeID) throws -> SoftDeckModels.ActionDefinition {
        try registration(for: id).definition
    }

    public func execute(
        _ request: ActionExecutionRequest, context executionContext: ActionExecutionContext
    ) async throws -> ActionExecutionResult {
        try Task.checkCancellation()
        guard let session = executionContext.session else { throw AuthorizationFailure.unauthenticated }
        try await authorization.authorize(session: session, action: request.typeID)

        let registration = try registration(for: request.typeID)
        let definition = registration.definition
        guard definition.schemaVersion == request.schemaVersion else { throw ActionFailure.unsupportedSchema }
        guard definition.supportedPlatforms.contains(executionContext.executionPlatform) else {
            throw ActionFailure.unsupportedPlatform
        }
        guard await permissions.allows(definition.requiredPermissions, for: session),
              await capabilities.supports(definition.requiredCapabilities, for: session)
        else { throw AuthorizationFailure.denied }
        guard definition.configurationSchema.validate(request.configuration).isValid,
              registration.handler.validate(request.configuration).isValid
        else { throw ActionFailure.invalidConfiguration }

        try Task.checkCancellation()
        return try await invoke(registration.handler, request: request, executionContext: executionContext)
    }

    private func registration(for id: ActionTypeID) throws -> Registration {
        guard let registration = registrations[id] else { throw ActionFailure.unsupportedType }
        return registration
    }

    private func invoke(
        _ handler: any ActionHandler, request: ActionExecutionRequest, executionContext: ActionExecutionContext
    ) async throws -> ActionExecutionResult {
        let id: ExecutionID = context.identifiers.next()
        let started = context.clock.now()
        await context.events.publish(.actionExecutionRequested(request.id))
        let result: ActionExecutionResult
        do {
            guard let session = executionContext.session else { throw AuthorizationFailure.unauthenticated }
            try await authorization.authorize(session: session, action: request.typeID)
            try Task.checkCancellation()
            let output = try await handler.execute(request.configuration, context: executionContext)
            try Task.checkCancellation()
            result = try ExecutionResult(
                id: id, status: .succeeded, startedAt: started, finishedAt: max(started, context.clock.now()),
                output: output
            )
        } catch is CancellationError {
            await context.events.publish(.actionExecutionCompleted(id))
            throw CancellationError()
        } catch let denial as AuthorizationFailure {
            await context.events.publish(.actionExecutionCompleted(id))
            throw denial
        } catch {
            if Task.isCancelled {
                await context.events.publish(.actionExecutionCompleted(id))
                throw CancellationError()
            }
            result = try ExecutionResult(
                id: id, status: .failed, startedAt: started, finishedAt: max(started, context.clock.now()),
                failure: ExecutionFailure(code: .handlerFailed)
            )
        }
        await context.events.publish(.actionExecutionCompleted(id))
        return result
    }
}
