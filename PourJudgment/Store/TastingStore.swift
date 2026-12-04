import CoreData
import Foundation

/// Every read helper and write for tastings. New objects always go into their
/// tasting's store (a shared tasting lives in the shared store), because Core
/// Data can't relate objects across stores.
enum TastingStore {
    /// Set when an invite is accepted, so the app opens the new shared tasting.
    static let openSharedKey = "tasting.openShared"
    static let freeTasters = 4
    static let partyTasters = 12

    // MARK: Fetching

    static var tastingsRequest: NSFetchRequest<Tasting> {
        let r = NSFetchRequest<Tasting>(entityName: "Tasting")
        r.sortDescriptors = [NSSortDescriptor(key: "date", ascending: false), NSSortDescriptor(key: "createdAt", ascending: false)]
        r.relationshipKeyPathsForPrefetching = ["pours", "tasters"]
        return r
    }

    static var customBottlesRequest: NSFetchRequest<CustomBottle> {
        let r = NSFetchRequest<CustomBottle>(entityName: "CustomBottle")
        r.predicate = NSPredicate(format: "archived == NO")
        r.sortDescriptors = [NSSortDescriptor(key: "name", ascending: true, selector: #selector(NSString.localizedCaseInsensitiveCompare(_:)))]
        return r
    }

    static var marksRequest: NSFetchRequest<BottleMark> {
        let r = NSFetchRequest<BottleMark>(entityName: "BottleMark")
        r.sortDescriptors = [NSSortDescriptor(key: "updatedAt", ascending: false)]
        return r
    }

    static func tasting(_ uuid: String, in context: NSManagedObjectContext) -> Tasting? {
        guard let id = UUID(uuidString: uuid) else { return nil }
        let r = NSFetchRequest<Tasting>(entityName: "Tasting")
        r.predicate = NSPredicate(format: "uuid == %@", id as CVarArg)
        r.fetchLimit = 1
        return try? context.fetch(r).first
    }

    // MARK: People

    static func me(in tasting: Tasting, memberID: String) -> Taster? {
        tasting.sortedTasters.first { $0.memberID == memberID }
    }

    /// Hosts: the creator, plus anyone they made a co-host.
    static func isHost(_ memberID: String, of tasting: Tasting) -> Bool {
        if tasting.hostMemberID == memberID { return true }
        return me(in: tasting, memberID: memberID)?.isHost ?? false
    }

    /// Tasters this phone can score for: me, plus pass-the-phone guests I manage.
    static func tastersOnThisPhone(_ tasting: Tasting, memberID: String) -> [Taster] {
        tasting.sortedTasters.filter { $0.memberID == memberID || ($0.isGuest && $0.managedBy == memberID) }
    }

    static func isFull(_ tasting: Tasting) -> Bool {
        tasting.capacity > 0 && (tasting.tasters?.count ?? 0) >= Int(tasting.capacity)
    }

    static func capacityLabel(_ tasting: Tasting) -> String {
        tasting.capacity > 0 ? "\(tasting.tasters?.count ?? 0) of \(tasting.capacity)" : "\(tasting.tasters?.count ?? 0)"
    }

    @discardableResult
    static func join(_ tasting: Tasting, memberID: String, name: String, colorHex: String, persistence: Persistence) -> Taster? {
        if let existing = me(in: tasting, memberID: memberID) { return existing }
        guard !isFull(tasting) else { return nil }
        let t = newTaster(in: tasting, name: name, colorHex: colorHex, persistence: persistence)
        t.memberID = memberID
        if memberID == Identity.shared.userID { t.photo = Identity.shared.photo }
        save(persistence.context)
        return t
    }

    @discardableResult
    static func addGuest(named name: String, to tasting: Tasting, managedBy memberID: String, persistence: Persistence) -> Taster? {
        guard !isFull(tasting) else { return nil }
        let used = Set(tasting.sortedTasters.compactMap(\.colorHex))
        let color = Theme.tasterColors.first { !used.contains($0) } ?? Theme.tasterColors.randomElement()!
        let t = newTaster(in: tasting, name: name, colorHex: color, persistence: persistence)
        t.managedBy = memberID
        save(persistence.context)
        return t
    }

    /// Puts my current name, color and photo on every taster that is me, in every
    /// tasting I can edit, so a change in Settings shows everywhere.
    static func applyMe(name: String, colorHex: String, photo: Data?, memberID: String, persistence: Persistence) {
        let r = NSFetchRequest<Taster>(entityName: "Taster")
        r.predicate = NSPredicate(format: "memberID == %@", memberID)
        let n = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Limits.name))
        for t in (try? persistence.context.fetch(r)) ?? [] {
            if let tasting = t.tasting, !persistence.canEdit(tasting) { continue }
            if !n.isEmpty && t.name != n { t.name = n }
            if t.colorHex != colorHex { t.colorHex = colorHex }
            if t.photo != photo { t.photo = photo }
        }
        save(persistence.context)
    }

