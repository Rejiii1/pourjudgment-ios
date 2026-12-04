import CoreData
import SwiftUI
import UIKit

/// Swipe through the pours, scoring each one.
struct PourPager: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var identity: Identity
    @EnvironmentObject private var nav: AppNav
    @ObservedObject var tasting: Tasting
    let startIndex: Int
    let actingKey: String?
    let peek: Bool
    @State private var page: Int?
    /// True while a finger is on a score slider, so the pages hold still.
    @State private var sliding = false

    private var index: Int { page ?? startIndex }

    var body: some View {
        let _ = nav.revision
        let ctx = TastingContext(tasting: tasting, memberID: identity.userID, actingKey: actingKey, peek: peek,
                                 shared: persistence.isInSharedStore(tasting), canEdit: persistence.canEdit(tasting))
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(Array(ctx.pours.enumerated()), id: \.element.objectID) { i, p in
                        PourScoreView(pour: p, ctx: ctx)
                            .containerRelativeFrame(.horizontal)
                            .id(i)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $page)
            .scrollIndicators(.hidden)
            .scrollDisabled(sliding)
            .environment(\.pagerLock, PagerLock { sliding = $0 })
            .onAppear {
                proxy.scrollTo(startIndex)
                page = startIndex
            }
            }
            .paperBackground()
            .navigationTitle(ctx.pours.indices.contains(index) ? ctx.label(ctx.pours[index]) : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }.bold()
                }
                ToolbarItem(placement: .principal) {
                    PourDots(ctx: ctx, index: Binding(get: { index }, set: { page = $0 }))
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
        }
    }
}

/// Lets a slider stop the pour pages from paging while it's being dragged.
struct PagerLock {
    var set: (Bool) -> Void = { _ in }
    init(_ set: @escaping (Bool) -> Void = { _ in }) { self.set = set }
}

private struct PagerLockKey: EnvironmentKey {
    static let defaultValue = PagerLock()
}

extension EnvironmentValues {
    var pagerLock: PagerLock {
        get { self[PagerLockKey.self] }
        set { self[PagerLockKey.self] = newValue }
    }
}

/// A, B, C … across the top: filled when scored, green ring when revealed.
struct PourDots: View {
    let ctx: TastingContext
    @Binding var index: Int

    var body: some View {
        // Up to 30 pours: scroll the dots instead of letting them push past the nav bar.
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(ctx.pours.enumerated()), id: \.element.objectID) { i, p in
                        dot(i, p).id(i)
                    }
                }
                .padding(.horizontal, 2)
            }
            .frame(maxWidth: 32 * 7)
            .fixedSize(horizontal: ctx.pours.count <= 7, vertical: false)
            .onAppear { proxy.scrollTo(index, anchor: .center) }
            .onChange(of: index) { _, i in withAnimation { proxy.scrollTo(i, anchor: .center) } }
        }
    }

    private func dot(_ i: Int, _ p: Pour) -> some View {
        let scored = (ctx.acting.flatMap { TastingStore.score(of: $0, for: p) }?.value ?? 0) > 0
        let revealed = ctx.facts.isRevealed(p.key)
        return Button { withAnimation { index = i } } label: {
            Text(TastingStore.letter(of: p))
                .font(.system(size: 12, weight: .bold))
                .frame(width: 26, height: 26)
                .background(scored ? Theme.amber : Theme.card, in: Circle())
                .foregroundStyle(scored ? .white : Theme.muted)
                .overlay(Circle().stroke(revealed ? Theme.green : (i == index ? Theme.ink : Theme.line), lineWidth: revealed || i == index ? 2 : 1))
                .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Pour \(TastingStore.letter(of: p))\(scored ? ", scored" : "")\(revealed ? ", revealed" : "")")
    }
}

struct PourScoreView: View {
    @Environment(\.persistence) private var persistence
    @ObservedObject var pour: Pour
    let ctx: TastingContext
    @State private var showNotes = false

