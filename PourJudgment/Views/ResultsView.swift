import SwiftUI
import UIKit

/// Final standings, votes, awards, the guessing game and sharing.
struct ResultsSection: View {
    @ObservedObject var tasting: Tasting
    let ctx: TastingContext
    @State private var detail: Pour?

    var body: some View {
        let facts = ctx.facts
        let standings = facts.standings
        VStack(alignment: .leading, spacing: 18) {
            if let top = standings.first, let p = ctx.pour(top.stats.pour.id) {
                WinnerCard(pour: p, standing: top, scale: tasting.scale, ties: standings.filter { $0.place == 1 }.count)
            }

            VStack(alignment: .leading, spacing: 10) {
                Ornament("Final standings")
                ForEach(standings, id: \.stats.pour.id) { s in
                    if let p = ctx.pour(s.stats.pour.id) {
                        Button { detail = p } label: { StandingRow(pour: p, standing: s, scale: tasting.scale) }
                            .buttonStyle(PressStyle())
                    }
                }
                Text("Ranked by everyone's rankings (first place earns the most points), then by average score.")
                    .font(.caption).foregroundStyle(Theme.muted)
            }

            VotesCard(ctx: ctx)
            AwardsCard(ctx: ctx)
            GuessCard(ctx: ctx)
            if let fight = facts.biggestFight, let p = ctx.pour(fight.stats.pour.id) {
                VStack(alignment: .leading, spacing: 6) {
                    Ornament("Biggest fight")
                    Text(ctx.label(p)).font(Theme.display(18)).foregroundStyle(Theme.ink)
                    Text("\(ctx.name(fight.high.tasterID)) gave it \(Format.rating(fight.high.value)), \(ctx.name(fight.low.tasterID)) gave it \(Format.rating(fight.low.value)).")
                        .font(.subheadline).foregroundStyle(Theme.muted)
                }
                .card()
            }
            ShareResults(tasting: tasting, ctx: ctx)
        }
        .sheet(item: $detail) { p in
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        PourHeader(pour: p, ctx: ctx, hidden: false)
                        TableScores(pour: p, ctx: ctx)
                        if !((p.nose ?? "") + (p.palate ?? "") + (p.finish ?? "")).isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Eyebrow("Notes from the library")
                                NotesGrid(nose: p.nose ?? "", palate: p.palate ?? "", finish: p.finish ?? "")
                            }
                            .card(fill: Theme.raised.opacity(0.5))
                        }
                    }
                    .padding(16)
                }
                .paperBackground()
                .navigationTitle(p.displayName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { detail = nil } } }
            }
            .presentationDetents([.large])
        }
    }
}

struct WinnerCard: View {
    let pour: Pour
    let standing: Standing
    let scale: Int
    let ties: Int

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                PourGlass(fill: 0.62, tone: pour.tone(hidden: false), animated: true, outline: Color.white.opacity(0.7))
                    .frame(height: 120)
                    .shadow(color: Theme.gold.opacity(0.5), radius: 26)
                Image(systemName: "trophy.fill").font(.system(size: 26))
                    .foregroundStyle(Foil.gold)
                    .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
                    .offset(x: 44, y: 40)
            }
            .frame(height: 150)
            .frame(maxWidth: .infinity)
            .background { Rays().frame(width: 420, height: 420).allowsHitTesting(false) }
            Text((ties > 1 ? "Tied for the win" : "Pour of the night").uppercased())
                .font(.system(size: 12, weight: .heavy)).tracking(3)
                .foregroundStyle(Foil.gold)
                .shimmer()
            Text(pour.displayName).font(Theme.display(32, .black)).foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text([pour.producer ?? "", pour.proofValue.map { Format.proof($0) } ?? "", Format.price(pour.price), pour.releaseLine]
                .filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.subheadline).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            HStack(spacing: 0) {
                stat(Format.avg(standing.stats.avg), "avg of \(scale)")
                divider
                stat("\(standing.points)", "points")
                divider
                stat("\(standing.firstPlaceVotes)", "1st place")
            }
            .padding(.vertical, 12)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.gold.opacity(0.25), lineWidth: 1))
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(22)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .heroPanel()
        .accessibilityElement(children: .combine)
    }

    private var divider: some View {
        Rectangle().fill(Theme.gold.opacity(0.25)).frame(width: 1, height: 34)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Theme.display(26, .black)).foregroundStyle(Foil.gold)
            Text(label.uppercased()).font(.system(size: 9, weight: .heavy)).tracking(1.2).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
    }
}

