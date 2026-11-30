# Gronow Core — App Nativo iPhone (Plano Pós-Grill & Contrato Goal-Loop)

**Data:** 2026-11-30  
**Máquina alvo:** `DESKTOP-PAR50GJ` (Windows 11 Pro, Beelink SER6)  
**Tailscale URL:** `https://desktop-par50gj.tail8f0c7e.ts.net`  
**LAN IP:** `192.168.0.68` | **MAC Wi-Fi:** `38-7A-0E-E0-54-6B` | **MAC Ethernet:** `84-47-09-1D-17-A4`

---

## Resumo Pós-Grill (Decisões Travadas)

1. **Propósito:** Centro de Comando Remoto no iPhone para **Comando Remoto do PC**, **Iniciar/Parar/Reiniciar servidor** e **Ligar PC**.
2. **Plataforma & Custo:** App **100% nativo em SwiftUI** (iOS 17+ com APIs nativas **Liquid Glass** no iOS 26+), compilado gratuitamente no **GitHub Actions (`macos-15`)** para `.ipa` sem assinatura e instalado no iPhone via **SideStore** ou **Sideloadly** (custo R$ 0, sem Mac, sem conta Apple Developer paga).
3. **Ligar PC:** **Wake-on-LAN nativo via UDP** direto no SwiftUI (pacote mágico de 102 bytes via BSD sockets `SO_BROADCAST` nas portas 9 e 7, pré-configurado com MAC Wi-Fi `38-7A-0E-E0-54-6B` e MAC Ethernet `84-47-09-1D-17-A4`, + campo opcional de relay/webhook futuro).
4. **Iniciar/Parar/Reiniciar servidor (mesmo parado):** Watchdog HTTP leve (`MobileWatchdogService`, porta `8767` via `TcpListener`, sem privilégios de administrador) embutido no `GronowCore.exe` (que já inicia com o Windows na bandeja do sistema).
5. **Escopo das 4 Abas (v1):**
   - **Painel:** Status PC/Servidor/Watchdog, Ligar PC (WoL UDP), Iniciar/Parar/Reiniciar servidor, Suspender/Bloquear/Reiniciar/Desligar PC e telemetria em tempo real.
   - **Remoto:** Tela do PC ao vivo (JPEG via Win32 `BitBlt`), toque para clicar, clique direito, trackpad virtual, teclado iOS, atalhos de teclas e controles rápidos de Mídia/Volume/Clipboard.
   - **Terminal:** Shell remoto ligado ao pool `warm-ps` com histórico e atalhos de 1 toque.
   - **Logs & MCPs:** Logs ao vivo (Rust + Watchdog) e gerenciamento/refresh dos MCPs externos.
6. **Conexão & Segurança:** Failover automático **Tailscale HTTPS -> LAN HTTP**, autenticação obrigatória por **Bearer Token** de 64 chars hex (`~/.ephs-pc-mcp/mobile_auth.json`) pareado via QR Code / cópia rápida, salvo no **iOS Keychain**, com proteção opcional de **Face ID** para ações destrutivas.

---

## Contrato `@goal-loop`

- **Objective:** Implementar a API móvel autenticada no backend Rust (`/api/mobile/*`), o Watchdog de controle no Launcher WPF (porta `8767`), o app nativo iOS SwiftUI completo em `ios_app/` e o workflow gratuito do GitHub Actions para compilar o `.ipa`.
- **Read first:** `server_rust/src/http_server.rs`, `server_rust/src/tools/mod.rs`, `server_rust/src/tools/desktop.rs`, `launcher_native/MainWindow.xaml.cs`, `launcher_native/Services/TrayService.cs`.
- **Constraints:** Não quebrar nenhuma das 18 tools MCP existentes nem o OAuth 2.1; zero stubs; todas as rotas `/api/mobile/*` e `/watchdog/*` devem exigir Bearer Token válido (pois Tailscale Funnel está ativo); não derrubar o processo `gronow-core-server` em execução na porta `8766` durante os testes.
- **Validate:** `cargo test -- --nocapture`, `cargo build --release`, `dotnet build launcher_native/EphsLauncher.csproj -c Release`, testes HTTP E2E reais contra o binário Rust compilado em porta temporária (`18766`), e validação estrutural do projeto SwiftUI + `project.yml` + `.github/workflows/build-ios-ipa.yml`.
- **Stop when:** Todos os builds e testes passarem com zero erros, endpoints reais validados, projeto iOS + workflow CI prontos para push no GitHub e documentação atualizada.
