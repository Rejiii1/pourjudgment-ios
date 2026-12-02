import Foundation

enum Format {
    /// 90 → "90 proof", 126.9 → "126.9 proof", varies → "~127 proof".
    static func proof(_ p: Double, varies: Bool = false) -> String {
        guard p > 0 else { return "" }
        let n = varies ? String(Int(p.rounded())) : number(p)
        return (varies ? "~" : "") + n + " proof"
    }

    static func age(_ years: Double) -> String {
        guard years > 0 else { return "" }
        return number(years) + " yr"
    }

    static func number(_ x: Double) -> String {
        x.rounded() == x ? String(Int(x)) : String(format: "%.1f", x)
    }

    /// Averages with one decimal: 3.67 → "3.7". nil → "–".
    static func avg(_ x: Double?) -> String {
        guard let x else { return "–" }
        return String(format: "%.1f", x)
    }

    static func price(_ dollars: Int?) -> String {
        guard let dollars, dollars > 0 else { return "" }
        return "$\(dollars)"
    }

    /// "A", "B" … "Z", "AA" …
    static func letter(_ index: Int) -> String {
        var i = index
        var s = ""
        repeat {
            s = String(UnicodeScalar(UInt8(65 + i % 26))) + s
            i = i / 26 - 1
        } while i >= 0
        return s
    }

    static func ordinal(_ n: Int) -> String {
        let suffix: String
        switch (n % 100, n % 10) {
        case (11...13, _): suffix = "th"
        case (_, 1): suffix = "st"
        case (_, 2): suffix = "nd"
        case (_, 3): suffix = "rd"
        default: suffix = "th"
        }
        return "\(n)\(suffix)"
    }

    /// "Ann", "Ann & Bo", "Ann, Bo & Cy"
    static func names(_ names: [String]) -> String {
        guard names.count > 2 else { return names.joined(separator: " & ") }
        return names.dropLast().joined(separator: ", ") + " & " + names.last!
    }

    static func plural(_ n: Int, _ word: String, _ pluralWord: String? = nil) -> String {
        "\(n) " + (n == 1 ? word : (pluralWord ?? word + "s"))
    }

    static func day(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    /// Words under the score buttons.
    static func scoreWord(_ value: Int, scale: Int) -> String {
        guard value > 0 else { return "" }
        let five = scale == 10 ? Int((Double(value) / 2).rounded(.up)) : value
        switch five {
        case 1: return "Not for me"
        case 2: return "Meh"
        case 3: return "Solid"
        case 4: return "Really good"
        default: return "Top shelf"
        }
    }
}
