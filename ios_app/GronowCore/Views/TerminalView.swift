import SwiftUI

struct TerminalView: View {
    @EnvironmentObject private var store: AppStore
    @State private var commandInput: String = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.quickCommands) { item in
                            Button {
                                Task { await store.runTerminalCommand(item.command) }
                            } label: {
                                Label(item.title, systemImage: item.icon)
                                    .font(.caption.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .tint(.cyan)
                            .disabled(store.isBusy)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                }

                List {
                    if store.terminalHistory.isEmpty {
                        ContentUnavailableView(
                            "Terminal PowerShell (warm-ps)",
                            systemImage: "terminal",
                            description: Text("Execute um comando abaixo ou toque em um atalho rápido acima.")
                        )
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(store.terminalHistory) { entry in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("$ \(entry.command)")
                                        .font(.caption.monospaced().weight(.semibold))
                                        .foregroundStyle(.cyan)
                                    Spacer()
                                    Text("exit \(entry.exitCode) • \(entry.durationMs)ms")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(entry.exitCode == 0 ? .green : .red)
                                }

                                Text(entry.output)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.primary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(Color.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
                            }
                            .padding(.vertical, 4)
                            .contextMenu {
                                Button("Copiar saída", systemImage: "doc.on.doc") {
                                    UIPasteboard.general.string = entry.output
                                    store.showToast("Saída copiada.")
                                }
                                Button("Rodar novamente", systemImage: "arrow.clockwise") {
                                    Task { await store.runTerminalCommand(entry.command) }
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
            .navigationTitle("Terminal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Limpar") {
                        store.terminalHistory.removeAll()
                    }
                    .disabled(store.terminalHistory.isEmpty)
                }
            }
            .gronowBottomBar {
                HStack(spacing: 8) {
                    TextField("PowerShell no PC...", text: $commandInput)
                        .font(.subheadline.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled(true)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.send)
                        .onSubmit { submitCommand() }

                    Button {
                        submitCommand()
                    } label: {
                        if store.isBusy {
                            ProgressView()
                        } else {
                            Image(systemName: "play.fill")
                        }
                    }
                    .gronowGlassButton(prominent: true, tint: .cyan)
                    .disabled(commandInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isBusy)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
        }
    }

    private func submitCommand() {
        let cmd = commandInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cmd.isEmpty else { return }
        commandInput = ""
        Task { await store.runTerminalCommand(cmd) }
    }
}
