import Foundation
import SwiftData

/// Maps a parsed/source merchant name to a user-chosen display name so renames survive sync.
@Model
final class MerchantAlias {
    @Attribute(.unique) var id: String
    /// Normalized source name (lowercase, collapsed whitespace).
    @Attribute(.unique) var sourceNormalized: String
    var displayName: String
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        sourceNormalized: String,
        displayName: String,
        createdAt: Date = .now
    ) {
        self.id = id
        self.sourceNormalized = sourceNormalized
        self.displayName = displayName
        self.createdAt = createdAt
    }
}