/// A medal: foil for the top three, a plain ring after that.
struct PlaceMedal: View {
    let place: Int
    var size: CGFloat = 34

    var body: some View {
        let c = Theme.medal(place)
        Text("\(place)")
            .font(Theme.display(size * 0.5, .black))
            .foregroundStyle(place <= 3 ? Color(hex: 0x2A1A0C) : Theme.muted)
            .frame(width: size, height: size)
            .background {
                if place <= 3 {
                    Circle().fill(LinearGradient(colors: [c.mix(.white, 0.45), c, c.mix(.black, 0.25)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.5), lineWidth: 1))
                        .shadow(color: c.opacity(0.5), radius: 6, y: 2)
                } else {
                    Circle().strokeBorder(Theme.line, lineWidth: 1.5)
                }
            }
            .accessibilityLabel(Format.ordinal(place) + " place")
    }
}

struct StandingRow: View {
    let pour: Pour
    let standing: Standing
    let scale: Int

    var body: some View {
        HStack(spacing: 12) {
            PlaceMedal(place: standing.place)
            PourGlass(fill: 0.55, tone: pour.tone(hidden: false)).frame(height: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(pour.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    Text("Pour \(TastingStore.letter(of: pour))").font(.caption).foregroundStyle(Theme.muted)
                    ForEach(VoteCategory.allCases) { c in
                        if let n = standing.votes[c] {
                            Label("\(n)", systemImage: c.symbol).font(.caption2).foregroundStyle(Theme.amber)
                                .accessibilityLabel("\(n) \(c.title) vote\(n == 1 ? "" : "s")")
                        }
                    }
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Format.avg(standing.stats.avg)).font(Theme.display(20)).foregroundStyle(Theme.amber)
                Text("\(standing.points) pts").font(.caption2).foregroundStyle(Theme.muted)
            }
        }
        .card(padding: 12)
        .accessibilityElement(children: .combine)
    }
}

struct VotesCard: View {
    let ctx: TastingContext

    var body: some View {
        let rows = VoteCategory.allCases.map { ($0, ctx.facts.voteWinners($0)) }.filter { !$0.1.pourIDs.isEmpty }
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Ornament("The votes")
                ForEach(rows, id: \.0) { c, w in
                    HStack(spacing: 12) {
                        Image(systemName: c.symbol).foregroundStyle(Theme.amber).frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.title).font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                            Text(Format.names(w.pourIDs.compactMap { ctx.pour($0) }.map(\.displayName)))
                                .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                        }
                        Spacer()
                        Text(Format.plural(w.count, "vote")).font(.caption).foregroundStyle(Theme.muted)
                    }
                }
            }
            .card()
        }
    }
}

struct AwardsCard: View {
    let ctx: TastingContext

    var body: some View {
        let awards = ctx.facts.awards
        if !awards.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Ornament("Awards")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(awards) { a in
                        AwardTile(award: a, names: a.tasterIDs.map { ctx.name($0) }, colors: a.tasterIDs.map { ctx.taster($0)?.colorHex })
                    }
                }
            }
            .card()
        }
    }
}

struct AwardTile: View {
    let award: Award
    let names: [String]
    let colors: [String?]
    var dark = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: award.symbol).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x2A1A0C))
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Foil.gold))
                    .shadow(color: Theme.gold.opacity(0.4), radius: 5, y: 2)
                Spacer()
                Text(award.stat).font(.caption2.weight(.semibold)).foregroundStyle(dark ? Color(hex: 0xC9B79F) : Theme.muted)
            }
            Text(award.title).font(.subheadline.weight(.bold)).foregroundStyle(dark ? Color(hex: 0xF3E8D8) : Theme.ink)
            Text(Format.names(names)).font(.subheadline).foregroundStyle(Theme.amber).lineLimit(2)
            Text(award.blurb).font(.caption2).foregroundStyle(dark ? Color(hex: 0xC9B79F) : Theme.muted).lineLimit(2)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
        .background(dark ? Color.white.opacity(0.06) : Theme.raised.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct GuessCard: View {
    let ctx: TastingContext

    var body: some View {
        let board = ctx.facts.guessBoard
        if ctx.tasting.blind && !board.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Ornament("Guessing game")
                ForEach(Array(board.enumerated()), id: \.offset) { i, row in
                    HStack(spacing: 10) {
                        Text("\(i + 1)").font(Theme.display(16)).foregroundStyle(Theme.medal(i + 1)).frame(width: 22)
                        TasterBadge(name: ctx.name(row.tasterID), colorHex: ctx.taster(row.tasterID)?.colorHex, size: 26, photo: ctx.taster(row.tasterID)?.photo)
                        Text(ctx.name(row.tasterID)).font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(row.named) named · \(Format.plural(row.points, "pt"))").font(.caption).foregroundStyle(Theme.muted)
                    }
                }
            }
            .card()
        }
    }
}

