import CoreData
import Foundation
import SwiftUI

/// Launch with `-demo` to run on an in-memory store filled with placeholder
/// data. `-tab library|journal|settings` picks a tab, `-open live|done` opens a
/// tasting, `-appearance light|dark` forces a color scheme. CI uses it for screenshots.
enum Demo {
    static var isOn: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }

    static func arg(_ name: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard isOn, let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static var appearance: ColorScheme? {
        guard let a = arg("-appearance") else { return nil }
        return a == "dark" ? .dark : .light
    }

    static var tab: AppTab? { arg("-tab").flatMap(AppTab.init(rawValue:)) }

    static func route(_ nav: AppNav, tastings: [Tasting]) {
        guard let which = arg("-open") else { return }
        let target = tastings.first { which == "done" ? $0.stage == .revealed : $0.stage != .revealed }
        if let target { nav.open(target) }
    }

    static let names = ["Alex", "Sam", "Jordan", "Riley", "Casey"]
    static let colors = ["#C2410C", "#2563EB", "#16A34A", "#DB2777", "#7C3AED"]

    static func seed(_ p: Persistence, identity: Identity) {
        UserDefaults.standard.set(true, forKey: OnboardingView.doneKey)
        identity.displayName = names[0]
        identity.colorHex = colors[0]
        let lib = Library.shared
        var rng = SeededRandom(seed: 11)

        // A finished tasting from last week.
        var done = TastingStore.Draft()
        let ageFlight = lib.flights.first { $0.id == "age-proof" }
        done.title = "Age & Proof Ladder"
        done.intro = ageFlight?.blurb ?? ""
        done.date = Calendar.current.date(byAdding: .day, value: -6, to: Date()) ?? Date()
        done.place = "The back porch"
        done.bottles = (ageFlight?.bottleIDs ?? []).compactMap { lib.bottle($0) }
        let d = TastingStore.create(done, hostID: identity.userID, hostName: names[0], hostColor: colors[0], capacity: 12, persistence: p)
        let doneTasters = addPeople(to: d, count: 4, p: p, me: identity.userID)
        let base = [3, 4, 4, 5, 5]
        for (ti, t) in doneTasters.enumerated() {
            for (pi, pour) in d.sortedPours.enumerated() {
                let v = max(1, min(5, base[pi] + Int(rng.next() % 3) - 1 - (ti == 2 ? 1 : 0)))
                TastingStore.edit(t, pour, persistence: p) { s in
                    s.value = d.raw(min(10, max(1, Double(v * 2) - (rng.next() % 3 == 0 ? 0.5 : 0))))
                    s.tags = Flavor.join(Array(Flavor.all.shuffledDeterministic(&rng).prefix(2)))
                    if pi == 4 { s.water = ti != 1 }
                    if (pi + ti) % 3 == 0 { s.comment = comments[(pi + ti) % comments.count] }
                }
            }
            TastingStore.setRanking(rankingFrom(d, taster: t), for: t, context: p.context)
            let pours = d.sortedPours
            TastingStore.setVote(.buy, pourID: pours[ti % 2 == 0 ? 3 : 4].key, for: t, context: p.context)
            TastingStore.setVote(.surprise, pourID: pours[1].key, for: t, context: p.context)
            TastingStore.setVote(.crowd, pourID: pours[ti == 3 ? 0 : 2].key, for: t, context: p.context)
        }
        if let stagg = d.sortedPours.first(where: { ($0.name ?? "").contains("Stagg") }) { stagg.batch = "23C" }
        TastingStore.setPhase(.revealed, of: d, context: p.context)

        // Tonight's blind tasting, mid-pour.
        var live = TastingStore.Draft()
        let hype = lib.flights.first { $0.id == "hype-check" }
        live.title = "Friday Night Blind"
        live.intro = hype?.blurb ?? ""
        live.blind = true
        live.showLineup = true
        live.bottles = (hype?.bottleIDs ?? []).compactMap { lib.bottle($0) }
        let t = TastingStore.create(live, hostID: identity.userID, hostName: names[0], hostColor: colors[0], capacity: 12, persistence: p)
        let people = addPeople(to: t, count: 5, p: p, me: identity.userID)
        people.last?.managedBy = identity.userID
        people.last?.memberID = ""
        let pours = t.sortedPours
        for (ti, taster) in people.enumerated() {
            for (pi, pour) in pours.enumerated() where pi < 2 || (pi == 2 && ti < 3) {
                TastingStore.edit(taster, pour, persistence: p) { s in
                    let v = max(1, min(5, [4, 3, 5, 2][pi] + Int(rng.next() % 3) - 1))
                    s.value = t.raw(min(10, max(1, Double(v * 2) - (rng.next() % 2 == 0 ? 0.5 : 0))))
                    s.tags = Flavor.join(Array(Flavor.all.shuffledDeterministic(&rng).prefix(3)))
                    s.guess = pi == 0 ? (ti % 2 == 0 ? "Blanton's Original Single Barrel" : "Elmer T. Lee") : ""
                    s.guessProof = pi == 0 ? [93, 90, 100, 93, 95][ti] : 0
                    if ti == 0 && pi == 0 {
                        s.nose = "Orange peel, honey, a little cherry"
                        s.palate = "Caramel, soft spice, citrus"
                        s.finish = "Medium, gentle oak"
                        s.comment = "Easy drinker. My money's on Blanton's."
                    } else if (pi + ti) % 2 == 1 {
                        s.comment = comments[(pi * 3 + ti) % comments.count]
                    }
                }
            }
        }
        // My bottles.
        let custom = Bottle(id: "", name: "Store Pick Single Barrel", producer: "Sample Distillery", style: "Bourbon", proof: 116.4,
                            proofVaries: false, age: 9, mashBill: "High rye", price: 70, availability: "", state: "KY",
                            nose: "Cherry, cinnamon, old oak", palate: "Dark caramel, clove, cocoa", finish: "Long and peppery",
                            about: "Picked by a local shop's whiskey club.", isCustom: true,
                            pick: "Sample Liquor", barrel: "42")
        TastingStore.saveCustom(custom, editing: nil, photo: nil, persistence: p)
        for id in ["weller-antique-107", "four-roses-single-barrel", "wild-turkey-rare-breed"] {
            TastingStore.updateMark(id, persistence: p) { $0.onShelf = true }
        }
        for id in ["george-t-stagg", "pappy-15"] {
            TastingStore.updateMark(id, persistence: p) { $0.wanted = true }
        }
    }

    private static let comments = [
        "Tastes like a campfire in the best way.",
        "Too hot neat. Great with a splash.",
        "Cherry bomb.",
        "I'd buy this again tomorrow.",
        "Overrated, fight me.",
        "Smooth, but where's the flavor?",
        "That finish goes on forever.",
    ]

    private static func addPeople(to t: Tasting, count: Int, p: Persistence, me: String) -> [Taster] {
        var list: [Taster] = []
        if let host = TastingStore.me(in: t, memberID: me) { list.append(host) }
        for i in 1..<count {
            if let g = TastingStore.addGuest(named: names[i], to: t, managedBy: "demo-\(i)", persistence: p) {
                g.colorHex = colors[i]
                g.memberID = "demo-member-\(i)"
                g.managedBy = ""
                list.append(g)
            }
        }
        TastingStore.save(p.context)
        return list
    }

    private static func rankingFrom(_ t: Tasting, taster: Taster) -> [String] {
        let facts = TastingStore.facts(t)
        let f = facts.tasters.first { $0.id == taster.key } ?? TasterFact(id: taster.key, name: "")
        return facts.ballot(f)
    }
}

extension Array {
    /// A shuffle that's the same on every run, for demo data.
    func shuffledDeterministic(_ rng: inout SeededRandom) -> [Element] {
        var a = self
        guard a.count > 1 else { return a }
        for i in stride(from: a.count - 1, to: 0, by: -1) {
            let j = Int(rng.next() % UInt64(i + 1))
            a.swapAt(i, j)
        }
        return a
    }
}
