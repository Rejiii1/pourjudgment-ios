import CoreData
import SwiftUI

/// Host: add, reorder, edit and remove pours.
struct LineupEditor: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var nav: AppNav
    @ObservedObject var tasting: Tasting
    @State private var picking = false
    @State private var addingCustom = false
    @State private var editing: Pour?
    /// A blank pour just added: Cancel in its editor takes it back out.
    @State private var newBlank: NSManagedObjectID?

    var body: some View {
        let _ = nav.revision
        let pours = tasting.sortedPours
        NavigationStack {
            List {
                Section {
                    ForEach(pours) { p in
                        Button { editing = p } label: {
                            HStack(spacing: 12) {
                                Text(TastingStore.letter(of: p)).font(Theme.display(20)).foregroundStyle(Theme.amber).frame(width: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.displayName).font(.body.weight(.medium)).foregroundStyle(Theme.ink)
                                    Text([p.proofValue.map { Format.proof($0) } ?? "", p.style ?? "", p.releaseLine].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                if !(p.scores ?? []).isEmpty {
                                    Text(Format.plural((p.scores ?? []).count, "score")).font(.caption2).foregroundStyle(Theme.muted)
                                }
                            }
                        }
                    }
                    .onMove { from, to in
                        var list = pours
                        list.move(fromOffsets: from, toOffset: to)
                        TastingStore.move(list, context: persistence.context)
                    }
                    .onDelete { idx in
                        for i in idx { TastingStore.delete(pours[i], context: persistence.context) }
                    }
                } header: {
                    Text(pours.isEmpty ? "No pours yet" : "Pour order")
                } footer: {
                    Text(tasting.blind
                         ? "Blind: everyone sees Pour A, B, C in this order. Pour them in the same order. Deleting a pour deletes its scores."
                         : "Drag to reorder. Deleting a pour deletes its scores.")
                }
                Section {
                    Button { picking = true } label: { Label("Add from the library", systemImage: "books.vertical") }
                        .accessibilityIdentifier("addFromLibrary")
                    Button { addingCustom = true } label: { Label("Add a bottle that's not listed", systemImage: "plus.square.on.square") }
                    Button {
                        let p = TastingStore.addPour(nil, to: tasting, persistence: persistence)
                        newBlank = p.objectID
                        editing = p
                    } label: { Label("Add a blank pour", systemImage: "questionmark.square.dashed") }
                }
                .disabled(pours.count >= Limits.maxPours)
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Lineup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.bold() } }
            .sheet(isPresented: $picking) {
                LibraryPicker(already: Set(pours.compactMap(\.bottleID))) { bottles in
                    for b in bottles.prefix(max(0, Limits.maxPours - pours.count)) {
                        TastingStore.addPour(b, to: tasting, persistence: persistence, saving: false)
                    }
                    TastingStore.save(persistence.context)
                }
            }
            .sheet(isPresented: $addingCustom) {
                CustomBottleEditor(existing: nil) { cb in
                    TastingStore.addPour(cb.asBottle, to: tasting, persistence: persistence)
                }
            }
            .sheet(item: $editing, onDismiss: { newBlank = nil }) { p in
                PourEditor(pour: p, onCancel: p.objectID == newBlank ? {
                    if (p.scores ?? []).isEmpty { TastingStore.delete(p, context: persistence.context) }
                } : nil)
            }
        }
    }
}

/// Edit one pour's details (what everyone sees after the reveal).
struct PourEditor: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var pour: Pour
    var onCancel: (() -> Void)? = nil
    @State private var b = Bottle(id: "", name: "", producer: "", style: "Bourbon", proof: 0, proofVaries: false, age: nil,
                                  mashBill: "", price: 0, availability: "", state: "", nose: "", palate: "", finish: "", about: "")

    var body: some View {
        NavigationStack {
            BottleForm(b: $b)
                .navigationTitle(pour.displayName)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { onCancel?(); dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            b.id = pour.bottleID ?? ""
                            TastingStore.fill(pour, from: b)
                            TastingStore.save(persistence.context)
                            dismiss()
                        }.bold()
                    }
                }
        }
        .onAppear {
            b = Bottle(id: pour.bottleID ?? "", name: pour.name ?? "", producer: pour.producer ?? "",
                       style: (pour.style ?? "").isEmpty ? "Bourbon" : pour.style!, proof: pour.proof,
                       proofVaries: Library.shared.bottle(pour.bottleID ?? "")?.proofVaries ?? false,
                       age: pour.ageValue, mashBill: pour.mashBill ?? "", price: pour.price ?? 0, availability: "", state: "",
                       nose: pour.nose ?? "", palate: pour.palate ?? "", finish: pour.finish ?? "", about: pour.note ?? "",
                       batch: pour.batch ?? "", pick: pour.pick ?? "", barrel: pour.barrel ?? "")
        }
    }
}

