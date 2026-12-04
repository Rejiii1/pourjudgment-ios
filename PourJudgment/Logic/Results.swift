import Foundation

// Pure rules for a tasting table: when a pour's scores reveal, the final
// standings, votes, awards and the blind guessing game. Built from plain facts
// (TableFacts) so it's testable without Core Data. Nothing here ever exposes a
// score for a pour that hasn't revealed.

enum RevealOverride: Int {
    case auto = 0, shown = 1, hidden = 2
}

struct PourFact: Hashable {
    var id: String
    var index: Int
    var name: String
    var bottleID: String = ""
    var proof: Double? = nil
    var price: Int? = nil
    var override: RevealOverride = .auto
    /// The name with its batch ("Stagg 23C"), as the lineup menu shows it.
    var fullName: String = ""
}

struct TasterFact: Hashable {
    var id: String
    var name: String
    var atTable: Bool = true
    var ranking: [String] = []
    var votes: [String: String] = [:]
}

struct ScoreFact: Hashable {
    var tasterID: String
    var pourID: String
    /// The rating as people see it (e.g. 7.5). 0 means not scored.
    var value: Double
    var water: Bool = false
    var hasNotes: Bool = false
    var comment: String = ""
    var guess: String = ""
    var guessProof: Double? = nil
}

struct TableFacts {
    var pours: [PourFact]
    var tasters: [TasterFact]
    var scores: [ScoreFact]
    var scale: Int = 5
    /// The host started the big reveal: everything shows.
    var allRevealed: Bool = false

    // MARK: Reveal

    /// Tasters whose score a pour waits for.
    var required: [TasterFact] { tasters.filter(\.atTable) }

    func scorers(of pourID: String) -> Set<String> {
        Set(scores.filter { $0.pourID == pourID && $0.value > 0 }.map(\.tasterID))
    }

    func isRevealed(_ pourID: String) -> Bool {
        if allRevealed { return true }
        guard let pour = pours.first(where: { $0.id == pourID }) else { return false }
        switch pour.override {
        case .shown: return true
        case .hidden: return false
        case .auto:
            let need = required
            guard !need.isEmpty else { return false }
            let done = scorers(of: pourID)
            return need.allSatisfy { done.contains($0.id) }
        }
    }

    /// Who the table is still waiting on for this pour.
    func waitingOn(_ pourID: String) -> [TasterFact] {
        let done = scorers(of: pourID)
        return required.filter { !done.contains($0.id) }
    }

    /// Scores for a pour, only once it has revealed.
    func revealedScores(_ pourID: String) -> [ScoreFact] {
        guard isRevealed(pourID) else { return [] }
        return scores.filter { $0.pourID == pourID && $0.value > 0 }
    }

    func stats(_ pour: PourFact) -> PourStats {
        let s = revealedScores(pour.id)
        let vals = s.map { Double($0.value) }
        return PourStats(pour: pour, revealed: isRevealed(pour.id), scores: s,
                         avg: vals.isEmpty ? nil : vals.reduce(0, +) / Double(vals.count),
                         spread: vals.count >= 2 ? vals.max()! - vals.min()! : 0)
    }

    /// Revealed pours ranked by average, best first. The running board during a tasting.
    var board: [PourStats] {
        pours.map(stats).filter { $0.revealed && $0.avg != nil }
            .sorted { ($0.avg!, $0.scores.count, -$0.pour.index) > ($1.avg!, $1.scores.count, -$1.pour.index) }
    }

    // MARK: Ranking

    /// A taster's ranking, best first: what they ranked, then anything they scored
    /// but didn't rank (by their score). With no ranking it's just their scores.
    func ballot(_ taster: TasterFact) -> [String] {
        let known = Set(pours.map(\.id))
        var out: [String] = []
        for id in taster.ranking where known.contains(id) && !out.contains(id) { out.append(id) }
        let mine = scores.filter { $0.tasterID == taster.id && $0.value > 0 && !out.contains($0.pourID) }
        let index = Dictionary(pours.map { ($0.id, $0.index) }, uniquingKeysWith: { a, _ in a })
        out += mine.sorted { ($0.value, -(index[$0.pourID] ?? 0)) > ($1.value, -(index[$1.pourID] ?? 0)) }.map(\.pourID)
        return out
    }