/// Text for the group chat, and a picture of the results.
struct ShareResults: View {
    @ObservedObject var tasting: Tasting
    let ctx: TastingContext

    var body: some View {
        let text = ShareText.summary(title: tasting.displayTitle + " · " + Format.day(tasting.when), facts: ctx.facts,
                                     label: { f in ctx.pour(f.id)?.displayName ?? f.name }, name: { ctx.name($0) })
        VStack(spacing: 10) {
            if let image = renderCard() {
                ShareLink(item: Image(uiImage: image), preview: SharePreview(tasting.displayTitle, image: Image(uiImage: image))) {
                    Label("Share results card", systemImage: "photo")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            ShareLink(item: text) {
                Label("Share as text", systemImage: "text.bubble")
            }
            .buttonStyle(OutlineButtonStyle())
        }
    }

    @MainActor
    private func renderCard() -> UIImage? {
        let renderer = ImageRenderer(content: ResultsCardImage(tasting: tasting, ctx: ctx))
        renderer.scale = 3
        return renderer.uiImage
    }
}

/// The shareable picture: title, podium and awards on dark oak.
struct ResultsCardImage: View {
    let tasting: Tasting
    let ctx: TastingContext

    var body: some View {
        let standings = ctx.facts.standings
        let cream = Color(hex: 0xF3E8D8)
        let dim = Color(hex: 0xC9B79F)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tasting.displayTitle).font(.system(size: 24, weight: .bold, design: .serif)).foregroundStyle(cream)
                    Text(Format.day(tasting.when) + " · " + Format.plural(ctx.tasters.count, "taster"))
                        .font(.system(size: 12)).foregroundStyle(dim)
                }
                Spacer()
                GlassMark(size: 40)
            }
            ForEach(standings.prefix(8), id: \.stats.pour.id) { s in
                HStack(spacing: 10) {
                    Text("\(s.place)").font(.system(size: 18, weight: .bold, design: .serif)).foregroundStyle(Theme.medal(s.place)).frame(width: 24)
                    Text(ctx.pour(s.stats.pour.id)?.displayName ?? s.stats.pour.name)
                        .font(.system(size: 15, weight: s.place == 1 ? .bold : .medium)).foregroundStyle(cream).lineLimit(1)
                    Spacer()
                    Text(Format.avg(s.stats.avg)).font(.system(size: 15, weight: .bold, design: .serif)).foregroundStyle(Color(hex: 0xE89A45))
                }
            }
            let awards = ctx.facts.awards.prefix(4)
            if !awards.isEmpty {
                Rectangle().fill(Color.white.opacity(0.12)).frame(height: 1)
                ForEach(Array(awards)) { a in
                    HStack {
                        Image(systemName: a.symbol).foregroundStyle(Theme.gold).frame(width: 20)
                        Text(a.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(cream)
                        Spacer()
                        Text(Format.names(a.tasterIDs.map { ctx.name($0) })).font(.system(size: 13)).foregroundStyle(dim)
                    }
                }
            }
            Text("Scored with Pour Judgment").font(.system(size: 11, weight: .medium)).foregroundStyle(dim)
                .frame(maxWidth: .infinity, alignment: .center).padding(.top, 4)
        }
        .padding(24)
        .frame(width: 380)
        .background(LinearGradient(colors: [Color(hex: 0x2E1B0D), Color(hex: 0x120D09)], startPoint: .top, endPoint: .bottom))
        .environment(\.colorScheme, .dark)
    }
}
