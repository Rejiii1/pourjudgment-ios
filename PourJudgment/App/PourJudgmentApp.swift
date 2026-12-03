import CloudKit
import Combine
import CoreData
import SwiftUI
import UIKit

@main
struct PourJudgmentApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var identity = Identity.shared
    @StateObject private var purchases = Purchases.shared
    private let persistence = Persistence.shared

    init() {
        Theme.styleNavigationBars()
        if Demo.isOn { Demo.seed(Persistence.shared, identity: Identity.shared) }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.managedObjectContext, persistence.context)
                .environment(\.persistence, persistence)
                .environmentObject(identity)
                .environmentObject(purchases)
                .tint(Theme.amber)
                .preferredColorScheme(Demo.appearance)
                .task {
                    await identity.resolve(using: persistence)
                    if !Demo.isOn { purchases.start() }
                }
        }
    }
}

struct RootView: View {
    @AppStorage(OnboardingView.doneKey) private var onboarded = false

    var body: some View {
        MainTabs()
            .fullScreenCover(isPresented: Binding(get: { !onboarded }, set: { onboarded = !$0 })) {
                OnboardingView()
            }
    }
}

enum AppTab: String, CaseIterable, Identifiable {
    case tastings, library, journal, settings
    var id: String { rawValue }
}

/// Which tab is showing, which tasting is open, and the toast, shared by every screen.
final class AppNav: ObservableObject {
    @Published var tab: AppTab
    @Published var path: [TastingRoute] = []
    @Published var toast: String?
    /// Bumped (debounced) whenever saved data changes, so screens that read
    /// through relationships redraw too.
    @Published var revision = 0
    /// A bottle to start a new tasting with (from the library).
    @Published var newTastingBottle: Bottle?
    private var toastTask: Task<Void, Never>?

    init(tab: AppTab = .tastings) { self.tab = tab }

    func flash(_ text: String) {
        toastTask?.cancel()
        withAnimation(.spring(duration: 0.3)) { toast = text }
        toastTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            withAnimation { self.toast = nil }
        }
    }

    func open(_ tasting: Tasting) {
        tab = .tastings
        path = [.tasting(tasting.objectID)]
    }
}

enum TastingRoute: Hashable {
    case tasting(NSManagedObjectID)
}

struct MainTabs: View {
    @Environment(\.persistence) private var persistence
    @EnvironmentObject private var identity: Identity
    @StateObject private var nav = AppNav(tab: Demo.tab ?? .tastings)
    @FetchRequest(fetchRequest: TastingStore.tastingsRequest) private var tastings: FetchedResults<Tasting>

    var body: some View {
        TabView(selection: $nav.tab) {
            TastingsHome()
                .tabItem { Label("Tastings", systemImage: "wineglass.fill") }
                .tag(AppTab.tastings)
            NavigationStack { LibraryView() }
                .tabItem { Label("Library", systemImage: "books.vertical.fill") }
                .tag(AppTab.library)
            NavigationStack { JournalView() }
                .tabItem { Label("Journal", systemImage: "book.closed.fill") }
                .tag(AppTab.journal)
            NavigationStack { SettingsView() }
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .overlay(alignment: .bottom) {
            if let t = nav.toast { Toast(text: t).padding(.bottom, 96) }
        }
        .environmentObject(nav)
        .onReceive(NotificationCenter.default
            .publisher(for: .NSManagedObjectContextObjectsDidChange, object: persistence.context)
            .debounce(for: .milliseconds(200), scheduler: RunLoop.main)) { _ in
            nav.revision &+= 1
        }
        .onChange(of: tastings.count, initial: true) { _, _ in openSharedIfNeeded() }
        .onAppear { Demo.route(nav, tastings: Array(tastings)) }
    }

    /// After accepting an invite, jump into the tasting once it has synced down.
    private func openSharedIfNeeded() {
        guard UserDefaults.standard.bool(forKey: TastingStore.openSharedKey),
              let shared = tastings.filter({ persistence.isInSharedStore($0) }).max(by: { $0.created < $1.created })
        else { return }
        UserDefaults.standard.set(false, forKey: TastingStore.openSharedKey)
        nav.open(shared)
        nav.flash("You're in: \(shared.displayTitle)")
    }
}

/// Accepting a tasting invite arrives through the scene delegate, so SwiftUI
/// needs a small UIKit bridge.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            Persistence.shared.accept(metadata)
        }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        Persistence.shared.accept(cloudKitShareMetadata)
    }
}

private struct PersistenceKey: EnvironmentKey {
    static let defaultValue: Persistence = .shared
}

extension EnvironmentValues {
    var persistence: Persistence {
        get { self[PersistenceKey.self] }
        set { self[PersistenceKey.self] = newValue }
    }
}
