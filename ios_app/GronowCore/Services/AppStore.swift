import Foundation
import SwiftUI
import UIKit

@MainActor
final class AppStore: ObservableObject {
    private let configKey = "gronow_server_config_v1"
    private let quickCmdsKey = "gronow_quick_commands_v1"

    let api = GronowAPIClient()

    @Published var config: ServerConfigModel {
        didSet { saveConfig() }
    }
    @Published var token: String {
        didSet { KeychainService.saveToken(token) }
    }
    @Published var quickCommands: [QuickCommandItem] {
        didSet { saveQuickCommands() }
    }

    @Published var activeRoute: ConnectionRoute = .offline
    @Published var latencyMs: Int?
    @Published var serverStatus: MobileStatusResponse?
    @Published var watchdogStatus: WatchdogStatusResponse?
    @Published var logs: [MobileLogEntry] = []
    @Published var mcps: [McpServerEntry] = []
    @Published var mcpMode: String = "gateway"
    @Published var mcpSavedPct: Int = 100
    @Published var terminalHistory: [TerminalHistoryEntry] = []

    @Published var isBusy: Bool = false
    @Published var toastMessage: String?
    @Published var lastError: String?

    private var pollTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?

    init() {
        if let data = UserDefaults.standard.data(forKey: configKey),
           let decoded = try? JSONDecoder().decode(ServerConfigModel.self, from: data) {
            self.config = decoded
        } else {
            self.config = ServerConfigModel()
        }

        self.token = KeychainService.loadToken()

        if let data = UserDefaults.standard.data(forKey: quickCmdsKey),
           let decoded = try? JSONDecoder().decode([QuickCommandItem].self, from: data),
           !decoded.isEmpty {
            self.quickCommands = decoded
        } else {
            self.quickCommands = QuickCommandItem.defaults
        }
    }

    var isServerOnline: Bool {
        serverStatus?.server_online == true
    }

    var isWatchdogOnline: Bool {
        watchdogStatus?.launcher_online == true
    }

