import SoftDeckModels

public struct ProfileInput: Sendable {
    public let name: String
    public let description: String
    public let icon: IconReference?
    public let sortOrder: Int

    public init(name: String, description: String = "", icon: IconReference? = nil, sortOrder: Int = 0) {
        self.name = name
        self.description = description
        self.icon = icon
        self.sortOrder = sortOrder
    }
}

public struct ProfileUseCases: Sendable {
    private let repository: any ProfileRepository
    private let context: MutationContext

    public init(repository: any ProfileRepository, context: MutationContext) {
        self.repository = repository
        self.context = context
    }

    public func createProfile(_ input: ProfileInput) async throws -> Profile {
        let now = context.clock.now()
        let profile = try Profile(
            id: context.identifiers.next(), name: input.name, description: input.description,
            icon: input.icon, sortOrder: input.sortOrder, createdAt: now, updatedAt: now
        )
        try await repository.createProfile(profile)
        await context.events.publish(.profileCreated(profile.id))
        return profile
    }

    public func updateProfile(id: ProfileID, input: ProfileInput) async throws -> Profile {
        guard let current = try await repository.profile(id: id) else { throw RepositoryFailure.notFound }
        let profile = try Profile(
            id: id, name: input.name, description: input.description, icon: input.icon, sortOrder: input.sortOrder,
            createdAt: current.createdAt, updatedAt: max(current.updatedAt, context.clock.now())
        )
        try await repository.updateProfile(profile, replacing: current)
        await context.events.publish(.profileUpdated(id))
        return profile
    }

    public func deleteProfile(id: ProfileID) async throws {
        try await repository.deleteProfile(id: id)
        await context.events.publish(.profileDeleted(id))
    }

    public func listProfiles() async throws -> [Profile] {
        try await repository.profiles()
    }
}
