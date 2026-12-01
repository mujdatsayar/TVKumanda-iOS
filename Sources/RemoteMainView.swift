import SwiftUI

enum RemoteDeckMode: String, CaseIterable, Identifiable {
    case simple = "Sade Kumanda"
    case trackpad = "Trackpad"
    case keypad = "0–9 Rakam"
    var id: String { rawValue }
}

struct RemoteMainView: View {
    @EnvironmentObject var manager: TVConnectionManager
    let onOpenKeyboardTab: () -> Void

    @State private var deckMode: RemoteDeckMode = .simple
    @State private var showVolumeSlider: Bool = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                topHeaderBar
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
            HStack(spacing: 10) {
                Button {
                    manager.sendKey(.power)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "power")
                            .font(.system(size: 17, weight: .bold))
                        Text("AÇ / KAPAT")
                            .font(.caption.weight(.bold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .tvGlassCapsule(interactive: true, tintColor: TVPalette.accentPink.opacity(0.65))
                }
                .buttonStyle(TactilePressStyle(highlightColor: TVPalette.accentPink))

                Button {
                    Haptics.light()
                    manager.showConnectionSheet = true
                } label: {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(statusDotColor)
                            .frame(width: 9, height: 9)
                            .shadow(color: statusDotColor.opacity(0.85), radius: 5)
                        Text(statusLabelText)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .padding(.horizontal, 10)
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
                        .frame(width: 46, height: 46)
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
        case .scanning: return "Aranıyor..."
        case .connecting: return "Bağlanıyor..."
        case .pairing: return "Eşleşiyor..."
        case .needsPin: return "PIN Girin"
        case .error, .idle:
            if let saved = manager.savedTV {
                return "Bağlan: \(saved.displayName)"
            }
            return "TV Bağla"
        }
    }

    // MARK: - Mode Selector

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

    @ViewBuilder
    private var centerDeckContent: some View {
        switch deckMode {
        case .simple:
            elderFriendlySimpleDeck
        case .trackpad:
            TrackpadDeck()
                .environmentObject(manager)
        case .keypad:
            keypadAndMediaDeck
        }
    }

    // MARK: - 1. Elder-Friendly Big & Clear Primary Remote

    private var elderFriendlySimpleDeck: some View {
        VStack(spacing: 14) {
            // Big Volume + Channel + Center Mute/PreCh
            HStack(spacing: 12) {
                // Big Volume Rocker
                VStack(spacing: 0) {
                    RepeatableRemoteButton(
                        systemImage: "plus",
                        label: "SES +",
                        accessibilityLabel: "Ses Artır"
                    ) {
                        manager.sendKey(.volUp)
                    }

                    Button {
                        Haptics.light()
                        showVolumeSlider = true
                    } label: {
                        Text(manager.isMuted ? "SESSİZ" : "SES %\(manager.volume)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(manager.isMuted ? TVPalette.accentPink : TVPalette.accentCyan)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(TactilePressStyle())

                    RepeatableRemoteButton(
                        systemImage: "minus",
                        label: "SES −",
                        accessibilityLabel: "Ses Azalt"
                    ) {
                        manager.sendKey(.volDown)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 158)
                .tvGlassCard(cornerRadius: 24, interactive: true)

                // Center Quick Stack: SESSİZ & KAYNAK
                VStack(spacing: 10) {
                    Button {
                        manager.toggleMute()
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: manager.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(manager.isMuted ? TVPalette.accentPink : .white)
                            Text(manager.isMuted ? "SESİ AÇ" : "SESSİZ")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .tvGlassCard(cornerRadius: 20, interactive: true, tintColor: manager.isMuted ? TVPalette.accentPink.opacity(0.35) : nil)
                    }
                    .buttonStyle(TactilePressStyle())

                    Button {
                        manager.sendKey(.source)
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: "rectangle.on.rectangle.angled")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(TVPalette.accentCyan)
                            Text("KAYNAK")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .tvGlassCard(cornerRadius: 20, interactive: true)
                    }
                    .buttonStyle(TactilePressStyle())
                }
                .frame(width: 106, height: 158)

                // Big Channel Rocker
                VStack(spacing: 0) {
                    RepeatableRemoteButton(
                        systemImage: "chevron.up",
                        label: "KANAL +",
                        accessibilityLabel: "Kanal Yukarı"
                    ) {
                        manager.sendKey(.chUp)
                    }

                    Text(manager.currentChannelMajor != nil ? "CH \(manager.currentChannelMajor!)" : "KANAL")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.vertical, 6)

                    RepeatableRemoteButton(
                        systemImage: "chevron.down",
                        label: "KANAL −",
                        accessibilityLabel: "Kanal Aşağı"
                    ) {
                        manager.sendKey(.chDown)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 158)
                .tvGlassCard(cornerRadius: 24, interactive: true)
            }

            // Big Clear Navigation D-Pad
            ZStack {
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(TVPalette.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 34, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [TVPalette.accentViolet.opacity(0.45), TVPalette.accentCyan.opacity(0.25)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.5
                            )
                    )
                    .frame(height: 220)
                    .shadow(color: .black.opacity(0.45), radius: 16, y: 6)

                DPadButton(systemImage: "chevron.up", title: nil) { manager.sendKey(.up) }
                    .offset(y: -72)
                DPadButton(systemImage: "chevron.down", title: nil) { manager.sendKey(.down) }
                    .offset(y: 72)
                DPadButton(systemImage: "chevron.left", title: nil) { manager.sendKey(.left) }
                    .offset(x: -96)
                DPadButton(systemImage: "chevron.right", title: nil) { manager.sendKey(.right) }
                    .offset(x: 96)

                Button {
                    Haptics.medium()
                    manager.sendKey(.enter)
                } label: {
                    Text("OK")
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(.white)
                        .frame(width: 92, height: 92)
                        .background(
                            LinearGradient(
                                colors: [TVPalette.accentViolet, TVPalette.accentCyan],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: Circle()
                        )
                        .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1.5))
                        .shadow(color: TVPalette.accentViolet.opacity(0.5), radius: 14, y: 4)
                }
                .buttonStyle(TactilePressStyle())
            }

            // Prominent Big Action Row: GERİ (Highlighted!) | ANA MENÜ | ÇIKIŞ
            HStack(spacing: 10) {
                Button {
                    manager.sendKey(.returnKey)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.headline.weight(.bold))
                        Text("GERİ")
                            .font(.subheadline.weight(.heavy))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .tvGlassCard(cornerRadius: 18, interactive: true, tintColor: Color.orange.opacity(0.55))
                }
                .buttonStyle(TactilePressStyle(highlightColor: .orange))

                Button {
                    manager.sendKey(.home)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "house.fill")
                            .font(.headline.weight(.bold))
                        Text("ANA MENÜ")
                            .font(.subheadline.weight(.bold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 58)
                    .tvGlassCard(cornerRadius: 18, interactive: true, tintColor: TVPalette.accentViolet.opacity(0.4))
                }
                .buttonStyle(TactilePressStyle())

                Button {
                    manager.sendKey(.exitKey)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "xmark")
                            .font(.headline.weight(.bold))
                        Text("ÇIKIŞ")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .frame(width: 94)
                    .frame(height: 58)
                    .tvGlassCard(cornerRadius: 18, interactive: true)
                }
                .buttonStyle(TactilePressStyle())
            }
        }
    }

