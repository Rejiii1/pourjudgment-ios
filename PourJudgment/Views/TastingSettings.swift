import SwiftUI

/// Host: the tasting's name, date, intro and blind mode.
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

    var body: some View {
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
                } footer: {
                    Text("Blind hides bottle names behind letters until the reveal.")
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
        }
    }
}
