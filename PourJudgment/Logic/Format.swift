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

    /// A rating: "8" or "7.5".
    static func rating(_ x: Double) -> String {
        x == x.rounded() ? String(Int(x)) : String(format: "%.1f", x)
    }

    /// The word for a score, on the 1 to 10 take scale (a 5-point score is doubled first).
    static func scoreWord(_ value: Double, scale: Int = 10) -> String {
        guard value > 0 else { return "" }
        let ten = scale == 5 ? value * 2 : value
        return words[min(10, max(0, Int((ten + 1e-6).rounded(.down))))]
    }

    static let words = ["Fail", "Disgusting", "Poor", "Bad", "Sub-par", "Good (average)", "Very good", "Great",
                        "Excellent", "Incredible", "Perfect"]
}
