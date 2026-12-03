import CoreData
import SwiftUI

/// The first tab: tastings happening now, coming up, and past, plus New tasting.
struct TastingsHome: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var nav: AppNav
    @EnvironmentObject private var identity: Identity
    @FetchRequest(fetchRequest: TastingStore.tastingsRequest) private var tastings: FetchedResults<Tasting>
    @State private var creating = false

    var body: some View {
        NavigationStack(path: $nav.path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    let live = tastings.filter { !$0.archived && $0.stage != .revealed }
                    let done = tastings.filter { !$0.archived && $0.stage == .revealed }
                    HomeHero(tastings: done.count)
                        .entrance(0)
                    Button { creating = true } label: {
                        Label("Pour a new tasting", systemImage: "plus")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("newTasting")
                    .entrance(1)

                    if tastings.isEmpty {
                        HowItWorks().entrance(2)
                    }
                    if !live.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            Ornament("On the table")
                            ForEach(live) { t in
                                NavigationLink(value: TastingRoute.tasting(t.objectID)) { LiveTastingCard(tasting: t) }
                                    .buttonStyle(PressStyle())
                            }
                        }
                        .entrance(2)
                    }
                    if !done.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Ornament("The record book")
                            ForEach(done) { t in
                                NavigationLink(value: TastingRoute.tasting(t.objectID)) { TastingRow(tasting: t) }
                                    .buttonStyle(PressStyle())
                            }
                        }
                        .entrance(3)
                    }
                    if !tastings.isEmpty {
                        JoinHint()
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .paperBackground()
            .navigationTitle("Tastings")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: TastingRoute.self) { route in
                switch route {
                case .tasting(let id):
                    if let t = try? persistence.context.existingObject(with: id) as? Tasting, !t.isDeleted {
                        TastingView(tasting: t)
                    } else {
                        EmptyBlock(title: "Tasting gone", message: "This tasting was deleted or you left it.")
                    }
                }
            }
            .sheet(isPresented: $creating) {
                NewTastingView { t in
                    creating = false
                    nav.open(t)
                }
                .environmentObject(nav)
            }
            .onChange(of: nav.newTastingBottle) { _, b in if b != nil { creating = true } }
        }
    }
}

/// The top of the home screen: the wordmark under a warm light.
struct HomeHero: View {
    let tastings: Int

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(Date.now.formatted(.dateTime.weekday(.wide)).uppercased() + " · " + greeting)
                    .font(.system(size: 11, weight: .heavy)).tracking(2.2)
                    .foregroundStyle(Theme.brass)
                Text("Pour\nJudgment")
                    .font(Theme.display(44, .black))
                    .lineSpacing(-6)
                    .foregroundStyle(Theme.ink)
                Text(tastings == 0 ? "Blind pours. Honest scores. One winner." : "\(Format.plural(tastings, "tasting")) in the record book.")
                    .font(.subheadline).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            PourGlass(fill: 0.5, tone: Whiskey.tone(0.55), animated: true)
                .frame(height: 118)
                .shadow(color: Theme.amber.opacity(0.35), radius: 24, y: 10)
                .padding(.trailing, 6)
        }
        .padding(.top, 12)
        .accessibilityElement(children: .combine)
    }

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: .now)
        return h < 12 ? "MORNING" : (h < 17 ? "AFTERNOON" : "EVENING")
    }
}

/// A tasting that's happening: a lit panel with a glass for each pour, filled as I score.
struct LiveTastingCard: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var nav: AppNav
    @EnvironmentObject private var identity: Identity
    @ObservedObject var tasting: Tasting

    var body: some View {
        let _ = nav.revision
        let pours = tasting.sortedPours
        let tasters = tasting.sortedTasters
        let me = TastingStore.me(in: tasting, memberID: identity.userID)
        let mine = pours.map { p in me.flatMap { TastingStore.score(of: $0, for: p) }.map { $0.rating } ?? 0 }
        let scored = mine.filter { $0 > 0 }.count
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                PhasePill(phase: tasting.stage)
                Spacer()
                Text(Format.day(tasting.when).uppercased())
                    .font(.system(size: 11, weight: .heavy)).tracking(1.6).foregroundStyle(Theme.brass)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(tasting.displayTitle).font(Theme.display(28)).foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Text(subtitle(pours.count, tasters.count)).font(.subheadline).foregroundStyle(Theme.muted)
            }
            if !pours.isEmpty {
                GlassRow(fills: pours.enumerated().map { i, p in
                    (fill: mine[i] > 0 ? 0.25 + 0.7 * mine[i] / Double(tasting.scale) : 0.06,
                     tone: p.tone(hidden: TastingStore.isHidden(p)))
                }, height: 46)
            }
            HStack(spacing: 10) {
                HStack(spacing: -8) {
                    ForEach(tasters.prefix(6)) { t in
                        TasterBadge(name: t.displayName, colorHex: t.colorHex, emoji: t.emoji, size: 28)
                    }
                }
                if tasters.count > 6 {
                    Text("+\(tasters.count - 6)").font(.caption.weight(.bold)).foregroundStyle(Theme.muted)
                }
                Spacer()
                if me != nil && !pours.isEmpty {
                    Text(scored == pours.count ? "All scored" : "\(scored) of \(pours.count) scored")
                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.amber)
                }
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.muted)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroPanel()
        .accessibilityElement(children: .combine)
    }

    private func subtitle(_ pours: Int, _ tasters: Int) -> String {
        var parts = [Format.plural(pours, "pour"), Format.plural(tasters, "taster")]
        if tasting.blind { parts.insert("Blind", at: 0) }
        if persistence.isInSharedStore(tasting) { parts.append("Invited") }
        if !(tasting.place ?? "").isEmpty { parts.append(tasting.place!) }
        return parts.joined(separator: " · ")
    }
}