    // MARK: - 3. Keypad & Media

    private var keypadAndMediaDeck: some View {
        VStack(spacing: 12) {
            let rows: [[(String, RemoteKey)]] = [
                [("1", .num1), ("2", .num2), ("3", .num3)],
                [("4", .num4), ("5", .num5), ("6", .num6)],
                [("7", .num7), ("8", .num8), ("9", .num9)],
                [("ÖNCEKİ", .preCh), ("0", .num0), ("BİLGİ", .info)]
            ]
            ForEach(0..<rows.count, id: \.self) { r in
                HStack(spacing: 10) {
                    ForEach(rows[r], id: \.0) { item in
                        Button {
                            manager.sendKey(item.1)
                        } label: {
                            Text(item.0)
                                .font(item.0.count > 2 ? .caption.weight(.bold) : .title2.weight(.bold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 56)
                                .tvGlassCard(cornerRadius: 18, interactive: true)
                        }
                        .buttonStyle(TactilePressStyle())
                    }
                }
            }

            HStack(spacing: 10) {
                colorDotButton(color: .red, key: .red)
                colorDotButton(color: .green, key: .green)
                colorDotButton(color: .yellow, key: .yellow)
                colorDotButton(color: .blue, key: .blue)
            }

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
                .frame(height: 32)
                .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.9))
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
                .frame(height: 48)
                .tvGlassCard(cornerRadius: 16, interactive: true)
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
                                    .strokeBorder(TVPalette.accentCyan.opacity(0.3), lineWidth: 1.4)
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
                                        colors: [TVPalette.accentCyan.opacity(0.65), .clear],
                                        center: .center,
                                        startRadius: 2,
                                        endRadius: 48
                                    )
                                )
                                .frame(width: 96, height: 96)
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
                BottomPillButton(icon: "arrow.uturn.backward", label: "GERİ", tint: .orange) {
                    manager.sendKey(.returnKey)
                }
                BottomPillButton(icon: "checkmark.circle.fill", label: "OK", tint: TVPalette.accentViolet) {
                    manager.sendKey(.enter)
                }
                BottomPillButton(icon: "house.fill", label: "ANA MENÜ") {
                    manager.sendKey(.home)
                }
            }
        }
    }
}

