import SwiftUI

/// Room for more tasters. The host pays once; guests never do.
struct PaywallView: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var purchases: Purchases
    @EnvironmentObject private var nav: AppNav
    /// The tasting that needs room, if this came from one.
    var tasting: Tasting?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ZStack {
                        HStack(alignment: .bottom, spacing: 6) {
                            ForEach(0..<5, id: \.self) { i in
                                PourGlass(fill: 0.5, tone: Whiskey.tone(Double(i) / 4), animated: i == 2)
                                    .frame(height: i == 2 ? 96 : 66)
                            }
                        }
                        .shadow(color: Theme.amber.opacity(0.4), radius: 20, y: 8)
                    }
                    .frame(maxWidth: .infinity).frame(height: 130)
                    .background { Rays(color: Theme.gold).frame(width: 460, height: 460) }
                    .clipped()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Pull up more chairs").font(Theme.display(32, .black)).foregroundStyle(Theme.ink)
                        Text("Pour Judgment is free for tastings of up to \(TastingStore.freeTasters). Only the host pays, once. Everyone you invite gets the app free. No subscription.")
                            .font(.subheadline).foregroundStyle(Theme.muted)
                    }
                    tier(title: "Free", price: "Free", detail: "Up to \(TastingStore.freeTasters) tasters, every feature.",
                         symbol: "person.2.fill", state: .included, action: nil)
                    tier(title: "Up to \(TastingStore.partyTasters)", price: purchases.price(Purchases.ID.party, fallback: "$1.99"),
                         detail: "One-time. Every tasting you host seats up to \(TastingStore.partyTasters), forever.",
                         symbol: "person.3.fill", state: purchases.hasParty ? .owned : .buy) {
                        Task {
                            if await purchases.buyParty() {
                                nav.flash("Your tastings now seat \(TastingStore.partyTasters)")
                                if let tasting, tasting.capacity > 0, tasting.capacity < Int64(TastingStore.partyTasters) {
                                    tasting.capacity = Int64(TastingStore.partyTasters)
                                    TastingStore.save(persistence.context)
                                }
                                dismiss()
                            }
                        }
                    }
                    if let tasting {
                        tier(title: "Big tasting", price: purchases.unusedPasses > 0 ? "Use pass" : purchases.price(Purchases.ID.bigEvent, fallback: "$4.99"),
                             detail: "One-time for \(tasting.displayTitle): no limit on tasters. For the company party or the bourbon club.",
                             symbol: "person.3.sequence.fill", state: tasting.capacity == 0 ? .owned : .buy) {
                            Task {
                                if await purchases.buyBigEvent(for: tasting, persistence: persistence) {
                                    nav.flash("No limit on \(tasting.displayTitle)")
                                    dismiss()
                                }
                            }
                        }
                    } else {
                        tier(title: "Big tasting", price: purchases.price(Purchases.ID.bigEvent, fallback: "$4.99"),
                             detail: "Over \(TastingStore.partyTasters)? Buy a one-time pass from that tasting's table screen.",
                             symbol: "person.3.sequence.fill", state: .info, action: nil)
                    }
                    Button("Restore purchases") { Task { await purchases.restore() } }
                        .font(.subheadline)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 6)
                    Text("Payment is charged to your Apple Account. Passes for one tasting can't be moved to another.")
                        .font(.caption2).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                .padding(16)
            }
            .paperBackground()
            .overlay { if purchases.busy { ProgressView().controlSize(.large) } }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .alert(purchases.message ?? "", isPresented: Binding(get: { purchases.message != nil }, set: { if !$0 { purchases.message = nil } })) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    enum TierState { case included, owned, buy, info }

    private func tier(title: String, price: String, detail: String, symbol: String, state: TierState,
                      action: (() -> Void)?) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(hex: 0xFFF7EA))
                .frame(width: 40, height: 40)
                .background(Circle().fill(state == .buy ? AnyShapeStyle(Foil.amber) : AnyShapeStyle(Theme.muted.opacity(0.5))))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.3), lineWidth: 1))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.display(19)).foregroundStyle(Theme.ink)
                Text(detail).font(.subheadline).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            switch state {
            case .included:
                Text("Included").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
            case .owned:
                Label("Yours", systemImage: "checkmark.seal.fill").font(.caption.weight(.semibold)).foregroundStyle(Theme.green)
            case .info:
                Text(price).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.muted)
            case .buy:
                Button { action?() } label: {
                    Text(price)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color(hex: 0x2A1A0C))
                        .padding(.horizontal, 16).frame(minHeight: 40)
                        .background(Capsule().fill(Foil.gold))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.5), lineWidth: 1))
                        .shadow(color: Theme.gold.opacity(0.45), radius: 8, y: 3)
                        .contentShape(Capsule())
                }
                .buttonStyle(PressStyle())
                .disabled(purchases.busy)
            }
        }
        .card()
    }
}
