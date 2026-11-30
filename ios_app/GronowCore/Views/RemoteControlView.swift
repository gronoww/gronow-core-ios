import SwiftUI

struct RemoteControlView: View {
    @EnvironmentObject private var store: AppStore
    @State private var screenImage: UIImage?
    @State private var isStreaming: Bool = false
    @State private var streamTask: Task<Void, Never>?
    @State private var textToType: String = ""
    @State private var rightClickMode: Bool = false
    @State private var lastDragLocation: CGPoint?

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                screenViewer
                hotkeyStrip
                mediaAndQuickControls
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Remoto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        toggleStream()
                    } label: {
                        Label(isStreaming ? "Pausar" : "Ao Vivo", systemImage: isStreaming ? "pause.fill" : "play.fill")
                    }
                }
            }
            .gronowBottomBar {
                HStack(spacing: 8) {
                    TextField("Digitar no PC...", text: $textToType)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.send)
                        .onSubmit { sendTypedText() }

                    Button {
                        sendTypedText()
                    } label: {
                        Image(systemName: "paperplane.fill")
                    }
                    .gronowGlassButton(prominent: true, tint: .cyan)
                    .disabled(textToType.isEmpty)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
            }
            .onDisappear {
                stopStream()
            }
        }
    }

    private var screenViewer: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.black)

                if let img = screenImage {
                    Image(uiImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .contentShape(Rectangle())
                        .gesture(
                            SpatialTapGesture()
                                .onEnded { value in
                                    let norm = normalizedPoint(value.location, in: geo.size, imageSize: img.size)
                                    let action = rightClickMode ? "right_click" : "click"
                                    Task { await sendInput(["action": action, "x": norm.x, "y": norm.y]) }
                                }
                        )
                        .simultaneousGesture(
                            LongPressGesture(minimumDuration: 0.45)
                                .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .local))
                                .onEnded { value in
                                    if case .second(true, let drag?) = value {
                                        let norm = normalizedPoint(drag.location, in: geo.size, imageSize: img.size)
                                        Task { await sendInput(["action": "right_click", "x": norm.x, "y": norm.y]) }
                                    }
                                }
                        )
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "display")
                            .font(.system(size: 38))
                            .foregroundStyle(.secondary)
                        Text("Toque em 'Ao Vivo' para ver a tela do PC")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Capturar Tela Agora") {
                            Task { await fetchSingleFrame() }
                        }
                        .gronowGlassButton(prominent: true, tint: .cyan)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .frame(height: 250)
    }

    private var hotkeyStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    rightClickMode.toggle()
                    store.lightHaptic()
                } label: {
                    Label(rightClickMode ? "Clique Dir." : "Clique Esq.", systemImage: "cursorarrow.click.2")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(rightClickMode ? .orange : .secondary)

                quickKeyButton("Enter", hotkey: "enter")
                quickKeyButton("Esc", hotkey: "escape")
                quickKeyButton("Win", hotkey: "win")
                quickKeyButton("Alt+Tab", hotkey: "alt+tab")
                quickKeyButton("Ctrl+C", hotkey: "ctrl+c")
                quickKeyButton("Ctrl+V", hotkey: "ctrl+v")
                quickKeyButton("Scroll ↑", scroll: 360)
                quickKeyButton("Scroll ↓", scroll: -360)
            }
            .padding(.vertical, 2)
        }
    }

    private func quickKeyButton(_ title: String, hotkey: String? = nil, scroll: Int? = nil) -> some View {
        Button(title) {
            store.lightHaptic()
            if let hotkey {
                Task { await sendInput(["action": "hotkey", "hotkey": hotkey]) }
            } else if let scroll {
                Task { await sendInput(["action": "scroll", "x": 0.5, "y": 0.5, "delta": scroll]) }
            }
        }
        .font(.caption.weight(.medium))
        .buttonStyle(.bordered)
    }

    private var mediaAndQuickControls: some View {
        VStack(spacing: 10) {
            GronowGlassGroup(spacing: 12) {
                HStack(spacing: 12) {
                    mediaButton(icon: "backward.fill", action: "media_prev")
                    mediaButton(icon: "playpause.fill", action: "media_play_pause", prominent: true)
                    mediaButton(icon: "forward.fill", action: "media_next")
                    mediaButton(icon: "speaker.slash.fill", action: "volume_mute")
                    mediaButton(icon: "speaker.wave.1.fill", action: "volume_down")
                    mediaButton(icon: "speaker.wave.3.fill", action: "volume_up")
                }
            }

            HStack(spacing: 10) {
                Button {
                    Task { await store.runQuickAction("clipboard_get") }
                } label: {
                    Label("Copiar do PC", systemImage: "doc.on.clipboard")
                        .font(.caption.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    let clip = UIPasteboard.general.string ?? ""
                    Task { await store.runQuickAction("clipboard_set", value: clip) }
                } label: {
                    Label("Enviar Clipboard", systemImage: "arrow.up.doc")
                        .font(.caption.weight(.medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private func mediaButton(icon: String, action: String, prominent: Bool = false) -> some View {
        Button {
            Task { await store.runQuickAction(action) }
        } label: {
            Image(systemName: icon)
                .font(.body)
                .frame(maxWidth: .infinity, minHeight: 36)
        }
        .gronowGlassButton(prominent: prominent, tint: prominent ? .cyan : nil, cornerRadius: 12)
    }

    private func normalizedPoint(_ tap: CGPoint, in box: CGSize, imageSize: CGSize) -> CGPoint {
        guard imageSize.width > 0, imageSize.height > 0, box.width > 0, box.height > 0 else {
            return CGPoint(x: 0.5, y: 0.5)
        }
        let scale = min(box.width / imageSize.width, box.height / imageSize.height)
        let renderedW = imageSize.width * scale
        let renderedH = imageSize.height * scale
        let offsetX = (box.width - renderedW) / 2
        let offsetY = (box.height - renderedH) / 2
        let nx = min(max((tap.x - offsetX) / renderedW, 0), 1)
        let ny = min(max((tap.y - offsetY) / renderedH, 0), 1)
        return CGPoint(x: nx, y: ny)
    }

    private func sendTypedText() {
        let txt = textToType
        guard !txt.isEmpty else { return }
        textToType = ""
        Task { await sendInput(["action": "type", "text": txt]) }
    }

    private func sendInput(_ payload: [String: Any]) async {
        store.lightHaptic()
        do {
            try await store.api.sendInput(config: store.config, token: store.token, payload: payload)
            if !isStreaming {
                try? await Task.sleep(for: .milliseconds(250))
                await fetchSingleFrame()
            }
        } catch {
            store.showToast(error.localizedDescription, haptic: .error)
        }
    }

    private func fetchSingleFrame() async {
        do {
            let (img, _) = try await store.api.fetchScreenImage(
                config: store.config,
                token: store.token,
                quality: store.config.streamQuality,
                scale: 0.65
            )
            self.screenImage = img
        } catch {
            if !isStreaming {
                store.showToast(error.localizedDescription, haptic: .error)
            }
        }
    }

    private func toggleStream() {
        if isStreaming {
            stopStream()
        } else {
            isStreaming = true
            let intervalMs = Int(1000.0 / max(0.5, store.config.streamFPS))
            streamTask = Task {
                while !Task.isCancelled && isStreaming {
                    await fetchSingleFrame()
                    try? await Task.sleep(for: .milliseconds(intervalMs))
                }
            }
        }
    }

    private func stopStream() {
        isStreaming = false
        streamTask?.cancel()
        streamTask = nil
    }
}
