import SoftDeckStorage
import Testing

private struct Record: Identifiable, Sendable {
    let id: Int
}

private actor TestRepository: Repository {
    private var records: [Int: Record] = [:]

    func entity(withID id: Int) -> Record? {
        records[id]
    }

    func save(_ entity: Record) {
        records[entity.id] = entity
    }

    func remove(id: Int) {
        records.removeValue(forKey: id)
    }
}

@Test func repositorySupportsTypedLookupAndRemoval() async throws {
    let repository: any Repository<Record> = TestRepository()
    let record = Record(id: 42)

    try await repository.save(record)
    #expect(try await repository.entity(withID: record.id)?.id == record.id)
    try await repository.remove(id: record.id)
    #expect(try await repository.entity(withID: record.id) == nil)
}
