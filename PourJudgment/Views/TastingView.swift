import CoreData
import SwiftUI
import UIKit

/// One tasting: the lineup with everyone's progress, scoring, ranking and votes,
/// host tools, and the results once revealed.
struct TastingView: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var identity: Identity
    @EnvironmentObject private var nav: AppNav
    @EnvironmentObject private var purchases: Purchases
    @ObservedObject var tasting: Tasting

    @State private var actingKey: String?
    @State private var peek = false
    @State private var pager: PagerTarget?
    @State private var sheet: Sheet?
    @State private var showReveal = false
    @State private var confirmReveal = false
    @State private var confirmDelete = false
    @State private var lastRevealed: Set<String> = []
    /// Pass-the-phone: the guest the phone is being handed to, behind a cover until they tap in.
    @State private var handoff: Taster?

    enum Sheet: String, Identifiable {
        case lineup, table, settings, paywall
        var id: String { rawValue }
    }

    struct PagerTarget: Identifiable {
        let index: Int
        var id: Int { index }
    }

    var body: some View {
        let _ = nav.revision
        let ctx = TastingContext(tasting: tasting, memberID: identity.userID, actingKey: actingKey, peek: peek,
                                 shared: persistence.isInSharedStore(tasting), canEdit: persistence.canEdit(tasting))
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                TastingHeader(tasting: tasting, ctx: ctx)

                if ctx.me == nil {
                    JoinCard(tasting: tasting, onPaywall: { sheet = .paywall })
                }
                if ctx.phoneTasters.count > 1 && tasting.stage != .revealed {
                    ScoringAsPicker(ctx: ctx, onPick: { t in
                        if t.key != ctx.acting?.key { handoff = t }
                    })
                }
                TableStrip(ctx: ctx, onManage: ctx.isHost ? { sheet = .table } : nil)

                if tasting.stage == .revealed {
                    Button { showReveal = true } label: {
                        Label("Replay the reveal", systemImage: "play.fill")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    ResultsSection(tasting: tasting, ctx: ctx)
                } else {
                    LineupSection(ctx: ctx, onOpen: { pager = PagerTarget(index: $0) }, onEdit: { sheet = .lineup })
                    if let acting = ctx.acting, !ctx.pours.isEmpty {
                        RankAndVote(ctx: ctx, taster: acting)
                    }
                    if ctx.isHost && !ctx.pours.isEmpty {
                        HostRevealCard(ctx: ctx) { confirmReveal = true }
                    } else if !ctx.pours.isEmpty {
                        Text("When everyone has ranked, the host starts the reveal and every phone plays it.")
                            .font(.caption).foregroundStyle(Theme.muted).frame(maxWidth: .infinity)
                    }
                    if !ctx.facts.board.isEmpty {
                        RunningBoard(ctx: ctx)
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 40)
        }
        .paperBackground()
        .navigationTitle(tasting.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar(ctx) }
        .sheet(item: $pager) { target in
            PourPager(tasting: tasting, startIndex: target.index, actingKey: ctx.acting?.key, peek: peek)
                .environmentObject(nav)
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .lineup: LineupEditor(tasting: tasting).environmentObject(nav)
            case .table: TableEditor(tasting: tasting, onPaywall: { sheet = .paywall }).environmentObject(nav)
            case .settings: TastingSettings(tasting: tasting).environmentObject(nav)
            case .paywall: PaywallView(tasting: tasting).environmentObject(nav)
            }
        }
        .fullScreenCover(item: $handoff) { t in
            HandoffCover(taster: t) {
                actingKey = t.key
                handoff = nil
            }
        }
        .fullScreenCover(isPresented: $showReveal) {
            RevealShow(tasting: tasting, peek: false, startStep: Demo.arg("-reveal").flatMap(Int.init) ?? -1)
                .environmentObject(nav)
        }
        .confirmationDialog("Start the reveal?", isPresented: $confirmReveal, titleVisibility: .visible) {
            Button("Reveal everything") {
                TastingStore.setPhase(.revealed, of: tasting, context: persistence.context)
                markRevealSeen()
                showReveal = true
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(revealWarning(ctx))
        }
        .alert(ctx.shared ? "Leave this tasting?" : "Delete this tasting?", isPresented: $confirmDelete) {
            Button(ctx.shared ? "Leave" : "Delete", role: .destructive) { deleteOrLeave(ctx) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(ctx.shared ? "It disappears from your phone. Your scores stay with the host."
                 : "Everyone's scores and notes for it are deleted, on every phone.")
        }
        .onAppear {
            TastingStore.mergeDuplicateTasters(in: tasting, context: persistence.context)
            lastRevealed = revealedKeys(ctx)
            if tasting.stage == .revealed && !revealSeen { showReveal = true; markRevealSeen() }
            if actingKey == nil { actingKey = ctx.me?.key }
            if let i = Demo.arg("-pour").flatMap(Int.init) { pager = PagerTarget(index: i) }
            if Demo.arg("-reveal") != nil { showReveal = true }
        }
        .onChange(of: tasting.phase) { _, phase in
            if phase == TastingPhase.revealed.rawValue && !revealSeen {
                markRevealSeen()
                showReveal = true
            }
        }
        .onChange(of: nav.revision) { _, _ in announceReveals(ctx) }
    }

    @ToolbarContentBuilder
    private func toolbar(_ ctx: TastingContext) -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if !ctx.shared, ctx.isHost, persistence.canShare, let id = persistence.cloudKitContainerID {
                ShareLink(item: TastingInvite(tastingID: tasting.objectID, containerID: id),
                          preview: SharePreview("Join \(tasting.displayTitle) on Pour Judgment")) {
                    Image(systemName: "person.badge.plus")
                }
                .accessibilityLabel("Invite people")
            }
            Menu {
                if ctx.isHost {
                    Button { sheet = .lineup } label: { Label("Edit the lineup", systemImage: "list.number") }
                    Button { sheet = .table } label: { Label("Table & guests", systemImage: "person.3") }
                    Button { sheet = .settings } label: { Label("Tasting settings", systemImage: "slider.horizontal.3") }
                    if tasting.blind && tasting.stage != .revealed {
                        Button { peek.toggle() } label: {
                            Label(peek ? "Hide bottle names" : "Peek at bottle names (only you)", systemImage: peek ? "eye.slash" : "eye")
                        }
                    }
                    Divider()
                    if tasting.stage == .revealed {
                        Button { TastingStore.setPhase(.ranking, of: tasting, context: persistence.context) } label: {
                            Label("Undo the reveal", systemImage: "arrow.uturn.backward")
                        }
                    } else if tasting.stage == .tasting {
                        Button { TastingStore.setPhase(.ranking, of: tasting, context: persistence.context) } label: {
                            Label("Move everyone to ranking", systemImage: "list.number")
                        }
                    } else {
                        Button { TastingStore.setPhase(.tasting, of: tasting, context: persistence.context) } label: {
                            Label("Back to tasting", systemImage: "arrow.uturn.backward")
                        }
                    }
                } else if ctx.me != nil {
                    Button { sheet = .table } label: { Label("Who's here", systemImage: "person.3") }
                }
                Divider()
                Button(role: .destructive) { confirmDelete = true } label: {
                    Label(ctx.shared ? "Leave tasting" : "Delete tasting", systemImage: ctx.shared ? "rectangle.portrait.and.arrow.right" : "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("Tasting options")
        }
    }

    private var revealSeenKey: String { "revealSeen." + (tasting.uuid?.uuidString ?? "") + "." + String(Int(tasting.revealStartedAt?.timeIntervalSince1970 ?? 0)) }
    private var revealSeen: Bool { UserDefaults.standard.bool(forKey: revealSeenKey) || Demo.isOn }
    private func markRevealSeen() { UserDefaults.standard.set(true, forKey: revealSeenKey) }

    private func revealWarning(_ ctx: TastingContext) -> String {
        let unscored = ctx.facts.pours.filter { !ctx.facts.waitingOn($0.id).isEmpty }.count
        let unranked = ctx.tasters.filter { $0.atTable && !$0.hasRanked }.map(\.displayName)
        var parts: [String] = []
        if unscored > 0 { parts.append("\(Format.plural(unscored, "pour")) still \(unscored == 1 ? "has" : "have") missing scores.") }
        if !unranked.isEmpty { parts.append("Not ranked yet: \(Format.names(unranked)). Their scores will stand in for a ranking.") }
        parts.append("Every score, ranking and bottle name shows on every phone, and the reveal plays from last place to first.")
        return parts.joined(separator: " ")
    }

    private func revealedKeys(_ ctx: TastingContext) -> Set<String> {
        Set(ctx.facts.pours.filter { ctx.facts.isRevealed($0.id) }.map(\.id))
    }

    /// A toast when a pour's scores reveal while I'm looking.
    private func announceReveals(_ ctx: TastingContext) {
        guard tasting.stage != .revealed else { return }
        let now = revealedKeys(ctx)
        let new = now.subtracting(lastRevealed)
        lastRevealed = now
        guard let key = new.first, let pour = ctx.pours.first(where: { $0.key == key }),
              let fact = ctx.facts.pours.first(where: { $0.id == key }) else { return }
        let avg = ctx.facts.stats(fact).avg
        nav.flash("\(ctx.label(pour)) revealed · table avg \(Format.avg(avg))")
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func deleteOrLeave(_ ctx: TastingContext) {
        if ctx.shared, let share = persistence.existingShare(for: tasting) {
            persistence.stoppedSharing(share, for: tasting)
        } else {
            TastingStore.delete(tasting, persistence: persistence)
        }
        nav.path = []
    }
}

/// Everything a tasting screen needs to know about who's looking, worked out once.
struct TastingContext {
    let tasting: Tasting
    let memberID: String
    let pours: [Pour]
    let tasters: [Taster]
    let me: Taster?
    let phoneTasters: [Taster]
    let acting: Taster?
    let isHost: Bool
    let peek: Bool
    let shared: Bool
    let canEdit: Bool
    let facts: TableFacts

    init(tasting: Tasting, memberID: String, actingKey: String?, peek: Bool, shared: Bool, canEdit: Bool) {
        self.tasting = tasting
        self.memberID = memberID
        pours = tasting.sortedPours
        tasters = tasting.sortedTasters
        me = TastingStore.me(in: tasting, memberID: memberID)
        phoneTasters = canEdit ? TastingStore.tastersOnThisPhone(tasting, memberID: memberID) : []
        acting = phoneTasters.first { $0.key == actingKey } ?? (canEdit ? me : nil) ?? phoneTasters.first
        isHost = TastingStore.isHost(memberID, of: tasting) && canEdit
        self.peek = peek && isHost
        self.shared = shared
        self.canEdit = canEdit
        facts = TastingStore.facts(tasting)
    }

    func label(_ pour: Pour) -> String { TastingStore.label(pour, peek: peek) }
    func hidden(_ pour: Pour) -> Bool { TastingStore.isHidden(pour) && !peek }
    func taster(_ key: String) -> Taster? { tasters.first { $0.key == key } }
    func name(_ key: String) -> String { taster(key)?.displayName ?? "Someone" }
    func pour(_ key: String) -> Pour? { pours.first { $0.key == key } }

    func scoredCount(_ t: Taster) -> Int {
        facts.scores.filter { $0.tasterID == t.key && $0.value > 0 }.count
    }
}

// MARK: Header

struct TastingHeader: View {
    @ObservedObject var tasting: Tasting
    let ctx: TastingContext

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text((Format.day(tasting.when) + ((tasting.place ?? "").isEmpty ? "" : " · " + tasting.place!)).uppercased())
                    .font(.system(size: 11, weight: .heavy)).tracking(1.8).foregroundStyle(Theme.brass)
                    .lineLimit(1)
                Spacer()
                PhasePill(phase: tasting.stage)
            }
            HStack(alignment: .bottom, spacing: 10) {
                Text(tasting.displayTitle).font(Theme.display(34, .black)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !ctx.pours.isEmpty {
                    GlassRow(fills: ctx.pours.prefix(5).map { p in
                        (fill: 0.55, tone: p.tone(hidden: ctx.hidden(p)))
                    }, height: 30)
                    .opacity(0.9)
                }
            }
            if !(tasting.intro ?? "").isEmpty {
                Text(tasting.intro!).font(.callout).foregroundStyle(Theme.ink.opacity(0.78))
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                if tasting.blind { tag("Blind", "eye.slash.fill") }
                tag("Out of \(tasting.scale)", "star.fill")
                tag(Format.plural(ctx.pours.count, "pour"), "drop.fill")
                if ctx.shared { tag("Invited", "link") }
            }
            PhaseTracker(phase: tasting.stage)
                .padding(.top, 6)
        }
        .padding(20)
        .heroPanel()
    }

    private func tag(_ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Color.white.opacity(0.07), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
            .foregroundStyle(Theme.ink.opacity(0.8))
    }
}

/// Tasting → Ranking → Revealed.
struct PhaseTracker: View {
    let phase: TastingPhase

    var body: some View {
        let all = TastingPhase.allCases
        let current = all.firstIndex(of: phase) ?? 0
        HStack(spacing: 6) {
            ForEach(Array(all.enumerated()), id: \.offset) { i, p in
                VStack(alignment: .leading, spacing: 6) {
                    Capsule()
                        .fill(i <= current ? AnyShapeStyle(Foil.amber) : AnyShapeStyle(Theme.line))
                        .frame(height: 5)
                        .shadow(color: i == current ? Theme.amber.opacity(0.8) : .clear, radius: 6)
                    Text((p == .revealed ? "Reveal" : p.label).uppercased())
                        .font(.system(size: 10, weight: i == current ? .heavy : .semibold)).tracking(1.2)
                        .foregroundStyle(i <= current ? Theme.ink : Theme.muted)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Stage: \(phase.label)")
    }
}

// MARK: Join

struct JoinCard: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity
    @EnvironmentObject private var nav: AppNav
    @ObservedObject var tasting: Tasting
    let onPaywall: () -> Void
    @State private var name = ""

    var body: some View {
        let full = TastingStore.isFull(tasting)
        let host = TastingStore.isHost(identity.userID, of: tasting)
        VStack(alignment: .leading, spacing: 12) {
            Text(host ? "Join your own table" : "Pull up a chair").font(Theme.display(20)).foregroundStyle(Theme.ink)
            if full {
                Text("This tasting is full (\(TastingStore.capacityLabel(tasting)) tasters). \(host ? "Make room for more to join." : "Ask the host to make room.")")
                    .font(.subheadline).foregroundStyle(Theme.muted)
                if host {
                    Button("Make room", action: onPaywall).buttonStyle(PrimaryButtonStyle())
                }
            } else {
                Text("Add yourself so you can score the pours.").font(.subheadline).foregroundStyle(Theme.muted)
                TextField("Your name", text: $name).inputBox().textInputAutocapitalization(.words)
                Button("Join as \(name.trimmingCharacters(in: .whitespaces).isEmpty ? identity.name : name)") {
                    let n = name.trimmingCharacters(in: .whitespaces).isEmpty ? identity.name : name
                    if identity.displayName.isEmpty { identity.displayName = n }
                    if TastingStore.join(tasting, memberID: identity.userID, name: n, colorHex: identity.colorHex,
                                         persistence: persistence) != nil {
                        nav.flash("Welcome to the table")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("joinTasting")
            }
        }
        .card()
        .onAppear { name = identity.displayName }
    }
}

/// Pass-the-phone: pick who's scoring on this phone right now.
struct ScoringAsPicker: View {
    let ctx: TastingContext
    let onPick: (Taster) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Ornament("Scoring on this phone as")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ctx.phoneTasters) { t in
                        let on = ctx.acting == t
                        Button {
                            onPick(t)
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } label: {
                            HStack(spacing: 6) {
                                TasterBadge(t, size: 24)
                                Text(t.displayName).font(.subheadline.weight(.medium))
                            }
                            .padding(.leading, 4).padding(.trailing, 12).frame(minHeight: 38)
                            .background(on ? Theme.amber.opacity(0.18) : Theme.card, in: Capsule())
                            .overlay(Capsule().stroke(on ? Theme.amber : Theme.line, lineWidth: on ? 2 : 1))
                            .foregroundStyle(Theme.ink)
                        }
                        .buttonStyle(PressStyle())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            Text("Tap the next person's name, then hand the phone over. Their screen opens when they tap in.")
                .font(.caption).foregroundStyle(Theme.muted)
        }
    }
}

/// Everyone at the table with how many pours they've scored.
struct TableStrip: View {
    let ctx: TastingContext
    var onManage: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Ornament("At the table · \(TastingStore.capacityLabel(ctx.tasting))") {
                if let onManage {
                    Button(action: onManage) { Text("Manage").hitTarget() }.font(.caption.weight(.semibold))
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(ctx.tasters) { t in
                        let n = ctx.scoredCount(t)
                        let done = !ctx.pours.isEmpty && n >= ctx.pours.count
                        VStack(spacing: 4) {
                            ZStack(alignment: .bottomTrailing) {
                                TasterBadge(t, size: 40)
                                    .opacity(t.atTable ? 1 : 0.4)
                                if done {
                                    Image(systemName: "checkmark.circle.fill").font(.system(size: 15))
                                        .foregroundStyle(.white, Theme.green)
                                        .offset(x: 3, y: 3)
                                }
                            }
                            Text(t.displayName).font(.caption2).foregroundStyle(Theme.ink).lineLimit(1)
                            Text(t.atTable ? "\(n)/\(ctx.pours.count)" : "away").font(.caption2).foregroundStyle(Theme.muted)
                        }
                        .frame(width: 56)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(t.displayName), \(t.atTable ? "scored \(n) of \(ctx.pours.count)" : "away from the table")")
                    }
                }
            }
        }
    }
}

/// Covers the screen while the phone changes hands, so the next guest never sees
/// the last person's scores and notes. Only they tap in.
struct HandoffCover: View {
    let taster: Taster
    let onReady: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Text("PASS THE PHONE").font(.system(size: 12, weight: .heavy)).tracking(3).foregroundStyle(Foil.gold)
            TasterBadge(taster, size: 110)
                .shadow(color: Theme.amber.opacity(0.45), radius: 24)
            Text("Hand it to \(taster.displayName)")
                .font(Theme.display(34, .black)).foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            Text("The last scores stay hidden until \(taster.displayName) taps in.")
                .font(.subheadline).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Spacer()
            Button(action: {
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                onReady()
            }) {
                Text("I'm \(taster.displayName). Let's taste")
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("handoffReady")
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .paperBackground()
        .preferredColorScheme(.dark)
    }
}

// MARK: Lineup

struct LineupSection: View {
    let ctx: TastingContext
    let onOpen: (Int) -> Void
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Ornament("The lineup") {
                if ctx.isHost {
                    Button(action: onEdit) { Text("Edit").hitTarget() }.font(.caption.weight(.semibold)).accessibilityIdentifier("editLineup")
                }
            }
            if ctx.pours.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(ctx.isHost ? "No pours yet" : "The host hasn't added pours yet").font(Theme.display(18)).foregroundStyle(Theme.ink)
                    if ctx.isHost {
                        Text("Add bottles from the library, a ready-made flight, or your own.").font(.subheadline).foregroundStyle(Theme.muted)
                        Button("Add pours", action: onEdit).buttonStyle(PrimaryButtonStyle())
                    }
                }
                .card()
            }
            ForEach(Array(ctx.pours.enumerated()), id: \.element.objectID) { i, p in
                Button { onOpen(i) } label: { PourRow(pour: p, ctx: ctx) }
                    .buttonStyle(PressStyle())
                    .accessibilityIdentifier("pour-\(i)")
            }
        }
    }
}

