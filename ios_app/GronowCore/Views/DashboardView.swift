import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var store: AppStore
    @Binding var showSettings: Bool
    @State private var confirmPowerAction: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if !store.hasToken {
                        pairingBanner
                    }

                    statusHeroCard
                    powerWakeSection
                    serverControlSection
                    telemetryGrid
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Gronow Core")
            .refreshable {
                await store.refreshAll()
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "qrcode.viewfinder")
                    }
                    .accessibilityLabel("Pareamento e Configurações")
                }
            }
            .confirmationDialog(
                "Confirmar ação no PC \(store.config.hostname)?",
                isPresented: Binding(
                    get: { confirmPowerAction != nil },
                    set: { if !$0 { confirmPowerAction = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let act = confirmPowerAction {
                    Button(powerLabel(for: act), role: act == "shutdown" || act == "restart" ? .destructive : nil) {
                        Task { await store.powerPC(act) }
                    }
                }
                Button("Cancelar", role: .cancel) {}
            }
        }
    }

    private var pairingBanner: some View {
        GronowSurfaceCard {
            HStack(spacing: 12) {
                Image(systemName: "key.fill")
                    .font(.title2)
                    .foregroundStyle(.cyan)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Pareamento necessário")
                        .font(.headline)
                    Text("Escaneie o QR Code ou cole o token do Gronow Core no PC.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Parear") {
                    showSettings = true
                }
                .buttonStyle(.borderedProminent)
                .tint(.cyan)
            }
        }
    }

    private var statusHeroCard: some View {
        GronowSurfaceCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(statusColor)
                            .frame(width: 10, height: 10)
                        Text(store.config.hostname)
                            .font(.headline)
                    }
                    Spacer()
                    Text(store.activeRoute.rawValue)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(statusColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(statusColor.opacity(0.15), in: Capsule())
                }

                HStack(spacing: 16) {
                    Label(store.isServerOnline ? "Servidor Online" : "Servidor Parado", systemImage: store.isServerOnline ? "checkmark.circle.fill" : "pause.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(store.isServerOnline ? .green : .orange)

                    Label(store.isWatchdogOnline ? "Watchdog Ativo" : "Watchdog Offline", systemImage: "shield.lefthalf.filled")
                        .font(.subheadline)
                        .foregroundStyle(store.isWatchdogOnline ? .cyan : .secondary)
                }

                if let ms = store.latencyMs {
                    Text("Latência: \(ms) ms • Versão \(store.serverStatus?.version ?? "0.3.0-rust")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var powerWakeSection: some View {
        GronowSurfaceCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Energia do PC")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                Button {
                    Task { await store.wakePC() }
                } label: {
                    Label("Ligar PC (Wake-on-LAN UDP)", systemImage: "power")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .buttonBorderShape(.roundedRectangle(radius: 14))

                HStack(spacing: 10) {
                    powerMiniButton("Bloquear", icon: "lock.fill", tint: .blue, action: "lock", needsConfirm: false)
                    powerMiniButton("Suspender", icon: "moon.zzz.fill", tint: .indigo, action: "sleep", needsConfirm: true)
                    powerMiniButton("Reiniciar", icon: "arrow.triangle.2.circlepath", tint: .orange, action: "restart", needsConfirm: true)
                    powerMiniButton("Desligar", icon: "power.circle.fill", tint: .red, action: "shutdown", needsConfirm: true)
                }
            }
        }
    }

    private func powerMiniButton(_ title: String, icon: String, tint: Color, action: String, needsConfirm: Bool) -> some View {
        Button {
            if needsConfirm {
                confirmPowerAction = action
            } else {
                Task { await store.powerPC(action) }
            }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.title3)
                Text(title)
                    .font(.caption2.weight(.medium))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        }
        .buttonStyle(.bordered)
        .tint(tint)
        .buttonBorderShape(.roundedRectangle(radius: 12))
    }

    private var serverControlSection: some View {
        GronowSurfaceCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Servidor Gronow Core")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if let pid = store.watchdogStatus?.server_pid {
                        Text("PID \(pid)")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 10) {
                    Button {
                        Task { await store.controlServer("start") }
                    } label: {
                        Label("Iniciar", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
                    .disabled(store.isBusy)

                    Button {
                        Task { await store.controlServer("restart") }
                    } label: {
                        Label("Reiniciar", systemImage: "arrow.clockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.orange)
                    .disabled(store.isBusy)

                    Button {
                        Task { await store.controlServer("stop") }
                    } label: {
                        Label("Parar", systemImage: "stop.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)
                    .disabled(store.isBusy)
                }
            }
        }
    }

    private var telemetryGrid: some View {
        let s = store.serverStatus
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            metricTile(
                title: "RAM do PC",
                value: s != nil ? "\(s?.system_memory_load_pct ?? 0)%" : "--",
                subtitle: s != nil ? "\((s?.system_memory_used_mb ?? 0) / 1024) / \((s?.system_memory_total_mb ?? 0) / 1024) GB" : "Offline",
                icon: "memorychip"
            )
            metricTile(
                title: "Servidor Rust",
                value: s != nil ? String(format: "%.1f MB", s?.process_memory_mb ?? 0) : "--",
                subtitle: formatUptime(s?.uptime_sec),
                icon: "cpu"
            )
            metricTile(
                title: "Tools MCP",
                value: s != nil ? "\(s?.tools_count ?? 18)" : "--",
                subtitle: "Modo \(s?.external_tools_mode ?? "gateway")",
                icon: "wrench.and.screwdriver"
            )
            metricTile(
                title: "MCPs Externos",
                value: "\(store.mcps.filter(\.connected).count)/\(store.mcps.count)",
                subtitle: "Economia \(store.mcpSavedPct)%",
                icon: "point.3.connected.trianglepath.dotted"
            )
        }
    }

    private func metricTile(title: String, value: String, subtitle: String, icon: String) -> some View {
        GronowSurfaceCard {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: icon)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.title2.weight(.bold).monospacedDigit())
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var statusColor: Color {
        switch store.activeRoute {
        case .tailscale, .lan: return .green
        case .watchdogOnly: return .orange
        case .offline: return .red
        }
    }

    private func powerLabel(for action: String) -> String {
        switch action {
        case "sleep": return "Suspender PC agora"
        case "restart": return "Reiniciar PC agora"
        case "shutdown": return "Desligar PC agora"
        default: return "Executar"
        }
    }

    private func formatUptime(_ seconds: Double?) -> String {
        guard let seconds else { return "Offline" }
        let total = Int(seconds)
        let h = total / 3600
        let m = (total % 3600) / 60
        return h > 0 ? "Uptime \(h)h \(m)m" : "Uptime \(m)m"
    }
}
