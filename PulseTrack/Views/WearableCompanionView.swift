import SwiftUI

struct WearableCompanionView: View {
    @ObservedObject private var store: WearableCompanionStore
    @Environment(\.scenePhase) private var scenePhase
    @State private var agreesToCloud = false
    @State private var confirmsDisconnect = false

    @MainActor init(store: WearableCompanionStore? = nil) { self.store = store ?? .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Label(L10n.string("companion.pilot"), systemImage: "applewatch.radiowaves.left.and.right")
                        .font(.headline).foregroundStyle(SportyTheme.neon)
                    Text(L10n.string("companion.intro")).foregroundStyle(.white)
                    Text(L10n.string("companion.scope"))
                        .font(.subheadline).foregroundStyle(SportyTheme.textSecondary)
                }
                .companionCard()

                instruction("1", title: "companion.install.title", body: "companion.install.body")
                if let url = store.configuration.wearStoreURL {
                    Link(destination: url) { Label(L10n.string("companion.install.open"), systemImage: "arrow.up.right.square") }
                        .tint(SportyTheme.neon)
                } else {
                    Text(L10n.string("companion.install.testing"))
                        .font(.footnote).foregroundStyle(SportyTheme.textSecondary)
                }
                instruction("2", title: "companion.pair.title", body: "companion.pair.body")
                instruction("3", title: "companion.sync.title", body: "companion.sync.body")

                if store.configuration.apiBaseURL == nil {
                    Label(L10n.string("companion.not_available"), systemImage: "clock")
                        .foregroundStyle(SportyTheme.textSecondary).companionCard()
                } else if let session = store.session {
                    connection(session)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(L10n.string("companion.privacy"))
                            .font(.footnote).foregroundStyle(SportyTheme.textSecondary)
                        Toggle(L10n.string("companion.consent"), isOn: $agreesToCloud)
                            .tint(SportyTheme.neon)
                        Button(L10n.string("companion.connect")) { Task { await store.connect() } }
                            .buttonStyle(.borderedProminent).tint(SportyTheme.neon).foregroundStyle(.black)
                            .disabled(!agreesToCloud || store.isBusy)
                            .accessibilityIdentifier("companion.connect")
                    }.companionCard()
                }

                if store.isBusy { ProgressView().frame(maxWidth: .infinity) }
                if let error = store.errorMessage { Text(error).foregroundStyle(SportyTheme.orangeBurst).font(.footnote) }
            }.padding(16)
        }
        .background(SportyTheme.backgroundGradient.ignoresSafeArea())
        .navigationTitle(L10n.string("companion.title"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(L10n.string("companion.disconnect.confirm"), isPresented: $confirmsDisconnect, titleVisibility: .visible) {
            Button(L10n.string("companion.disconnect"), role: .destructive) { Task { await store.disconnect() } }
        }
        .task {
            while !Task.isCancelled {
                if scenePhase == .active { await store.refresh() }
                do { try await Task.sleep(for: .seconds(15)) } catch { break }
            }
        }
    }

    private func instruction(_ number: String, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number).font(.headline).foregroundStyle(.black)
                .frame(width: 30, height: 30).background(SportyTheme.neon, in: Circle())
            VStack(alignment: .leading, spacing: 5) {
                Text(L10n.string(title)).font(.headline).foregroundStyle(.white)
                Text(L10n.string(body)).font(.subheadline).foregroundStyle(SportyTheme.textSecondary)
            }
        }
    }

    @ViewBuilder private func connection(_ session: CompanionSession) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if store.snapshot?.paired == true {
                Label(store.snapshot?.device ?? L10n.string("companion.connected"), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(SportyTheme.neon)
                if let reading = store.snapshot?.latestHeartRate {
                    Text(L10n.format("companion.heart_rate", Int(reading.value.rounded())))
                        .font(.system(size: 36, weight: .bold)).foregroundStyle(.white)
                    Text(reading.measuredAt, format: .dateTime.month().day().hour().minute().second())
                        .font(.footnote).foregroundStyle(SportyTheme.textSecondary)
                    Text(L10n.string("companion.measurement_note")).font(.footnote).foregroundStyle(SportyTheme.textSecondary)
                } else { Text(L10n.string("companion.waiting_reading")) }
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    if context.date < session.pairingExpiresAt {
                        Text(session.pairingCode).font(.system(size: 28, weight: .bold, design: .monospaced))
                            .textSelection(.enabled).environment(\.layoutDirection, .leftToRight)
                            .accessibilityIdentifier("companion.pairing_code")
                        Text(L10n.string("companion.code_expires")) + Text(session.pairingExpiresAt, style: .timer)
                    } else {
                        Text(L10n.string("companion.code_expired"))
                        Button(L10n.string("companion.new_code")) { Task { await store.connect() } }
                    }
                }
            }
            Button(L10n.string("companion.refresh")) { Task { await store.refresh() } }.disabled(store.isBusy)
            Button(L10n.string("companion.disconnect"), role: .destructive) { confirmsDisconnect = true }
                .disabled(store.isBusy)
        }
        .foregroundStyle(.white).companionCard()
    }
}

private extension View {
    func companionCard() -> some View {
        padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(SportyTheme.cardStroke))
    }
}

#Preview {
    NavigationStack { WearableCompanionView() }.preferredColorScheme(.dark)
}