    /// Final standings: a Borda count of everyone's ballots (first of N pours earns N
    /// points, last earns 1), ties broken by average score. Tied pours share a place.
    var standings: [Standing] {
        let n = pours.count
        var points: [String: Int] = [:]
        var firsts: [String: Int] = [:]
        for t in tasters {
            for (i, id) in ballot(t).enumerated() {
                points[id, default: 0] += n - i
                if i == 0 { firsts[id, default: 0] += 1 }
            }
        }
        let rows = pours.map { p -> Standing in
            let st = stats(p)
            var votes: [VoteCategory: Int] = [:]
            for c in VoteCategory.allCases {
                let count = tasters.filter { $0.votes[c.rawValue] == p.id }.count
                if count > 0 { votes[c] = count }
            }
            return Standing(place: 0, stats: st, points: points[p.id] ?? 0, firstPlaceVotes: firsts[p.id] ?? 0, votes: votes)
        }
        let sorted = rows.sorted {
            ($0.points, $0.stats.avg ?? 0, -$0.stats.pour.index) > ($1.points, $1.stats.avg ?? 0, -$1.stats.pour.index)
        }
        var out: [Standing] = []
        for (i, var row) in sorted.enumerated() {
            if let prev = out.last, prev.points == row.points, abs((prev.stats.avg ?? 0) - (row.stats.avg ?? 0)) < 1e-9 {
                row.place = prev.place
            } else {
                row.place = i + 1
            }
            out.append(row)
        }
        return out
    }

    /// Pours with the most votes in a category (ties all win). Empty if nobody voted.
    func voteWinners(_ category: VoteCategory) -> (pourIDs: [String], count: Int) {
        var tally: [String: Int] = [:]
        for t in tasters { if let id = t.votes[category.rawValue], pours.contains(where: { $0.id == id }) { tally[id, default: 0] += 1 } }
        guard let best = tally.values.max() else { return ([], 0) }
        let ids = pours.map(\.id).filter { tally[$0] == best }
        return (ids, best)
    }

    /// The revealed pour the table disagreed on most, with its highest and lowest scorer.
    var biggestFight: (stats: PourStats, high: ScoreFact, low: ScoreFact)? {
        let candidates = pours.map(stats).filter { $0.spread > 0 }
            .sorted { ($0.spread, $0.scores.count) > ($1.spread, $1.scores.count) }
        guard let top = candidates.first else { return nil }
        let s = top.scores.sorted { $0.value > $1.value }
        return (top, s.first!, s.last!)
    }

    /// Each taster's favorite revealed pour(s).
    func favorites(of tasterID: String) -> (pourIDs: [String], value: Double)? {
        let mine = scores.filter { $0.tasterID == tasterID && $0.value > 0 && isRevealed($0.pourID) }
        guard let best = mine.map(\.value).max() else { return nil }
        let ids = pours.map(\.id).filter { id in mine.contains { $0.pourID == id && $0.value == best } }
        return (ids, best)
    }

    // MARK: Guessing game (blind)

    /// 3 points for naming the bottle, 2 for proof within 2, 1 for proof within 5.
    /// A batched pour counts its plain name or its name with the batch; naming the
    /// right bottle but the wrong batch earns nothing.
    static func guessPoints(_ score: ScoreFact, pour: PourFact) -> Int {
        var pts = 0
        let g = score.guess.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let names = [pour.bottleID, pour.name, pour.fullName].map { $0.lowercased() }.filter { !$0.isEmpty }
        if !g.isEmpty, names.contains(g) { pts += 3 }
        if let gp = score.guessProof, gp > 0, let p = pour.proof {
            let d = abs(gp - p)
            if d <= 2 { pts += 2 } else if d <= 5 { pts += 1 }
        }
        return pts
    }

    /// Guessing game totals, best first. Only counts revealed pours; empty if nobody guessed.
    var guessBoard: [(tasterID: String, points: Int, named: Int)] {
        var pts: [String: Int] = [:]
        var named: [String: Int] = [:]
        var anyGuess = false
        for s in scores where isRevealed(s.pourID) {
            guard let p = pours.first(where: { $0.id == s.pourID }) else { continue }
            if !s.guess.isEmpty || (s.guessProof ?? 0) > 0 { anyGuess = true } else { continue }
            let g = TableFacts.guessPoints(s, pour: p)
            pts[s.tasterID, default: 0] += g
            if g >= 3 { named[s.tasterID, default: 0] += 1 }
        }
        guard anyGuess else { return [] }
        return tasters.filter { pts[$0.id] != nil }
            .map { (tasterID: $0.id, points: pts[$0.id] ?? 0, named: named[$0.id] ?? 0) }
            .sorted { ($0.points, $0.named) > ($1.points, $1.named) }
    }

    // MARK: Awards

