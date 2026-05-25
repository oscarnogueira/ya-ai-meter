import Foundation

public enum ProviderID: String, Sendable { case claude }

public protocol UsageProvider: Sendable {
    var id: ProviderID { get }
    func fetch() async throws -> UsageSnapshot
}
