import Foundation
import UIKit

enum APIError: LocalizedError {
    case missingToken
    case invalidURL(String)
    case unauthorized
    case serverError(Int, String)
    case unreachable

    var errorDescription: String? {
        switch self {
        case .missingToken:
            return "Token de pareamento não configurado. Abra Configurações para parear."
        case .invalidURL(let s):
            return "URL inválida: \(s)"
        case .unauthorized:
            return "Token Bearer rejeitado (401). Verifique o pareamento."
        case .serverError(let code, let msg):
            return "Erro HTTP \(code): \(msg)"
        case .unreachable:
            return "PC ou servidor inacessível via Tailscale e Wi-Fi LAN."
        }
    }
}

final class GronowAPIClient {
    private let session: URLSession
    private let shortSession: URLSession

    init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 12
        cfg.timeoutIntervalForResource = 25
        cfg.waitsForConnectivity = false
        self.session = URLSession(configuration: cfg)

        let fast = URLSessionConfiguration.default
        fast.timeoutIntervalForRequest = 3.5
        fast.timeoutIntervalForResource = 5.0
        fast.waitsForConnectivity = false
        self.shortSession = URLSession(configuration: fast)
    }

    func candidateServerURLs(config: ServerConfigModel) -> [(ConnectionRoute, String)] {
        var list: [(ConnectionRoute, String)] = []
        let ts = config.tailscaleURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !ts.isEmpty {
            list.append((.tailscale, ts))
        }
        let lan = config.lanIP.trimmingCharacters(in: .whitespacesAndNewlines)
        if !lan.isEmpty {
            list.append((.lan, "http://\(lan):\(config.serverPort)"))
        }
        return list
    }

    func candidateWatchdogURLs(config: ServerConfigModel) -> [String] {
        var list: [String] = []
        let lan = config.lanIP.trimmingCharacters(in: .whitespacesAndNewlines)
        if !lan.isEmpty {
            list.append("http://\(lan):\(config.watchdogPort)")
        }
        let ts = config.tailscaleURL.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if !ts.isEmpty {
            list.append(ts)
        }
        return list
    }

    private func makeRequest(
        baseURL: String,
        path: String,
        method: String = "GET",
        token: String,
        body: [String: Any]? = nil
    ) throws -> URLRequest {
        guard !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw APIError.missingToken
        }
        let full = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + path
        guard let url = URL(string: full) else {
            throw APIError.invalidURL(full)
        }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("Bearer \(token.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return req
    }

    private func performRaw(_ request: URLRequest, fast: Bool = false) async throws -> (Data, HTTPURLResponse) {
        let s = fast ? shortSession : session
        let (data, resp) = try await s.data(for: request)
        guard let http = resp as? HTTPURLResponse else {
            throw APIError.unreachable
        }
        if http.statusCode == 401 {
            throw APIError.unauthorized
        }
        if http.statusCode >= 400 {
            let msg = (try? JSONDecoder().decode(SimpleActionResponse.self, from: data).error)
                ?? String(data: data, encoding: .utf8)
                ?? "Erro desconhecido"
            throw APIError.serverError(http.statusCode, msg)
        }
        return (data, http)
    }

    /// Tries Tailscale HTTPS first, then automatically falls back to LAN HTTP.
    func requestWithFailover<T: Decodable>(
        config: ServerConfigModel,
        token: String,
        path: String,
        method: String = "GET",
        body: [String: Any]? = nil,
        fast: Bool = false
    ) async throws -> (T, ConnectionRoute, Int) {
        let candidates = candidateServerURLs(config: config)
        var lastError: Error = APIError.unreachable

        for (route, baseURL) in candidates {
            let start = Date()
            do {
                let req = try makeRequest(baseURL: baseURL, path: path, method: method, token: token, body: body)
                let (data, _) = try await performRaw(req, fast: fast)
                let decoded = try JSONDecoder().decode(T.self, from: data)
                let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
                return (decoded, route, ms)
            } catch APIError.unauthorized {
                throw APIError.unauthorized
            } catch APIError.missingToken {
                throw APIError.missingToken
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    func fetchStatus(config: ServerConfigModel, token: String) async throws -> (MobileStatusResponse, ConnectionRoute, Int) {
        try await requestWithFailover(config: config, token: token, path: "/api/mobile/status", fast: true)
    }

    func fetchWatchdogStatus(config: ServerConfigModel, token: String) async throws -> WatchdogStatusResponse {
        var lastError: Error = APIError.unreachable
        for baseURL in candidateWatchdogURLs(config: config) {
            do {
                let req = try makeRequest(baseURL: baseURL, path: "/watchdog/status", token: token)
                let (data, _) = try await performRaw(req, fast: true)
                return try JSONDecoder().decode(WatchdogStatusResponse.self, from: data)
            } catch APIError.unauthorized {
                throw APIError.unauthorized
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    func watchdogServerAction(_ action: String, config: ServerConfigModel, token: String) async throws -> SimpleActionResponse {
        var lastError: Error = APIError.unreachable
        for baseURL in candidateWatchdogURLs(config: config) {
            do {
                let req = try makeRequest(baseURL: baseURL, path: "/watchdog/server/\(action)", method: "POST", token: token, body: [:])
                let (data, _) = try await performRaw(req)
                return try JSONDecoder().decode(SimpleActionResponse.self, from: data)
            } catch APIError.unauthorized {
                throw APIError.unauthorized
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    func sendPowerAction(_ action: String, config: ServerConfigModel, token: String) async throws -> SimpleActionResponse {
        do {
            let (resp, _, _): (SimpleActionResponse, ConnectionRoute, Int) = try await requestWithFailover(
                config: config,
                token: token,
                path: "/api/mobile/power",
                method: "POST",
                body: ["action": action, "confirm": true]
            )
            return resp
        } catch {
            // Fallback to Watchdog if Rust server is stopped
            for baseURL in candidateWatchdogURLs(config: config) {
                if let req = try? makeRequest(baseURL: baseURL, path: "/watchdog/pc/power", method: "POST", token: token, body: ["action": action, "confirm": true]),
                   let (data, _) = try? await performRaw(req),
                   let decoded = try? JSONDecoder().decode(SimpleActionResponse.self, from: data) {
                    return decoded
                }
            }
            throw error
        }
    }

    func fetchScreenImage(config: ServerConfigModel, token: String, quality: Int, scale: Double) async throws -> (UIImage, CGSize) {
        let path = "/api/mobile/screen?quality=\(quality)&scale=\(String(format: "%.2f", scale))"
        var lastError: Error = APIError.unreachable
        for (_, baseURL) in candidateServerURLs(config: config) {
            do {
                let req = try makeRequest(baseURL: baseURL, path: path, token: token)
                let (data, http) = try await performRaw(req, fast: true)
                guard let img = UIImage(data: data) else { continue }
                let w = Double(http.value(forHTTPHeaderField: "x-screen-width") ?? "") ?? Double(img.size.width)
                let h = Double(http.value(forHTTPHeaderField: "x-screen-height") ?? "") ?? Double(img.size.height)
                return (img, CGSize(width: w, height: h))
            } catch APIError.unauthorized {
                throw APIError.unauthorized
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    func sendInput(config: ServerConfigModel, token: String, payload: [String: Any]) async throws {
        let _: (SimpleActionResponse, ConnectionRoute, Int) = try await requestWithFailover(
            config: config,
            token: token,
            path: "/api/mobile/input",
            method: "POST",
            body: payload,
            fast: true
        )
    }

    func sendQuickAction(_ action: String, value: String? = nil, config: ServerConfigModel, token: String) async throws -> SimpleActionResponse {
        var body: [String: Any] = ["action": action]
        if let value { body["value"] = value }
        let (resp, _, _): (SimpleActionResponse, ConnectionRoute, Int) = try await requestWithFailover(
            config: config,
            token: token,
            path: "/api/mobile/quick",
            method: "POST",
            body: body
        )
        return resp
    }

    func execCommand(_ command: String, config: ServerConfigModel, token: String) async throws -> MobileExecResponse {
        let (resp, _, _): (MobileExecResponse, ConnectionRoute, Int) = try await requestWithFailover(
            config: config,
            token: token,
            path: "/api/mobile/exec",
            method: "POST",
            body: ["command": command, "timeout_sec": 30]
        )
        return resp
    }

    func fetchLogs(config: ServerConfigModel, token: String, limit: Int = 120) async throws -> [MobileLogEntry] {
        do {
            let (resp, _, _): (MobileLogsResponse, ConnectionRoute, Int) = try await requestWithFailover(
                config: config,
                token: token,
                path: "/api/mobile/logs?limit=\(limit)",
                fast: true
            )
            return resp.logs
        } catch {
            // Fallback to Watchdog logs if Rust server is stopped
            for baseURL in candidateWatchdogURLs(config: config) {
                if let req = try? makeRequest(baseURL: baseURL, path: "/watchdog/logs?limit=\(limit)", token: token),
                   let (data, _) = try? await performRaw(req, fast: true),
                   let decoded = try? JSONDecoder().decode(MobileLogsResponse.self, from: data) {
                    return decoded.logs
                }
            }
            throw error
        }
    }

    func fetchMcps(config: ServerConfigModel, token: String) async throws -> ([McpServerEntry], String, Int) {
        var lastError: Error = APIError.unreachable
        for (_, baseURL) in candidateServerURLs(config: config) {
            do {
                let req = try makeRequest(baseURL: baseURL, path: "/api/mobile/mcps", token: token)
                let (data, _) = try await performRaw(req, fast: true)
                return parseMcpsPayload(data)
            } catch APIError.unauthorized {
                throw APIError.unauthorized
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    func refreshMcps(config: ServerConfigModel, token: String) async throws -> ([McpServerEntry], String, Int) {
        var lastError: Error = APIError.unreachable
        for (_, baseURL) in candidateServerURLs(config: config) {
            do {
                let req = try makeRequest(baseURL: baseURL, path: "/api/mobile/mcps/refresh", method: "POST", token: token, body: [:])
                let (data, _) = try await performRaw(req)
                return parseMcpsPayload(data)
            } catch APIError.unauthorized {
                throw APIError.unauthorized
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    func triggerWolRelay(urlString: String, token: String) async throws {
        guard let url = URL(string: urlString) else {
            throw APIError.invalidURL(urlString)
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        if !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (_, resp) = try await shortSession.data(for: req)
        guard let http = resp as? HTTPURLResponse, http.statusCode < 400 else {
            throw APIError.unreachable
        }
    }

    private func parseMcpsPayload(_ data: Data) -> ([McpServerEntry], String, Int) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return ([], "gateway", 0)
        }
        let mode = root["mode"] as? String ?? "gateway"
        let savingsDict = root["gateway_savings"] as? [String: Any]
        let savedPct = savingsDict?["schema_reduction_pct"] as? Int ?? (mode == "gateway" ? 100 : 0)

        var entries: [McpServerEntry] = []
        if let summary = root["summary"] as? [String: Any],
           let servers = summary["servers"] as? [String: Any] {
            for (name, val) in servers.sorted(by: { $0.key < $1.key }) {
                if let info = val as? [String: Any] {
                    entries.append(
                        McpServerEntry(
                            name: name,
                            connected: info["connected"] as? Bool ?? false,
                            toolsCount: info["tools_count"] as? Int ?? 0,
                            transport: info["transport"] as? String ?? "stdio",
                            error: info["error"] as? String
                        )
                    )
                }
            }
        }
        return (entries, mode, savedPct)
    }
}
