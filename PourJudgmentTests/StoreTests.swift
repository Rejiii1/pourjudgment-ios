import CoreData
import XCTest
@testable import PourJudgment

/// TastingStore on an in-memory store: creating, joining, capacity, scores.
final class StoreTests: XCTestCase {
    var p: Persistence!

    override func setUp() {
        p = Persistence(inMemory: true)
    }

    func make(capacity: Int = 4, bottles: Int = 3) -> Tasting {
        var d = TastingStore.Draft()
        d.title = "Sample Tasting"
        d.bottles = Array(Library.shared.bottles.prefix(bottles))
        return TastingStore.create(d, hostID: "host", hostName: "Sample Host", hostColor: "#C2410C", capacity: capacity, persistence: p)
    }

    func testCreateMakesHostAndPoursInOrder() {
        let t = make()
        XCTAssertEqual(t.sortedTasters.count, 1)
        XCTAssertTrue(TastingStore.isHost("host", of: t))
        XCTAssertFalse(TastingStore.isHost("someone", of: t))
        XCTAssertEqual(t.sortedPours.map(\.sortOrder), [0, 1, 2])
        XCTAssertEqual(t.sortedPours.first?.name, Library.shared.bottles.first?.name)
    }

    func testCapacityLimitsJoinsAndGuests() {
        let t = make(capacity: 3)
        XCTAssertNotNil(TastingStore.join(t, memberID: "m1", name: "Sample A", colorHex: "#2563EB", persistence: p))
        XCTAssertNotNil(TastingStore.addGuest(named: "Sample Guest", to: t, managedBy: "host", persistence: p))
        XCTAssertTrue(TastingStore.isFull(t))
        XCTAssertNil(TastingStore.join(t, memberID: "m2", name: "Sample B", colorHex: "#16A34A", persistence: p))
        XCTAssertNotNil(TastingStore.join(t, memberID: "m1", name: "again", colorHex: "", persistence: p), "rejoining returns the same taster")
        t.capacity = 0
        XCTAssertFalse(TastingStore.isFull(t))
    }

    func testPassThePhoneTasters() {
        let t = make()
        TastingStore.addGuest(named: "Sample Guest", to: t, managedBy: "host", persistence: p)
        TastingStore.join(t, memberID: "other", name: "Sample Other", colorHex: "", persistence: p)
        XCTAssertEqual(TastingStore.tastersOnThisPhone(t, memberID: "host").map(\.displayName), ["Sample Host", "Sample Guest"])
    }

    func testScoresAndFacts() {
        let t = make(bottles: 2)
        let host = TastingStore.me(in: t, memberID: "host")!
        let guest = TastingStore.addGuest(named: "Sample Guest", to: t, managedBy: "host", persistence: p)!
        let pour = t.sortedPours[0]
        XCTAssertTrue(t.halfPoints, "new tastings score 1 to 10 in halves")
        TastingStore.edit(host, pour, persistence: p) { $0.value = t.raw(7.5) }
        TastingStore.edit(host, pour, persistence: p) { $0.comment = "Sample note" }
        XCTAssertEqual((host.scores ?? []).count, 1, "edits reuse the same score")
        var facts = TastingStore.facts(t)
        XCTAssertFalse(facts.isRevealed(pour.key))
        TastingStore.edit(guest, pour, persistence: p) { $0.value = t.raw(4) }
        facts = TastingStore.facts(t)
        XCTAssertTrue(facts.isRevealed(pour.key))
        XCTAssertEqual(facts.stats(facts.pours[0]).avg, 5.75)
    }

    func testBlindLabels() {
        var d = TastingStore.Draft()
        d.blind = true
        d.bottles = Array(Library.shared.bottles.prefix(2))
        let t = TastingStore.create(d, hostID: "host", hostName: "Sample Host", hostColor: "", capacity: 4, persistence: p)
        let second = t.sortedPours[1]
        XCTAssertEqual(TastingStore.label(second), "Pour B")
        XCTAssertEqual(TastingStore.label(second, peek: true), second.displayName)
        second.nameRevealed = true
        XCTAssertEqual(TastingStore.label(second), second.displayName)
        TastingStore.setPhase(.revealed, of: t, context: p.context)
        XCTAssertEqual(TastingStore.label(t.sortedPours[0]), t.sortedPours[0].displayName)
    }

    func testDeletingAPourRenumbers() {
        let t = make()
        TastingStore.delete(t.sortedPours[0], context: p.context)
        XCTAssertEqual(t.sortedPours.map(\.sortOrder), [0, 1])
    }

    func testMergeDuplicateTasters() {
        let t = make(capacity: 0, bottles: 2)
        let first = TastingStore.join(t, memberID: "dup", name: "Sample Dup", colorHex: "", persistence: p)!
        TastingStore.edit(first, t.sortedPours[0], persistence: p) { $0.value = 3 }
        // A second phone joined before sync.
        let c = p.context
        let second = Taster(context: c)
        second.uuid = UUID(); second.memberID = "dup"; second.name = "Sample Dup"; second.createdAt = Date().addingTimeInterval(5)
        second.tasting = t
        TastingStore.edit(second, t.sortedPours[1], persistence: p) { $0.value = 5 }
        TastingStore.mergeDuplicateTasters(in: t, context: c)
        let dups = t.sortedTasters.filter { $0.memberID == "dup" }
        XCTAssertEqual(dups.count, 1)
        XCTAssertEqual(dups.first?.scores?.count, 2)
    }

    func testCustomBottlesAndMarks() {
        var b = Library.shared.bottles[0]
        b.name = "  Sample Pick  "
        let cb = TastingStore.saveCustom(b, editing: nil, photo: nil, persistence: p)
        XCTAssertEqual(cb.displayName, "Sample Pick")
        XCTAssertTrue(cb.asBottle.isCustom)
        XCTAssertEqual(TastingStore.customBottle(cb.bottleID, in: p.context), cb)
        TastingStore.updateMark("x", persistence: p) { $0.onShelf = true }
        TastingStore.updateMark("x", persistence: p) { $0.wanted = true }
        let m = TastingStore.mark(for: "x", in: p.context)
        XCTAssertEqual(m?.onShelf, true)
        XCTAssertEqual(m?.wanted, true)
    }

    func testRaiseCapacityOnlyGrowsMyLimitedTastings() {
        let mine = make(capacity: 4)
        let unlimited = make(capacity: 0)
        TastingStore.raiseCapacity(to: 12, hostID: "host", context: p.context)
        XCTAssertEqual(mine.capacity, 12)
        XCTAssertEqual(unlimited.capacity, 0)
    }
}