/// A finished tasting in the record book, with its winner.
struct TastingRow: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var nav: AppNav
    @ObservedObject var tasting: Tasting

    var body: some View {
        let _ = nav.revision
        let pours = tasting.sortedPours
        let winnerID = tasting.stage == .revealed ? TastingStore.facts(tasting).standings.first?.stats.pour.id : nil
        let winner = pours.first { $0.key == winnerID }
        HStack(alignment: .center, spacing: 14) {
            VStack(spacing: 0) {
                Text(tasting.when.formatted(.dateTime.month(.abbreviated)).uppercased())
                    .font(.system(size: 10, weight: .heavy)).tracking(1.2).foregroundStyle(Theme.brass)
                Text(tasting.when.formatted(.dateTime.day()))
                    .font(Theme.display(26)).foregroundStyle(Theme.ink)
            }
            .frame(width: 46)
            Rectangle().fill(Theme.line).frame(width: 1, height: 44)
            VStack(alignment: .leading, spacing: 5) {
                Text(tasting.displayTitle).font(Theme.display(18, .semibold)).foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if let winner {
                    HStack(spacing: 5) {
                        Image(systemName: "trophy.fill").font(.caption2).foregroundStyle(Foil.gold)
                        Text(winner.displayName).font(.caption.weight(.semibold)).foregroundStyle(Theme.ink.opacity(0.85))
                            .lineLimit(1)
                    }
                }
                Text(subtitle(pours: pours.count)).font(.caption).foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
            if let winner {
                PourGlass(fill: 0.6, tone: winner.tone(hidden: false))
                    .frame(height: 44)
            } else {
                PhasePill(phase: tasting.stage)
            }
        }
        .card(padding: 16)
        .accessibilityElement(children: .combine)
    }

    private func subtitle(pours: Int) -> String {
        var parts = [Format.plural(pours, "pour"), Format.plural(tasting.sortedTasters.count, "taster")]
        if tasting.blind { parts.insert("Blind", at: 0) }
        if persistence.isInSharedStore(tasting) { parts.append("Invited") }
        if !(tasting.place ?? "").isEmpty { parts.append(tasting.place!) }
        return parts.joined(separator: " · ")
    }
}

struct PhasePill: View {
    let phase: TastingPhase

    var body: some View {
        let color: Color = switch phase {
        case .tasting: Theme.amber
        case .ranking: Theme.copper
        case .revealed: Theme.green
        }
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
                .shadow(color: color, radius: phase == .revealed ? 0 : 4)
            Text(phase == .tasting ? "LIVE" : phase.label.uppercased())
                .font(.system(size: 10, weight: .heavy)).tracking(1.2)
        }
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(color.opacity(0.14), in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.35), lineWidth: 1))
        .foregroundStyle(color)
    }
}

/// Shown before the first tasting: the whole idea in four steps.
struct HowItWorks: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                GlassMark(size: 54)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Host a bourbon tasting").font(Theme.display(22)).foregroundStyle(Theme.ink)
                    Text("Everyone scores on their own phone. Nobody sees a score until the whole table has scored.")
                        .font(.subheadline).foregroundStyle(Theme.muted)
                }
            }
            step(1, "Pick the pours", "From 140+ bourbons and ryes with tasting notes, a ready-made flight, or your own bottles.")
            step(2, "Invite the table", "Send a link in the group chat. Friends without the app can score on your phone.")
            step(3, "Taste, score, argue", "Score each pour, tag flavors, write notes. Scores reveal when everyone's in.")
            step(4, "Rank, vote, reveal", "Rank the flight, vote on superlatives, then reveal the winner from last place up.")
        }
        .card()
    }

    private func step(_ n: Int, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(Theme.display(16)).foregroundStyle(.white)
                .frame(width: 28, height: 28).background(Theme.amber, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                Text(body).font(.subheadline).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct JoinHint: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "link").foregroundStyle(Theme.muted)
            Text("Joining someone else's tasting? Open the link they sent you. It shows up here.")
                .font(.caption).foregroundStyle(Theme.muted)
        }
        .padding(.horizontal, 4)
    }
}