    var body: some View {
        let hidden = ctx.hidden(pour)
        let score = ctx.acting.flatMap { TastingStore.score(of: $0, for: pour) }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PourHeader(pour: pour, ctx: ctx, hidden: hidden)
                if ctx.isHost { HostPourControls(pour: pour, ctx: ctx) }
                if let acting = ctx.acting {
                    ScorePad(pour: pour, taster: acting, ctx: ctx, score: score)
                        .id([pour.objectID, acting.objectID])
                    NotesEditor(pour: pour, taster: acting, score: score, hidden: hidden, ctx: ctx)
                        .id([pour.objectID, acting.objectID])
                } else {
                    Text(ctx.canEdit ? "Join the tasting to score." : "You can look but not score in this tasting.")
                        .font(.subheadline).foregroundStyle(Theme.muted).card()
                }
                if !hidden && !((pour.nose ?? "") + (pour.palate ?? "") + (pour.finish ?? "")).isEmpty {
                    LibraryNotes(pour: pour, scored: (score?.value ?? 0) > 0, show: $showNotes)
                }
                TableScores(pour: pour, ctx: ctx)
            }
            .padding(16)
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

struct PourHeader: View {
    @ObservedObject var pour: Pour
    let ctx: TastingContext
    let hidden: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(TastingStore.letter(of: pour))
                .font(Theme.display(44)).foregroundStyle(Theme.amber)
                .frame(minWidth: 44)
            VStack(alignment: .leading, spacing: 6) {
                Text(hidden ? "Pour \(TastingStore.letter(of: pour))" : pour.displayName)
                    .font(Theme.display(26)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if hidden {
                    Text("Blind. Trust your nose.").font(.subheadline).foregroundStyle(Theme.muted)
                } else {
                    let facts = [pour.producer ?? "", pour.proofValue.map { Format.proof($0) } ?? "",
                                 pour.ageValue.map { Format.age($0) } ?? "", Format.price(pour.price), pour.releaseLine].filter { !$0.isEmpty }
                    if !facts.isEmpty {
                        Text(facts.joined(separator: " · ")).font(.subheadline).foregroundStyle(Theme.muted)
                    }
                    if !(pour.mashBill ?? "").isEmpty || !(pour.style ?? "").isEmpty {
                        Text([pour.style ?? "", pour.mashBill ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(Theme.muted)
                    }
                }
            }
        }
    }
}

/// Reveal now / hide / auto, and showing a blind pour's name early.
struct HostPourControls: View {
    @Environment(\.persistence) private var persistence
    @ObservedObject var pour: Pour
    let ctx: TastingContext

    var body: some View {
        let o = RevealOverride(rawValue: Int(pour.revealOverride)) ?? .auto
        HStack(spacing: 8) {
            Image(systemName: "crown.fill").foregroundStyle(Theme.gold).font(.caption)
            Menu {
                Button { TastingStore.setOverride(.shown, for: pour, context: persistence.context) } label: {
                    Label("Reveal scores now", systemImage: "eye")
                }
                Button { TastingStore.setOverride(.hidden, for: pour, context: persistence.context) } label: {
                    Label("Keep scores hidden", systemImage: "eye.slash")
                }
                Button { TastingStore.setOverride(.auto, for: pour, context: persistence.context) } label: {
                    Label("Auto: when everyone's scored", systemImage: "wand.and.stars")
                }
            } label: {
                Label(o == .auto ? "Scores: auto" : (o == .shown ? "Scores: shown" : "Scores: hidden"), systemImage: "slider.horizontal.3")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Theme.raised, in: Capsule())
            }
            if ctx.tasting.blind && ctx.tasting.stage != .revealed {
                Button {
                    pour.nameRevealed.toggle()
                    TastingStore.save(persistence.context)
                } label: {
                    Label(pour.nameRevealed ? "Name shown" : "Show name", systemImage: pour.nameRevealed ? "tag.fill" : "tag")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(pour.nameRevealed ? Theme.amber.opacity(0.2) : Theme.raised, in: Capsule())
                }
            }
            Spacer()
        }
        .foregroundStyle(Theme.ink)
    }
}

/// The big 1–5 (or 1–10) buttons.
struct ScorePad: View {
    @Environment(\.persistence) private var persistence
    let pour: Pour
    let taster: Taster
    let ctx: TastingContext
    let score: Score?
    /// While a finger is on the slider. Saved once, when it lifts.
    @State private var dragging: Double?
    /// What was last saved here, so the number never flickers back while iCloud catches up.
    @State private var committed: Double?
    @State private var showScale = false
    @State private var water: Bool?

