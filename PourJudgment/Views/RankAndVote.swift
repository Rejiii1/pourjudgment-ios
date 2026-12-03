import SwiftUI
import UIKit

/// Once a taster has scored every pour: put the flight in order and vote on
/// the superlatives. The order starts from their scores.
struct RankAndVote: View {
    @Environment(\.persistence) private var persistence
    let ctx: TastingContext
    @ObservedObject var taster: Taster
    @State private var order: [String] = []
    @State private var dirty = false

    var body: some View {
        let scored = ctx.scoredCount(taster)
        let total = ctx.pours.count
        let ready = scored >= total || ctx.tasting.stage == .ranking
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ctx.phoneTasters.count > 1 ? "\(taster.displayName)'s ranking" : "Rank the flight")
                        .font(Theme.display(20)).foregroundStyle(Theme.ink)
                    Text(ready ? "Best at the top. Your scores set the starting order; ties are yours to break."
                         : "Score every pour to rank the flight (\(scored) of \(total)).")
                        .font(.subheadline).foregroundStyle(Theme.muted)
                }
                Spacer()
                if taster.hasRanked && !dirty {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.green).font(.title2)
                        .accessibilityLabel("Ranked")
                }
            }
            if ready {
                VStack(spacing: 6) {
                    ForEach(Array(order.enumerated()), id: \.element) { i, key in
                        if let p = ctx.pour(key) {
                            rankRow(i, p)
                        }
                    }
                }
                Button(taster.hasRanked && !dirty ? "Ranking saved" : "Lock in my ranking") {
                    TastingStore.setRanking(order, for: taster, context: persistence.context)
                    dirty = false
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
                .buttonStyle(PrimaryButtonStyle(enabled: dirty || !taster.hasRanked))
                .disabled(taster.hasRanked && !dirty)
                .accessibilityIdentifier("lockRanking")

                Rectangle().fill(Theme.line).frame(height: 1)
                Eyebrow("Votes")
                ForEach(VoteCategory.allCases) { c in
                    voteRow(c)
                }
            }
        }
        .card()
        .onAppear(perform: loadOrder)
        .onChange(of: taster.objectID) { _, _ in loadOrder() }
        .onChange(of: ctx.pours.map(\.key)) { _, _ in loadOrder() }
        .onChange(of: taster.ranking) { _, _ in if !dirty { loadOrder() } }
    }

    private func rankRow(_ i: Int, _ p: Pour) -> some View {
        let score = TastingStore.score(of: taster, for: p)
        return HStack(spacing: 12) {
            Text("\(i + 1)").font(Theme.display(20)).foregroundStyle(Theme.medal(i + 1)).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(ctx.label(p)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                if let v = score?.rating, v > 0 {
                    Text("You gave it \(Format.rating(v)) · \(Format.scoreWord(v, scale: ctx.tasting.scale))").font(.caption).foregroundStyle(Theme.muted)
                }
            }
            Spacer()
            Button { move(i, by: -1) } label: { Image(systemName: "chevron.up").frame(width: 36, height: 36) }
                .disabled(i == 0)
                .accessibilityLabel("Move \(ctx.label(p)) up")
            Button { move(i, by: 1) } label: { Image(systemName: "chevron.down").frame(width: 36, height: 36) }
                .disabled(i == order.count - 1)
                .accessibilityLabel("Move \(ctx.label(p)) down")
        }
        .buttonStyle(.bordered)
        .tint(Theme.ink)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Theme.raised.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: move(i, by: -1)
            case .decrement: move(i, by: 1)
            @unknown default: break
            }
        }
    }

    private func voteRow(_ c: VoteCategory) -> some View {
        let current = taster.voteMap[c.rawValue]
        return HStack(spacing: 12) {
            Image(systemName: c.symbol).foregroundStyle(Theme.amber).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(c.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Text(c.prompt).font(.caption).foregroundStyle(Theme.muted)
            }
            Spacer()
            Menu {
                Button("No vote") { TastingStore.setVote(c, pourID: nil, for: taster, context: persistence.context) }
                ForEach(ctx.pours) { p in
                    Button(ctx.label(p)) { TastingStore.setVote(c, pourID: p.key, for: taster, context: persistence.context) }
                }
            } label: {
                Text(current.flatMap { ctx.pour($0) }.map { ctx.label($0) } ?? "Pick")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 12).frame(minHeight: 34)
                    .background(current == nil ? Theme.raised : Theme.amber.opacity(0.18), in: Capsule())
                    .foregroundStyle(current == nil ? Theme.muted : Theme.amber)
            }
            .accessibilityLabel("\(c.title) vote")
        }
    }

    private func move(_ i: Int, by d: Int) {
        let j = i + d
        guard order.indices.contains(i), order.indices.contains(j) else { return }
        withAnimation(.snappy) { order.swapAt(i, j) }
        dirty = true
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func loadOrder() {
        let fact = ctx.facts.tasters.first { $0.id == taster.key } ?? TasterFact(id: taster.key, name: taster.displayName)
        var o = ctx.facts.ballot(fact)
        for p in ctx.pours where !o.contains(p.key) { o.append(p.key) }
        order = o
        dirty = false
    }
}
