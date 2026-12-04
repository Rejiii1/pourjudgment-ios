import XCTest
@testable import PourJudgment

/// The table rules: hidden scores, reveal, rankings, votes, awards, guessing.
/// Placeholder names only.
final class ResultsTests: XCTestCase {
    let a = TasterFact(id: "a", name: "Sample A")
    let b = TasterFact(id: "b", name: "Sample B")
    let c = TasterFact(id: "c", name: "Sample C")

    func pours(_ n: Int) -> [PourFact] {
        (0..<n).map { PourFact(id: "p\($0)", index: $0, name: "Bottle \($0)", bottleID: "bottle-\($0)", proof: Double(90 + $0 * 10)) }
    }

    func s(_ t: String, _ p: String, _ v: Double, water: Bool = false, notes: Bool = false) -> ScoreFact {
        ScoreFact(tasterID: t, pourID: p, value: v, water: water, hasNotes: notes)
    }

    func testPourRevealsOnlyWhenEveryoneAtTheTableHasScored() {
        var f = TableFacts(pours: pours(1), tasters: [a, b], scores: [s("a", "p0", 4)])
        XCTAssertFalse(f.isRevealed("p0"))
        XCTAssertEqual(f.waitingOn("p0").map(\.id), ["b"])
        XCTAssertTrue(f.revealedScores("p0").isEmpty, "hidden scores never leak")
        XCTAssertNil(f.stats(f.pours[0]).avg)
        f.scores.append(s("b", "p0", 2))
        XCTAssertTrue(f.isRevealed("p0"))
        XCTAssertEqual(f.stats(f.pours[0]).avg, 3)
        XCTAssertEqual(f.stats(f.pours[0]).spread, 2)
    }

    func testAwayTastersDontHoldUpAReveal() {
        var away = b
        away.atTable = false
        let f = TableFacts(pours: pours(1), tasters: [a, away], scores: [s("a", "p0", 4)])
        XCTAssertTrue(f.isRevealed("p0"))
    }

    func testNotesWithoutAScoreDontCount() {
        let f = TableFacts(pours: pours(1), tasters: [a, b], scores: [s("a", "p0", 4), s("b", "p0", 0, notes: true)])
        XCTAssertFalse(f.isRevealed("p0"))
    }

    func testHostOverrides() {
        var p = pours(1)
        p[0].override = .shown
        XCTAssertTrue(TableFacts(pours: p, tasters: [a, b], scores: []).isRevealed("p0"))
        p[0].override = .hidden
        let all = [s("a", "p0", 3), s("b", "p0", 3)]
        XCTAssertFalse(TableFacts(pours: p, tasters: [a, b], scores: all).isRevealed("p0"))
        XCTAssertTrue(TableFacts(pours: p, tasters: [a, b], scores: all, allRevealed: true).isRevealed("p0"))
    }

    func testNobodyAtTheTableMeansNoAutoReveal() {
        var away = a
        away.atTable = false
        XCTAssertFalse(TableFacts(pours: pours(1), tasters: [away], scores: []).isRevealed("p0"))
    }

    func testBallotUsesRankingThenScores() {
        var ranked = a
        ranked.ranking = ["p2", "p0", "gone"]
        let f = TableFacts(pours: pours(3), tasters: [ranked], scores: [s("a", "p0", 2), s("a", "p1", 5), s("a", "p2", 1)])
        XCTAssertEqual(f.ballot(ranked), ["p2", "p0", "p1"], "unknown ids dropped, unranked scored pours appended")
        XCTAssertEqual(f.ballot(TasterFact(id: "a", name: "")), ["p1", "p0", "p2"], "no ranking: by score")
    }

    func testBallotTiesKeepPourOrder() {
        let f = TableFacts(pours: pours(3), tasters: [a], scores: [s("a", "p2", 4), s("a", "p0", 4), s("a", "p1", 4)])
        XCTAssertEqual(f.ballot(a), ["p0", "p1", "p2"])
    }

    func testStandingsAreBordaWithSharedPlaces() {
        var ra = a, rb = b
        ra.ranking = ["p0", "p1", "p2"]
        rb.ranking = ["p1", "p0", "p2"]
        let scores = [s("a", "p0", 4), s("a", "p1", 4), s("a", "p2", 1), s("b", "p0", 4), s("b", "p1", 4), s("b", "p2", 2)]
        let f = TableFacts(pours: pours(3), tasters: [ra, rb], scores: scores, allRevealed: true)
        let st = f.standings
        XCTAssertEqual(st.map(\.points), [5, 5, 2])
        XCTAssertEqual(st.map(\.place), [1, 1, 3], "same points and average share a place")
        XCTAssertEqual(st.last?.stats.pour.id, "p2")
        XCTAssertEqual(st.first?.firstPlaceVotes, 1)
    }