    var body: some View {
        let t = ctx.tasting
        let saved = committed ?? score.map { t.rating($0.value) } ?? 0
        let shown = dragging ?? saved
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Eyebrow(ctx.phoneTasters.count > 1 ? "\(taster.displayName)'s score" : "Your score")
                Spacer()
                if saved > 0 && dragging == nil {
                    Button { commit(0) } label: { Text("Clear").hitTarget() }
                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                        .buttonStyle(.plain)
                }
            }
            HStack(alignment: .center, spacing: 18) {
                PourGlass(fill: shown > 0 ? 0.12 + 0.86 * (shown - 1) / max(1, Double(t.scale) - 1) : 0.03,
                          tone: pour.tone(hidden: ctx.hidden(pour)), animated: true, outline: Color.white.opacity(0.6))
                    .frame(height: 128)
                    .shadow(color: Theme.amber.opacity(shown > 0 ? 0.45 : 0), radius: 22, y: 8)
                    .animation(.spring(duration: 0.5, bounce: 0.25), value: shown)
                VStack(alignment: .leading, spacing: 2) {
                    Text(shown > 0 ? Format.rating(shown) : "–")
                        .font(Theme.display(68, .black)).monospacedDigit()
                        .foregroundStyle(shown > 0 ? AnyShapeStyle(Foil.gold) : AnyShapeStyle(Theme.muted.opacity(0.5)))
                        .contentTransition(.numericText(value: shown))
                    Text(shown > 0 ? Format.scoreWord(shown, scale: t.scale) : "Slide to score")
                        .font(Theme.display(22)).foregroundStyle(Theme.ink)
                        .contentTransition(.opacity)
                    Text(t.halfPoints ? "1 to 10 · half points count" : "out of \(t.scale)")
                        .font(.caption).foregroundStyle(Theme.muted)
                        .padding(.top, 2)
                }
                Spacer(minLength: 0)
            }
            .animation(.snappy(duration: 0.18), value: shown)
            .accessibilityHidden(true)
            RatingSlider(value: shown, top: Double(t.scale), step: t.halfPoints ? 0.5 : 1,
                         onChange: { dragging = $0 }, onCommit: { dragging = nil; commit($0) })
            if t.scale == 10 {
                Button {
                    withAnimation(.snappy(duration: 0.25)) { showScale.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Text("The scale").font(.caption.weight(.semibold))
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold))
                            .rotationEffect(.degrees(showScale ? 180 : 0))
                    }
                    .foregroundStyle(Theme.amber)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if showScale { ScaleLegend(current: shown) }
            }
            Rectangle().fill(Theme.line).frame(height: 1)
            Toggle(isOn: Binding(get: { water ?? score?.water ?? false }, set: { v in
                water = v
                TastingStore.edit(taster, pour, persistence: persistence) { $0.water = v }
            })) {
                Label("Added water", systemImage: "drop.fill").font(.subheadline)
            }
            .tint(Theme.amber)
        }
        .padding(20)
        .heroPanel()
    }

    private func commit(_ v: Double) {
        committed = v
        let raw = v > 0 ? ctx.tasting.raw(v) : 0
        TastingStore.edit(taster, pour, persistence: persistence) { $0.value = raw }
        Haptics.tap(v > 0 ? .medium : .light)
    }
}

enum Haptics {
    private static let selection = UISelectionFeedbackGenerator()
    static func tick() { selection.selectionChanged() }
    static func tap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
}

