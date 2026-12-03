import CoreData
import PhotosUI
import SwiftUI
import UIKit

/// The built-in library plus my own bottles, my shelf and wish list.
struct LibraryView: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var nav: AppNav
    @FetchRequest(fetchRequest: TastingStore.customBottlesRequest) private var customs: FetchedResults<CustomBottle>
    @FetchRequest(fetchRequest: TastingStore.marksRequest) private var marks: FetchedResults<BottleMark>
    @State private var query = ""
    @State private var scope: Scope = .all
    @State private var style: String?
    @State private var tier: PriceTier?
    @State private var sort: Sort = .name
    @State private var adding = false

    enum Scope: String, CaseIterable, Identifiable {
        case all = "All", mine = "Mine", shelf = "Shelf", wish = "Wish list"
        var id: String { rawValue }
    }

    enum Sort: String, CaseIterable, Identifiable {
        case name = "Name", proof = "Proof", price = "Price"
        var id: String { rawValue }
    }

    var body: some View {
        let mine = customs.map(\.asBottle)
        let shelfIDs = Set(marks.filter(\.onShelf).compactMap(\.bottleID))
        let wishIDs = Set(marks.filter(\.wanted).compactMap(\.bottleID))
        let base: [Bottle] = switch scope {
        case .all: mine + Library.shared.bottles
        case .mine: mine
        case .shelf: (mine + Library.shared.bottles).filter { shelfIDs.contains($0.id) }
        case .wish: (mine + Library.shared.bottles).filter { wishIDs.contains($0.id) }
        }
        let results = sorted(Library.search(base, query: query, style: style, tier: tier))
        List {
            Section {
                Picker("Show", selection: $scope) {
                    ForEach(Scope.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Menu {
                            Picker("Sort", selection: $sort) { ForEach(Sort.allCases) { Text($0.rawValue).tag($0) } }
                            Picker("Price", selection: $tier) {
                                Text("Any price").tag(PriceTier?.none)
                                ForEach(PriceTier.allCases.filter { $0 != .unknown }) { Text($0.range).tag(PriceTier?.some($0)) }
                            }
                        } label: {
                            Label(tier?.range ?? "Sort & price", systemImage: "line.3.horizontal.decrease.circle")
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 12).frame(minHeight: 38)
                                .background(tier == nil ? Theme.card : Theme.amber.opacity(0.2), in: Capsule())
                                .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
                        }
                        ForEach(Library.shared.styles, id: \.self) { s in
                            Chip(title: s, selected: style == s) { style = style == s ? nil : s }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }
            Section {
                ForEach(results) { b in
                    NavigationLink { BottleDetail(bottle: b) } label: {
                        BottleRow(bottle: b, onShelf: shelfIDs.contains(b.id), wanted: wishIDs.contains(b.id))
                    }
                }
            } header: {
                Text(Format.plural(results.count, "bottle"))
            } footer: {
                if results.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(emptyText)
                        Button("Add your own bottle") { adding = true }.font(.subheadline.weight(.semibold))
                    }
                } else {
                    Text("Notes are a starting point, not gospel. Batches and barrels vary, and prices are rough US retail.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .paperBackground()
        .searchable(text: $query, prompt: "Bourbon, distillery, flavor…")
        .navigationTitle("Library")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { adding = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add your own bottle")
            }
        }
        .sheet(isPresented: $adding) {
            CustomBottleEditor(existing: nil) { _ in nav.flash("Added to your bottles") }
        }
    }

    private var emptyText: String {
        switch scope {
        case .mine: "Bottles you add show up here, private to you."
        case .shelf: "Mark bottles you own as On my shelf to plan tastings from what you have."
        case .wish: "Mark bottles you want to try. Handy in the liquor store."
        case .all: "Nothing matches. Not every bottle is here yet, so add it yourself."
        }
    }

    private func sorted(_ list: [Bottle]) -> [Bottle] {
        switch sort {
        case .name: list
        case .proof: list.sorted { $0.proof > $1.proof }
        case .price: list.sorted { ($0.price == 0 ? Int.max : $0.price) < ($1.price == 0 ? Int.max : $1.price) }
        }
    }
}

struct BottleRow: View {
    let bottle: Bottle
    var onShelf = false
    var wanted = false

    var body: some View {
        HStack(spacing: 14) {
            PourGlass(fill: 0.5, tone: bottle.tone).frame(height: 40)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(bottle.name).font(Theme.display(17, .semibold)).foregroundStyle(Theme.ink)
                    if bottle.isCustom { Image(systemName: "person.fill").font(.caption2).foregroundStyle(Theme.muted).accessibilityLabel("Yours") }
                    if onShelf { Image(systemName: "house.fill").font(.caption2).foregroundStyle(Theme.amber).accessibilityLabel("On your shelf") }
                    if wanted { Image(systemName: "star.fill").font(.caption2).foregroundStyle(Theme.gold).accessibilityLabel("On your wish list") }
                }
                Text(bottle.summary).font(.caption).foregroundStyle(Theme.muted)
                if !bottle.palate.isEmpty {
                    Text(bottle.palate).font(.caption).foregroundStyle(Theme.ink.opacity(0.75)).lineLimit(1)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(bottle.priceTier.label).font(.caption.weight(.semibold)).foregroundStyle(Theme.amber)
                if bottle.availability == "Allocated" {
                    Text("Allocated").font(.caption2).foregroundStyle(Theme.muted)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct BottleDetail: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var nav: AppNav
    @EnvironmentObject private var identity: Identity
    let bottle: Bottle
    @State private var note = ""
    @State private var editing = false
    @State private var confirmDelete = false

    var body: some View {
        let _ = nav.revision
        let mark = TastingStore.mark(for: bottle.id, in: persistence.context)
        let custom = TastingStore.customBottle(bottle.id, in: persistence.context)
        let current = custom?.asBottle ?? bottle
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Eyebrow(current.producer.isEmpty ? current.style : current.producer)
                        Text(current.name).font(Theme.display(32, .black)).foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(current.summary).font(.subheadline).foregroundStyle(Theme.muted)
                        if !current.releaseLine.isEmpty {
                            Text(current.releaseLine).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.amber)
                        }
                    }
                    Spacer(minLength: 0)
                    PourGlass(fill: 0.6, tone: current.tone, animated: true, outline: Color.white.opacity(0.65))
                        .frame(height: 110)
                        .shadow(color: Theme.amber.opacity(0.4), radius: 18, y: 6)
                }
                .padding(20)
                .heroPanel()
                if let data = custom?.photo, let img = UIImage(data: data) {
                    Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("Bottle photo")
                }
                HStack(spacing: 10) {
                    markButton("On my shelf", "house", on: mark?.onShelf ?? false) { m in m.onShelf.toggle() }
                    markButton("Wish list", "star", on: mark?.wanted ?? false) { m in m.wanted.toggle() }
                }
                factsGrid(current)
                if !(current.nose + current.palate + current.finish).isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Eyebrow("Tasting notes")
                        NotesGrid(nose: current.nose, palate: current.palate, finish: current.finish)
                    }
                    .card()
                }
                if !current.about.isEmpty {
                    Text(current.about).font(.body.italic()).foregroundStyle(Theme.ink.opacity(0.85))
                        .padding(.leading, 12)
                        .overlay(alignment: .leading) { Rectangle().fill(Theme.amber).frame(width: 3) }
                }
                MyHistory(bottleID: current.id, memberID: identity.userID)
                VStack(alignment: .leading, spacing: 6) {
                    Eyebrow("My private note")
                    TextField("Where you bought it, what you paid, who liked it…", text: $note, axis: .vertical)
                        .lineLimit(2...6)
                        .padding(.vertical, 10)
                        .inputBox()
                        .onSubmit(saveNote)
                }
                Button {
                    nav.newTastingBottle = current
                    nav.tab = .tastings
                } label: { Label("Start a tasting with this", systemImage: "wineglass") }
                    .buttonStyle(PrimaryButtonStyle())
                if custom != nil {
                    HStack {
                        Button("Edit") { editing = true }.buttonStyle(OutlineButtonStyle())
                        Button("Delete") { confirmDelete = true }.buttonStyle(OutlineButtonStyle(tint: Theme.red))
                    }
                }
            }
            .padding(16)
            .padding(.bottom, 30)
        }
        .paperBackground()
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { note = mark?.note ?? "" }
        .onDisappear(perform: saveNote)
        .sheet(isPresented: $editing) {
            if let custom { CustomBottleEditor(existing: custom) { _ in } }
        }
        .alert("Delete \(current.name)?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                if let custom { TastingStore.archive(custom, context: persistence.context) }
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Tastings that poured it keep their copy.") }
    }

    private func saveNote() {
        let existing = TastingStore.mark(for: bottle.id, in: persistence.context)?.note ?? ""
        guard note != existing else { return }
        TastingStore.updateMark(bottle.id, persistence: persistence) { $0.note = String(note.prefix(Limits.longText)) }
    }

    private func markButton(_ title: String, _ symbol: String, on: Bool, _ change: @escaping (BottleMark) -> Void) -> some View {
        Button {
            TastingStore.updateMark(bottle.id, persistence: persistence, change)
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            Label(title, systemImage: on ? symbol + ".fill" : symbol)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Theme.amber.opacity(0.18) : Theme.card, in: Capsule())
                .overlay(Capsule().stroke(on ? Theme.amber : Theme.line, lineWidth: 1))
                .foregroundStyle(on ? Theme.amber : Theme.ink)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func factsGrid(_ b: Bottle) -> some View {
        let facts: [(String, String)] = [
            ("Proof", b.proof > 0 ? Format.proof(b.proof, varies: b.proofVaries).replacingOccurrences(of: " proof", with: "") : "–"),
            ("Age", b.age.map { Format.age($0) } ?? "NAS"),
            ("Price", b.price > 0 ? "~$\(b.price)" : "–"),
            ("Mash bill", b.mashBill.isEmpty ? "–" : b.mashBill),
            ("From", b.state.isEmpty ? "–" : b.state),
            ("Find it", b.availability.isEmpty ? "–" : b.availability),
        ]
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 14) {
            ForEach(facts, id: \.0) { k, v in
                VStack(alignment: .leading, spacing: 3) {
                    Text(k.uppercased()).font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(Theme.muted)
                    Text(v).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(2)
                }
            }
        }
        .card()
    }
}