    /// Superlatives from revealed scores. Each lists everyone tied for it; an award
    /// nobody qualifies for, or everyone ties for, is left out.
    var awards: [Award] {
        struct Person { var given: [Double] = []; var water = 0; var notes = 0; var dev: [Double] = [] }
        var people: [String: Person] = [:]
        for p in pours {
            let st = stats(p)
            guard st.revealed, let avg = st.avg else { continue }
            for s in st.scores {
                var person = people[s.tasterID] ?? Person()
                person.given.append(Double(s.value))
                if s.water { person.water += 1 }
                if s.hasNotes { person.notes += 1 }
                if st.scores.count >= 2 { person.dev.append(abs(Double(s.value) - avg)) }
                people[s.tasterID] = person
            }
        }
        let ids = people.keys.sorted()
        guard ids.count >= 2 else { return [] }
        func mean(_ xs: [Double]) -> Double { xs.reduce(0, +) / Double(xs.count) }
        func pick(_ metric: (Person) -> Double?, low: Bool = false, above: Double = -.infinity) -> (ids: [String], value: Double)? {
            let vals = ids.compactMap { id -> (String, Double)? in
                guard let v = metric(people[id]!), v > above else { return nil }
                return (id, v)
            }
            guard !vals.isEmpty else { return nil }
            let nums = vals.map { $0.1 }
            let best = low ? nums.min()! : nums.max()!
            return (vals.filter { abs($0.1 - best) < 1e-9 }.map { $0.0 }, best)
        }
        let avgGiven: (Person) -> Double? = { $0.given.count >= 2 ? mean($0.given) : nil }
        var out: [Award] = []
        func add(_ key: String, _ title: String, _ blurb: String, _ symbol: String,
                 _ r: (ids: [String], value: Double)?, _ stat: (Double) -> String) {
            guard let r, r.ids.count < ids.count else { return }
            out.append(Award(key: key, title: title, blurb: blurb, symbol: symbol, tasterIDs: r.ids, stat: stat(r.value)))
        }
        add("tough", "Toughest grader", "Lowest average score handed out", "hand.thumbsdown.fill",
            pick(avgGiven, low: true), { String(format: "%.1f avg", $0) })
        add("soft", "Softest touch", "Never met a bourbon they didn't like", "heart.fill",
            pick(avgGiven), { String(format: "%.1f avg", $0) })
        add("contrarian", "Contrarian", "Furthest from the table on average", "arrow.left.arrow.right",
            pick({ $0.dev.count >= 2 ? mean($0.dev) : nil }, above: 0), { String(format: "±%.1f", $0) })
        add("hivemind", "Hive mind", "Closest to the table's average", "person.3.sequence.fill",
            pick({ $0.dev.count >= 2 ? mean($0.dev) : nil }, low: true), { String(format: "±%.1f", $0) })
        add("water", "Needs a splash", "Most pours cut with water", "drop.fill",
            pick({ Double($0.water) }, above: 0), { Format.plural(Int($0), "pour") })
        add("poet", "Poet laureate", "Most tasting notes written", "pencil.and.scribble",
            pick({ Double($0.notes) }, above: 0), { Format.plural(Int($0), "note") })
        if let top = guessBoard.first, top.points > 0 {
            let winners = guessBoard.filter { $0.points == top.points }.map(\.tasterID)
            if winners.count < guessBoard.count || guessBoard.count == 1 {
                out.append(Award(key: "palate", title: "Golden palate", blurb: "Best at the blind guessing game",
                                 symbol: "eye.slash.fill", tasterIDs: winners, stat: Format.plural(top.points, "point")))
            }
        }
        return out
    }
}

struct PourStats: Hashable {
    var pour: PourFact
    var revealed: Bool
    var scores: [ScoreFact]
    var avg: Double?
    var spread: Double
}

struct Standing: Hashable {
    var place: Int
    var stats: PourStats
    var points: Int
    var firstPlaceVotes: Int
    var votes: [VoteCategory: Int]
}

struct Award: Hashable, Identifiable {
    var key: String
    var title: String
    var blurb: String
    var symbol: String
    var tasterIDs: [String]
    var stat: String
    var id: String { key }
}

enum ShareText {
    /// A text summary for the group chat.
    static func summary(title: String, facts: TableFacts, label: (PourFact) -> String, name: (String) -> String) -> String {
        var lines = [title, ""]
        let standings = facts.standings.filter { $0.stats.revealed }
        for s in standings {
            lines.append("\(s.place). \(label(s.stats.pour)) · \(Format.avg(s.stats.avg))/\(facts.scale)")
        }
        let hidden = facts.pours.filter { !facts.isRevealed($0.id) }.count
        if hidden > 0 { lines.append("(\(hidden) still hidden)") }
        for c in VoteCategory.allCases {
            let w = facts.voteWinners(c)
            guard !w.pourIDs.isEmpty else { continue }
            let names = w.pourIDs.compactMap { id in facts.pours.first { $0.id == id } }.map(label)
            lines.append("\(c.title): \(Format.names(names))")
        }
        if let fight = facts.biggestFight {
            lines.append("")
            lines.append("Biggest fight: \(label(fight.stats.pour)), \(name(fight.high.tasterID)) \(Format.rating(fight.high.value)) vs \(name(fight.low.tasterID)) \(Format.rating(fight.low.value))")
        }
        let awards = facts.awards
        if !awards.isEmpty {
            lines.append("")
            for a in awards { lines.append("\(a.title): \(Format.names(a.tasterIDs.map(name)))") }
        }
        lines.append("")
        lines.append("Scored with Pour Judgment")
        return lines.joined(separator: "\n")
    }
}
