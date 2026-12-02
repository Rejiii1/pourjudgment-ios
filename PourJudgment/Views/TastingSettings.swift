import SwiftUI

/// Host: the tasting's name, date, intro, blind mode and scale.
struct TastingSettings: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var tasting: Tasting
    @State private var title = ""
    @State private var place = ""
    @State private var intro = ""
    @State private var date = Date()
    @State private var blind = false
    @State private var showLineup = true
    @State private var scale = 5

    var body: some View {
        let hasScores = !(tasting.scores ?? []).filter { $0.value > 0 }.isEmpty
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $title)
                    TextField("Where", text: $place)
                    DatePicker("When", selection: $date, displayedComponents: [.date])
                }
                Section("Intro for the table") {
                    TextField("What's the theme tonight?", text: $intro, axis: .vertical).lineLimit(2...8)
                }
                Section {
                    Toggle("Blind tasting", isOn: $blind)
                    if blind { Toggle("Show the lineup for guessing", isOn: $showLineup) }
                    Picker("Score out of", selection: $scale) {
                        Text("5").tag(5)
                        Text("10").tag(10)
                    }
                    .disabled(hasScores)
                } footer: {
                    Text(hasScores ? "The scale is fixed once anyone has scored." : "Blind hides bottle names behind letters until the reveal.")
                }
                .disabled(tasting.stage == .revealed)
            }
            .tint(Theme.amber)
            .navigationTitle("Tasting settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        tasting.title = String((t.isEmpty ? tasting.displayTitle : t).prefix(Limits.title))
                        tasting.place = String(place.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Limits.title))
                        tasting.intro = String(intro.prefix(Limits.longText))
                        tasting.date = date
                        tasting.blind = blind
                        tasting.showLineup = showLineup
                        if !hasScores { tasting.scaleMax = Int64(scale) }
                        TastingStore.save(persistence.context)
                        dismiss()
                    }.bold()
                }
            }
        }
        .onAppear {
            title = tasting.title ?? ""
            place = tasting.place ?? ""
            intro = tasting.intro ?? ""
            date = tasting.when
            blind = tasting.blind
            showLineup = tasting.showLineup
            scale = tasting.scale
        }
    }
}
