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
    @State private var index = 0

    var body: some View {
        let _ = nav.revision
        let ctx = TastingContext(tasting: tasting, memberID: identity.userID, actingKey: actingKey, peek: peek,
                                 shared: persistence.isInSharedStore(tasting), canEdit: persistence.canEdit(tasting))
        NavigationStack {
            TabView(selection: $index) {
                ForEach(Array(ctx.pours.enumerated()), id: \.element.objectID) { i, p in
                    PourScoreView(pour: p, ctx: ctx)
                        .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .paperBackground()
            .navigationTitle(ctx.pours.indices.contains(index) ? ctx.label(ctx.pours[index]) : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }.bold()
                }
                ToolbarItem(placement: .principal) {
                    PourDots(ctx: ctx, index: $index)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
        }
        .onAppear { index = startIndex }
    }
}

/// A, B, C … across the top: filled when scored, green ring when revealed.
struct PourDots: View {
    let ctx: TastingContext
    @Binding var index: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(ctx.pours.enumerated()), id: \.element.objectID) { i, p in
                let scored = (ctx.acting.flatMap { TastingStore.score(of: $0, for: p) }?.value ?? 0) > 0
                let revealed = ctx.facts.isRevealed(p.key)
                Button { withAnimation { index = i } } label: {
                    Text(TastingStore.letter(of: p))
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 26, height: 26)
                        .background(scored ? Theme.amber : Theme.card, in: Circle())
                        .foregroundStyle(scored ? .white : Theme.muted)
                        .overlay(Circle().stroke(revealed ? Theme.green : (i == index ? Theme.ink : Theme.line), lineWidth: revealed || i == index ? 2 : 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pour \(TastingStore.letter(of: p))\(scored ? ", scored" : "")\(revealed ? ", revealed" : "")")
            }
        }
    }
}

struct PourScoreView: View {
    @Environment(\.persistence) private var persistence
    @ObservedObject var pour: Pour
    let ctx: TastingContext
    @State private var showNotes = false

    var body: some View {
        let hidden = ctx.hidden(pour)
        let revealed = ctx.facts.isRevealed(pour.key)
        let score = ctx.acting.flatMap { TastingStore.score(of: $0, for: pour) }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PourHeader(pour: pour, ctx: ctx, hidden: hidden)
                if ctx.isHost { HostPourControls(pour: pour, ctx: ctx) }
                if let acting = ctx.acting {
                    ScorePad(pour: pour, taster: acting, ctx: ctx, score: score, locked: revealed && (score?.value ?? 0) > 0)
                    NotesEditor(pour: pour, taster: acting, score: score, hidden: hidden, ctx: ctx)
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
                                 pour.ageValue.map { Format.age($0) } ?? "", Format.price(pour.price)].filter { !$0.isEmpty }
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
    let locked: Bool

    var body: some View {
        let scale = ctx.tasting.scale
        let value = Int(score?.value ?? 0)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Eyebrow(ctx.phoneTasters.count > 1 ? "\(taster.displayName)'s score" : "Your score")
                if value > 0 {
                    Text(Format.scoreWord(value, scale: scale)).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.amber)
                }
                Spacer()
                if locked {
                    Label("Locked", systemImage: "lock.fill").font(.caption).foregroundStyle(Theme.muted)
                }
            }
            let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 5)
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(1...scale, id: \.self) { n in
                    let on = value == n
                    Button {
                        guard !locked else { return }
                        TastingStore.edit(taster, pour, persistence: persistence) { $0.value = on ? 0 : Int64(n) }
                        UIImpactFeedbackGenerator(style: on ? .light : .medium).impactOccurred()
                    } label: {
                        Text("\(n)")
                            .font(Theme.display(scale == 10 ? 22 : 26))
                            .frame(maxWidth: .infinity, minHeight: scale == 10 ? 50 : 62)
                            .background(on ? Theme.amber : Theme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(on ? .white : Theme.ink)
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(on ? Theme.amber : Theme.line, lineWidth: 1))
                    }
                    .buttonStyle(PressStyle())
                    .disabled(locked)
                    .opacity(locked && !on ? 0.45 : 1)
                    .accessibilityLabel("\(n), \(Format.scoreWord(n, scale: scale))")
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("score-\(n)")
                }
            }
            HStack {
                Text(Format.scoreWord(1, scale: scale)).font(.caption2).foregroundStyle(Theme.muted)
                Spacer()
                Text(Format.scoreWord(scale, scale: scale)).font(.caption2).foregroundStyle(Theme.muted)
            }
            Toggle(isOn: Binding(get: { score?.water ?? false }, set: { v in
                TastingStore.edit(taster, pour, persistence: persistence) { $0.water = v }
            })) {
                Label("Added water", systemImage: "drop.fill").font(.subheadline)
            }
            .tint(Theme.amber)
        }
        .card()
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

    var body: some View {
        let tags = score?.tagList ?? []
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
                                    TastingStore.edit(taster, pour, persistence: persistence) { $0.tags = Flavor.join(next) }
                                    UISelectionFeedbackGenerator().selectionChanged()
                                } label: {
                                    Text(tag).font(.footnote.weight(.medium))
                                        .padding(.horizontal, 10).frame(minHeight: 32)
                                        .background(on ? Theme.amber : Theme.raised, in: Capsule())
                                        .foregroundStyle(on ? .white : Theme.ink)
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
        .onChange(of: score?.objectID) { _, _ in load() }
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
        guard loadedFor != score?.objectID || loadedFor == nil else { return }
        loadedFor = score?.objectID
        nose = score?.nose ?? ""
        palate = score?.palate ?? ""
        finish = score?.finish ?? ""
        comment = score?.comment ?? ""
        guessText = score?.guess ?? ""
        proofText = (score?.guessProof ?? 0) > 0 ? Format.number(score!.guessProof) : ""
    }

    private func saveText() {
        let proof = Double(proofText.replacingOccurrences(of: ",", with: ".")) ?? 0
        let current = (score?.nose ?? "", score?.palate ?? "", score?.finish ?? "", score?.comment ?? "", score?.guess ?? "", score?.guessProof ?? 0)
        let next = (nose, palate, finish, comment, guessText, max(0, min(200, proof)))
        guard current != next else { return }
        // Nothing typed and no score yet: don't create an empty record.
        if score == nil && [nose, palate, finish, comment, guessText].allSatisfy(\.isEmpty) && proof == 0 { return }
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
                            TasterBadge(name: t.displayName, colorHex: t.colorHex, emoji: t.emoji, size: 22)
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
            TasterBadge(name: taster.displayName, colorHex: taster.colorHex, emoji: taster.emoji, size: 30)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(taster.displayName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                    if score.water { Image(systemName: "drop.fill").font(.caption2).foregroundStyle(Theme.muted) }
                    Spacer()
                    if score.value > 0 {
                        Text("\(score.value)").font(Theme.display(20)).foregroundStyle(Theme.amber)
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
                    let fact = PourFact(id: pour.key, index: 0, name: pour.name ?? "", bottleID: pour.bottleID ?? "", proof: pour.proofValue)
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
