import SwiftUI
import UIKit

/// The big reveal: last place to first, one tap at a time, then the awards.
/// Plays on every phone when the host starts it.
struct RevealShow: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var identity: Identity
    @ObservedObject var tasting: Tasting
    let peek: Bool
    var startStep = -1
    /// -1 is the title card; then one step per pour (last place first); then awards.
    @State private var step = -1
    @State private var flipped = false

    private let cream = Color(hex: 0xF3E8D8)
    private let dim = Color(hex: 0xC9B79F)

    var body: some View {
        let ctx = TastingContext(tasting: tasting, memberID: identity.userID, actingKey: nil, peek: peek,
                                 shared: persistence.isInSharedStore(tasting), canEdit: persistence.canEdit(tasting))
        let order = Array(ctx.facts.standings.reversed())
        ZStack {
            ZStack {
                LinearGradient(colors: [Color(hex: 0x2E1B0D), Color(hex: 0x0D0907)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Color(hex: 0xE89A45).opacity(0.25), .clear], center: .top, startRadius: 0, endRadius: 500)
                Grain().opacity(0.8)
            }
            .ignoresSafeArea()
            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.headline).foregroundStyle(dim)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Close")
                }
                Spacer()
                Group {
                    if step < 0 {
                        titleCard(count: order.count)
                    } else if step < order.count {
                        placeCard(order[step], ctx: ctx, total: order.count)
                            .id(step)
                    } else {
                        awardsCard(ctx)
                    }
                }
                .transition(.asymmetric(insertion: .scale(scale: 0.85).combined(with: .opacity), removal: .opacity))
                Spacer()
                Text(hint(order.count)).font(.footnote).foregroundStyle(dim).padding(.bottom, 24)
            }
            .padding(.horizontal, 20)
            if step >= 0 && step < order.count && order[step].place == 1 && flipped {
                Confetti().allowsHitTesting(false).ignoresSafeArea()
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { advance(order.count) }
        .accessibilityAction(named: "Next") { advance(order.count) }
        .preferredColorScheme(.dark)
        .onAppear {
            if startStep >= 0 {
                step = startStep
                flipped = true
            }
        }
    }

    private func hint(_ count: Int) -> String {
        if step >= count { return "Tap to finish" }
        if step >= 0 && !flipped { return "Tap to reveal" }
        return "Tap to continue"
    }

    private func advance(_ count: Int) {
        if step >= 0 && step < count && !flipped {
            withAnimation(.spring(duration: 0.6)) { flipped = true }
            UIImpactFeedbackGenerator(style: step == count - 1 ? .heavy : .medium).impactOccurred()
            return
        }
        if step >= count {
            dismiss()
            return
        }
        withAnimation(.spring(duration: 0.45)) {
            step += 1
            flipped = false
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func titleCard(count: Int) -> some View {
        VStack(spacing: 16) {
            GlassMark(size: 90, fill: 0.6)
            Text("The results are in").font(Theme.display(34)).foregroundStyle(cream).multilineTextAlignment(.center)
            Text(tasting.displayTitle).font(.title3).foregroundStyle(dim)
            Text("\(Format.plural(count, "pour")), revealed from last place to first.")
                .font(.subheadline).foregroundStyle(dim)
        }
    }

    private func placeCard(_ s: Standing, ctx: TastingContext, total: Int) -> some View {
        let pour = ctx.pour(s.stats.pour.id)
        let medal = Theme.medal(s.place)
        return VStack(spacing: 18) {
            Text(s.place == 1 ? "AND THE WINNER IS" : Format.ordinal(s.place).uppercased() + " PLACE")
                .font(.system(size: 13, weight: .bold)).tracking(2).foregroundStyle(medal)
            ZStack {
                // Front: the letter, back: the bottle.
                cardFace {
                    VStack(spacing: 6) {
                        PourGlass(fill: 0.55, tone: Whiskey.blind, animated: true, outline: Color.white.opacity(0.6))
                            .frame(height: 110)
                        Text("POUR").font(.system(size: 12, weight: .heavy)).tracking(3).foregroundStyle(dim)
                        Text(pour.map { TastingStore.letter(of: $0) } ?? "?").font(Theme.display(72, .black)).foregroundStyle(Foil.amber)
                    }
                }
                .opacity(flipped ? 0 : 1)
                .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0))
                cardFace {
                    VStack(spacing: 10) {
                        ZStack {
                            if s.place == 1 {
                                Rays().frame(width: 360, height: 360).frame(width: 0, height: 0)
                            }
                            PourGlass(fill: 0.62, tone: pour?.tone(hidden: false) ?? Whiskey.blind, animated: flipped,
                                      outline: Color.white.opacity(0.7))
                                .frame(height: 96)
                            if s.place == 1 {
                                Image(systemName: "trophy.fill").font(.system(size: 24)).foregroundStyle(Foil.gold)
                                    .offset(x: 38, y: 34)
                            }
                        }
                        .frame(height: 110)
                        Text(pour?.displayName ?? s.stats.pour.name).font(Theme.display(30)).foregroundStyle(cream)
                            .multilineTextAlignment(.center).minimumScaleFactor(0.6)
                        Text([pour?.producer ?? "", pour?.proofValue.map { Format.proof($0) } ?? "", Format.price(pour?.price), pour?.releaseLine ?? ""]
                            .filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.subheadline).foregroundStyle(dim).multilineTextAlignment(.center)
                        HStack(spacing: 22) {
                            stat(Format.avg(s.stats.avg), "avg of \(tasting.scale)")
                            stat("\(s.points)", "points")
                        }
                        .padding(.top, 6)
                        let votes = VoteCategory.allCases.compactMap { c in s.votes[c].map { "\(c.title) ×\($0)" } }
                        if !votes.isEmpty {
                            Text(votes.joined(separator: "  ·  ")).font(.caption).foregroundStyle(Color(hex: 0xE89A45))
                                .multilineTextAlignment(.center)
                        }
                    }
                }
                .opacity(flipped ? 1 : 0)
                .rotation3DEffect(.degrees(flipped ? 0 : -180), axis: (x: 0, y: 1, z: 0))
            }
            .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(medal.opacity(flipped ? 0.8 : 0.3), lineWidth: 2))
            if flipped, s.place == 1 {
                Text(winnerLine(s, ctx: ctx)).font(.subheadline).foregroundStyle(dim).multilineTextAlignment(.center)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func winnerLine(_ s: Standing, ctx: TastingContext) -> String {
        let fans = ctx.tasters.filter { t in
            ctx.facts.ballot(ctx.facts.tasters.first { $0.id == t.key } ?? TasterFact(id: t.key, name: "")).first == s.stats.pour.id
        }.map(\.displayName)
        return fans.isEmpty ? "" : "First choice for \(Format.names(fans))."
    }

    private func cardFace<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        content()
            .padding(24)
            .frame(maxWidth: .infinity, minHeight: 340)
            .background(
                LinearGradient(colors: [Color.white.opacity(0.09), Color.white.opacity(0.03)], startPoint: .top, endPoint: .bottom),
                in: RoundedRectangle(cornerRadius: 26, style: .continuous)
            )
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Theme.display(26)).foregroundStyle(Theme.gold)
            Text(label).font(.caption).foregroundStyle(dim)
        }
    }

    private func awardsCard(_ ctx: TastingContext) -> some View {
        let awards = ctx.facts.awards
        return VStack(spacing: 16) {
            Text(awards.isEmpty ? "That's a wrap" : "And the awards go to…").font(Theme.display(28)).foregroundStyle(cream)
            if awards.isEmpty {
                Text("Scroll down on the tasting for everyone's scores and notes.").font(.subheadline).foregroundStyle(dim)
                    .multilineTextAlignment(.center)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(awards) { a in
                        AwardTile(award: a, names: a.tasterIDs.map { ctx.name($0) }, colors: [], dark: true)
                    }
                }
            }
        }
    }
}

