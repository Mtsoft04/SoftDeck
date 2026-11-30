import Foundation
import SoftDeckActions
import SoftDeckCore
import SoftDeckModels
import SoftDeckSecurity
import Testing

private struct AllowTestAction: ActionAuthorizing, PermissionChecking, CapabilityChecking {
    func authorize(session _: AuthenticatedSession, action _: ActionTypeID) async throws {}
    func allows(_: Set<ActionPermission>, for _: AuthenticatedSession) async -> Bool {
        true
    }

    func supports(_: DeviceCapabilities, for _: AuthenticatedSession) async -> Bool {
        true
    }
}

private actor RecordedActions: EventPublishing {
    private(set) var events: [DomainEvent] = []
    func publish(_ event: DomainEvent) {
        events.append(event)
    }
}

private struct EchoTestAction: ActionHandler {
    let definition: SoftDeckModels.ActionDefinition

    init(id: ActionTypeID) throws {
        definition = try SoftDeckModels.ActionDefinition(
            typeID: id, displayName: "Echo", description: "In-memory test command", category: .application,
            configurationSchema: ActionConfigurationSchema(fields: ["text": ConfigurationField(.string)]),
            supportedPlatforms: [.macOS], requiredCapabilities: DeviceCapabilities(), requiredPermissions: [],
            schemaVersion: 1
        )
    }

    func execute(_ configuration: ActionConfiguration, context _: ActionExecutionContext) -> ActionConfiguration? {
        configuration
    }
}

private struct ActionFixture {
    let events = RecordedActions()
    let session = AuthenticatedSession(id: SessionID(), deviceID: DeviceID())
    let handler: EchoTestAction
    let context: MutationContext
    let uuid: UUID

    init() throws {
        uuid = try #require(UUID(uuidString: "00000000-0000-0000-0000-000000000010"))
        let uuid = uuid
        let id = try #require(ActionTypeID(rawValue: "softdeck.testing.echo"))
        handler = try EchoTestAction(id: id)
        context = MutationContext(
            clock: ApplicationClock(now: { Date(timeIntervalSince1970: 42) }),
            identifiers: IdentifierGenerator(generate: { uuid }), events: events
        )
    }

    func request(_ configuration: ActionConfiguration, schema: UInt16 = 1) throws -> ActionExecutionRequest {
        try ActionExecutionRequest(id: RequestID(uuid), typeID: handler.definition.typeID,
                                   schemaVersion: schema, configuration: configuration)
    }
}

@Test func registryRejectsDuplicateAndUnsupportedActionTypes() async throws {
    let fixture = try ActionFixture()
    let registry = ActionRegistry(context: fixture.context)
    try await registry.register(fixture.handler)
    #expect(try await registry.definition(for: fixture.handler.definition.typeID) == fixture.handler.definition)
    await #expect(throws: ActionFailure.duplicateRegistration) { try await registry.register(fixture.handler) }
    let absent = try #require(ActionTypeID(rawValue: "softdeck.testing.absent"))
    await #expect(throws: ActionFailure.unsupportedType) { try await registry.definition(for: absent) }
}

@Test func actionRegistryDeniesByDefaultEvenWithAnAuthenticatedSession() async throws {
    let fixture = try ActionFixture()
    let registry = ActionRegistry(context: fixture.context)
    try await registry.register(fixture.handler)
    let request = try fixture.request(ActionConfiguration(["text": .string("echo")]))
    await #expect(throws: AuthorizationFailure.unauthenticated) {
        try await registry.execute(request, context: ActionExecutionContext(session: nil, executionPlatform: .macOS))
    }
    await #expect(throws: AuthorizationFailure.denied) {
        try await registry.execute(request,
                                   context: ActionExecutionContext(session: fixture.session, executionPlatform: .macOS))
    }
    #expect(await fixture.events.events.isEmpty)
}

@Test func actionRegistryValidatesBeforeCallingAnAuthorizedHarmlessHandler() async throws {
    let fixture = try ActionFixture()
    let access = AllowTestAction()
    let registry = ActionRegistry(
        context: fixture.context, authorization: access, permissions: access, capabilities: access
    )
    try await registry.register(fixture.handler)
    let context = ActionExecutionContext(session: fixture.session, executionPlatform: .macOS)
    let invalid = try fixture.request(ActionConfiguration(["text": .boolean(false)]))
    await #expect(throws: ActionFailure.invalidConfiguration) { try await registry.execute(invalid, context: context) }
    let configuration = try ActionConfiguration(["text": .string("echo")])
    let wrongVersion = try fixture.request(configuration, schema: 2)
    await #expect(throws: ActionFailure.unsupportedSchema) {
        try await registry.execute(wrongVersion, context: context)
    }
    #expect(await fixture.events.events.isEmpty)
    let request = try fixture.request(configuration)
    let execution = try await registry.execute(request, context: context)
    #expect(execution.id == ExecutionID(fixture.uuid))
    #expect(execution.status == .succeeded)
    #expect(execution.output == configuration)
    #expect(await fixture.events.events == [
        .actionExecutionRequested(request.id), .actionExecutionCompleted(execution.id),
    ])
}

private actor RevokeBeforeExecution: ActionAuthorizing {
    private var authorized = false

    func authorize(session _: AuthenticatedSession, action _: ActionTypeID) throws {
        guard !authorized else { throw AuthorizationFailure.denied }
        authorized = true
    }
}

@Test func registryRevalidatesAuthorizationBeforeInvokingHandler() async throws {
    let fixture = try ActionFixture()
    let requirements = AllowTestAction()
    let registry = ActionRegistry(context: fixture.context, authorization: RevokeBeforeExecution(),
                                  permissions: requirements, capabilities: requirements)
    try await registry.register(fixture.handler)
    let request = try fixture.request(ActionConfiguration(["text": .string("revoked")]))
    let context = ActionExecutionContext(session: fixture.session, executionPlatform: .macOS)
    await #expect(throws: AuthorizationFailure.denied) {
        try await registry.execute(request, context: context)
    }
}
