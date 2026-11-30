import SwiftUI

struct PairingSettingsView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var showScanner = false
    @State private var showToken = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Pareamento Rápido") {
                    Button {
                        showScanner = true
                    } label: {
                        Label("Escanear QR Code do PC", systemImage: "qrcode.viewfinder")
                    }

                    Button {
                        if let raw = UIPasteboard.general.string {
                            if !store.applyPairingJSON(raw) {
                                // If user copied just the raw token (grn_...)
                                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                                if trimmed.hasPrefix("grn_") && trimmed.count >= 24 {
                                    store.token = trimmed
                                    store.showToast("Token aplicado!", haptic: .success)
                                    Task { await store.refreshAll() }
                                } else {
                                    store.showToast("Clipboard não contém JSON ou token grn_ válido.", haptic: .warning)
                                }
                            }
                        }
                    } label: {
                        Label("Colar Pareamento / Token do Clipboard", systemImage: "doc.on.clipboard")
                    }
                }

                Section("Autenticação (Keychain)") {
                    HStack {
                        if showToken {
                            TextField("Token grn_...", text: $store.token)
                                .font(.caption.monospaced())
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled(true)
                        } else {
                            SecureField("Token grn_...", text: $store.token)
                                .font(.caption.monospaced())
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled(true)
                        }
                        Button {
                            showToken.toggle()
                        } label: {
                            Image(systemName: showToken ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.borderless)
                    }

                    Toggle("Exigir Face ID para ações destrutivas", isOn: $store.config.requireFaceID)
                }

                Section("Conexão (Failover Tailscale → LAN)") {
                    TextField("Hostname", text: $store.config.hostname)
                    TextField("URL Tailscale HTTPS", text: $store.config.tailscaleURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                    TextField("IP LAN Wi-Fi", text: $store.config.lanIP)
                        .keyboardType(.numbersAndPunctuation)
                    Stepper("Porta Servidor: \(store.config.serverPort)", value: $store.config.serverPort, in: 1024...65535)
                    Stepper("Porta Watchdog: \(store.config.watchdogPort)", value: $store.config.watchdogPort, in: 1024...65535)
                }

                Section("Wake-on-LAN (Ligar PC via UDP)") {
                    TextField("MAC Wi-Fi", text: $store.config.macWifi)
                        .font(.subheadline.monospaced())
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled(true)
                    TextField("MAC Ethernet", text: $store.config.macEthernet)
                        .font(.subheadline.monospaced())
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled(true)
                    TextField("Broadcast LAN", text: $store.config.broadcastIP)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("Webhook Relay 4G/5G (opcional)", text: $store.config.wolRelayURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                }

                Section("Tela Remota") {
                    VStack(alignment: .leading) {
                        Text("Taxa de quadros: \(String(format: "%.1f", store.config.streamFPS)) FPS")
                            .font(.subheadline)
                        Slider(value: $store.config.streamFPS, in: 0.5...4.0, step: 0.5)
                    }
                    VStack(alignment: .leading) {
                        Text("Qualidade JPEG: \(store.config.streamQuality)%")
                            .font(.subheadline)
                        Slider(
                            value: Binding(
                                get: { Double(store.config.streamQuality) },
                                set: { store.config.streamQuality = Int($0) }
                            ),
                            in: 35...90,
                            step: 5
                        )
                    }
                }

                Section {
                    Button {
                        Task {
                            await store.refreshAll()
                            if store.isServerOnline {
                                store.showToast("Conectado via \(store.activeRoute.rawValue)!", haptic: .success)
                            } else if store.isWatchdogOnline {
                                store.showToast("Watchdog ativo (servidor parado).", haptic: .warning)
                            } else {
                                store.showToast(store.lastError ?? "Sem resposta do PC.", haptic: .error)
                            }
                        }
                    } label: {
                        Label("Testar Conexão Agora", systemImage: "antenna.radiowaves.left.and.right")
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle("Configurações")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Concluir") { dismiss() }
                }
            }
            .sheet(isPresented: $showScanner) {
                QRScannerView { code in
                    showScanner = false
                    if !store.applyPairingJSON(code) {
                        store.showToast("QR Code inválido.", haptic: .error)
                    }
                }
            }
        }
    }
}