/// A short burst of amber and gold confetti.
struct Confetti: View {
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { ctx, size in
                let t = timeline.date.timeIntervalSince(start)
                guard t < 4 else { return }
                var rng = SeededRandom(seed: 42)
                let colors: [Color] = [Theme.gold, Color(hex: 0xE89A45), Color(hex: 0xF3E8D8), Color(hex: 0xB35F17)]
                for i in 0..<90 {
                    let x0 = Double(rng.next() % 1000) / 1000 * size.width
                    let speed = 180 + Double(rng.next() % 220)
                    let drift = (Double(rng.next() % 200) - 100) * 0.6
                    let delay = Double(rng.next() % 600) / 1000
                    let tt = max(0, t - delay)
                    let y = -20 + speed * tt + 40 * tt * tt
                    let x = x0 + drift * tt + sin(tt * 3 + Double(i)) * 12
                    guard y < size.height + 20 else { continue }
                    let rect = CGRect(x: x, y: y, width: 7, height: 11)
                    var c = ctx
                    c.translateBy(x: rect.midX, y: rect.midY)
                    c.rotate(by: .degrees(tt * 240 + Double(i * 17)))
                    c.fill(Path(CGRect(x: -3.5, y: -5.5, width: 7, height: 11)), with: .color(colors[i % colors.count].opacity(max(0, 1 - t / 4))))
                }
            }
        }
        .onAppear { start = Date() }
    }
}

/// Deterministic numbers for confetti and demo data.
struct SeededRandom {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 33
    }
}
