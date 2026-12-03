import CoreData
import SwiftUI

/// Everything I've scored, across every tasting: my favorites, my palate, my notes.
struct JournalView: View {
    @EnvironmentObject private var identity: Identity
    @EnvironmentObject private var nav: AppNav

    var body: some View {
        JournalContent(memberID: identity.userID)
            .navigationTitle("Journal")
    }
}

private struct JournalContent: View {
    @EnvironmentObject private var nav: AppNav
    @FetchRequest private var scores: FetchedResults<Score>

    init(memberID: String) {
        let r = NSFetchRequest<Score>(entityName: "Score")
        r.predicate = NSPredicate(format: "taster.memberID == %@ AND (value > 0 OR comment != '' OR tags != '')", memberID)
        r.sortDescriptors = [NSSortDescriptor(key: "updatedAt", ascending: false)]
        r.relationshipKeyPathsForPrefetching = ["pour", "tasting"]
        _scores = FetchRequest(fetchRequest: r)
    }

    var body: some View {
        let _ = nav.revision
        let scored = scores.filter { $0.value > 0 && $0.pour != nil }
        let tastings = Set(scored.compactMap { $0.tasting?.objectID }).count
        let normalized = scored.map { $0.rating / Double($0.tasting?.scale ?? 10) * 10 }
        let avg = normalized.isEmpty ? nil : normalized.reduce(0, +) / Double(normalized.count)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if scored.isEmpty {
                    EmptyBlock(title: "Your journal", message: "Every pour you score lands here: your favorites, your flavors, your notes.")
                } else {
                    HStack(spacing: 0) {
                        statTile("\(tastings)", tastings == 1 ? "tasting" : "tastings")
                        Rectangle().fill(Theme.gold.opacity(0.25)).frame(width: 1, height: 40)
                        statTile("\(scored.count)", "pours scored")
                        Rectangle().fill(Theme.gold.opacity(0.25)).frame(width: 1, height: 40)
                        statTile(Format.avg(avg), "avg of 10")
                    }
                    .padding(.vertical, 18)
                    .heroPanel()
                    .entrance(0)
                    favorites(scored)
                    flavorProfile(scored)
                    recent(scored)
                }
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .paperBackground()
    }

    private func statTile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(Theme.display(32, .black)).foregroundStyle(Foil.gold)
            Text(label.uppercased()).font(.system(size: 9, weight: .heavy)).tracking(1.2)
                .foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    /// Only revealed pours: a blind pour's name stays hidden until its tasting's reveal.
    private func visibleName(_ s: Score) -> String? {
        guard let p = s.pour else { return nil }
        return TastingStore.isHidden(p) ? nil : p.displayName
    }

    private func favorites(_ scored: [Score]) -> some View {
        let top = scored.filter { visibleName($0) != nil }
            .sorted { $0.rating / Double($0.tasting?.scale ?? 10) > $1.rating / Double($1.tasting?.scale ?? 10) }
            .prefix(8)
        return VStack(alignment: .leading, spacing: 10) {
            Eyebrow("Your top pours")
            if top.isEmpty {
                Text("Blind pours show up once their tasting is revealed.").font(.subheadline).foregroundStyle(Theme.muted)
            }
            ForEach(Array(top.enumerated()), id: \.element.objectID) { i, s in
                HStack(spacing: 10) {
                    PlaceMedal(place: i + 1, size: 28)
                    PourGlass(fill: 0.55, tone: s.pour?.tone(hidden: false) ?? Whiskey.blind).frame(height: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(visibleName(s) ?? "").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                        Text(s.tasting?.displayTitle ?? "").font(.caption).foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Text("\(Format.rating(s.rating))/\(s.tasting?.scale ?? 10)").font(Theme.display(17)).foregroundStyle(Theme.amber)
                }
            }
        }
        .card()
    }

    private func flavorProfile(_ scored: [Score]) -> some View {
        var counts: [String: Int] = [:]
        for s in scored { for t in s.tagList { counts[t, default: 0] += 1 } }
        let top = counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(10)
        let maxCount = top.first?.value ?? 1
        return Group {
            if !top.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Eyebrow("Flavors you find most")
                    ForEach(Array(top), id: \.key) { tag, n in
                        HStack(spacing: 10) {
                            Text(tag).font(.subheadline).foregroundStyle(Theme.ink).frame(width: 110, alignment: .leading)
                            GeometryReader { g in
                                Capsule().fill(Foil.amber)
                                    .frame(width: max(8, g.size.width * CGFloat(n) / CGFloat(maxCount)))
                            }
                            .frame(height: 10)
                            Text("\(n)").font(.caption.monospacedDigit()).foregroundStyle(Theme.muted).frame(width: 24, alignment: .trailing)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(tag), \(n) times")
                    }
                }
                .card()
            }
        }
    }

    private func recent(_ scored: [Score]) -> some View {
        let noted = scores.filter { $0.hasNotes }.prefix(12)
        return Group {
            if !noted.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow("Recent notes")
                    ForEach(Array(noted)) { s in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(visibleName(s) ?? (s.pour.map { "Pour " + TastingStore.letter(of: $0) } ?? "Pour"))
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                                Spacer()
                                Text(Format.day(s.lastEdited)).font(.caption).foregroundStyle(Theme.muted)
                            }
                            ForEach([NoteLine("Nose", s.nose), NoteLine("Palate", s.palate), NoteLine("Finish", s.finish)].filter { !$0.text.isEmpty }) { line in
                                (Text(line.label + " ").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted) + Text(line.text).font(.caption).foregroundStyle(Theme.ink))
                            }
                            if let c = s.comment, !c.isEmpty { Text("“\(c)”").font(.caption.italic()).foregroundStyle(Theme.ink) }
                            if !s.tagList.isEmpty { Text(s.tagList.joined(separator: " · ")).font(.caption2).foregroundStyle(Theme.muted) }
                        }
                        if s != noted.last { Rectangle().fill(Theme.line).frame(height: 1) }
                    }
                }
                .card()
            }
        }
    }
}