// MARK: - Supporting Subviews

struct BottomPillButton: View {
    let icon: String
    let label: String
    var tint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.bold))
                Text(label)
                    .font(.caption.weight(.bold))
                    .lineLimit(1)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .tvGlassCard(cornerRadius: 16, interactive: true, tintColor: tint?.opacity(0.45))
        }
        .buttonStyle(TactilePressStyle())
    }
}

struct DPadButton: View {
    let systemImage: String
    let title: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: systemImage)
                    .font(.title.weight(.bold))
                if let t = title {
                    Text(t).font(.caption2.weight(.bold))
                }
            }
            .foregroundStyle(.white)
            .frame(width: 72, height: 64)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(TactilePressStyle())
    }
}

struct RepeatableRemoteButton: View {
    let systemImage: String
    let label: String
    let accessibilityLabel: String
    let action: () -> Void

    @State private var timer: Timer?
    @State private var isPressedVisual = false

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: systemImage)
                .font(.title3.weight(.bold))
            Text(label)
                .font(.system(size: 11, weight: .bold))
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(isPressedVisual ? TVPalette.accentCyan.opacity(0.28) : Color.clear)
        .scaleEffect(isPressedVisual ? 0.92 : 1.0)
        .animation(.easeOut(duration: 0.1), value: isPressedVisual)
        .contentShape(Rectangle())
        .accessibilityLabel(accessibilityLabel)
        .onTapGesture {
            isPressedVisual = true
            action()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) {
                isPressedVisual = false
            }
        }
        .onLongPressGesture(minimumDuration: 0.35, pressing: { isPressing in
            isPressedVisual = isPressing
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
                    .buttonStyle(TactilePressStyle())

                    Button {
                        dismiss()
                    } label: {
                        Text("Tamam")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .tvGlassCapsule(interactive: true, tintColor: TVPalette.accentViolet.opacity(0.45))
                    }
                    .buttonStyle(TactilePressStyle())
                }
            }
            .padding(24)
        }
        .onAppear {
            sliderVal = Double(manager.volume)
        }
    }
}
