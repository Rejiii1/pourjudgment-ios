import CoreData
import Foundation

// Core Data + NSPersistentCloudKitContainer, so a tasting can be shared with
// CKShare. CloudKit rules: every attribute optional or defaulted, every
// relationship optional with an inverse, no unique constraints. Adding
// attributes/entities is fine later; renaming, removing or changing a type
// breaks sync (and schema/cloudkit.ckdb must match).
//
// Shared (lives in the tasting's zone): Tasting → Pour, Taster, Score.
// Private only: CustomBottle, BottleMark.

@objc(Tasting)
final class Tasting: NSManagedObject {
    @NSManaged var uuid: UUID?
    @NSManaged var title: String?
    @NSManaged var place: String?
    @NSManaged var intro: String?
    @NSManaged var date: Date?
    @NSManaged var createdAt: Date?
    /// iCloud user record name of the person who created it.
    @NSManaged var hostMemberID: String?
    /// Bottle names are hidden behind letters until the reveal.
    @NSManaged var blind: Bool
    /// In a blind tasting, show the bottle list (not which letter is which) so people can guess.
    @NSManaged var showLineup: Bool
    /// 20: scores run 1 to 10 in half points, stored doubled (Score.value 2...20).
    /// Older tastings: 5 or 10 whole points.
    @NSManaged var scaleMax: Int64
    /// How many tasters can take part. 0 means no limit.
    @NSManaged var capacity: Int64
    /// TastingPhase raw value.
    @NSManaged var phase: String?
    @NSManaged var revealStartedAt: Date?
    @NSManaged var archived: Bool
    @NSManaged var pours: Set<Pour>?
    @NSManaged var tasters: Set<Taster>?
    @NSManaged var scores: Set<Score>?

    var displayTitle: String { (title ?? "").isEmpty ? "Tasting" : (title ?? "") }
    var created: Date { createdAt ?? .distantPast }
    var when: Date { date ?? created }
    var halfPoints: Bool { scaleMax == 20 }
    /// The top score people see: 10 (or 5 on old tastings).
    var scale: Int { halfPoints || scaleMax == 10 ? 10 : 5 }
    /// A stored Score.value as the rating people see.
    func rating(_ raw: Int64) -> Double { halfPoints ? Double(raw) / 2 : Double(raw) }
    /// A rating as the value to store.
    func raw(_ rating: Double) -> Int64 { halfPoints ? Int64((rating * 2).rounded()) : Int64(rating.rounded()) }
    var stage: TastingPhase { TastingPhase(rawValue: phase ?? "") ?? .tasting }

    var sortedPours: [Pour] {
        (pours ?? []).sorted { ($0.sortOrder, $0.created) < ($1.sortOrder, $1.created) }
    }
    var sortedTasters: [Taster] {
        (tasters ?? []).sorted { ($0.sortOrder, $0.created) < ($1.sortOrder, $1.created) }
    }
    var activeTasters: [Taster] { sortedTasters.filter(\.atTable) }
}

enum TastingPhase: String, CaseIterable {
    case tasting, ranking, revealed

    var label: String {
        switch self {
        case .tasting: "Tasting"
        case .ranking: "Ranking"
        case .revealed: "Revealed"
        }
    }
}

@objc(Pour)
final class Pour: NSManagedObject {
    @NSManaged var uuid: UUID?
    @NSManaged var sortOrder: Int64
    @NSManaged var createdAt: Date?
    /// Id of the built-in library bottle or the custom bottle it came from, if any.
    @NSManaged var bottleID: String?
    @NSManaged var name: String?
    @NSManaged var producer: String?
    @NSManaged var style: String?
    @NSManaged var proof: Double
    @NSManaged var age: Double
    @NSManaged var mashBill: String?
    @NSManaged var priceDollars: Int64
    @NSManaged var nose: String?
    @NSManaged var palate: String?
    @NSManaged var finish: String?
    @NSManaged var note: String?
    /// RevealOverride raw value: 0 auto, 1 shown now, 2 hidden.
    @NSManaged var revealOverride: Int64
    /// Blind tastings: the bottle's name is shown for this pour before the big reveal.
    @NSManaged var nameRevealed: Bool
    /// Batch of a batched release, like "24A" or "B524".
    @NSManaged var batch: String?
    /// Who picked the barrel: a store, a club.
    @NSManaged var pick: String?
    /// Barrel number of a single barrel or a pick.
    @NSManaged var barrel: String?
    @NSManaged var tasting: Tasting?
    @NSManaged var scores: Set<Score>?

