import PhotosUI
import SwiftUI

struct SettingsView: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity
    @EnvironmentObject private var purchases: Purchases
    @EnvironmentObject private var nav: AppNav
    @ObservedObject private var sync = SyncLog.shared
    @State private var paywall = false
    @State private var confirmErase = false
    @State private var photoItem: PhotosPickerItem?
    /// Name and color as last pushed to my tasters (nil until the screen first settles).
    @State private var applied: String?

    static let siteURL = URL(string: "https://rejiii1.github.io/pourjudgment-ios/")!

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        TasterBadge(name: identity.name, colorHex: identity.colorHex, size: 58, photo: identity.photo)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "camera.fill").font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(Color(hex: 0x2A1A0C))
                                    .frame(width: 22, height: 22)
                                    .background(Circle().fill(Foil.gold))
                                    .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                                    .offset(x: 3, y: 3)
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(identity.photo == nil ? "Add a profile photo" : "Change your profile photo")
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Your name", text: $identity.displayName).font(Theme.display(20, .semibold))
                            .textInputAutocapitalization(.words)
                        if identity.photo != nil {
                            Button("Remove photo") { setPhoto(nil) }
                                .font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                                .buttonStyle(.plain)
                        } else {
                            Text("Tap the circle to add a photo").font(.caption).foregroundStyle(Theme.muted)
                        }
                    }
                }
                .padding(.vertical, 4)
                ColorRow(selected: $identity.colorHex)
            } header: { Text("You") } footer: {
                Text("Your name, color and photo show on your badge in every tasting you host or join.")
            }

            Section {
                HStack {
                    Label(purchases.hasParty ? "Tastings seat up to \(TastingStore.partyTasters)" : "Free: up to \(TastingStore.freeTasters) tasters",
                          systemImage: "person.3.fill")
                    Spacer()
                    if purchases.hasParty { Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.green) }
                }
                if purchases.unusedPasses > 0 {
                    Text("You have \(Format.plural(purchases.unusedPasses, "big-tasting pass", "big-tasting passes")) to use. Open a tasting's table screen to apply it.")
                        .font(.footnote)
                }
                Button("Room for more tasters") { paywall = true }
                Button("Restore purchases") { Task { await purchases.restore() } }
            } header: { Text("Bigger tables") }

            Section {
                NavigationLink { HostGuide() } label: { Label("How to host a great tasting", systemImage: "wineglass") }
                NavigationLink { BourbonRules() } label: { Label("What makes it bourbon?", systemImage: "checklist") }
            } header: { Text("Learn") }

            Section {
                HStack {
                    Text("iCloud")
                    Spacer()
                    Text(persistence.mode == .iCloud ? sync.accountStatus : "Off (this phone only)").foregroundStyle(Theme.muted)
                }
                NavigationLink("Sync details") { SyncDetailsView() }
            } header: { Text("Sync") } footer: {
                Text("Tastings you host live in your iCloud. Tastings you join live in the host's. Nothing goes to any server of ours.")
            }

            Section {
                Link(destination: SettingsView.siteURL.appendingPathComponent("support.html")) {
                    Label("Help & feedback", systemImage: "questionmark.circle")
                }
                Link(destination: SettingsView.siteURL.appendingPathComponent("privacy.html")) {
                    Label("Privacy policy", systemImage: "hand.raised")
                }
                Button(role: .destructive) { confirmErase = true } label: {
                    Label("Erase my data", systemImage: "trash")
                }
            } header: { Text("About") } footer: {
                Text("Pour Judgment \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "")). Please taste responsibly: small pours, plenty of water, and nobody drives.")
            }
        }
        .tint(Theme.amber)
        .scrollContentBackground(.hidden)
        .paperBackground()
        .navigationTitle("Settings")
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let small = await ImageTools.avatarInBackground(data) {
                    setPhoto(small)
                } else {
                    nav.flash("Couldn't use that photo")
                }
                photoItem = nil
            }
        }
        .task(id: identity.displayName + identity.colorHex) {
            // A moment after typing stops, so every keystroke isn't an iCloud upload.
            try? await Task.sleep(for: .milliseconds(800))
            let key = identity.displayName + identity.colorHex
            guard !Task.isCancelled, let applied, applied != key else { return }
            self.applied = key
            applyMe()
        }
        .onAppear { if applied == nil { applied = identity.displayName + identity.colorHex } }
        .sheet(isPresented: $paywall) { PaywallView(tasting: nil).environmentObject(nav) }
        .alert("Erase your data?", isPresented: $confirmErase) {
            Button("Erase", role: .destructive) {
                TastingStore.eraseMine(persistence: persistence)
                identity.photo = nil
                nav.flash("Erased")
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Deletes the tastings you host (for everyone in them), your bottles, shelf, notes and photo, from this phone and your iCloud. Tastings you joined stay with their hosts.")
        }
    }
}