/// A big custom slider: 1 to `top`, a tick at every step, numbers under the whole points,
/// a click on every step. Grabs horizontal drags before the pour pager can.
struct RatingSlider: View {
    let value: Double
    let top: Double
    let step: Double
    let onChange: (Double) -> Void
    let onCommit: (Double) -> Void
    @State private var last: Double = 0
    @Environment(\.pagerLock) private var pagerLock

    private let thumb: CGFloat = 30

    var body: some View {
        GeometryReader { g in
            let w = max(1, g.size.width - thumb)
            let frac = value > 0 ? (value - 1) / (top - 1) : 0
            let steps = Int(((top - 1) / step).rounded())
            ZStack(alignment: .topLeading) {
                Capsule().fill(Theme.line.opacity(0.9))
                    .frame(width: w, height: 8).offset(x: thumb / 2, y: 11)
                if value > 0 {
                    Capsule()
                        .fill(LinearGradient(colors: [Theme.amber.opacity(0.5), Theme.amber, Theme.gold], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(8, w * frac), height: 8).offset(x: thumb / 2, y: 11)
                        .shadow(color: Theme.amber.opacity(0.7), radius: 8)
                }
                ForEach(0...steps, id: \.self) { i in
                    let v = 1 + Double(i) * step
                    let whole = v == v.rounded()
                    let x = thumb / 2 + w * CGFloat(i) / CGFloat(max(1, steps))
                    Capsule().fill(v <= value ? Color.white.opacity(0.7) : Theme.muted.opacity(0.35))
                        .frame(width: 2, height: whole ? 8 : 4)
                        .offset(x: x - 1, y: whole ? 11 : 13)
                    if whole {
                        Text(Format.rating(v))
                            .font(.system(size: 12, weight: v == value ? .bold : .medium, design: .rounded))
                            .foregroundStyle(v == value ? Theme.amber : Theme.muted)
                            .fixedSize()
                            .frame(width: 24)
                            .offset(x: x - 12, y: 38)
                    }
                }
                Circle()
                    .fill(value > 0 ? AnyShapeStyle(Foil.gold) : AnyShapeStyle(Theme.card))
                    .overlay(Circle().strokeBorder(Color.white.opacity(value > 0 ? 0.6 : 0.2), lineWidth: 1.5))
                    .overlay(Circle().fill(Color.black.opacity(0.18)).frame(width: 8, height: 8).opacity(value > 0 ? 1 : 0))
                    .shadow(color: (value > 0 ? Theme.gold : Color.black).opacity(0.45), radius: 10, y: 3)
                    .frame(width: thumb, height: thumb)
                    .scaleEffect(value > 0 ? 1 : 0.85)
                    .opacity(value > 0 ? 1 : 0.6)
                    .offset(x: w * frac, y: 0)
            }
            .frame(width: g.size.width, height: 58, alignment: .topLeading)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { d in
                        let v = snap(d.location.x, width: w)
                        if last == 0 { pagerLock.set(true) }
                        if v != last { last = v; Haptics.tick() }
                        onChange(v)
                    }
                    .onEnded { d in
                        let v = snap(d.location.x, width: w)
                        last = 0
                        pagerLock.set(false)
                        onCommit(v)
                    }
            )
        }
        .frame(height: 58)
        .accessibilityElement()
        .accessibilityLabel("Score")
        .accessibilityValue(value > 0 ? "\(Format.rating(value)), \(Format.scoreWord(value, scale: Int(top)))" : "Not scored")
        .accessibilityAdjustableAction { dir in
            let base = value > 0 ? value : 1 - step
            switch dir {
            case .increment: onCommit(min(top, base + step))
            case .decrement: onCommit(max(1, base - step))
            @unknown default: break
            }
        }
        .accessibilityIdentifier("score-slider")
    }

    private func snap(_ x: CGFloat, width: CGFloat) -> Double {
        let f = min(1, max(0, Double((x - thumb / 2) / width)))
        let raw = 1 + f * (top - 1)
        return min(top, max(1, (raw / step).rounded() * step))
    }
}