    var displayName: String {
        let n = (name ?? "").isEmpty ? "Mystery pour" : (name ?? "")
        let b = (batch ?? "").trimmingCharacters(in: .whitespaces)
        return b.isEmpty ? n : "\(n) \(b)"
    }
    /// "Sample Liquor pick · Barrel 123", or empty.
    var releaseLine: String { Bottle.releaseLine(pick: pick ?? "", barrel: barrel ?? "") }
    var created: Date { createdAt ?? .distantPast }
    var key: String { uuid?.uuidString ?? objectID.uriRepresentation().absoluteString }
    var proofValue: Double? { proof > 0 ? proof : nil }
    var ageValue: Double? { age > 0 ? age : nil }
    var price: Int? { priceDollars > 0 ? Int(priceDollars) : nil }
}

@objc(Taster)
final class Taster: NSManagedObject {
    @NSManaged var uuid: UUID?
    @NSManaged var name: String?
    @NSManaged var colorHex: String?
    @NSManaged var emoji: String?
    /// iCloud user record name when this is a person with their own phone.
    @NSManaged var memberID: String?
    /// For a pass-the-phone guest: the member whose phone scores for them.
    @NSManaged var managedBy: String?
    @NSManaged var isHost: Bool
    /// At the table: their score is needed before a pour reveals.
    @NSManaged var atTable: Bool
    @NSManaged var sortOrder: Int64
    @NSManaged var createdAt: Date?
    /// Final ranking, pour UUIDs best first, comma separated.
    @NSManaged var ranking: String?
    @NSManaged var rankedAt: Date?
    /// Votes as "category=pourUUID" pairs, comma separated.
    @NSManaged var votes: String?
    /// A small square JPEG of their face, shown on their badge.
    @NSManaged var photo: Data?
    @NSManaged var tasting: Tasting?
    @NSManaged var scores: Set<Score>?

    var displayName: String { (name ?? "").isEmpty ? "Someone" : (name ?? "") }
    var created: Date { createdAt ?? .distantPast }
    var key: String { uuid?.uuidString ?? objectID.uriRepresentation().absoluteString }
    var isGuest: Bool { (memberID ?? "").isEmpty }
    var rankedPourIDs: [String] { (ranking ?? "").split(separator: ",").map(String.init) }
    var hasRanked: Bool { rankedAt != nil && !rankedPourIDs.isEmpty }
    var voteMap: [String: String] { Votes.decode(votes) }
}

@objc(Score)
final class Score: NSManagedObject {
    @NSManaged var uuid: UUID?
    /// 0 means not scored yet (notes only).
    @NSManaged var value: Int64
    @NSManaged var comment: String?
    @NSManaged var nose: String?
    @NSManaged var palate: String?
    @NSManaged var finish: String?
    /// Flavor tags, comma separated.
    @NSManaged var tags: String?
    @NSManaged var water: Bool
    /// Blind guess: the bottle id or a typed name.
    @NSManaged var guess: String?
    @NSManaged var guessProof: Double
    @NSManaged var createdAt: Date?
    @NSManaged var updatedAt: Date?
    @NSManaged var pour: Pour?
    @NSManaged var taster: Taster?
    @NSManaged var tasting: Tasting?

