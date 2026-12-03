import CloudKit
import CoreData
import PhotosUI
import SwiftUI
import UIKit

/// Who's at the table: invite people, add pass-the-phone guests, mark who's
/// away, make co-hosts, and make room for more.
struct TableEditor: View {
    @Environment(\.persistence) private var persistence
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var identity: Identity
    @EnvironmentObject private var nav: AppNav
    @ObservedObject var tasting: Tasting
    let onPaywall: () -> Void
    @State private var guestName = ""
    @State private var preparing = false
    @State private var error: String?

    var body: some View {
        let _ = nav.revision
        let host = TastingStore.isHost(identity.userID, of: tasting) && persistence.canEdit(tasting)
        let tasters = tasting.sortedTasters
        let full = TastingStore.isFull(tasting)
        NavigationStack {
            List {
                Section {
                    ForEach(tasters) { t in
                        TasterRow(taster: t, tasting: tasting, canManage: host, myID: identity.userID)
                    }
                } header: {
                    Text("Tasters · \(TastingStore.capacityLabel(tasting))")
                } footer: {
                    Text(host ? "Away means a pour won't wait for them before revealing. Removing someone deletes their scores."
                         : "Only hosts can change the table.")
                }

                if host {
                    Section {
                        if persistence.canShare, let id = persistence.cloudKitContainerID, !persistence.isInSharedStore(tasting) {
                            ShareLink(item: TastingInvite(tastingID: tasting.objectID, containerID: id),
                                      preview: SharePreview("Join \(tasting.displayTitle) on Pour Judgment")) {
                                Label("Invite with a link", systemImage: "link.badge.plus")
                            }
                            .disabled(full)
                            if persistence.existingShare(for: tasting) != nil {
                                Button(preparing ? "Opening…" : "Manage who has the link") { Task { await manage() } }
                                    .disabled(preparing)
                            }
                        } else if !persistence.canShare {
                            Label("Sign in to iCloud in Settings to invite people with their own phones. Guests below work without it.",
                                  systemImage: "icloud.slash")
                                .font(.footnote).foregroundStyle(Theme.muted)
                        }
                    } header: {
                        Text("Their own phones")
                    } footer: {
                        Text("Send the link to the group chat. Everyone needs the free app and iCloud. The tasting is stored in your iCloud.")
                    }

                    Section {
                        HStack {
                            TextField("Guest's name", text: $guestName).textInputAutocapitalization(.words)
                            Button("Add") {
                                let n = guestName.trimmingCharacters(in: .whitespaces)
                                guard !n.isEmpty else { return }
                                if TastingStore.addGuest(named: n, to: tasting, managedBy: identity.userID, persistence: persistence) != nil {
                                    guestName = ""
                                    nav.flash("\(n) can score on your phone")
                                }
                            }
                            .disabled(guestName.trimmingCharacters(in: .whitespaces).isEmpty || full)
                            .accessibilityIdentifier("addGuest")
                        }
                    } header: {
                        Text("Pass the phone")
                    } footer: {
                        Text("For anyone without the app: they score on your phone. Pick their name at the top of the tasting, then hand it over.")
                    }

                    Section {
                        if full {
                            Button { onPaywall() } label: {
                                Label("Make room for more tasters", systemImage: "person.3.sequence.fill")
                            }
                        }
                        Text(capacityText).font(.footnote).foregroundStyle(Theme.muted)
                    } header: { Text("Room at the table") }
                } else {
                    Section {
                        Text("Ask a host to add pass-the-phone guests or invite more people.")
                            .font(.footnote).foregroundStyle(Theme.muted)
                    }
                }
            }
            .navigationTitle("Table")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.bold() } }
            .alert("Couldn't open sharing", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(error ?? "") }
        }
    }

    private var capacityText: String {
        switch tasting.capacity {
        case 0: "No limit on this tasting."
        case Int64(TastingStore.freeTasters): "Free tastings seat up to \(TastingStore.freeTasters), counting you and guests."
        default: "This tasting seats up to \(tasting.capacity). Bigger events can add a one-time pass."
        }
    }

    @MainActor
    private func manage() async {
        preparing = true
        defer { preparing = false }
        do {
            let (share, container) = try await persistence.share(tasting)
            CloudSharing.present(share: share, container: container, tasting: tasting, persistence: persistence)
        } catch {
            SyncLog.shared.add("Open sharing", ok: false, error: error)
            self.error = "Check that you're signed in to iCloud and online, then try again."
        }
    }
}