    func testAverageBreaksBordaTies() {
        var ra = a, rb = b
        ra.ranking = ["p0", "p1"]
        rb.ranking = ["p1", "p0"]
        let f = TableFacts(pours: pours(2), tasters: [ra, rb],
                           scores: [s("a", "p0", 5), s("a", "p1", 4), s("b", "p0", 2), s("b", "p1", 5)], allRevealed: true)
        XCTAssertEqual(f.standings.map(\.stats.pour.id), ["p1", "p0"])
        XCTAssertEqual(f.standings.map(\.place), [1, 2])
    }

    func testVotes() {
        var va = a, vb = b, vc = c
        va.votes = ["buy": "p1"]
        vb.votes = ["buy": "p1", "surprise": "p0"]
        vc.votes = ["buy": "p0", "surprise": "missing"]
        let f = TableFacts(pours: pours(2), tasters: [va, vb, vc], scores: [])
        XCTAssertEqual(f.voteWinners(.buy).pourIDs, ["p1"])
        XCTAssertEqual(f.voteWinners(.buy).count, 2)
        XCTAssertEqual(f.voteWinners(.surprise).pourIDs, ["p0"], "votes for removed pours are ignored")
        XCTAssertTrue(f.voteWinners(.crowd).pourIDs.isEmpty)
        XCTAssertEqual(Votes.decode(Votes.encode(["buy": "x", "crowd": "y", "surprise": ""])), ["buy": "x", "crowd": "y"])
        XCTAssertEqual(Votes.decode("garbage,=x,a="), [:])
    }

    func testGuessPoints() {
        let pour = PourFact(id: "p", index: 0, name: "Sample Bourbon", bottleID: "sample-bourbon", proof: 100)
        func pts(_ guess: String, _ proof: Double?) -> Int {
            TableFacts.guessPoints(ScoreFact(tasterID: "a", pourID: "p", value: 3, guess: guess, guessProof: proof), pour: pour)
        }
        XCTAssertEqual(pts("sample bourbon", nil), 3)
        XCTAssertEqual(pts("sample-bourbon", 101.5), 5)
        XCTAssertEqual(pts("Other", 96), 1)
        XCTAssertEqual(pts("", 90), 0)
    }

    func testGuessingABatchFromTheLineup() {
        let c = PourFact(id: "c", index: 0, name: "Sample Stagg", bottleID: "sample-stagg", proof: 130, fullName: "Sample Stagg 23C")
        func pts(_ guess: String) -> Int {
            TableFacts.guessPoints(ScoreFact(tasterID: "a", pourID: "c", value: 6, guess: guess), pour: c)
        }
        XCTAssertEqual(pts("Sample Stagg 23C"), 3, "the lineup menu picks the name with its batch")
        XCTAssertEqual(pts("sample stagg"), 3, "typing the plain name still counts")
        XCTAssertEqual(pts("Sample Stagg 23D"), 0, "the wrong batch doesn't")
    }

    func testGuessBoardOnlyCountsRevealedPours() {
        let p = pours(2)
        var scores = [ScoreFact(tasterID: "a", pourID: "p0", value: 3, guess: "Bottle 0", guessProof: 90),
                      ScoreFact(tasterID: "b", pourID: "p0", value: 3, guess: "Bottle 1")]
        scores.append(ScoreFact(tasterID: "a", pourID: "p1", value: 3, guess: "Bottle 1"))
        let f = TableFacts(pours: p, tasters: [a, b], scores: scores)
        // p0 revealed (both scored); p1 isn't.
        let board = f.guessBoard
        XCTAssertEqual(board.first?.tasterID, "a")
        XCTAssertEqual(board.first?.points, 5)
        XCTAssertEqual(board.first(where: { $0.tasterID == "b" })?.points, 0)
    }

    func testAwards() {
        let scores = [
            s("a", "p0", 5, notes: true), s("a", "p1", 5, notes: true), s("a", "p2", 4),
            s("b", "p0", 1, water: true), s("b", "p1", 2, water: true), s("b", "p2", 2),
            s("c", "p0", 3), s("c", "p1", 4), s("c", "p2", 3),
        ]
        let f = TableFacts(pours: pours(3), tasters: [a, b, c], scores: scores, allRevealed: true)
        let awards = Dictionary(uniqueKeysWithValues: f.awards.map { ($0.key, $0) })
        XCTAssertEqual(awards["tough"]?.tasterIDs, ["b"])
        XCTAssertEqual(awards["soft"]?.tasterIDs, ["a"])
        XCTAssertEqual(awards["water"]?.tasterIDs, ["b"])
        XCTAssertEqual(awards["poet"]?.tasterIDs, ["a"])
        XCTAssertEqual(awards["hivemind"]?.tasterIDs, ["c"])
        XCTAssertNil(awards["palate"], "no guesses, no guessing award")
    }

    func testAwardsNeedTwoPeopleAndSkipEveryoneTied() {
        XCTAssertTrue(TableFacts(pours: pours(2), tasters: [a], scores: [s("a", "p0", 3), s("a", "p1", 3)], allRevealed: true).awards.isEmpty)
        let even = TableFacts(pours: pours(2), tasters: [a, b],
                              scores: [s("a", "p0", 3), s("a", "p1", 3), s("b", "p0", 3), s("b", "p1", 3)], allRevealed: true)
        XCTAssertNil(even.awards.first { $0.key == "tough" })
    }