    /// The rating people see (1 to 10 in halves on new tastings).
    var rating: Double { tasting?.rating(value) ?? Double(value) }
    var lastEdited: Date { updatedAt ?? createdAt ?? .distantPast }
    var tagList: [String] { Flavor.split(tags) }
    var hasScore: Bool { value > 0 }
    var hasNotes: Bool {
        ![comment, nose, palate, finish].allSatisfy { ($0 ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            || !tagList.isEmpty
    }
}

/// A bottle someone added themselves. Private to them; pours copy its details.
@objc(CustomBottle)
final class CustomBottle: NSManagedObject {
    @NSManaged var uuid: UUID?
    @NSManaged var name: String?
    @NSManaged var producer: String?
    @NSManaged var style: String?
    @NSManaged var proof: Double
    @NSManaged var age: Double
    @NSManaged var mashBill: String?
    @NSManaged var priceDollars: Int64
    @NSManaged var state: String?
    @NSManaged var nose: String?
    @NSManaged var palate: String?
    @NSManaged var finish: String?
    @NSManaged var about: String?
    @NSManaged var photo: Data?
    @NSManaged var createdAt: Date?
    @NSManaged var archived: Bool
    @NSManaged var batch: String?
    @NSManaged var pick: String?
    @NSManaged var barrel: String?

    var displayName: String { (name ?? "").isEmpty ? "My bottle" : (name ?? "") }
    var created: Date { createdAt ?? .distantPast }
    var bottleID: String { "custom:" + (uuid?.uuidString ?? "") }

    var asBottle: Bottle {
        Bottle(id: bottleID, name: displayName, producer: producer ?? "", style: (style ?? "").isEmpty ? "Bourbon" : style!,
               proof: proof, proofVaries: false, age: age > 0 ? age : nil, mashBill: mashBill ?? "",
               price: Int(priceDollars), availability: "", state: state ?? "",
               nose: nose ?? "", palate: palate ?? "", finish: finish ?? "", about: about ?? "", isCustom: true,
               batch: batch ?? "", pick: pick ?? "", barrel: barrel ?? "")
    }
}

/// My mark on a library or custom bottle: on my shelf, on my wish list, a private note.
@objc(BottleMark)
final class BottleMark: NSManagedObject {
    @NSManaged var uuid: UUID?
    @NSManaged var bottleID: String?
    @NSManaged var onShelf: Bool
    @NSManaged var wanted: Bool
    @NSManaged var note: String?
    @NSManaged var updatedAt: Date?
}

extension Tasting: Identifiable { public var id: NSManagedObjectID { objectID } }
extension Pour: Identifiable { public var id: NSManagedObjectID { objectID } }
extension Taster: Identifiable { public var id: NSManagedObjectID { objectID } }
extension Score: Identifiable { public var id: NSManagedObjectID { objectID } }
extension CustomBottle: Identifiable { public var id: NSManagedObjectID { objectID } }

enum CoreDataModel {
    /// Built in code (no .xcdatamodeld to keep in sync with XcodeGen). One shared
    /// instance, so every container in the process uses the same entities.
    static let model: NSManagedObjectModel = {
        func attr(_ name: String, _ type: NSAttributeType, default value: Any? = nil, external: Bool = false) -> NSAttributeDescription {
            let a = NSAttributeDescription()
            a.name = name
            a.attributeType = type
            a.isOptional = true
            a.defaultValue = value
            a.allowsExternalBinaryDataStorage = external
            return a
        }
        func entity(_ name: String, _ cls: AnyClass, _ attrs: [NSAttributeDescription]) -> NSEntityDescription {
            let e = NSEntityDescription()
            e.name = name
            e.managedObjectClassName = NSStringFromClass(cls)
            e.properties = attrs
            return e
        }
        func relate(_ a: NSEntityDescription, _ aName: String, toMany aMany: Bool, _ aRule: NSDeleteRule,
                    _ b: NSEntityDescription, _ bName: String, toMany bMany: Bool, _ bRule: NSDeleteRule) {
            let ra = NSRelationshipDescription()
            ra.name = aName
            ra.destinationEntity = b
            ra.minCount = 0
            ra.maxCount = aMany ? 0 : 1
            ra.isOptional = true
            ra.deleteRule = aRule
            let rb = NSRelationshipDescription()
            rb.name = bName
            rb.destinationEntity = a
            rb.minCount = 0
            rb.maxCount = bMany ? 0 : 1
            rb.isOptional = true
            rb.deleteRule = bRule
            ra.inverseRelationship = rb
            rb.inverseRelationship = ra
            a.properties.append(ra)
            b.properties.append(rb)
        }

        let tasting = entity("Tasting", Tasting.self, [
            attr("uuid", .UUIDAttributeType),
            attr("title", .stringAttributeType, default: ""),
            attr("place", .stringAttributeType, default: ""),
            attr("intro", .stringAttributeType, default: ""),
            attr("date", .dateAttributeType),
            attr("createdAt", .dateAttributeType),
            attr("hostMemberID", .stringAttributeType, default: ""),
            attr("blind", .booleanAttributeType, default: false),
            attr("showLineup", .booleanAttributeType, default: true),
            attr("scaleMax", .integer64AttributeType, default: 5),
            attr("capacity", .integer64AttributeType, default: 4),
            attr("phase", .stringAttributeType, default: "tasting"),
            attr("revealStartedAt", .dateAttributeType),
            attr("archived", .booleanAttributeType, default: false),
        ])
        let pour = entity("Pour", Pour.self, [
            attr("uuid", .UUIDAttributeType),
            attr("sortOrder", .integer64AttributeType, default: 0),
            attr("createdAt", .dateAttributeType),
            attr("bottleID", .stringAttributeType, default: ""),
            attr("name", .stringAttributeType, default: ""),
            attr("producer", .stringAttributeType, default: ""),
            attr("style", .stringAttributeType, default: ""),
            attr("proof", .doubleAttributeType, default: 0.0),
            attr("age", .doubleAttributeType, default: 0.0),
            attr("mashBill", .stringAttributeType, default: ""),
            attr("priceDollars", .integer64AttributeType, default: 0),
            attr("nose", .stringAttributeType, default: ""),
            attr("palate", .stringAttributeType, default: ""),
            attr("finish", .stringAttributeType, default: ""),
            attr("note", .stringAttributeType, default: ""),
            attr("revealOverride", .integer64AttributeType, default: 0),
            attr("nameRevealed", .booleanAttributeType, default: false),
            attr("batch", .stringAttributeType, default: ""),
            attr("pick", .stringAttributeType, default: ""),
            attr("barrel", .stringAttributeType, default: ""),
        ])
        let taster = entity("Taster", Taster.self, [
            attr("uuid", .UUIDAttributeType),
            attr("name", .stringAttributeType, default: ""),
            attr("colorHex", .stringAttributeType, default: ""),
            attr("emoji", .stringAttributeType, default: ""),
            attr("memberID", .stringAttributeType, default: ""),
            attr("managedBy", .stringAttributeType, default: ""),
            attr("isHost", .booleanAttributeType, default: false),
            attr("atTable", .booleanAttributeType, default: true),
            attr("sortOrder", .integer64AttributeType, default: 0),
            attr("createdAt", .dateAttributeType),
            attr("ranking", .stringAttributeType, default: ""),
            attr("rankedAt", .dateAttributeType),
            attr("votes", .stringAttributeType, default: ""),
            attr("photo", .binaryDataAttributeType),
        ])
        let score = entity("Score", Score.self, [
            attr("uuid", .UUIDAttributeType),
            attr("value", .integer64AttributeType, default: 0),
            attr("comment", .stringAttributeType, default: ""),
            attr("nose", .stringAttributeType, default: ""),
            attr("palate", .stringAttributeType, default: ""),
            attr("finish", .stringAttributeType, default: ""),
            attr("tags", .stringAttributeType, default: ""),
            attr("water", .booleanAttributeType, default: false),
            attr("guess", .stringAttributeType, default: ""),
            attr("guessProof", .doubleAttributeType, default: 0.0),
            attr("createdAt", .dateAttributeType),
            attr("updatedAt", .dateAttributeType),
        ])
        let custom = entity("CustomBottle", CustomBottle.self, [
            attr("uuid", .UUIDAttributeType),
            attr("name", .stringAttributeType, default: ""),
            attr("producer", .stringAttributeType, default: ""),
            attr("style", .stringAttributeType, default: ""),
            attr("proof", .doubleAttributeType, default: 0.0),
            attr("age", .doubleAttributeType, default: 0.0),
            attr("mashBill", .stringAttributeType, default: ""),
            attr("priceDollars", .integer64AttributeType, default: 0),
            attr("state", .stringAttributeType, default: ""),
            attr("nose", .stringAttributeType, default: ""),
            attr("palate", .stringAttributeType, default: ""),
            attr("finish", .stringAttributeType, default: ""),
            attr("about", .stringAttributeType, default: ""),
            attr("photo", .binaryDataAttributeType, external: true),
            attr("createdAt", .dateAttributeType),
            attr("archived", .booleanAttributeType, default: false),
            attr("batch", .stringAttributeType, default: ""),
            attr("pick", .stringAttributeType, default: ""),
            attr("barrel", .stringAttributeType, default: ""),
        ])
        let mark = entity("BottleMark", BottleMark.self, [
            attr("uuid", .UUIDAttributeType),
            attr("bottleID", .stringAttributeType, default: ""),
            attr("onShelf", .booleanAttributeType, default: false),
            attr("wanted", .booleanAttributeType, default: false),
            attr("note", .stringAttributeType, default: ""),
            attr("updatedAt", .dateAttributeType),
        ])

        relate(tasting, "pours", toMany: true, .cascadeDeleteRule, pour, "tasting", toMany: false, .nullifyDeleteRule)
        relate(tasting, "tasters", toMany: true, .cascadeDeleteRule, taster, "tasting", toMany: false, .nullifyDeleteRule)
        relate(tasting, "scores", toMany: true, .cascadeDeleteRule, score, "tasting", toMany: false, .nullifyDeleteRule)
        relate(pour, "scores", toMany: true, .cascadeDeleteRule, score, "pour", toMany: false, .nullifyDeleteRule)
        relate(taster, "scores", toMany: true, .cascadeDeleteRule, score, "taster", toMany: false, .nullifyDeleteRule)

        let model = NSManagedObjectModel()
        model.entities = [tasting, pour, taster, score, custom, mark]
        return model
    }()
}
