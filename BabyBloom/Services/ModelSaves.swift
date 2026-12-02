import Combine
import Foundation
import SwiftData

/// The saves this app makes, for the screens that read the store themselves.
enum ModelSaves {
    /// On the main queue: a save can be made on another one.
    @MainActor static let publisher = NotificationCenter.default
        .publisher(for: ModelContext.didSave)
        .map { _ in }
        .receive(on: DispatchQueue.main)
}