    func testBiggestFight() {
        let f = TableFacts(pours: pours(2), tasters: [a, b],
                           scores: [s("a", "p0", 5), s("b", "p0", 1), s("a", "p1", 3), s("b", "p1", 4)])
        let fight = f.biggestFight
        XCTAssertEqual(fight?.stats.pour.id, "p0")
        XCTAssertEqual(fight?.high.tasterID, "a")
        XCTAssertEqual(fight?.low.tasterID, "b")
    }

    func testShareTextHidesUnrevealedPours() {
        let f = TableFacts(pours: pours(2), tasters: [a, b], scores: [s("a", "p0", 5), s("b", "p0", 3), s("a", "p1", 1)])
        let text = ShareText.summary(title: "Sample Night", facts: f, label: { $0.name }, name: { $0 })
        XCTAssertTrue(text.contains("Bottle 0"))
        XCTAssertFalse(text.contains("Bottle 1"))
        XCTAssertTrue(text.contains("(1 still hidden)"))
    }
}

final class FormatAndLibraryTests: XCTestCase {
    func testLetters() {
        XCTAssertEqual((0..<3).map(Format.letter), ["A", "B", "C"])
        XCTAssertEqual(Format.letter(25), "Z")
        XCTAssertEqual(Format.letter(26), "AA")
    }

    func testFormat() {
        XCTAssertEqual(Format.proof(126.9), "126.9 proof")
        XCTAssertEqual(Format.proof(90), "90 proof")
        XCTAssertEqual(Format.proof(127.3, varies: true), "~127 proof")
        XCTAssertEqual(Format.ordinal(1), "1st")
        XCTAssertEqual(Format.ordinal(12), "12th")
        XCTAssertEqual(Format.ordinal(23), "23rd")
        XCTAssertEqual(Format.names(["A", "B", "C"]), "A, B & C")
        XCTAssertEqual(Format.scoreWord(10), "Perfect")
        XCTAssertEqual(Format.scoreWord(1), "Disgusting")
        XCTAssertEqual(Format.scoreWord(7.5), "Great")
        XCTAssertEqual(Format.scoreWord(3, scale: 5), "Very good")
        XCTAssertEqual(Format.scoreWord(5.5), "Good (average)")
        XCTAssertEqual(Format.rating(7.5), "7.5")
        XCTAssertEqual(Format.rating(8), "8")
    }

    func testReleaseLine() {
        XCTAssertEqual(Bottle.releaseLine(pick: "Sample Liquor", barrel: "42"), "Sample Liquor pick · Barrel 42")
        XCTAssertEqual(Bottle.releaseLine(pick: "Sample Club Pick", barrel: "#7"), "Sample Club Pick · #7")
        XCTAssertEqual(Bottle.releaseLine(pick: " ", barrel: ""), "")
    }

    func testFlavorTags() {
        XCTAssertEqual(Flavor.split(" Caramel, ,Oak "), ["Caramel", "Oak"])
        XCTAssertEqual(Flavor.join(["Oak", "oak", "Cherry"]), "Oak,Cherry")
    }

    func testBundledLibraryIsSound() {
        let lib = Library.shared
        XCTAssertGreaterThan(lib.bottles.count, 100)
        XCTAssertEqual(Set(lib.bottles.map(\.id)).count, lib.bottles.count, "ids are unique")
        for b in lib.bottles {
            XCTAssertFalse(b.name.isEmpty)
            XCTAssertTrue((80...145).contains(b.proof), "\(b.id) proof \(b.proof)")
            XCTAssertFalse(b.nose.isEmpty || b.palate.isEmpty || b.finish.isEmpty, b.id)
        }
        XCTAssertGreaterThanOrEqual(lib.flights.count, 8)
        for f in lib.flights {
            XCTAssertTrue(f.bottleIDs.allSatisfy { lib.bottle($0) != nil }, f.id)
            XCTAssertEqual(Set(f.bottleIDs).count, f.bottleIDs.count, f.id)
        }
    }

    func testSearch() {
        let lib = Library.shared
        XCTAssertTrue(Library.search(lib.bottles, query: "weller wheat").allSatisfy { $0.searchText.contains("weller") })
        XCTAssertFalse(Library.search(lib.bottles, query: "buffalo trace").isEmpty)
        XCTAssertTrue(Library.search(lib.bottles, query: "", style: "Rye").allSatisfy { $0.style == "Rye" })
        XCTAssertTrue(Library.search(lib.bottles, query: "zzzz-nothing").isEmpty)
        XCTAssertEqual(PriceTier.of(0), .unknown)
        XCTAssertEqual(PriceTier.of(30), .budget)
        XCTAssertEqual(PriceTier.of(100), .splurge)
    }
}
