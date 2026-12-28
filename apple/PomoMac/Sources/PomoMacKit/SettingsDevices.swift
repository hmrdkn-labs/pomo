import AppKit
import PomoUI
import SwiftUI

/// Settings > Devices: this Mac, paired Devices, sync, revoke, and pairing both ways.
struct DevicesPane: View {
    let model: DevicesViewModel
    @State private var pairing = false
    @State private var revoking: DeviceInfo?
    @State private var retrying = false
    @State private var closed = false
    @State private var copiedId = false
    @State private var copiedTicket = false

    var body: some View {
        SettingsForm {
            switch model.availability {
            case .loading:
                Section("Devices") { ProgressView("Looking for your devices…").controlSize(.small).frame(maxWidth: .infinity) }
            case let .offline(message):
                offline(message)
            case .syncDisabled:
                Section("Devices") {
                    notice("Sync is turned off",
                           "Pomo's background part was started with --sync off. Start it without that option to pair devices.",
                           symbol: "icloud.slash")
                }
            case .ready:
                // The code takes the place of the list, so it is never below the edge of a long one.
                if pairing { pairingCode } else { ready }
            }
        }
        .task { await model.load() }
        .confirmationDialog(
            "Revoke \(revoking?.name ?? "device")?",
            isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } }),
            presenting: revoking
        ) { device in
            Button("Revoke", role: .destructive) { Task { await model.revoke(device) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It will stop getting your blocks. Pair it again to bring it back.")
        }
        .onChange(of: pairing) { _, on in
            if on { Task { await model.beginOfferSession() } } else { model.endOfferSession() }
        }
        .onChange(of: model.availability) { _, a in if a != .ready { pairing = false } }
        .onChange(of: model.pairedNotice) { _, n in if n != nil { pairing = false } }
        .onDisappear(perform: endPairing)
        .onWindow(NSWindow.willCloseNotification) {
            endPairing()
            closed = true
        }
        // A window opened again keeps its views, so `task` does not run a second time.
        .onWindow(NSWindow.didBecomeKeyNotification) {
            guard closed else { return }
            closed = false
            Task { await model.load() }
        }
    }

    private func endPairing() {
        pairing = false
        model.endOfferSession()
    }

    // MARK: Ready

    @ViewBuilder private var ready: some View {
        Section("This Mac") {
            HStack {
                identity(model.ownName, id: model.ownId, symbol: "macbook")
                Spacer()
                Button {
                    copy(model.ownId)
                    copiedId = true
                } label: { Image(systemName: copiedId ? "checkmark" : "doc.on.doc") }
                    .buttonStyle(.borderless)
                    .help("Copy device ID")
                    .accessibilityLabel(copiedId ? "Device ID copied" : "Copy device ID")
            }
            .onChange(of: model.ownId) { _, _ in copiedId = false }
        }
        Section("Paired devices") {
            if let notice = model.pairedNotice { Label(notice, systemImage: "checkmark.circle") }
            if model.devices.isEmpty {
                Text("No paired devices yet.").foregroundStyle(.secondary)
            } else {
                ForEach(model.devices) { row($0) }
                syncRow
            }
            if let error = model.actionError { failure(error) }
        }
        Section("Pair a device") {
            LabeledContent("Show a code to scan on the other device") {
                Button("Show code") { pairing = true }
            }
            joinRow
        }
    }

    private func identity(_ name: String, id: String, symbol: String, revoked: Bool = false) -> some View {
        HStack(spacing: Tokens.space2) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 20).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .strikethrough(revoked)
                    .foregroundStyle(revoked ? .secondary : .primary)
                    .lineLimit(2).truncationMode(.middle)
                    .help(name)
                    .accessibilityLabel(revoked ? "\(name), revoked" : name)
                Text(id.count > 12 ? "\(id.prefix(8))…\(id.suffix(4))" : id)
                    .font(Tokens.smallFont.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .help(id)
                    .accessibilityLabel("Device ID \(id)")
            }
        }
    }

    private func row(_ device: DeviceInfo) -> some View {
        HStack {
            identity(device.name, id: device.deviceId, symbol: device.revoked ? "iphone.slash" : "iphone",
                     revoked: device.revoked)
            Spacer()
            if device.revoked {
                Text("Revoked").foregroundStyle(.secondary).accessibilityHidden(true)
            } else {
                Button("Revoke…") { revoking = device }.accessibilityLabel("Revoke \(device.name)")
            }
        }
    }

    private var syncRow: some View {
        VStack(alignment: .leading, spacing: Tokens.space2) {
            HStack(spacing: Tokens.space2) {
                Button("Sync now") { Task { await model.syncNow() } }.disabled(!model.canSync)
                if model.isSyncing {
                    ProgressView().controlSize(.small).accessibilityHidden(true)
                    Text("Syncing…").foregroundStyle(.secondary)
                } else if model.activeDevices.isEmpty {
                    Text("Every paired device is revoked.").foregroundStyle(.secondary)
                }
            }
            if let error = model.syncError { failure(error) }
            if let results = model.syncResults {
                if results.isEmpty {
                    Text("No device can be reached from this Mac yet. Sync from the other device, or pair again from here.")
                        .font(Tokens.smallFont).foregroundStyle(.secondary)
                }
                ForEach(results) { result in
                    let name = model.name(for: result.deviceId)
                    if let error = result.error {
                        failure("\(name): \(error)")
                    } else {
                        Label("\(name): sent \(result.sent ?? 0), received \(result.received ?? 0)",
                              systemImage: "checkmark.circle")
                            .font(Tokens.smallFont).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var joinRow: some View {
        @Bindable var m = model
        return VStack(alignment: .leading, spacing: Tokens.space2) {
            Text("Or paste the ticket that the other device shows")
            HStack {
                TextField("Ticket from the other device", text: $m.joinTicket, prompt: Text("pomo-pair:"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await model.join() } }
                if model.isJoining { ProgressView().controlSize(.small).accessibilityLabel("Pairing") }
                Button("Pair") { Task { await model.join() } }.disabled(!model.canJoin)
            }
            if let message = model.joinMessage {
                if model.joinFailed {
                    failure(message)
                } else {
                    Label(message, systemImage: "checkmark.circle").font(Tokens.smallFont)
                }
            }
        }
    }

    // MARK: Pairing

    private var pairingCode: some View {
        Section("Pair a device") {
            VStack(spacing: Tokens.space3) {
                if let state = model.offer {
                    Text("Scan this code on the other device, or paste the ticket there.")
                    QRView(ticket: state.offer.ticket, size: 260)
                    Text("Works once. Expires in \(state.countdownText), then a new code appears.")
                        .monospacedDigit()
                        .foregroundStyle(state.remainingSeconds <= 30 ? AnyShapeStyle(Tokens.danger) : AnyShapeStyle(.secondary))
                        .accessibilityLabel("The code expires in \(state.remainingSeconds) seconds")
                } else if let error = model.offerError, !model.isOffering {
                    failure(error)
                    Button("Try again") { Task { await model.newOffer() } }
                } else {
                    ProgressView("Getting a code…")
                }
                HStack {
                    if let ticket = model.offer?.offer.ticket {
                        Button(copiedTicket ? "Copied" : "Copy ticket") {
                            copy(ticket)
                            copiedTicket = true
                        }
                    }
                    Button("Done") { pairing = false }.keyboardShortcut(.cancelAction)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical, Tokens.space2)
            .onChange(of: model.offer?.offer.ticket) { _, _ in copiedTicket = false }
        }
    }

    // MARK: Parts

    private func offline(_ message: String) -> some View {
        Section("Devices") {
            notice("Pomo's background part is not running", "Devices, sync and the timer need it.",
                   symbol: "exclamationmark.triangle")
            LabeledContent {
                HStack(spacing: Tokens.space2) {
                    // Starting it again can take many seconds.
                    if retrying { ProgressView().controlSize(.small).accessibilityLabel("Starting") }
                    Button("Try again") {
                        retrying = true
                        Task { await model.load(); retrying = false }
                    }
                    .disabled(retrying)
                }
            } label: {
                Text(message).font(Tokens.smallFont).foregroundStyle(.secondary).textSelection(.enabled)
            }
        }
    }

    private func notice(_ title: String, _ detail: String, symbol: String) -> some View {
        HStack(alignment: .top, spacing: Tokens.space2) {
            Image(systemName: symbol).foregroundStyle(.secondary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                Text(detail).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func failure(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle").font(Tokens.smallFont).foregroundStyle(Tokens.danger)
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

/// A QR code drawn with integer module scaling and no interpolation, black on white in both appearances.
private struct QRView: View {
    var ticket: String
    var size: CGFloat

    var body: some View {
        if let qr = QRCode.render(ticket, maxPixels: Int(size * 2)) {
            Image(decorative: qr.image, scale: 2)
                .interpolation(.none)
                .resizable()
                .frame(width: CGFloat(qr.image.width) / 2, height: CGFloat(qr.image.height) / 2)
                .accessibilityElement()
                .accessibilityLabel("Pairing code")
                .accessibilityHint("Scan it with the other device, or copy the ticket instead")
        } else {
            Text("The code could not be drawn. Copy the ticket instead.").foregroundStyle(.secondary)
        }
    }
}
