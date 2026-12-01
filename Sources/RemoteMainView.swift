import SwiftUI

enum RemoteDeckMode: String, CaseIterable, Identifiable {
    case dpad = "Yön Tuşları"
    case trackpad = "Trackpad"
    case keypad = "Sayı & Medya"
    var id: String { rawValue }
}

struct RemoteMainView: View {
    @EnvironmentObject var manager: TVConnectionManager
    let onOpenKeyboardTab: () -> Void

    @State private var deckMode: RemoteDeckMode = .dpad
    @State private var showVolumeSlider: Bool = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                topHeaderBar
                upperRockersAndGrid
                deckModeSelector
                centerDeckContent
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 108)
        }
        .sheet(isPresented: $showVolumeSlider) {
            VolumeControlSheet()
                .environmentObject(manager)
                .presentationDetents([.height(230)])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Top Header Bar

    private var topHeaderBar: some View {
        LiquidGlassContainer(spacing: 10) {
            HStack(spacing: 12) {
                Button {
                    manager.sendKey(.powerOff)
                } label: {
                    Image(systemName: "power")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(TVPalette.accentPink)
                        .frame(width: 48, height: 48)
                        .tvGlassCapsule(interactive: true, tintColor: TVPalette.accentPink.opacity(0.25))
                }
                .buttonStyle(TactilePressStyle())

                Button {
                    Haptics.light()
                    manager.showConnectionSheet = true
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(statusDotColor)
                            .frame(width: 9, height: 9)
                            .shadow(color: statusDotColor.opacity(0.8), radius: 5)
                        Text(statusLabelText)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .padding(.horizontal, 12)
                    .tvGlassCapsule(interactive: true)
                }
                .buttonStyle(TactilePressStyle())

                Button {
                    Haptics.light()
                    onOpenKeyboardTab()
                } label: {
                    Image(systemName: "keyboard")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(TVPalette.accentCyan)
                        .frame(width: 48, height: 48)
                        .tvGlassCapsule(interactive: true)
                }
                .buttonStyle(TactilePressStyle())
            }
        }
    }

    private var statusDotColor: Color {
        switch manager.connectionState {
        case .connected: return TVPalette.accentGreen
        case .scanning, .connecting, .pairing: return TVPalette.accentCyan
        case .needsPin: return .orange
        case .idle, .error: return TVPalette.accentPink
        }
    }

    private var statusLabelText: String {
        switch manager.connectionState {
        case .connected(let tv): return tv.displayName
        case .scanning: return "TV Aranıyor..."
        case .connecting: return "Bağlanıyor..."
        case .pairing: return "PIN Doğrulanıyor..."
        case .needsPin(let tv, _): return "PIN Girin • \(tv.displayName)"
        case .error: return "Bağlantı Yok • Seç"
        case .idle: return manager.savedTV?.displayName ?? "Televizyon Bağla"
        }
    }

    // MARK: - Upper Rockers + 2x2 Quick Grid (Matches Reference Remote Proportions)

    private var upperRockersAndGrid: some View {
        HStack(spacing: 12) {
            // Volume Rocker
            VStack(spacing: 0) {
                RepeatableRemoteButton(
                    systemImage: "plus",
                    accessibilityLabel: "Ses Artır"
                ) {
                    manager.sendKey(.volUp)
                }

                Button {
                    Haptics.light()
                    showVolumeSlider = true
                } label: {
                    VStack(spacing: 2) {
                        Text("SES")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                        Text("\(manager.isMuted ? "Sessiz" : "\(manager.volume)")")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(manager.isMuted ? TVPalette.accentPink : TVPalette.accentCyan)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                RepeatableRemoteButton(
                    systemImage: "minus",
                    accessibilityLabel: "Ses Azalt"
                ) {
                    manager.sendKey(.volDown)
                }
            }
            .frame(width: 82, height: 156)
            .tvGlassCard(cornerRadius: 26, interactive: true)

            // Center 2x2 Quick Actions
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    QuickTileButton(icon: "rectangle.on.rectangle.angled", label: "Kaynak") {
                        manager.sendKey(.source)
                    }
                    QuickTileButton(icon: "sparkles.tv", label: "Smart Hub", tint: TVPalette.accentViolet) {
                        manager.sendKey(.home)
                    }
                }
                HStack(spacing: 10) {
                    QuickTileButton(icon: "slider.horizontal.3", label: "Menü") {
                        manager.sendKey(.menu)
                    }
                    QuickTileButton(
                        icon: manager.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                        label: manager.isMuted ? "Sesi Aç" : "Sessiz",
                        tint: manager.isMuted ? TVPalette.accentPink : nil
                    ) {
                        manager.toggleMute()
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 156)

            // Channel Rocker
            VStack(spacing: 0) {
                RepeatableRemoteButton(
                    systemImage: "chevron.up",
                    accessibilityLabel: "Kanal Yukarı"
                ) {
                    manager.sendKey(.chUp)
                }

                VStack(spacing: 2) {
                    Text("KANAL")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                    if let cur = manager.currentChannelMajor {
                        Text("\(cur)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                    } else {
                        Text("CH")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .padding(.vertical, 6)

                RepeatableRemoteButton(
                    systemImage: "chevron.down",
                    accessibilityLabel: "Kanal Aşağı"
                ) {
                    manager.sendKey(.chDown)
                }
            }
            .frame(width: 82, height: 156)
            .tvGlassCard(cornerRadius: 26, interactive: true)
        }
    }

    // MARK: - Segmented Control

    private var deckModeSelector: some View {
        HStack(spacing: 6) {
            ForEach(RemoteDeckMode.allCases) { mode in
                let active = deckMode == mode
                Button {
                    Haptics.light()
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                        deckMode = mode
                    }
                } label: {
                    Text(mode.rawValue)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(active ? .white : .secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(
                            active
                                ? AnyShapeStyle(LinearGradient(colors: [TVPalette.accentViolet, TVPalette.accentCyan], startPoint: .leading, endPoint: .trailing))
                                : AnyShapeStyle(Color.clear),
                            in: Capsule()
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .tvGlassCapsule(interactive: false)
    }

    // MARK: - Center Deck Modes

    @ViewBuilder
    private var centerDeckContent: some View {
        switch deckMode {
        case .dpad:
            dPadDeck
        case .trackpad:
            TrackpadDeck()
                .environmentObject(manager)
        case .keypad:
            keypadAndMediaDeck
        }
    }

    private var dPadDeck: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(TVPalette.surface)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                LinearGradient(
                                    colors: [TVPalette.accentViolet.opacity(0.45), TVPalette.accentCyan.opacity(0.2)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.5
                            )
                    )
                    .frame(width: 244, height: 244)
                    .shadow(color: .black.opacity(0.45), radius: 18, y: 8)

                // Directional arrows
                DPadButton(systemImage: "chevron.up") { manager.sendKey(.up) }
                    .offset(y: -82)
                DPadButton(systemImage: "chevron.down") { manager.sendKey(.down) }
                    .offset(y: 82)
                DPadButton(systemImage: "chevron.left") { manager.sendKey(.left) }
                    .offset(x: -82)
                DPadButton(systemImage: "chevron.right") { manager.sendKey(.right) }
                    .offset(x: 82)

                // Center OK button
                Button {
                    Haptics.medium()
                    manager.sendKey(.enter)
                } label: {
                    Text("OK")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 92, height: 92)
                        .background(
                            LinearGradient(
                                colors: [TVPalette.accentViolet, TVPalette.accentCyan.opacity(0.85)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: Circle()
                        )
                        .overlay(Circle().strokeBorder(.white.opacity(0.28), lineWidth: 1))
                        .shadow(color: TVPalette.accentViolet.opacity(0.45), radius: 14, y: 4)
                }
                .buttonStyle(TactilePressStyle())
            }
            .padding(.top, 4)

            // Bottom row: Back, Home, Guide, Exit
            HStack(spacing: 10) {
                BottomPillButton(icon: "arrow.uturn.backward", label: "Geri") {
                    manager.sendKey(.returnKey)
                }
                BottomPillButton(icon: "house.fill", label: "Ana Ekran") {
                    manager.sendKey(.home)
                }
                BottomPillButton(icon: "list.bullet.rectangle", label: "Rehber") {
                    manager.sendKey(.guide)
                }
                BottomPillButton(icon: "xmark", label: "Çıkış") {
                    manager.sendKey(.exitKey)
                }
            }
        }
    }

    private var keypadAndMediaDeck: some View {
        VStack(spacing: 12) {
            let rows: [[(String, RemoteKey)]] = [
                [("1", .num1), ("2", .num2), ("3", .num3)],
                [("4", .num4), ("5", .num5), ("6", .num6)],
                [("7", .num7), ("8", .num8), ("9", .num9)],
                [("PRE-CH", .preCh), ("0", .num0), ("BİLGİ", .info)]
            ]
            ForEach(0..<rows.count, id: \.self) { r in
                HStack(spacing: 10) {
                    ForEach(rows[r], id: \.0) { item in
                        Button {
                            manager.sendKey(item.1)
                        } label: {
                            Text(item.0)
                                .font(item.0.count > 2 ? .caption.weight(.bold) : .title3.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .tvGlassCard(cornerRadius: 16, interactive: true)
                        }
                        .buttonStyle(TactilePressStyle())
                    }
                }
            }

            // 4 Color buttons
            HStack(spacing: 10) {
                colorDotButton(color: .red, key: .red)
                colorDotButton(color: .green, key: .green)
                colorDotButton(color: .yellow, key: .yellow)
                colorDotButton(color: .blue, key: .blue)
            }

            // Media Playback row
            HStack(spacing: 10) {
                mediaButton(icon: "backward.fill", key: .rewind)
                mediaButton(icon: "play.fill", key: .play)
                mediaButton(icon: "pause.fill", key: .pause)
                mediaButton(icon: "stop.fill", key: .stop)
                mediaButton(icon: "forward.fill", key: .ff)
            }
        }
    }

    private func colorDotButton(color: Color, key: RemoteKey) -> some View {
        Button {
            manager.sendKey(key)
        } label: {
            Capsule()
                .fill(color.opacity(0.88))
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .overlay(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 0.8))
        }
        .buttonStyle(TactilePressStyle())
    }

    private func mediaButton(icon: String, key: RemoteKey) -> some View {
        Button {
            manager.sendKey(key)
        } label: {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .tvGlassCard(cornerRadius: 15, interactive: true)
        }
        .buttonStyle(TactilePressStyle())
    }
}

// MARK: - Smooth Swipe Trackpad Deck

struct TrackpadDeck: View {
    @EnvironmentObject var manager: TVConnectionManager
    var height: CGFloat = 248

    @State private var touchLocation: CGPoint?
    @State private var accumX: CGFloat = 0
    @State private var accumY: CGFloat = 0
    @State private var scrollAccumY: CGFloat = 0

    private let stepThreshold: CGFloat = 34

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                // Main gesture pad
                GeometryReader { _ in
                    ZStack {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [TVPalette.surfaceElevated, TVPalette.surface],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 26, style: .continuous)
                                    .strokeBorder(TVPalette.accentCyan.opacity(0.24), lineWidth: 1.2)
                            )

                        VStack(spacing: 6) {
                            Image(systemName: "hand.point.up.left.and.text")
                                .font(.title2)
                                .foregroundStyle(TVPalette.accentCyan.opacity(0.85))
                            Text("Parmağınızı kaydırın • Dokunun = OK")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }

                        if let pt = touchLocation {
                            Circle()
                                .fill(
                                    RadialGradient(
                                        colors: [TVPalette.accentCyan.opacity(0.55), .clear],
                                        center: .center,
                                        startRadius: 2,
                                        endRadius: 44
                                    )
                                )
                                .frame(width: 88, height: 88)
                                .position(pt)
                        }
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                if touchLocation == nil {
                                    accumX = 0
                                    accumY = 0
                                }
                                let prev = touchLocation ?? value.startLocation
                                touchLocation = value.location

                                accumX += (value.location.x - prev.x)
                                accumY += (value.location.y - prev.y)

                                while accumX >= stepThreshold {
                                    accumX -= stepThreshold
                                    Haptics.rigid()
                                    manager.sendKey(.right)
                                }
                                while accumX <= -stepThreshold {
                                    accumX += stepThreshold
                                    Haptics.rigid()
                                    manager.sendKey(.left)
                                }
                                while accumY >= stepThreshold {
                                    accumY -= stepThreshold
                                    Haptics.rigid()
                                    manager.sendKey(.down)
                                }
                                while accumY <= -stepThreshold {
                                    accumY += stepThreshold
                                    Haptics.rigid()
                                    manager.sendKey(.up)
                                }
                            }
                            .onEnded { value in
                                let dist = hypot(value.translation.width, value.translation.height)
                                touchLocation = nil
                                accumX = 0
                                accumY = 0
                                if dist < 10 {
                                    Haptics.medium()
                                    manager.sendKey(.enter)
                                }
                            }
                    )
                }

                // Right-edge channel/page scroll bar
                VStack(spacing: 6) {
                    Image(systemName: "chevron.up")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("K\nA\nY\nD\nI\nR")
                        .font(.system(size: 10, weight: .bold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.secondary.opacity(0.75))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 14)
                .frame(width: 44)
                .tvGlassCard(cornerRadius: 20, interactive: true)
                .gesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { val in
                            let dy = val.location.y - val.startLocation.y
                            let delta = dy - scrollAccumY
                            if delta >= 38 {
                                scrollAccumY += 38
                                manager.sendKey(.down)
                            } else if delta <= -38 {
                                scrollAccumY -= 38
                                manager.sendKey(.up)
                            }
                        }
                        .onEnded { _ in scrollAccumY = 0 }
                )
            }
            .frame(height: height)

            HStack(spacing: 10) {
                BottomPillButton(icon: "arrow.uturn.backward", label: "Geri") {
                    manager.sendKey(.returnKey)
                }
                BottomPillButton(icon: "checkmark.circle.fill", label: "OK", tint: TVPalette.accentViolet) {
                    manager.sendKey(.enter)
                }
                BottomPillButton(icon: "house.fill", label: "Ana Ekran") {
                    manager.sendKey(.home)
                }
            }
        }
    }
}

// MARK: - Supporting Subviews

struct QuickTileButton: View {
    let icon: String
    let label: String
    var tint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(tint ?? .white)
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .tvGlassCard(cornerRadius: 20, interactive: true, tintColor: tint?.opacity(0.22))
        }
        .buttonStyle(TactilePressStyle())
    }
}

