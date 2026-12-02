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
                VStack(alignment: .leading, spacing: 22) {
                    let live = tastings.filter { !$0.archived && $0.stage != .revealed }
                    let done = tastings.filter { !$0.archived && $0.stage == .revealed }
                    Button { creating = true } label: {
                        Label("New tasting", systemImage: "plus")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("newTasting")

                    if tastings.isEmpty {
                        HowItWorks()
                    }
                    if !live.isEmpty {
                        section("On the table", live)
                    }
                    if !done.isEmpty {
                        section("Past tastings", done)
                    }
                    if !tastings.isEmpty {
                        JoinHint()
                    }
                }
                .padding(16)
                .padding(.bottom, 30)
            }
            .paperBackground()
            .navigationTitle("Tastings")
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

    private func section(_ title: String, _ list: [Tasting]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(title)
            ForEach(list) { t in
                NavigationLink(value: TastingRoute.tasting(t.objectID)) {
                    TastingRow(tasting: t)
                }
                .buttonStyle(PressStyle())
            }
        }
    }
}

struct TastingRow: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var nav: AppNav
    @EnvironmentObject private var identity: Identity
    @ObservedObject var tasting: Tasting

    var body: some View {
        let _ = nav.revision
        let pours = tasting.sortedPours
        let tasters = tasting.sortedTasters
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 2) {
                Text(tasting.when.formatted(.dateTime.month(.abbreviated)).uppercased())
                    .font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.amber)
                Text(tasting.when.formatted(.dateTime.day()))
                    .font(Theme.display(24)).foregroundStyle(Theme.ink)
            }
            .frame(width: 48)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(tasting.displayTitle).font(Theme.display(19, .semibold)).foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                    if tasting.blind {
                        Image(systemName: "eye.slash.fill").font(.caption).foregroundStyle(Theme.muted)
                            .accessibilityLabel("Blind")
                    }
                }
                Text(subtitle(pours: pours.count)).font(.caption).foregroundStyle(Theme.muted)
                HStack(spacing: -6) {
                    ForEach(tasters.prefix(7)) { t in
                        TasterBadge(name: t.displayName, colorHex: t.colorHex, emoji: t.emoji, size: 24)
                    }
                    if tasters.count > 7 {
                        Text("+\(tasters.count - 7)").font(.caption2.weight(.bold)).foregroundStyle(Theme.muted).padding(.leading, 10)
                    }
                }
            }
            Spacer(minLength: 0)
            PhasePill(phase: tasting.stage)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private func subtitle(pours: Int) -> String {
        var parts = [Format.plural(pours, "pour")]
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
        Text(phase.label.uppercased())
            .font(.system(size: 10, weight: .bold)).tracking(0.8)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(color.opacity(0.15), in: Capsule())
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