/// The take scale, 1 to 10, with the current score's row lit up.
struct ScaleLegend: View {
    let current: Double

    var body: some View {
        let lit = current > 0 ? Int((current + 1e-6).rounded(.down)) : -1
        VStack(spacing: 2) {
            ForEach((1...10).reversed(), id: \.self) { n in
                HStack(spacing: 12) {
                    Text("\(n)").font(Theme.display(16)).monospacedDigit()
                        .foregroundStyle(n == lit ? .white : Theme.amber)
                        .frame(width: 28, height: 26)
                        .background(n == lit ? Theme.amber : Theme.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    Text(Format.words[n]).font(.subheadline.weight(n == lit ? .semibold : .regular))
                        .foregroundStyle(n == lit ? Theme.ink : Theme.muted)
                    Spacer()
                }
                .padding(.vertical, 2)
            }
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

/// Flavor tags, nose / palate / finish, a comment, and blind guesses. Text saves
/// a moment after typing stops, so every keystroke isn't an iCloud upload.
struct NotesEditor: View {
    @Environment(\.persistence) private var persistence
    let pour: Pour
    let taster: Taster
    let score: Score?
    let hidden: Bool
    let ctx: TastingContext

    @State private var nose = ""
    @State private var palate = ""
    @State private var finish = ""
    @State private var comment = ""
    @State private var guessText = ""
    @State private var proofText = ""
    @State private var loadedFor: NSManagedObjectID?
    @State private var allFlavors = false
    /// The tags as shown. The screen owns them while it's open, so a tap shows at once
    /// even before Core Data hands the view a fresh Score.
    @State private var tags: [String] = []
    /// What this screen last saved. The Score passed in can be a step behind, so
    /// comparing against it could skip a save (like clearing a note back to empty).
    @State private var lastSaved: [String]?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Eyebrow("Flavors")
                    Spacer()
                    Button(allFlavors ? "Fewer" : "All flavors") { withAnimation(.snappy) { allFlavors.toggle() } }
                        .font(.caption.weight(.semibold))
                }
                let groups = allFlavors ? Flavor.groups : Array(Flavor.groups.prefix(4))
                ForEach(groups, id: \.name) { g in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(g.name).font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                        FlowLayout(spacing: 6) {
                            ForEach(allFlavors ? g.tags : Array(g.tags.prefix(6)), id: \.self) { tag in
                                let on = tags.contains(tag)
                                Button {
                                    var next = tags
                                    if on { next.removeAll { $0 == tag } } else { next.append(tag) }
                                    withAnimation(.snappy(duration: 0.18)) { tags = next }
                                    TastingStore.edit(taster, pour, persistence: persistence) { $0.tags = Flavor.join(next) }
                                    Haptics.tick()
                                } label: {
                                    Text(tag).font(.footnote.weight(.medium))
                                        .padding(.horizontal, 12).frame(minHeight: 34)
                                        .background {
                                            if on {
                                                Capsule().fill(Foil.amber).shadow(color: Theme.amber.opacity(0.35), radius: 5, y: 2)
                                            } else {
                                                Capsule().fill(Theme.raised)
                                            }
                                        }
                                        .foregroundStyle(on ? Color(hex: 0xFFF7EA) : Theme.ink)
                                        .contentShape(Capsule())
                                }
                                .buttonStyle(PressStyle())
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                }
            }
            .card()

            VStack(alignment: .leading, spacing: 12) {
                Eyebrow("Your notes")
                noteField("Nose", "What you smell", $nose)
                noteField("Palate", "What you taste", $palate)
                noteField("Finish", "How it ends", $finish)
                noteField("Comment", "The hot take for the table", $comment)
            }
            .card()

            if ctx.tasting.blind && hidden {
                guessCard
            }
        }
        .onAppear(perform: load)
        .onChange(of: taster.objectID) { _, _ in loadedFor = nil; load() }
        .task(id: [nose, palate, finish, comment, guessText, proofText]) {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            saveText()
        }
        .onDisappear(perform: saveText)
    }

    private var guessCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Eyebrow("Your guess")
                Spacer()
                Text("3 pts for the bottle, 2 for proof within 2").font(.caption2).foregroundStyle(Theme.muted)
            }
            if ctx.tasting.showLineup {
                let lineup = Array(Set(ctx.pours.map(\.displayName))).sorted()
                Menu {
                    Button("No guess") { guessText = "" }
                    ForEach(lineup, id: \.self) { name in Button(name) { guessText = name } }
                } label: {
                    HStack {
                        Text(guessText.isEmpty ? "Which bottle is it?" : guessText)
                            .foregroundStyle(guessText.isEmpty ? Theme.muted : Theme.ink)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").foregroundStyle(Theme.muted)
                    }
                    .inputBox()
                }
            } else {
                TextField("Which bottle is it?", text: $guessText).inputBox()
            }
            HStack {
                Text("Proof").font(.subheadline)
                TextField("e.g. 100", text: $proofText).keyboardType(.decimalPad).inputBox().frame(maxWidth: 120)
                Spacer()
            }
        }
        .card()
    }

    private func noteField(_ label: String, _ prompt: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(Theme.amber)
            TextField(prompt, text: text, axis: .vertical)
                .lineLimit(1...5)
                .padding(.vertical, 10)
                .inputBox()
        }
    }

    private func load() {
        guard loadedFor != taster.objectID else { return }
        loadedFor = taster.objectID
        tags = score?.tagList ?? []
        nose = score?.nose ?? ""
        palate = score?.palate ?? ""
        finish = score?.finish ?? ""
        comment = score?.comment ?? ""
        guessText = score?.guess ?? ""
        proofText = (score?.guessProof ?? 0) > 0 ? Format.number(score!.guessProof) : ""
        lastSaved = textState
    }

    private var textState: [String] { [nose, palate, finish, comment, guessText, proofText] }

    private func saveText() {
        let proof = Double(proofText.replacingOccurrences(of: ",", with: ".")) ?? 0
        // Unchanged since the last save (or since it loaded, so an untouched pour gets no empty record).
        guard let lastSaved, textState != lastSaved else { return }
        self.lastSaved = textState
        TastingStore.edit(taster, pour, persistence: persistence) { s in
            s.nose = String(nose.prefix(Limits.longText))
            s.palate = String(palate.prefix(Limits.longText))
            s.finish = String(finish.prefix(Limits.longText))
            s.comment = String(comment.prefix(Limits.longText))
            s.guess = String(guessText.prefix(Limits.title))
            s.guessProof = max(0, min(200, proof))
        }
    }
}

