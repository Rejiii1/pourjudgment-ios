import CloudKit
import Foundation

/// Who "me" is: the iCloud user record name (the same on all of a user's
/// devices, opaque, never shown). Until that is known, a random local ID stands
/// in and is swapped out once resolved. Also my display name and color.
final class Identity: ObservableObject {
    static let shared = Identity()

    private let defaults: UserDefaults
    @Published private(set) var userID: String
    @Published var displayName: String {
        didSet { defaults.set(displayName, forKey: Keys.name) }
    }
    @Published var colorHex: String {
        didSet { defaults.set(colorHex, forKey: Keys.color) }
    }
    /// My profile photo: a small square JPEG, copied onto my taster in each tasting.
    @Published var photo: Data? {
        didSet { defaults.set(photo, forKey: Keys.photo) }
    }

    private enum Keys {
        static let id = "identity.userID"
        static let name = "identity.displayName"
        static let color = "identity.color"
        static let photo = "identity.photo"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let saved = defaults.string(forKey: Keys.id) {
            userID = saved
        } else {
            let local = "local-" + UUID().uuidString
            defaults.set(local, forKey: Keys.id)
            userID = local
        }
        displayName = defaults.string(forKey: Keys.name) ?? ""
        colorHex = defaults.string(forKey: Keys.color) ?? Theme.tasterColors[0]
        photo = defaults.data(forKey: Keys.photo)
    }

    var isResolved: Bool { !userID.hasPrefix("local-") }
    var name: String { displayName.trimmingCharacters(in: .whitespaces).isEmpty ? "Me" : displayName }

    /// Swaps the local stand-in for the iCloud user ID and re-labels tasters
    /// made before it was known.
    @MainActor
    func resolve(using persistence: Persistence) async {
        guard !isResolved, let id = persistence.cloudKitContainerID else { return }
        guard let record = try? await CKContainer(identifier: id).userRecordID() else { return }
        let old = userID
        userID = record.recordName
        defaults.set(userID, forKey: Keys.id)
        TastingStore.reassignMember(from: old, to: userID, in: persistence.context)
    }
}
