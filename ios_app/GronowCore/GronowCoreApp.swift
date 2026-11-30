import SwiftUI

@main
struct GronowCoreApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .task {
                    await store.refreshAll()
                    store.startPolling()
                }
        }
    }
}

struct RootTabView: View {
    @EnvironmentObject private var store: AppStore
    @State private var selectedTab: Int = 0
    @State private var showSettings = false

    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $selectedTab) {
                DashboardView(showSettings: $showSettings)
                    .tabItem {
                        Label("Painel", systemImage: "bolt.shield.fill")
                    }
                    .tag(0)

                RemoteControlView()
                    .tabItem {
                        Label("Remoto", systemImage: "display")
                    }
                    .tag(1)

                TerminalView()
                    .tabItem {
                        Label("Terminal", systemImage: "terminal.fill")
                    }
                    .tag(2)

                LogsMcpsView()
                    .tabItem {
                        Label("Logs & MCPs", systemImage: "list.bullet.rectangle.portrait")
                    }
                    .tag(3)
            }
            .tint(.cyan)

            if let toast = store.toastMessage {
                Text(toast)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .gronowGlassCapsule()
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(99)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: store.toastMessage)
        .sheet(isPresented: $showSettings) {
            PairingSettingsView()
                .environmentObject(store)
        }
    }
}
