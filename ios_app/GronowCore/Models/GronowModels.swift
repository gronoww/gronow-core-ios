import Foundation

enum ConnectionRoute: String, Codable {
    case tailscale = "Tailscale HTTPS"
    case lan = "Wi-Fi Local (LAN)"
    case watchdogOnly = "Watchdog (Servidor Parado)"
    case offline = "Offline"
}

struct ServerConfigModel: Codable, Equatable {
    var hostname: String = "DESKTOP-PAR50GJ"
    var tailscaleURL: String = "https://desktop-par50gj.tail8f0c7e.ts.net"
    var lanIP: String = "192.168.0.68"
    var serverPort: Int = 8766
    var watchdogPort: Int = 8767
    var macWifi: String = "38-7A-0E-E0-54-6B"
    var macEthernet: String = "84-47-09-1D-17-A4"
    var broadcastIP: String = "192.168.0.255"
    var wolRelayURL: String = ""
    var requireFaceID: Bool = true
    var streamFPS: Double = 2.0
    var streamQuality: Int = 65

    var lanBaseURL: String {
        "http://\(lanIP):\(serverPort)"
    }

    var watchdogLanBaseURL: String {
        "http://\(lanIP):\(watchdogPort)"
    }
}

struct PairingPayload: Codable {
    let hostname: String?
    let tailscale_url: String?
    let lan_url: String?
    let watchdog_lan_url: String?
    let watchdog_port: Int?
    let token: String
    let mac_wifi: String?
    let mac_ethernet: String?
}

struct MobileStatusResponse: Codable {
    let ok: Bool
    let server_online: Bool?
    let server_name: String?
    let version: String?
    let hostname: String?
    let uptime_sec: Double?
    let in_flight_calls: UInt64?
    let tools_count: Int?
    let process_memory_mb: Double?
    let system_memory_used_mb: UInt64?
    let system_memory_total_mb: UInt64?
    let system_memory_load_pct: UInt32?
    let http_port: Int?
    let watchdog_port: Int?
    let lan_ip: String?
    let public_url: String?
    let external_tools_mode: String?
}

struct WatchdogStatusResponse: Codable {
    let ok: Bool
    let launcher_online: Bool?
    let server_running: Bool
    let external_running: Bool?
    let server_pid: Int?
    let server_port: Int?
    let hostname: String?
    let lan_ip: String?
    let tailscale_url: String?
    let mac_wifi: String?
    let mac_ethernet: String?
}

struct SimpleActionResponse: Codable {
    let ok: Bool
    let message: String?
    let error: String?
    let text: String?
}

struct MobileExecResponse: Codable {
    let ok: Bool
    let exit_code: Int?
    let output: String?
    let duration_ms: UInt64?
    let backend: String?
    let error: String?
}

struct MobileLogEntry: Codable, Identifiable, Equatable {
    let id: UInt64
    let ts: String
    let level: String
    let source: String
    let message: String
}

struct MobileLogsResponse: Codable {
    let ok: Bool
    let logs: [MobileLogEntry]
}

struct McpServerEntry: Codable, Identifiable {
    var id: String { name }
    let name: String
    let connected: Bool
    let toolsCount: Int
    let transport: String
    let error: String?
}

struct QuickCommandItem: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var title: String
    var icon: String
    var command: String

    static let defaults: [QuickCommandItem] = [
        QuickCommandItem(title: "Rede & IP", icon: "wifi", command: "Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.InterfaceAlias -in @('Wi-Fi','Tailscale') } | Select-Object InterfaceAlias, IPAddress | Format-Table -AutoSize"),
        QuickCommandItem(title: "Top RAM", icon: "memorychip", command: "Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 8 Name, @{N='MB';E={[math]::Round($_.WorkingSet64/1MB,1)}} | Format-Table -AutoSize"),
        QuickCommandItem(title: "Tailscale", icon: "network", command: "tailscale serve status"),
        QuickCommandItem(title: "Disco C:", icon: "internaldrive", command: "Get-PSDrive C | Select-Object Name, @{N='UsedGB';E={[math]::Round($_.Used/1GB,1)}}, @{N='FreeGB';E={[math]::Round($_.Free/1GB,1)}} | Format-Table -AutoSize"),
        QuickCommandItem(title: "Reiniciar Explorer", icon: "arrow.clockwise", command: "Stop-Process -Name explorer -Force; Start-Process explorer")
    ]
}

struct TerminalHistoryEntry: Identifiable, Equatable {
    let id = UUID()
    let timestamp: String
    let command: String
    let output: String
    let exitCode: Int
    let durationMs: UInt64
}