/// The library's notes for this bottle, tucked away until you've scored so they don't steer you.
struct LibraryNotes: View {
    let pour: Pour
    let scored: Bool
    @Binding var show: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Eyebrow("Notes from the library")
                Spacer()
                if !(show || scored) {
                    Button("Peek") { withAnimation { show = true } }.font(.caption.weight(.semibold))
                }
            }
            if show || scored {
                NotesGrid(nose: pour.nose ?? "", palate: pour.palate ?? "", finish: pour.finish ?? "")
                if !(pour.note ?? "").isEmpty {
                    Text(pour.note!).font(.subheadline.italic()).foregroundStyle(Theme.muted)
                        .padding(.leading, 10)
                        .overlay(alignment: .leading) { Rectangle().fill(Theme.amber).frame(width: 2) }
                }
            } else {
                Text("Score it first so the notes don't steer you.").font(.subheadline).foregroundStyle(Theme.muted)
            }
        }
        .card(fill: Theme.raised.opacity(0.5))
    }
}

struct NotesGrid: View {
    let nose: String
    let palate: String
    let finish: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach([NoteLine("Nose", nose), NoteLine("Palate", palate), NoteLine("Finish", finish)].filter { !$0.text.isEmpty }) { line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(line.label.uppercased()).font(.system(size: 10, weight: .bold)).tracking(1.2).foregroundStyle(Theme.amber)
                        .frame(width: 52, alignment: .leading)
                    Text(line.text).font(.subheadline).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

struct NoteLine: Identifiable {
    let label: String
    let text: String
    init(_ label: String, _ text: String?) {
        self.label = label
        self.text = text ?? ""
    }
    var id: String { label }
}

/// Who has scored, and once revealed, everyone's scores and notes.
struct TableScores: View {
    let pour: Pour
    let ctx: TastingContext

    var body: some View {
        let revealed = ctx.facts.isRevealed(pour.key)
        let scorers = ctx.facts.scorers(of: pour.key)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Eyebrow(revealed ? "The table" : "Scores hidden until everyone's in")
                Spacer()
                if revealed, let fact = ctx.facts.pours.first(where: { $0.id == pour.key }) {
                    Text("avg \(Format.avg(ctx.facts.stats(fact).avg))").font(.subheadline.weight(.bold)).foregroundStyle(Theme.green)
                }
            }
            if revealed {
                ForEach(ctx.tasters) { t in
                    if let s = TastingStore.score(of: t, for: pour), s.value > 0 || s.hasNotes {
                        RevealedScoreRow(taster: t, score: s, scale: ctx.tasting.scale, showGuess: ctx.tasting.blind, pour: pour)
                    }
                }
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(ctx.tasters.filter(\.atTable)) { t in
                        let done = scorers.contains(t.key)
                        HStack(spacing: 6) {
                            TasterBadge(t, size: 22)
                            Text(t.displayName).font(.footnote)
                            Image(systemName: done ? "checkmark.circle.fill" : "hourglass")
                                .font(.caption).foregroundStyle(done ? Theme.green : Theme.muted)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Theme.raised, in: Capsule())
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(t.displayName) \(done ? "has scored" : "hasn't scored yet")")
                    }
                }
            }
        }
        .card()
    }
}

