import SwiftUI

/// Name the tasting, pick a ready-made flight or start blank, choose blind or
/// not and the score scale.
struct NewTastingView: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var identity: Identity
    @EnvironmentObject private var purchases: Purchases
    @EnvironmentObject private var nav: AppNav
    let onCreate: (Tasting) -> Void

    @State private var draft = TastingStore.Draft()
    @State private var flightID: String?
    @FocusState private var titleFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    FieldBlock(label: "Name") {
                        TextField("Friday Night Flight", text: $draft.title)
                            .font(Theme.display(20, .semibold))
                            .focused($titleFocused)
                            .inputBox()
                            .accessibilityIdentifier("tastingTitle")
                    }
                    HStack(spacing: 12) {
                        FieldBlock(label: "When") {
                            DatePicker("When", selection: $draft.date, displayedComponents: [.date])
                                .labelsHidden()
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        FieldBlock(label: "Where") {
                            TextField("Optional", text: $draft.place).inputBox()
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Eyebrow("Start from")
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                FlightCard(title: "Blank", blurb: "Pick the pours yourself.", count: nil, selected: flightID == nil) {
                                    pick(nil)
                                }
                                ForEach(Library.shared.flights) { f in
                                    FlightCard(title: f.title, blurb: f.blurb, count: f.bottleIDs.count, selected: flightID == f.id) {
                                        pick(f)
                                    }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        if let f = Library.shared.flights.first(where: { $0.id == flightID }) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(f.blurb).font(.subheadline).foregroundStyle(Theme.ink)
                                ForEach(Array(f.bottleIDs.enumerated()), id: \.offset) { i, id in
                                    if let b = Library.shared.bottle(id) {
                                        HStack(spacing: 8) {
                                            Text(Format.letter(i)).font(.caption.weight(.bold)).foregroundStyle(Theme.amber).frame(width: 18)
                                            Text(b.name).font(.subheadline).foregroundStyle(Theme.ink)
                                            Spacer()
                                            Text(Format.proof(b.proof, varies: b.proofVaries)).font(.caption).foregroundStyle(Theme.muted)
                                        }
                                    }
                                }
                            }
                            .card(padding: 14, fill: Theme.raised.opacity(0.5))
                        }
                        if let b = nav.newTastingBottle {
                            Label("Starts with \(b.name)", systemImage: "plus.circle.fill")
                                .font(.subheadline).foregroundStyle(Theme.amber)
                        }
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        Eyebrow("How it plays")
                        Toggle(isOn: $draft.blind) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Blind tasting").font(.body.weight(.medium))
                                Text("Pours show as Pour A, B, C until the reveal. You pour; everyone guesses.")
                                    .font(.caption).foregroundStyle(Theme.muted)
                            }
                        }
                        .accessibilityIdentifier("blindToggle")
                        if draft.blind {
                            Toggle(isOn: $draft.showLineup) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Show the lineup").font(.body.weight(.medium))
                                    Text("Everyone sees which bottles are in play, just not which letter is which. Makes guessing a game.")
                                        .font(.caption).foregroundStyle(Theme.muted)
                                }
                            }
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Score out of").font(.body.weight(.medium))
                            Picker("Score out of", selection: $draft.scale) {
                                Text("5").tag(5)
                                Text("10").tag(10)
                            }
                            .pickerStyle(.segmented)
                        }
                    }
                    .tint(Theme.amber)
                    .card()

                    HStack(spacing: 8) {
                        Image(systemName: "person.2.fill").foregroundStyle(Theme.muted)
                        Text(purchases.hasParty
                             ? "Up to \(TastingStore.partyTasters) tasters. Over \(TastingStore.partyTasters)? Add a big-tasting pass later."
                             : "Free for up to \(TastingStore.freeTasters) tasters. You can make room for more later.")
                            .font(.caption).foregroundStyle(Theme.muted)
                    }
                }
                .padding(16)
            }
            .paperBackground()
            .navigationTitle("New tasting")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        nav.newTastingBottle = nil
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create", action: create).bold().accessibilityIdentifier("createTasting")
                }
            }
        }
        .onAppear { if draft.title.isEmpty && !Demo.isOn { titleFocused = true } }
    }

    private func pick(_ f: Flight?) {
        withAnimation(.snappy) {
            flightID = f?.id
            if let f {
                draft.blind = f.blind
                if draft.title.isEmpty || Library.shared.flights.contains(where: { $0.title == draft.title }) {
                    draft.title = f.title
                }
                draft.intro = f.blurb
            } else {
                draft.intro = ""
            }
        }
    }

    private func create() {
        var d = draft
        if d.title.trimmingCharacters(in: .whitespaces).isEmpty { d.title = "Bourbon Tasting" }
        if let f = Library.shared.flights.first(where: { $0.id == flightID }) {
            d.bottles = f.bottleIDs.compactMap { Library.shared.bottle($0) }
        }
        if let b = nav.newTastingBottle, !d.bottles.contains(where: { $0.id == b.id }) { d.bottles.append(b) }
        nav.newTastingBottle = nil
        let t = TastingStore.create(d, hostID: identity.userID, hostName: identity.name, hostColor: identity.colorHex,
                                    capacity: purchases.defaultCapacity, persistence: persistence)
        onCreate(t)
    }
}

struct FlightCard: View {
    let title: String
    let blurb: String
    let count: Int?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(Theme.display(16, .semibold)).foregroundStyle(selected ? .white : Theme.ink)
                    .lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text(count.map { Format.plural($0, "pour") } ?? "Your call")
                    .font(.caption).foregroundStyle(selected ? Color.white.opacity(0.85) : Theme.muted)
            }
            .padding(12)
            .frame(width: 140, height: 92, alignment: .topLeading)
            .background(selected ? Theme.amber : Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(selected ? Theme.amber : Theme.line, lineWidth: 1))
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(blurb)
    }
}