extension SettingsView {
    fileprivate func setPhoto(_ data: Data?) {
        identity.photo = data
        applyMe()
    }

    fileprivate func applyMe() {
        TastingStore.applyMe(name: identity.displayName, colorHex: identity.colorHex, photo: identity.photo,
                             memberID: identity.userID, persistence: persistence)
    }
}

struct ColorRow: View {
    @Binding var selected: String

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Theme.tasterColors, id: \.self) { hex in
                    Button { selected = hex } label: {
                        Circle().fill(Color(hexString: hex)).frame(width: 30, height: 30)
                            .overlay(Circle().stroke(Theme.ink, lineWidth: selected == hex ? 3 : 0).padding(-3))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Color \(hex)")
                    .accessibilityAddTraits(selected == hex ? .isSelected : [])
                }
            }
            .padding(4)
        }
    }
}

struct SyncDetailsView: View {
    @ObservedObject private var sync = SyncLog.shared

    var body: some View {
        List {
            Section("Account") { Text(sync.accountStatus) }
            Section("Recent activity") {
                if sync.entries.isEmpty { Text("Nothing yet.").foregroundStyle(Theme.muted) }
                ForEach(sync.entries) { e in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Image(systemName: e.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(e.ok ? Theme.green : Theme.red)
                            Text(e.title).font(.subheadline.weight(.medium))
                            Spacer()
                            Text(e.date.formatted(date: .omitted, time: .standard)).font(.caption).foregroundStyle(Theme.muted)
                        }
                        if !e.ok { Text(e.detail).font(.caption2.monospaced()).foregroundStyle(Theme.muted).textSelection(.enabled) }
                    }
                }
            }
        }
        .navigationTitle("Sync details")
    }
}

struct BourbonRules: View {
    private let rules: [(String, String)] = [
        ("Made in the USA", "Any state counts. Kentucky just makes most of it."),
        ("At least 51% corn", "Rye or wheat and malted barley fill out the rest of the mash bill."),
        ("New charred oak", "Every barrel is brand new and charred inside. Used barrels go to scotch, rum and tequila."),
        ("Nothing added", "Only water. No coloring, no flavoring."),
        ("160 proof max off the still", "Distilled low enough to keep the grain's flavor."),
        ("125 proof max into the barrel", "Water brings it down before it goes into the oak."),
        ("80 proof or more in the bottle", "Barrel proof means no water was added at the end."),
        ("Straight means 2+ years", "And if it's under 4, the label has to say how old it is."),
        ("Bottled in Bond", "One distillery, one season, at least 4 years in a bonded warehouse, exactly 100 proof."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("What makes it bourbon?").font(Theme.display(28)).foregroundStyle(Theme.ink)
                Text("Proof is two times the alcohol by volume: 100 proof is 50% ABV.").font(.subheadline).foregroundStyle(Theme.muted)
                ForEach(Array(rules.enumerated()), id: \.offset) { i, r in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(i + 1)").font(Theme.display(18)).foregroundStyle(Theme.amber).frame(width: 24)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(r.0).font(.headline).foregroundStyle(Theme.ink)
                            Text(r.1).font(.subheadline).foregroundStyle(Theme.muted)
                        }
                    }
                    .card(padding: 14)
                }
            }
            .padding(16)
        }
        .paperBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct HostGuide: View {
    private let tips: [(String, String, String)] = [
        ("drop.fill", "Small pours", "Half an ounce per pour is plenty. Five pours is a lot of bourbon; plan on it."),
        ("arrow.up.right", "Low to high proof", "Go from lowest proof to highest so the big ones don't flatten your palate."),
        ("eye.slash.fill", "Pour blind", "Number the glasses, not the bottles. Have someone who isn't tasting do the pouring, or use the host's peek and keep a straight face."),
        ("cup.and.saucer.fill", "Water and crackers", "Water between pours, and plain crackers or bread to reset. A dropper of water opens up barrel-proof pours."),
        ("hourglass", "Give it time", "Let each pour sit a minute or two. Nose it, sip it, sip again before you score."),
        ("person.3.fill", "Everyone scores alone", "Scores stay hidden until the table is in, so nobody anchors on the loudest opinion."),
        ("car.fill", "Get everyone home", "Plan rides before the first pour."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Host a great tasting").font(Theme.display(28)).foregroundStyle(Theme.ink)
                ForEach(tips, id: \.1) { symbol, title, text in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: symbol).foregroundStyle(Theme.amber).frame(width: 26)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(title).font(.headline).foregroundStyle(Theme.ink)
                            Text(text).font(.subheadline).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .card(padding: 14)
                }
            }
            .padding(16)
        }
        .paperBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}