struct RevealedScoreRow: View {
    let taster: Taster
    let score: Score
    let scale: Int
    let showGuess: Bool
    let pour: Pour

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            TasterBadge(taster, size: 30)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(taster.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                    if score.water { Image(systemName: "drop.fill").font(.caption2).foregroundStyle(Theme.muted) }
                    Spacer()
                    if score.value > 0 {
                        Text(Format.rating(score.rating)).font(Theme.display(20)).foregroundStyle(Theme.amber)
                        + Text("/\(scale)").font(.caption).foregroundStyle(Theme.muted)
                    }
                }
                ForEach([NoteLine("Nose", score.nose), NoteLine("Palate", score.palate), NoteLine("Finish", score.finish)].filter { !$0.text.isEmpty }) { line in
                    (Text(line.label + " ").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted) + Text(line.text).font(.caption).foregroundStyle(Theme.ink))
                }
                if let c = score.comment, !c.isEmpty {
                    Text("“\(c)”").font(.subheadline.italic()).foregroundStyle(Theme.ink)
                }
                if !score.tagList.isEmpty {
                    Text(score.tagList.joined(separator: " · ")).font(.caption).foregroundStyle(Theme.muted)
                }
                if showGuess, !(score.guess ?? "").isEmpty || score.guessProof > 0 {
                    let fact = PourFact(id: pour.key, index: 0, name: pour.name ?? "", bottleID: pour.bottleID ?? "", proof: pour.proofValue,
                                        fullName: pour.displayName)
                    let sf = ScoreFact(tasterID: "", pourID: "", value: 0, guess: score.guess ?? "", guessProof: score.guessProof > 0 ? score.guessProof : nil)
                    let pts = TableFacts.guessPoints(sf, pour: fact)
                    Text("Guessed \([score.guess ?? "", score.guessProof > 0 ? Format.proof(score.guessProof) : ""].filter { !$0.isEmpty }.joined(separator: ", ")) · \(Format.plural(pts, "pt"))")
                        .font(.caption).foregroundStyle(pts > 0 ? Theme.green : Theme.muted)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
