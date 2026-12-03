import SwiftUI

/// First launch: what the app does, and your name for the table.
struct OnboardingView: View {
    static let doneKey = "onboarding.done"
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var identity: Identity
    @AppStorage(OnboardingView.doneKey) private var done = false
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                ZStack {
                    Rays(color: Theme.amber).frame(width: 520, height: 520)
                    PourGlass(fill: 0.55, tone: Whiskey.tone(0.55), animated: true)
                        .frame(height: 150)
                        .shadow(color: Theme.amber.opacity(0.5), radius: 30, y: 10)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 190)
                .padding(.top, 20)
                .entrance(0)
                VStack(alignment: .leading, spacing: 10) {
                    Text("A TASTING GAME FOR BOURBON PEOPLE").font(.system(size: 11, weight: .heavy)).tracking(2.2)
                        .foregroundStyle(Theme.brass)
                    Text("Pour\nJudgment").font(Theme.display(52, .black)).lineSpacing(-8).foregroundStyle(Theme.ink)
                    Text("Bourbon tastings with friends. Everyone scores on their own phone, nobody sees a score until the table is in, and the winner is revealed at the end.")
                        .font(.body).foregroundStyle(Theme.muted)
                }
                .entrance(1)
                VStack(alignment: .leading, spacing: 14) {
                    point("eye.slash.fill", "Blind or not", "Pours hide behind letters until the big reveal.")
                    point("list.number", "Rank and vote", "Score, tag flavors, write notes, rank the flight.")
                    point("books.vertical.fill", "140+ bottles", "Tasting notes built in, plus your own bottles.")
                    point("iphone.gen3", "One phone is fine", "Pass the phone to friends without the app.")
                }
                FieldBlock(label: "What should the table call you?") {
                    TextField("Your name", text: $identity.displayName)
                        .font(.title3)
                        .textInputAutocapitalization(.words)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(finish)
                        .inputBox()
                        .accessibilityIdentifier("onboardingName")
                }
                ColorRow(selected: $identity.colorHex)
                Button("Let's pour", action: finish)
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("onboardingDone")
                Text("Must be of legal drinking age. Please taste responsibly.")
                    .font(.caption).foregroundStyle(Theme.muted).frame(maxWidth: .infinity)
            }
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollClipDisabled()
        .paperBackground()
        .interactiveDismissDisabled()
    }

    private func point(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(hex: 0xFFF7EA))
                .frame(width: 36, height: 36)
                .background(Circle().fill(Foil.amber))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.3), lineWidth: 1))
                .shadow(color: Theme.amber.opacity(0.35), radius: 6, y: 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(Theme.ink)
                Text(text).font(.subheadline).foregroundStyle(Theme.muted)
            }
        }
    }

    private func finish() {
        identity.displayName = identity.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        done = true
        dismiss()
    }
}