struct TasterRow: View {
    @Environment(\.persistence) private var persistence
    @ObservedObject var taster: Taster
    @ObservedObject var tasting: Tasting
    let canManage: Bool
    let myID: String
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmRemove = false
    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        let creator = taster.memberID == tasting.hostMemberID && !taster.isGuest
        HStack(spacing: 12) {
            if canManage && taster.isGuest {
                // A pass-the-phone guest has no phone of their own: the host can snap their photo.
                PhotosPicker(selection: $photoItem, matching: .images) { TasterBadge(taster, size: 34) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Photo for \(taster.displayName)")
            } else {
                TasterBadge(taster, size: 34)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(taster.displayName).font(.body.weight(.medium))
                    if taster.memberID == myID { Text("you").font(.caption).foregroundStyle(Theme.muted) }
                    if taster.isHost || creator { Image(systemName: "crown.fill").font(.caption).foregroundStyle(Theme.gold) }
                }
                Text(taster.isGuest ? "Guest on a host's phone" : (taster.atTable ? "At the table" : "Away"))
                    .font(.caption).foregroundStyle(Theme.muted)
            }
            Spacer()
            if canManage {
                Toggle("At the table", isOn: Binding(get: { taster.atTable }, set: { v in
                    taster.atTable = v
                    TastingStore.save(persistence.context)
                }))
                .labelsHidden()
                .tint(Theme.amber)
            }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let small = await ImageTools.avatarInBackground(data) {
                    taster.photo = small
                    TastingStore.save(persistence.context)
                }
                photoItem = nil
            }
        }
        .contextMenu {
            if canManage && taster.isGuest && taster.photo != nil {
                Button { taster.photo = nil; TastingStore.save(persistence.context) } label: {
                    Label("Remove photo", systemImage: "person.crop.circle.badge.xmark")
                }
            }
            if canManage || taster.memberID == myID {
                Button { newName = taster.displayName; renaming = true } label: { Label("Rename", systemImage: "pencil") }
            }
            if canManage && !taster.isGuest && !creator {
                Button {
                    taster.isHost.toggle()
                    TastingStore.save(persistence.context)
                } label: { Label(taster.isHost ? "Remove co-host" : "Make co-host", systemImage: "crown") }
            }
            if canManage && !creator {
                Button(role: .destructive) { confirmRemove = true } label: { Label("Remove", systemImage: "person.fill.xmark") }
            }
        }
        .swipeActions {
            if canManage && !creator {
                Button("Remove", role: .destructive) { confirmRemove = true }
            }
        }
        .alert("Rename", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Save") {
                let n = newName.trimmingCharacters(in: .whitespaces)
                if !n.isEmpty { taster.name = String(n.prefix(Limits.name)); TastingStore.save(persistence.context) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Remove \(taster.displayName)?", isPresented: $confirmRemove) {
            Button("Remove", role: .destructive) { TastingStore.remove(taster, persistence: persistence) }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Their scores and notes for this tasting are deleted.") }
    }
}

/// What the Invite button hands to the system share sheet. The share is only
/// created (or reused) when the person actually picks Messages, Mail or Copy Link.
struct TastingInvite: Transferable {
    let tastingID: NSManagedObjectID
    let containerID: String

    static var transferRepresentation: some TransferRepresentation {
        CKShareTransferRepresentation { invite in
            let options = CKAllowedSharingOptions(allowedParticipantPermissionOptions: .readWrite,
                                                  allowedParticipantAccessOptions: .any)
            return .prepareShare(container: CKContainer(identifier: invite.containerID), allowedSharingOptions: options) {
                try await TastingInvite.makeShare(invite.tastingID)
            }
        }
    }

    @MainActor
    static func makeShare(_ id: NSManagedObjectID) async throws -> CKShare {
        let persistence = Persistence.shared
        do {
            guard let tasting = try persistence.context.existingObject(with: id) as? Tasting else {
                throw CocoaError(.fileNoSuchFile)
            }
            let (share, _) = try await persistence.share(tasting)
            SyncLog.shared.add("Create invite: \(share.url == nil ? "no link yet" : "link ready")", ok: share.url != nil)
            return share
        } catch {
            SyncLog.shared.add("Create invite", ok: false, error: error)
            throw error
        }
    }
}

/// Apple's controller for managing who has the link.
enum CloudSharing {
    static func present(share: CKShare, container: CKContainer, tasting: Tasting, persistence: Persistence) {
        let controller = UICloudSharingController(share: share, container: container)
        controller.availablePermissions = [.allowReadWrite, .allowPublic, .allowPrivate]
        let delegate = Delegate(tasting: tasting, persistence: persistence)
        controller.delegate = delegate
        objc_setAssociatedObject(controller, &Delegate.key, delegate, .OBJC_ASSOCIATION_RETAIN)
        topViewController()?.present(controller, animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    final class Delegate: NSObject, UICloudSharingControllerDelegate {
        static var key: UInt8 = 0
        let tasting: Tasting
        let persistence: Persistence

        init(tasting: Tasting, persistence: Persistence) {
            self.tasting = tasting
            self.persistence = persistence
        }

        func itemTitle(for csc: UICloudSharingController) -> String? { tasting.displayTitle }

        func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) {
            SyncLog.shared.add("Save share", ok: false, error: error)
        }

        func cloudSharingControllerDidSaveShare(_ csc: UICloudSharingController) {
            if let share = csc.share { persistence.persistUpdated(share, for: tasting) }
        }

        func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) {
            if let share = csc.share { persistence.stoppedSharing(share, for: tasting) }
        }
    }
}