struct PourRow: View {
    @ObservedObject var pour: Pour
    let ctx: TastingContext

    var body: some View {
        let fact = ctx.facts.pours.first { $0.id == pour.key }
        let stats = fact.map { ctx.facts.stats($0) }
        let mine = ctx.acting.flatMap { TastingStore.score(of: $0, for: pour) }
        let waiting = fact.map { ctx.facts.waitingOn($0.id) } ?? []
        let hidden = ctx.hidden(pour)
        HStack(alignment: .center, spacing: 14) {
            let myRating = mine?.rating ?? 0
            VStack(spacing: 2) {
                PourGlass(fill: myRating > 0 ? 0.15 + 0.8 * myRating / Double(ctx.tasting.scale) : 0.05,
                          tone: pour.tone(hidden: hidden))
                    .frame(height: 46)
                Text(TastingStore.letter(of: pour))
                    .font(Theme.display(15, .heavy)).foregroundStyle(Theme.amber)
            }
            .frame(width: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(hidden ? "Pour \(TastingStore.letter(of: pour))" : pour.displayName)
                    .font(Theme.display(18, .semibold)).foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                Text(detail(hidden: hidden)).font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
                if stats?.revealed == true {
                    Label("Table avg \(Format.avg(stats?.avg))", systemImage: "eye.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.green)
                } else if !waiting.isEmpty {
                    Text("Waiting on \(Format.names(waiting.map(\.name)))").font(.caption).foregroundStyle(Theme.muted).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            ScoreBubble(value: mine?.rating ?? 0, scale: ctx.tasting.scale)
        }
        .card(padding: 14)
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .stroke(stats?.revealed == true ? Theme.green.opacity(0.6) : .clear, lineWidth: 2))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens scoring")
    }

    private func detail(hidden: Bool) -> String {
        if hidden { return "Blind · " + (ctx.tasting.showLineup ? "guess which bottle" : "guess the bottle") }
        var parts: [String] = []
        if let p = pour.proofValue { parts.append(Format.proof(p)) }
        if let a = pour.ageValue { parts.append(Format.age(a)) }
        if !(pour.style ?? "").isEmpty { parts.append(pour.style!) }
        if !pour.releaseLine.isEmpty { parts.append(pour.releaseLine) }
        return parts.joined(separator: " · ")
    }
}

/// My score in a circle, or an empty ring if not scored.
struct ScoreBubble: View {
    let value: Double
    let scale: Int
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            Circle().stroke(value > 0 ? Theme.amber : Theme.line, lineWidth: 2)
            if value > 0 {
                Circle().fill(Theme.amber.opacity(0.15))
                Text(Format.rating(value)).font(Theme.display(size * (value == value.rounded() ? 0.42 : 0.34))).foregroundStyle(Theme.amber)
                    .minimumScaleFactor(0.6).padding(.horizontal, 3)
            } else {
                Image(systemName: "plus").font(.system(size: size * 0.3, weight: .semibold)).foregroundStyle(Theme.muted)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(value > 0 ? "Your score \(Format.rating(value)) of \(scale)" : "Not scored")
    }
}

// MARK: Host

struct HostRevealCard: View {
    let ctx: TastingContext
    let onReveal: () -> Void

    var body: some View {
        let ranked = ctx.tasters.filter { $0.atTable && $0.hasRanked }.count
        let atTable = ctx.tasters.filter(\.atTable).count
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "crown.fill").foregroundStyle(Foil.gold)
                Text("Ready when you are").font(Theme.display(20)).foregroundStyle(Theme.ink)
            }
            Text("\(ranked) of \(atTable) ranked. When the table's ready, start the reveal: the winner is announced from last place to first on every phone.")
                .font(.subheadline).foregroundStyle(Theme.muted)
            Button(action: onReveal) { Label("Start the reveal", systemImage: "sparkles") }
                .buttonStyle(PrimaryButtonStyle(tint: Theme.copper))
                .accessibilityIdentifier("startReveal")
        }
        .padding(20)
        .background(Rays(color: Theme.gold).opacity(0.6).frame(width: 600, height: 600).offset(x: 140, y: -120))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .heroPanel()
    }
}

/// Revealed pours by average, while the tasting is still going.
struct RunningBoard: View {
    let ctx: TastingContext

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Ornament("Revealed so far")
            ForEach(Array(ctx.facts.board.enumerated()), id: \.element.pour.id) { i, s in
                if let p = ctx.pour(s.pour.id) {
                    HStack {
                        Text("\(i + 1)").font(Theme.display(16)).foregroundStyle(Theme.medal(i + 1)).frame(width: 22)
                        Text(ctx.label(p)).font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink)
                        Spacer()
                        Text(Format.avg(s.avg)).font(.subheadline.monospacedDigit().weight(.semibold)).foregroundStyle(Theme.amber)
                    }
                }
            }
        }
        .card()
    }
}
