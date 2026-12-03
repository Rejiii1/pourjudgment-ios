import Foundation

/// A bottle from the built-in library (Library.json) or one someone added.
struct Bottle: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var producer: String
    var style: String
    var proof: Double
    var proofVaries: Bool
    var age: Double?
    var mashBill: String
    var price: Int
    var availability: String
    var state: String
    var nose: String
    var palate: String
    var finish: String
    var about: String
    var isCustom: Bool = false
    /// For a pour or my own bottle: which batch, whose barrel pick, which barrel.
    var batch: String = ""
    var pick: String = ""
    var barrel: String = ""

    /// "Sample Liquor pick · Barrel 123"
    static func releaseLine(pick: String, barrel: String) -> String {
        let p = pick.trimmingCharacters(in: .whitespaces), b = barrel.trimmingCharacters(in: .whitespaces)
        var parts: [String] = []
        if !p.isEmpty { parts.append(p.lowercased().hasSuffix("pick") ? p : p + " pick") }
        if !b.isEmpty { parts.append(b.hasPrefix("#") || b.lowercased().hasPrefix("barrel") ? b : "Barrel " + b) }
        return parts.joined(separator: " · ")
    }

    var releaseLine: String { Bottle.releaseLine(pick: pick, barrel: barrel) }

    enum CodingKeys: String, CodingKey {
        case id, name, producer, style, proof, proofVaries, age, mashBill, price, availability, state, nose, palate, finish, about
    }

    /// "Wheated Bourbon · 107 proof · 12 yr"
    var summary: String {
        var parts = [style]
        if !batch.isEmpty { parts.append("Batch " + batch) }
        if proof > 0 { parts.append(Format.proof(proof, varies: proofVaries)) }
        if let age, age > 0 { parts.append(Format.age(age)) }
        return parts.joined(separator: " · ")
    }

    var priceTier: PriceTier { PriceTier.of(price) }

    /// Lowercased text searched by the library's search field.
    var searchText: String {
        [name, producer, style, mashBill, state, nose, palate, finish].joined(separator: " ").lowercased()
    }
}

enum PriceTier: Int, CaseIterable, Identifiable {
    case unknown = 0, budget, mid, premium, splurge
    var id: Int { rawValue }

    static func of(_ dollars: Int) -> PriceTier {
        switch dollars {
        case ..<1: .unknown
        case ..<35: .budget
        case ..<60: .mid
        case ..<100: .premium
        default: .splurge
        }
    }

    var label: String {
        switch self {
        case .unknown: "?"
        case .budget: "$"
        case .mid: "$$"
        case .premium: "$$$"
        case .splurge: "$$$$"
        }
    }

    var range: String {
        switch self {
        case .unknown: "Unknown"
        case .budget: "Under $35"
        case .mid: "$35–60"
        case .premium: "$60–100"
        case .splurge: "$100+"
        }
    }
}

/// A ready-made lineup to start a tasting from.
struct Flight: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var blurb: String
    var blind: Bool
    var bottleIDs: [String]
}

/// The built-in bottle library and flights, loaded once from the app bundle.
final class Library {
    static let shared = Library()

    let bottles: [Bottle]
    let flights: [Flight]
    private let byID: [String: Bottle]

    init(bundle: Bundle = .main) {
        struct BottleFile: Decodable { var bottles: [Bottle] }
        struct FlightFile: Decodable { var flights: [Flight] }
        let b = Library.load(BottleFile.self, "Library", bundle)?.bottles ?? []
        bottles = b
        flights = Library.load(FlightFile.self, "Flights", bundle)?.flights ?? []
        byID = Dictionary(b.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    init(bottles: [Bottle], flights: [Flight]) {
        self.bottles = bottles
        self.flights = flights
        byID = Dictionary(bottles.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    private static func load<T: Decodable>(_ type: T.Type, _ name: String, _ bundle: Bundle) -> T? {
        guard let url = bundle.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    func bottle(_ id: String) -> Bottle? { byID[id] }

    var styles: [String] { Array(Set(bottles.map(\.style))).sorted() }
    var producers: [String] { Array(Set(bottles.map(\.producer))).sorted() }

    /// Every word of the query must appear somewhere in the bottle's text.
    static func search(_ bottles: [Bottle], query: String, style: String? = nil, tier: PriceTier? = nil,
                       minProof: Double? = nil) -> [Bottle] {
        let words = query.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
        return bottles.filter { b in
            if let style, b.style != style { return false }
            if let tier, b.priceTier != tier { return false }
            if let minProof, b.proof < minProof { return false }
            guard !words.isEmpty else { return true }
            let text = b.searchText
            return words.allSatisfy { text.contains($0) }
        }
    }
}

/// Flavor tags people can tap instead of typing, grouped like a simple flavor wheel.
enum Flavor {
    static let groups: [(name: String, tags: [String])] = [
        ("Sweet", ["Caramel", "Vanilla", "Honey", "Butterscotch", "Toffee", "Brown sugar", "Maple", "Molasses", "Marshmallow"]),
        ("Fruit", ["Cherry", "Orange", "Apple", "Pear", "Banana", "Apricot", "Dried fruit", "Raisin", "Berries"]),
        ("Spice", ["Cinnamon", "Black pepper", "Clove", "Nutmeg", "Mint", "Anise", "Rye spice"]),
        ("Wood", ["Oak", "Charred", "Tobacco", "Leather", "Cedar", "Smoke"]),
        ("Grain & nut", ["Corn", "Bread", "Peanut", "Almond", "Pecan", "Cereal"]),
        ("Rich", ["Chocolate", "Coffee", "Cocoa", "Cola"]),
        ("Other", ["Floral", "Herbal", "Ethanol", "Medicinal", "Dusty", "Funky"]),
    ]

    static let all: [String] = groups.flatMap(\.tags)

    static func split(_ text: String?) -> [String] {
        (text ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func join(_ tags: [String]) -> String {
        var seen = Set<String>()
        return tags.filter { seen.insert($0.lowercased()).inserted }.joined(separator: ",")
    }
}

/// Bottle and taster votes at the end of a tasting.
enum VoteCategory: String, CaseIterable, Identifiable {
    case buy, surprise, crowd
    var id: String { rawValue }

    var title: String {
        switch self {
        case .buy: "I'd buy a bottle"
        case .surprise: "Biggest surprise"
        case .crowd: "Crowd pleaser"
        }
    }

    var prompt: String {
        switch self {
        case .buy: "The one you'd actually spend money on."
        case .surprise: "Better (or worse) than you expected."
        case .crowd: "The one you'd pour for someone new to bourbon."
        }
    }

    var symbol: String {
        switch self {
        case .buy: "cart.fill"
        case .surprise: "sparkles"
        case .crowd: "person.3.fill"
        }
    }
}

enum Votes {
    static func decode(_ text: String?) -> [String: String] {
        var out: [String: String] = [:]
        for pair in (text ?? "").split(separator: ",") {
            let kv = pair.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2, !kv[0].isEmpty, !kv[1].isEmpty { out[kv[0]] = kv[1] }
        }
        return out
    }

    static func encode(_ map: [String: String]) -> String {
        map.filter { !$0.value.isEmpty }.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ",")
    }
}
