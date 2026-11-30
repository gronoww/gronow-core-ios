import SwiftUI

struct LogsMcpsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var segment: Int = 0
    @State private var searchText: String = ""

    private var filteredLogs: [MobileLogEntry] {
        guard !searchText.isEmpty else { return store.logs }
        let q = searchText.lowercased()
        return store.logs.filter {
            $0.message.lowercased().contains(q) || $0.source.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Visualização", selection: $segment) {
                    Text("Logs (\(store.logs.count))").tag(0)
                    Text("MCPs (\(store.mcps.count))").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                if segment == 0 {
                    logsList
                } else {
                    mcpsList
                }
            }
            .navigationTitle("Logs & MCPs")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Filtrar logs...")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task {
                            if segment == 0 {
                                await store.refreshLogs()
                            } else {
                                await store.refreshMcps(forceReload: true)
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .task {
                await store.refreshLogs()
                await store.refreshMcps(forceReload: false)
            }
        }
    }

    private var logsList: some View {
        List {
            if filteredLogs.isEmpty {
                ContentUnavailableView(
                    "Sem logs ainda",
                    systemImage: "doc.text.magnifyingglass",
                    description: Text("Puxe para atualizar ou conecte ao servidor.")
                )
            } else {
                ForEach(filteredLogs) { log in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(log.source.uppercased())
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(levelColor(log.level))
                            Spacer()
                            Text(log.ts)
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Text(log.message)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await store.refreshLogs()
        }
    }

    private var mcpsList: some View {
        List {
            Section("Dynamic Tool Gateway") {
                LabeledContent("Modo", value: store.mcpMode)
                LabeledContent("Economia de Schema", value: "\(store.mcpSavedPct)%")
            }

            Section("Servidores MCP Externos") {
                if store.mcps.isEmpty {
                    Text("Nenhum MCP externo conectado.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.mcps) { mcp in
                        HStack {
                            Circle()
                                .fill(mcp.connected ? Color.green : Color.red)
                                .frame(width: 9, height: 9)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mcp.name)
                                    .font(.headline)
                                Text("\(mcp.transport) • \(mcp.toolsCount) tools")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let err = mcp.error, !err.isEmpty {
                                    Text(err)
                                        .font(.caption2)
                                        .foregroundStyle(.red)
                                }
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            await store.refreshMcps(forceReload: true)
        }
    }

    private func levelColor(_ level: String) -> Color {
        switch level.lowercased() {
        case "error": return .red
        case "warn", "warning": return .orange
        default: return .cyan
        }
    }
}
