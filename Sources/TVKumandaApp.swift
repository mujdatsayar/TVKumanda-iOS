import SwiftUI

enum MainTab: String, CaseIterable, Identifiable {
    case remote = "Kumanda"
    case channels = "Kanallar"
    case apps = "Uygulamalar"
    case keyboard = "Klavye"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .remote: return "appletvremote.gen4.fill"
        case .channels: return "list.number"
        case .apps: return "square.grid.2x2.fill"
        case .keyboard: return "keyboard.fill"
        }
    }
}

@main
struct TVKumandaApp: App {
    @StateObject private var manager = TVConnectionManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootShellView()
                .environmentObject(manager)
                .preferredColorScheme(.dark)
                .onAppear {
                    manager.startInitialConnection()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        manager.refreshIfNeeded()
                    }
                }
        }
    }
}

struct RootShellView: View {
    @EnvironmentObject var manager: TVConnectionManager
    @State private var selectedTab: MainTab = .remote

    var body: some View {
        ZStack(alignment: .bottom) {
            TVPalette.bg.ignoresSafeArea()

            // Main content canvas
            Group {
                switch selectedTab {
                case .remote:
                    RemoteMainView {
                        selectedTab = .keyboard
                    }
                case .channels:
                    ChannelsView()
                case .apps:
                    KeyboardAndAppsView(mode: .apps)
                case .keyboard:
                    KeyboardAndAppsView(mode: .keyboard)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Toast notification banner
            if let toast = manager.toastMessage {
                Text(toast)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .tvGlassCapsule(interactive: false, tintColor: TVPalette.accentViolet.opacity(0.6))
                    .padding(.bottom, 86)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Floating Liquid Glass Bottom Tab Bar
            LiquidGlassContainer(spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(MainTab.allCases) { tab in
                        let active = selectedTab == tab
                        Button {
                            Haptics.light()
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                                selectedTab = tab
                            }
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: tab.icon)
                                    .font(.system(size: 18, weight: .semibold))
                                Text(tab.rawValue)
                                    .font(.system(size: 10.5, weight: .bold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(active ? .white : .secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(
                                active
                                    ? AnyShapeStyle(LinearGradient(colors: [TVPalette.accentViolet.opacity(0.75), TVPalette.accentCyan.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                    : AnyShapeStyle(Color.clear),
                                in: Capsule()
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(6)
                .tvGlassCapsule(interactive: false)
                .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .sheet(isPresented: $manager.showConnectionSheet) {
            ConnectionSheetView()
                .environmentObject(manager)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
}
