import PomoKit
import PomoUI
import SwiftUI

/// This device, the paired ones, pairing and Sync. Pushed inside the Settings sheet.
struct DevicesScreen: View {
    var devices: DevicesViewModel
    var sync: SyncCoordinator
    @State private var confirmRevoke: DeviceInfo?
    @FocusState private var ticketFocused: Bool

    var body: some View {
        List {
            thisDevice
            pairedDevices
            pairing
            syncSection
        }
        .navigationTitle("Devices")
        .navigationBarTitleDisplayMode(.inline)
        .task { await devices.load() }
        .refreshable { await devices.load() }
        .confirmationDialog(
            "Revoke \(confirmRevoke?.name ?? "device")?", isPresented: Binding(
                get: { confirmRevoke != nil }, set: { if !$0 { confirmRevoke = nil } }
            ), titleVisibility: .visible
        ) {
            Button("Revoke", role: .destructive) {
                if let d = confirmRevoke { Task { await devices.revoke(d) } }
                confirmRevoke = nil
            }
        } message: {
            Text("It stops receiving your events. Pair it again to restore it.")
        }
    }

    private var thisDevice: some View {
        Section("This device") {
            LabeledContent("Name", value: devices.ownName.isEmpty ? "–" : devices.ownName)
            LabeledContent("ID", value: String(devices.ownId.prefix(12)))
                .font(Tokens.smallFont.monospaced())
        }
    }

    private var pairedDevices: some View {
        Section("Paired devices") {
            if devices.devices.isEmpty {
                Text("None yet. Scan the QR code shown on your Mac, or paste its ticket below.")
                    .font(Tokens.smallFont).foregroundStyle(.secondary)
            }
            ForEach(devices.devices) { d in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.name.isEmpty ? String(d.deviceId.prefix(8)) : d.name)
                        Text(d.revoked ? "Revoked" : (d.paired ? "Paired" : "Not paired"))
                            .font(Tokens.smallFont)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !d.revoked {
                        Button("Revoke", role: .destructive) { confirmRevoke = d }
                            .buttonStyle(.borderless)
                            .foregroundStyle(Tokens.danger)
                            .accessibilityLabel("Revoke \(d.name)")
                    }
                }
            }
            if let e = devices.actionError {
                Text(e).foregroundStyle(Tokens.danger).font(Tokens.smallFont)
            }
        }
    }

    private var pairing: some View {
        Section {
            NavigationLink { ScannerScreen(devices: devices) } label: { Label("Scan QR code", systemImage: "qrcode.viewfinder") }
                .frame(minHeight: 44)
            TextField("Or paste a pairing ticket", text: Bindable(devices).joinTicket, axis: .vertical)
                .lineLimit(1...3)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(Tokens.smallFont.monospaced())
                .accessibilityIdentifier("devices.ticket")
                .focused($ticketFocused)
            if !devices.joinTicket.isEmpty {
                Button { ticketFocused = false; Task { await devices.join() } } label: {
                    if devices.isJoining { ProgressView() } else { Text("Pair") }
                }
                .disabled(!devices.canJoin)
                .frame(minHeight: 44)
                .accessibilityIdentifier("devices.pair")
            }
            if let m = devices.joinMessage {
                Text(m).font(Tokens.smallFont)
                    .foregroundStyle(devices.joinFailed ? Tokens.danger : .primary)
                    .accessibilityIdentifier("devices.joinMessage")
            }
        } header: {
            Text("Pair another device")
        } footer: {
            Text("On your Mac run `pomo pair offer`, or open Settings in the Pomo menu bar app, and scan the code. The ticket works once and expires after five minutes.")
        }
    }

    private var syncSection: some View {
        Section {
            Button {
                Task { await sync.syncNow(); await devices.load() }
            } label: {
                HStack {
                    Label("Sync now", systemImage: "arrow.triangle.2.circlepath")
                    Spacer()
                    if sync.isSyncing { ProgressView() }
                }
            }
            .disabled(sync.isSyncing)
            .frame(minHeight: 44)
            ForEach(sync.lastResults) { r in
                VStack(alignment: .leading, spacing: 2) {
                    Text(devices.name(for: r.deviceId))
                    if let e = r.error {
                        Text(e).foregroundStyle(Tokens.danger)
                    } else {
                        Text("Sent \(r.sent ?? 0), received \(r.received ?? 0)").foregroundStyle(.secondary)
                    }
                }
                .font(Tokens.smallFont)
            }
            if let e = sync.lastError, sync.lastResults.isEmpty {
                Text(e).foregroundStyle(Tokens.danger).font(Tokens.smallFont)
            }
        } header: {
            Text("Sync")
        } footer: {
            Text(syncFooter)
        }
    }

    private var syncFooter: String {
        let base = "Sync runs when the app opens and every minute while it is open."
        guard let ms = sync.lastSyncMs else { return base }
        return base + " Last: " + Date(timeIntervalSince1970: Double(ms) / 1000).formatted(date: .omitted, time: .standard) + "."
    }
}

/// The scanner. A recognised ticket pairs and goes back; any other code is ignored.
private struct ScannerScreen: View {
    var devices: DevicesViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var gate = ScanGate()
    @State private var status = "Point the camera at the QR code on your Mac."

    var body: some View {
        QRScannerView { payload in
            guard let ticket = gate.accept(payload, now: Date()) else { return }
            status = "Pairing…"
            Task {
                devices.joinTicket = ticket
                await devices.join()
                if devices.joinFailed {
                    status = devices.joinMessage ?? "Pairing failed."
                } else {
                    dismiss()
                }
            }
        }
        // The bar above keeps its own ground, so its words never stand on the camera picture.
        .ignoresSafeArea(edges: .bottom)
        .overlay(alignment: .bottom) {
            Text(status)
                .padding(Tokens.space3)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Tokens.surfaceRadius))
                .padding(Tokens.space4)
                .accessibilityAddTraits(.updatesFrequently)
        }
        .navigationTitle("Scan to pair")
        .navigationBarTitleDisplayMode(.inline)
    }
}