/// The fields of a bottle, shared by custom bottles and pour edits.
struct BottleForm: View {
    @Binding var b: Bottle
    static let styles = ["Bourbon", "Wheated Bourbon", "Rye", "Tennessee Whiskey", "American Whiskey", "Other"]

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $b.name).textInputAutocapitalization(.words)
                TextField("Distillery or brand", text: $b.producer).textInputAutocapitalization(.words)
                Picker("Style", selection: $b.style) {
                    ForEach(BottleForm.styles + (BottleForm.styles.contains(b.style) ? [] : [b.style]), id: \.self) { Text($0) }
                }
            }
            Section {
                TextField("Batch (e.g. 24A, B524, C923)", text: $b.batch)
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                TextField("Barrel pick: store or club", text: $b.pick).textInputAutocapitalization(.words)
                TextField("Barrel number", text: $b.barrel).autocorrectionDisabled()
            } header: { Text("Batch & barrel") } footer: {
                Text(b.proofVaries
                     ? "This one changes from batch to batch, so note which you're pouring. Set the proof from the label below."
                     : "Optional. For batched releases, single barrels and store picks.")
            }
            Section {
                numberRow("Proof", value: Binding(get: { b.proof }, set: { b.proof = $0 }), placeholder: "e.g. 100")
                numberRow("Age (years)", value: Binding(get: { b.age ?? 0 }, set: { b.age = $0 > 0 ? $0 : nil }), placeholder: "Optional")
                numberRow("Price ($)", value: Binding(get: { Double(b.price) }, set: { b.price = Int($0) }), placeholder: "Optional")
                TextField("Mash bill (e.g. High rye, Wheated)", text: $b.mashBill)
            }
            Section("Tasting notes") {
                TextField("Nose", text: $b.nose, axis: .vertical)
                TextField("Palate", text: $b.palate, axis: .vertical)
                TextField("Finish", text: $b.finish, axis: .vertical)
                TextField("About it (a fun fact for the table)", text: $b.about, axis: .vertical)
            }
        }
    }

    private func numberRow(_ label: String, value: Binding<Double>, placeholder: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            NumberField(placeholder: placeholder, value: value)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 120)
        }
    }
}

/// A decimal field that updates its value on every keystroke, so tapping Save while
/// it still has focus keeps what was typed. Empty means 0, and 0 shows as empty.
struct NumberField: View {
    let placeholder: String
    @Binding var value: Double
    @State private var text = ""

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(.decimalPad)
            .onAppear { text = NumberField.format(value) }
            .onChange(of: text) { _, t in
                let v = Double(t.replacingOccurrences(of: ",", with: ".")) ?? 0
                if v != value { value = v }
            }
            .onChange(of: value) { _, v in
                let typed = Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0
                if typed != v { text = NumberField.format(v) }
            }
    }

    static func format(_ v: Double) -> String {
        guard v > 0 else { return "" }
        return v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }
}

/// Search the library and pick several bottles at once.
struct LibraryPicker: View {
    @Environment(\.dismiss) private var dismiss
    @FetchRequest(fetchRequest: TastingStore.customBottlesRequest) private var customs: FetchedResults<CustomBottle>
    let already: Set<String>
    let onPick: ([Bottle]) -> Void
    @State private var query = ""
    @State private var style: String?
    @State private var picked: [Bottle] = []

    var body: some View {
        let all = customs.map(\.asBottle) + Library.shared.bottles
        let results = Library.search(all, query: query, style: style)
        NavigationStack {
            List {
                Section {
                    SearchField(text: $query, prompt: "Bourbon, distillery, flavor…")
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(Color.clear)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Chip(title: "All", selected: style == nil) { style = nil }
                            ForEach(Library.shared.styles, id: \.self) { s in
                                Chip(title: s, selected: style == s) { style = style == s ? nil : s }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowInsets(EdgeInsets(top: 0, leading: 12, bottom: 0, trailing: 12))
                    .listRowBackground(Color.clear)
                }
                Section {
                    ForEach(results) { b in
                        let on = picked.contains(b)
                        let inTasting = already.contains(b.id)
                        Button {
                            if on { picked.removeAll { $0 == b } } else { picked.append(b) }
                            Haptics.tick()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(on ? Theme.amber : Theme.muted).font(.title3)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(b.name).foregroundStyle(Theme.ink)
                                        if b.isCustom { Image(systemName: "person.fill").font(.caption2).foregroundStyle(Theme.muted) }
                                    }
                                    Text(b.summary).font(.caption).foregroundStyle(Theme.muted)
                                }
                                Spacer()
                                if inTasting { Text("In lineup").font(.caption2).foregroundStyle(Theme.green) }
                                Text(b.priceTier.label).font(.caption).foregroundStyle(Theme.muted)
                            }
                        }
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                } footer: {
                    if results.isEmpty { Text("Nothing matches. Add it as your own bottle instead.") }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .safeAreaInset(edge: .bottom) {
                if !picked.isEmpty {
                    Button {
                        onPick(picked)
                        dismiss()
                    } label: {
                        Text(picked.count == 1 ? "Add 1 pour" : "Add \(picked.count) pours")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.horizontal, 16).padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.25), value: picked.isEmpty)
            .navigationTitle(picked.isEmpty ? "Add pours" : "\(picked.count) picked")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        onPick(picked)
                        dismiss()
                    }
                    .bold()
                    .disabled(picked.isEmpty)
                }
            }
        }
    }
}