    private static func newTaster(in tasting: Tasting, name: String, colorHex: String, persistence: Persistence) -> Taster {
        let c = persistence.context
        let t = Taster(context: c)
        if let store = persistence.store(of: tasting) { c.assign(t, to: store) }
        t.uuid = UUID()
        t.name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Limits.name))
        t.colorHex = colorHex
        t.createdAt = Date()
        t.atTable = true
        t.sortOrder = Int64((tasting.sortedTasters.map(\.sortOrder).max() ?? -1) + 1)
        t.tasting = tasting
        return t
    }

    static func remove(_ taster: Taster, persistence: Persistence) {
        persistence.context.delete(taster)
        save(persistence.context)
    }

    /// The same person can end up twice (joined from two phones before sync). Keep
    /// the oldest and move the other's scores over where the oldest has none.
    static func mergeDuplicateTasters(in tasting: Tasting, context: NSManagedObjectContext) {
        let groups = Dictionary(grouping: tasting.sortedTasters.filter { !$0.isGuest }, by: { $0.memberID ?? "" })
        var changed = false
        for (_, list) in groups where list.count > 1 {
            let keep = list.min { $0.created < $1.created }!
            for dupe in list where dupe != keep {
                let kept = Set((keep.scores ?? []).compactMap { $0.pour?.objectID })
                for s in dupe.scores ?? [] {
                    if let p = s.pour?.objectID, !kept.contains(p) { s.taster = keep } else { context.delete(s) }
                }
                if !keep.hasRanked, dupe.hasRanked { keep.ranking = dupe.ranking; keep.rankedAt = dupe.rankedAt }
                if (keep.votes ?? "").isEmpty { keep.votes = dupe.votes }
                if dupe.isHost { keep.isHost = true }
                context.delete(dupe)
                changed = true
            }
        }
        if changed { save(context) }
    }

    /// When the iCloud user ID resolves, re-label tasters made with the stand-in.
    static func reassignMember(from old: String, to new: String, in context: NSManagedObjectContext) {
        let r = NSFetchRequest<Taster>(entityName: "Taster")
        r.predicate = NSPredicate(format: "memberID == %@ OR managedBy == %@", old, old)
        for t in (try? context.fetch(r)) ?? [] {
            if t.memberID == old { t.memberID = new }
            if t.managedBy == old { t.managedBy = new }
        }
        let tr = NSFetchRequest<Tasting>(entityName: "Tasting")
        tr.predicate = NSPredicate(format: "hostMemberID == %@", old)
        for t in (try? context.fetch(tr)) ?? [] { t.hostMemberID = new }
        save(context)
    }

    // MARK: Tastings

    struct Draft {
        var title = ""
        var place = ""
        var intro = ""
        var date = Date()
        var blind = false
        var showLineup = true
        var bottles: [Bottle] = []
    }

    @discardableResult
    static func create(_ d: Draft, hostID: String, hostName: String, hostColor: String, capacity: Int,
                       persistence: Persistence) -> Tasting {
        let c = persistence.context
        let t = Tasting(context: c)
        if let store = persistence.privateStore { c.assign(t, to: store) }
        t.uuid = UUID()
        t.title = String(d.title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Limits.title))
        t.place = String(d.place.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Limits.title))
        t.intro = String(d.intro.prefix(Limits.longText))
        t.date = d.date
        t.createdAt = Date()
        t.blind = d.blind
        t.showLineup = d.showLineup
        t.scaleMax = 20
        t.capacity = Int64(capacity)
        t.phase = TastingPhase.tasting.rawValue
        t.hostMemberID = hostID
        let host = newTaster(in: t, name: hostName, colorHex: hostColor, persistence: persistence)
        host.memberID = hostID
        host.isHost = true
        if hostID == Identity.shared.userID { host.photo = Identity.shared.photo }
        for b in d.bottles { _ = addPour(b, to: t, persistence: persistence, saving: false) }
        save(c)
        return t
    }

    static func delete(_ tasting: Tasting, persistence: Persistence) {
        persistence.context.delete(tasting)
        save(persistence.context)
    }

    static func setPhase(_ phase: TastingPhase, of tasting: Tasting, context: NSManagedObjectContext) {
        tasting.phase = phase.rawValue
        if phase == .revealed { tasting.revealStartedAt = Date() }
        save(context)
    }

    /// When I buy more room, my own tastings that are still at an older limit grow with it.
    static func raiseCapacity(to capacity: Int, hostID: String, context: NSManagedObjectContext) {
        let r = NSFetchRequest<Tasting>(entityName: "Tasting")
        r.predicate = NSPredicate(format: "hostMemberID == %@", hostID)
        var changed = false
        for t in (try? context.fetch(r)) ?? [] where t.capacity > 0 && t.capacity < capacity {
            t.capacity = Int64(capacity)
            changed = true
        }
        if changed { save(context) }
    }

    // MARK: Pours

    @discardableResult
    static func addPour(_ bottle: Bottle?, to tasting: Tasting, persistence: Persistence, saving: Bool = true) -> Pour {
        let c = persistence.context
        let p = Pour(context: c)
        if let store = persistence.store(of: tasting) { c.assign(p, to: store) }
        p.uuid = UUID()
        p.createdAt = Date()
        p.sortOrder = Int64(((tasting.pours ?? []).map(\.sortOrder).max() ?? -1) + 1)
        p.tasting = tasting
        if let b = bottle { fill(p, from: b) }
        if saving { save(c) }
        return p
    }

    static func fill(_ p: Pour, from b: Bottle) {
        p.bottleID = b.id
        p.name = b.name
        p.producer = b.producer
        p.style = b.style
        p.proof = b.proof
        p.age = b.age ?? 0
        p.mashBill = b.mashBill
        p.priceDollars = Int64(b.price)
        p.nose = b.nose
        p.palate = b.palate
        p.finish = b.finish
        p.note = b.about
        p.batch = String(b.batch.trimmingCharacters(in: .whitespaces).prefix(Limits.short))
        p.pick = String(b.pick.trimmingCharacters(in: .whitespaces).prefix(Limits.title))
        p.barrel = String(b.barrel.trimmingCharacters(in: .whitespaces).prefix(Limits.short))
    }

    static func move(_ pours: [Pour], context: NSManagedObjectContext) {
        for (i, p) in pours.enumerated() where p.sortOrder != Int64(i) { p.sortOrder = Int64(i) }
        save(context)
    }

    static func delete(_ pour: Pour, context: NSManagedObjectContext) {
        let tasting = pour.tasting
        context.delete(pour)
        if let tasting {
            let rest = tasting.sortedPours.filter { $0 != pour }
            for (i, p) in rest.enumerated() { p.sortOrder = Int64(i) }
        }
        save(context)
    }

    static func setOverride(_ o: RevealOverride, for pour: Pour, context: NSManagedObjectContext) {
        pour.revealOverride = Int64(o.rawValue)
        save(context)
    }

    /// How a pour is labeled for everyone: "Pour B" while blind, else its name.
    static func isHidden(_ pour: Pour) -> Bool {
        guard let t = pour.tasting else { return false }
        return t.blind && !pour.nameRevealed && t.stage != .revealed
    }

    static func letter(of pour: Pour) -> String {
        let index = pour.tasting?.sortedPours.firstIndex(of: pour) ?? 0
        return Format.letter(index)
    }

    static func label(_ pour: Pour, peek: Bool = false) -> String {
        if isHidden(pour) && !peek { return "Pour \(letter(of: pour))" }
        return pour.displayName
    }

    // MARK: Scores

    /// A taster's score for a pour. If two phones both made one, the newest wins.
    static func score(of taster: Taster, for pour: Pour) -> Score? {
        (taster.scores ?? []).filter { $0.pour == pour }.max { $0.lastEdited < $1.lastEdited }
    }

    static func scoreOrNew(of taster: Taster, for pour: Pour, persistence: Persistence) -> Score {
        if let s = score(of: taster, for: pour) { return s }
        let c = persistence.context
        let s = Score(context: c)
        if let store = persistence.store(of: pour) { c.assign(s, to: store) }
        s.uuid = UUID()
        s.createdAt = Date()
        s.updatedAt = Date()
        s.pour = pour
        s.taster = taster
        s.tasting = pour.tasting
        return s
    }

    /// Change one thing about a score, creating it if needed.
    static func edit(_ taster: Taster, _ pour: Pour, persistence: Persistence, _ change: (Score) -> Void) {
        let s = scoreOrNew(of: taster, for: pour, persistence: persistence)
        change(s)
        s.updatedAt = Date()
        save(persistence.context)
    }

    static func setRanking(_ pourIDs: [String], for taster: Taster, context: NSManagedObjectContext) {
        taster.ranking = pourIDs.joined(separator: ",")
        taster.rankedAt = Date()
        save(context)
    }

    static func setVote(_ category: VoteCategory, pourID: String?, for taster: Taster, context: NSManagedObjectContext) {
        var map = taster.voteMap
        map[category.rawValue] = pourID
        taster.votes = Votes.encode(map)
        save(context)
    }

    // MARK: Facts for the pure rules

    static func facts(_ tasting: Tasting) -> TableFacts {
        let pours = tasting.sortedPours
        let pourFacts = pours.enumerated().map { i, p in
            PourFact(id: p.key, index: i, name: p.name ?? "", bottleID: p.bottleID ?? "", proof: p.proofValue,
                     price: p.price, override: RevealOverride(rawValue: Int(p.revealOverride)) ?? .auto, fullName: p.displayName)
        }
        let tasters = tasting.sortedTasters
        let tasterFacts = tasters.map {
            TasterFact(id: $0.key, name: $0.displayName, atTable: $0.atTable, ranking: $0.rankedPourIDs, votes: $0.voteMap)
        }
        var scoreFacts: [ScoreFact] = []
        for t in tasters {
            for p in pours {
                guard let s = score(of: t, for: p) else { continue }
                scoreFacts.append(ScoreFact(tasterID: t.key, pourID: p.key, value: tasting.rating(s.value), water: s.water,
                                            hasNotes: s.hasNotes, comment: s.comment ?? "", guess: s.guess ?? "",
                                            guessProof: s.guessProof > 0 ? s.guessProof : nil))
            }
        }
        return TableFacts(pours: pourFacts, tasters: tasterFacts, scores: scoreFacts, scale: tasting.scale,
                          allRevealed: tasting.stage == .revealed)
    }

    // MARK: My bottles

    @discardableResult
    static func saveCustom(_ b: Bottle, editing existing: CustomBottle?, photo: Data?, persistence: Persistence) -> CustomBottle {
        let c = persistence.context
        let cb: CustomBottle
        if let existing {
            cb = existing
        } else {
            cb = CustomBottle(context: c)
            if let store = persistence.privateStore { c.assign(cb, to: store) }
            cb.uuid = UUID()
            cb.createdAt = Date()
        }
        cb.name = String(b.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Limits.title))
        cb.producer = String(b.producer.prefix(Limits.title))
        cb.style = b.style
        cb.proof = max(0, min(200, b.proof))
        cb.age = max(0, min(50, b.age ?? 0))
        cb.mashBill = String(b.mashBill.prefix(Limits.title))
        cb.priceDollars = Int64(max(0, min(100_000, b.price)))
        cb.state = String(b.state.prefix(40))
        cb.nose = String(b.nose.prefix(Limits.longText))
        cb.palate = String(b.palate.prefix(Limits.longText))
        cb.finish = String(b.finish.prefix(Limits.longText))
        cb.about = String(b.about.prefix(Limits.longText))
        cb.batch = String(b.batch.trimmingCharacters(in: .whitespaces).prefix(Limits.short))
        cb.pick = String(b.pick.trimmingCharacters(in: .whitespaces).prefix(Limits.title))
        cb.barrel = String(b.barrel.trimmingCharacters(in: .whitespaces).prefix(Limits.short))
        if let photo { cb.photo = photo }
        save(c)
        return cb
    }

    static func archive(_ cb: CustomBottle, context: NSManagedObjectContext) {
        cb.archived = true
        save(context)
    }

    static func customBottle(_ bottleID: String, in context: NSManagedObjectContext) -> CustomBottle? {
        guard bottleID.hasPrefix("custom:"), let id = UUID(uuidString: String(bottleID.dropFirst(7))) else { return nil }
        let r = NSFetchRequest<CustomBottle>(entityName: "CustomBottle")
        r.predicate = NSPredicate(format: "uuid == %@", id as CVarArg)
        r.fetchLimit = 1
        return try? context.fetch(r).first
    }

    static func mark(for bottleID: String, in context: NSManagedObjectContext) -> BottleMark? {
        let r = NSFetchRequest<BottleMark>(entityName: "BottleMark")
        r.predicate = NSPredicate(format: "bottleID == %@", bottleID)
        r.sortDescriptors = [NSSortDescriptor(key: "updatedAt", ascending: false)]
        r.fetchLimit = 1
        return try? context.fetch(r).first
    }

    static func updateMark(_ bottleID: String, persistence: Persistence, _ change: (BottleMark) -> Void) {
        let c = persistence.context
        let m: BottleMark
        if let existing = mark(for: bottleID, in: c) {
            m = existing
        } else {
            m = BottleMark(context: c)
            if let store = persistence.privateStore { c.assign(m, to: store) }
            m.uuid = UUID()
            m.bottleID = bottleID
        }
        change(m)
        m.updatedAt = Date()
        save(c)
    }

    // MARK: Erase

    /// Deletes everything this person has: tastings they host, their custom bottles
    /// and marks. Shared tastings they joined are left by the caller.
    static func eraseMine(persistence: Persistence) {
        let c = persistence.context
        for name in ["Tasting", "CustomBottle", "BottleMark"] {
            let r = NSFetchRequest<NSManagedObject>(entityName: name)
            for o in (try? c.fetch(r)) ?? [] where !persistence.isInSharedStore(o) { c.delete(o) }
        }
        save(c)
    }

    static func save(_ context: NSManagedObjectContext) {
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            SyncLog.shared.add("Save", ok: false, error: error)
            context.rollback()
        }
    }
}

enum Limits {
    static let name = 40
    static let title = 80
    static let short = 24
    static let longText = 2_000
    static let maxPours = 30
    static let photoInputBytes = 40_000_000
    static let photoPixels = 1_600
}