    var hasToken: Bool {
        !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                guard let self, !Task.isCancelled else { break }
                if self.hasToken {
                    await self.refreshStatusOnly()
                }
            }
        }
    }

    func showToast(_ message: String, haptic: UINotificationFeedbackGenerator.FeedbackType? = nil) {
        if let haptic {
            UINotificationFeedbackGenerator().notificationOccurred(haptic)
        }
        toastMessage = message
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.8))
            if !Task.isCancelled {
                self?.toastMessage = nil
            }
        }
    }

    func lightHaptic() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func refreshAll() async {
        guard hasToken else {
            activeRoute = .offline
            return
        }
        await refreshStatusOnly()
        await refreshLogs()
        await refreshMcps(forceReload: false)
    }

    func refreshStatusOnly() async {
        guard hasToken else { return }
        async let watchdogAttempt: WatchdogStatusResponse? = try? api.fetchWatchdogStatus(config: config, token: token)

        do {
            let (status, route, ms) = try await api.fetchStatus(config: config, token: token)
            self.serverStatus = status
            self.activeRoute = route
            self.latencyMs = ms
            self.lastError = nil
        } catch {
            self.serverStatus = nil
            self.latencyMs = nil
            self.lastError = error.localizedDescription
        }

        let wd = await watchdogAttempt
        self.watchdogStatus = wd
        if self.serverStatus == nil {
            self.activeRoute = (wd?.launcher_online == true) ? .watchdogOnly : .offline
        }
    }

    func wakePC() async {
        lightHaptic()
        var messages: [String] = []
        do {
            let res = try WakeOnLANService.wake(
                macAddresses: [config.macWifi, config.macEthernet],
                broadcastIP: config.broadcastIP
            )
            messages.append("WoL UDP enviado (\(res.packetsSent) pacotes)")
        } catch {
            messages.append("WoL UDP falhou: \(error.localizedDescription)")
        }

        let relay = config.wolRelayURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !relay.isEmpty {
            do {
                try await api.triggerWolRelay(urlString: relay, token: token)
                messages.append("Relay acionado")
            } catch {
                messages.append("Relay falhou")
            }
        }
        showToast(messages.joined(separator: " • "), haptic: .success)
    }

    func controlServer(_ action: String) async {
        guard hasToken else {
            showToast("Configure o token primeiro.", haptic: .warning)
            return
        }
        isBusy = true
        defer { isBusy = false }
        lightHaptic()
        do {
            let resp = try await api.watchdogServerAction(action, config: config, token: token)
            showToast(resp.message ?? "Comando '\(action)' enviado.", haptic: .success)
            try? await Task.sleep(for: .seconds(1.5))
            await refreshStatusOnly()
        } catch {
            showToast(error.localizedDescription, haptic: .error)
        }
    }

    func powerPC(_ action: String) async {
        guard hasToken else {
            showToast("Configure o token primeiro.", haptic: .warning)
            return
        }
        if config.requireFaceID && action != "lock" {
            let ok = await BiometricAuthService.authenticate(reason: "Confirmar ação '\(action)' no PC \(config.hostname)")
            guard ok else {
                showToast("Autenticação cancelada.", haptic: .warning)
                return
            }
        }
        isBusy = true
        defer { isBusy = false }
        do {
            let resp = try await api.sendPowerAction(action, config: config, token: token)
            showToast(resp.message ?? "Ação executada.", haptic: .success)
            await refreshStatusOnly()
        } catch {
            showToast(error.localizedDescription, haptic: .error)
        }
    }

    func runQuickAction(_ action: String, value: String? = nil) async {
        guard hasToken else { return }
        lightHaptic()
        do {
            let resp = try await api.sendQuickAction(action, value: value, config: config, token: token)
            if action == "clipboard_get", let text = resp.text {
                UIPasteboard.general.string = text
                showToast("Clipboard do PC copiado para o iPhone.", haptic: .success)
            } else {
                showToast(resp.message ?? "Executado.", haptic: .success)
            }
        } catch {
            showToast(error.localizedDescription, haptic: .error)
        }
    }

    func runTerminalCommand(_ command: String) async {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, hasToken else { return }
        isBusy = true
        defer { isBusy = false }
        lightHaptic()

        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        let ts = df.string(from: Date())

        do {
            let resp = try await api.execCommand(trimmed, config: config, token: token)
            let entry = TerminalHistoryEntry(
                timestamp: ts,
                command: trimmed,
                output: resp.output ?? resp.error ?? "(sem saída)",
                exitCode: resp.exit_code ?? (resp.ok ? 0 : -1),
                durationMs: resp.duration_ms ?? 0
            )
            terminalHistory.insert(entry, at: 0)
            if terminalHistory.count > 40 {
                terminalHistory.removeLast(terminalHistory.count - 40)
            }
        } catch {
            let entry = TerminalHistoryEntry(
                timestamp: ts,
                command: trimmed,
                output: "Erro: \(error.localizedDescription)",
                exitCode: -1,
                durationMs: 0
            )
            terminalHistory.insert(entry, at: 0)
        }
    }

    func refreshLogs() async {
        guard hasToken else { return }
        if let fetched = try? await api.fetchLogs(config: config, token: token, limit: 150) {
            self.logs = fetched.reversed()
        }
    }

    func refreshMcps(forceReload: Bool) async {
        guard hasToken else { return }
        do {
            let (entries, mode, saved) = forceReload
                ? try await api.refreshMcps(config: config, token: token)
                : try await api.fetchMcps(config: config, token: token)
            self.mcps = entries
            self.mcpMode = mode
            self.mcpSavedPct = saved
            if forceReload {
                showToast("MCPs atualizados (\(entries.count) servidores).", haptic: .success)
            }
        } catch {
            if forceReload {
                showToast(error.localizedDescription, haptic: .error)
            }
        }
    }

    func applyPairingJSON(_ raw: String) -> Bool {
        guard let data = raw.data(using: .utf8),
              let payload = try? JSONDecoder().decode(PairingPayload.self, from: data) else {
            return false
        }
        token = payload.token
        if let host = payload.hostname, !host.isEmpty { config.hostname = host }
        if let ts = payload.tailscale_url, !ts.isEmpty { config.tailscaleURL = ts }
        if let lanUrl = payload.lan_url, let comps = URLComponents(string: lanUrl) {
            if let host = comps.host, !host.isEmpty { config.lanIP = host }
            if let port = comps.port { config.serverPort = port }
        }
        if let wp = payload.watchdog_port { config.watchdogPort = wp }
        if let mw = payload.mac_wifi, !mw.isEmpty { config.macWifi = mw }
        if let me = payload.mac_ethernet, !me.isEmpty { config.macEthernet = me }
        showToast("Pareado com \(config.hostname)!", haptic: .success)
        Task { await refreshAll() }
        return true
    }

    private func saveConfig() {
        if let data = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(data, forKey: configKey)
        }
    }

    private func saveQuickCommands() {
        if let data = try? JSONEncoder().encode(quickCommands) {
            UserDefaults.standard.set(data, forKey: quickCmdsKey)
        }
    }
}