/// My scores for a bottle across every tasting.
struct MyHistory: View {
    @FetchRequest private var scores: FetchedResults<Score>

    init(bottleID: String, memberID: String) {
        let r = NSFetchRequest<Score>(entityName: "Score")
        r.predicate = NSPredicate(format: "pour.bottleID == %@ AND taster.memberID == %@ AND value > 0", bottleID, memberID)
        r.sortDescriptors = [NSSortDescriptor(key: "updatedAt", ascending: false)]
        _scores = FetchRequest(fetchRequest: r)
    }

    var body: some View {
        if !scores.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Eyebrow("You've had it \(Format.plural(scores.count, "time"))")
                ForEach(scores) { s in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.tasting?.displayTitle ?? "Tasting").font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink)
                            Text(Format.day(s.tasting?.when ?? s.lastEdited)).font(.caption).foregroundStyle(Theme.muted)
                            if let c = s.comment, !c.isEmpty { Text("“\(c)”").font(.caption.italic()).foregroundStyle(Theme.ink) }
                        }
                        Spacer()
                        Text("\(Format.rating(s.rating))/\(s.tasting?.scale ?? 10)").font(Theme.display(18)).foregroundStyle(Theme.amber)
                    }
                }
            }
            .card()
        }
    }
}

/// Add or edit one of my own bottles, with an optional photo.
struct CustomBottleEditor: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    let existing: CustomBottle?
    let onSave: (CustomBottle) -> Void
    @State private var b = Bottle(id: "", name: "", producer: "", style: "Bourbon", proof: 0, proofVaries: false, age: nil,
                                  mashBill: "", price: 0, availability: "", state: "", nose: "", palate: "", finish: "", about: "", isCustom: true)
    @State private var photoItem: PhotosPickerItem?
    @State private var photo: Data?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                BottleForm(b: $b)
                    .safeAreaInset(edge: .bottom) {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label(photo == nil && existing?.photo == nil ? "Add a photo" : "Change photo", systemImage: "camera")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(OutlineButtonStyle())
                        .padding(16)
                        .background(.bar)
                    }
            }
            .navigationTitle(existing == nil ? "New bottle" : "Edit bottle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let cb = TastingStore.saveCustom(b, editing: existing, photo: photo, persistence: persistence)
                        onSave(cb)
                        dismiss()
                    }
                    .bold()
                    .disabled(b.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .onAppear { if let existing { b = existing.asBottle } }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    photo = await ImageTools.encodeInBackground(data)
                }
            }
        }
    }
}