struct BottomPillButton: View {
    let icon: String
    let label: String
    var tint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.bold))
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .tvGlassCard(cornerRadius: 16, interactive: true, tintColor: tint?.opacity(0.32))
        }
        .buttonStyle(TactilePressStyle())
    }
}

struct DPadButton: View {
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title2.weight(.bold))
                .foregroundStyle(.white.opacity(0.92))
                .frame(width: 58, height: 58)
                .contentShape(Circle())
        }
        .buttonStyle(TactilePressStyle())
    }
}

struct RepeatableRemoteButton: View {
    let systemImage: String
    let accessibilityLabel: String
    let action: () -> Void

    @State private var timer: Timer?

    var body: some View {
        Image(systemName: systemImage)
            .font(.title3.weight(.bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .accessibilityLabel(accessibilityLabel)
            .onTapGesture {
                action()
            }
            .onLongPressGesture(minimumDuration: 0.35, pressing: { isPressing in
                if isPressing {
                    timer?.invalidate()
                    timer = Timer.scheduledTimer(withTimeInterval: 0.16, repeats: true) { _ in
                        Task { @MainActor in action() }
                    }
                } else {
                    timer?.invalidate()
                    timer = nil
                }
            }, perform: {})
    }
}

struct VolumeControlSheet: View {
    @EnvironmentObject var manager: TVConnectionManager
    @Environment(\.dismiss) var dismiss
    @State private var sliderVal: Double = 15

    var body: some View {
        ZStack {
            TVPalette.bg.ignoresSafeArea()
            VStack(spacing: 20) {
                HStack {
                    Label("Canlı Ses Seviyesi", systemImage: "speaker.wave.3.fill")
                        .font(.headline)
                    Spacer()
                    Text("%\(Int(sliderVal))")
                        .font(.title3.bold())
                        .foregroundStyle(TVPalette.accentCyan)
                }

                Slider(value: $sliderVal, in: 0...100, step: 1) { editing in
                    if !editing {
                        manager.applyVolumeSlider(Int(sliderVal))
                    }
                }
                .tint(TVPalette.accentCyan)

                HStack(spacing: 12) {
                    Button {
                        manager.toggleMute()
                    } label: {
                        Label(manager.isMuted ? "Sesi Aç" : "Sessize Al", systemImage: manager.isMuted ? "speaker.wave.2.fill" : "speaker.slash.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .tvGlassCapsule(interactive: true, tintColor: manager.isMuted ? TVPalette.accentPink.opacity(0.35) : nil)
                    }
                    .buttonStyle(.plain)

                    Button {
                        dismiss()
                    } label: {
                        Text("Tamam")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .tvGlassCapsule(interactive: true, tintColor: TVPalette.accentViolet.opacity(0.45))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(24)
        }
        .onAppear {
            sliderVal = Double(manager.volume)
        }
    }
}
