import SwiftUI

struct ConnectionSheetView: View {
    @EnvironmentObject var manager: TVConnectionManager
    @Environment(\.dismiss) var dismiss

    @State private var showHelpModal = false
    @State private var manualIP: String = "192.168.1.8"
    @State private var showManualEntry = false
    @State private var pulse = false

    var body: some View {
        NavigationStack {
            ZStack {
                TVPalette.bg.ignoresSafeArea()

                Group {
                    switch manager.connectionState {
                    case .needsPin(let tv, let errMsg):
                        PinPairingView(tv: tv, errorMessage: errMsg)
                            .environmentObject(manager)
                    case .pairing(let msg):
                        statusLoadingView(title: "Eşleştiriliyor", subtitle: msg)
                    case .connecting(let msg):
                        statusLoadingView(title: "Bağlanıyor", subtitle: msg)
                    default:
                        discoveryMainView
                    }
                }
            }
            .navigationTitle("Bağlantılarınız")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showHelpModal = true
                    } label: {
                        Image(systemName: "questionmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.white)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kapat") {
                        dismiss()
                    }
                    .foregroundStyle(TVPalette.accentCyan)
                }
            }
            .alert("Bağlantı Yardımı", isPresented: $showHelpModal) {
                Button("Tamam", role: .cancel) {}
            } message: {
                Text("1. iPhone ve TV aynı Wi-Fi ağına bağlı olmalıdır.\n2. TV açık durumda olmalıdır.\n3. İlk bağlantıda TV ekranında beliren 4 haneli PIN kodunu girmeniz yeterlidir.\n4. Otomatik bulunmazsa IP ile elle bağlanabilirsiniz.")
            }
        }
        .onAppear {
            pulse = true
            if let saved = manager.savedTV, !saved.ip.isEmpty {
                manualIP = saved.ip
            }
        }
    }

    private var discoveryMainView: some View {
        VStack(spacing: 18) {
            if case .scanning = manager.connectionState {
                scanningRadarView
            } else if manager.discoveredTVs.isEmpty {
                notFoundView
            } else {
                discoveredListView
            }

            if showManualEntry {
                HStack(spacing: 10) {
                    TextField("Örn: 192.168.1.8", text: $manualIP)
                        .keyboardType(.decimalPad)
                        .padding(12)
                        .background(TVPalette.surfaceElevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Button {
                        Haptics.medium()
                        Task { await manager.connectManualIP(manualIP) }
                    } label: {
                        Text("Bağlan")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(TVPalette.accentCyan, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .padding(.horizontal, 20)
            }

            Spacer(minLength: 8)
        }
        .padding(.top, 12)
    }

    private var scanningRadarView: some View {
        VStack(spacing: 22) {
            Spacer()
            ZStack {
                Circle()
                    .stroke(TVPalette.accentCyan.opacity(0.25), lineWidth: 2)
                    .frame(width: 120, height: 120)
                    .scaleEffect(pulse ? 1.35 : 0.85)
                    .opacity(pulse ? 0.0 : 0.9)
                    .animation(.easeOut(duration: 1.5).repeatForever(autoreverses: false), value: pulse)

                Circle()
                    .fill(TVPalette.surfaceElevated)
                    .frame(width: 84, height: 84)
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(spacing: 8) {
                Text("Cihaz aranıyor...")
                    .font(.headline)
                Text("Telefonunuzun ve televizyonunuzun aynı Wi-Fi ağına bağlı olduğundan emin olun.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)

                if !manager.localIP.isEmpty {
                    Text("Ağınız: \(manager.localIP) • %\(Int(manager.scanProgress * 100))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(TVPalette.accentCyan)
                        .padding(.top, 4)
                }
            }

            Spacer()

            Button {
                showManualEntry.toggle()
            } label: {
                Text("IP ile Bağlan")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(.white, in: Capsule())
            }
            .padding(.horizontal, 36)
        }
    }

    private var notFoundView: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "tv.slash")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)

            VStack(spacing: 8) {
                Text("Televizyon Bulunamadı")
                    .font(.headline)
                Text("Televizyonun açık ve aynı Wi-Fi ağında olduğundan emin olun. iPhone Ayarlar > Gizlilik > Yerel Ağ iznini kontrol edin.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }

            HStack(spacing: 12) {
                Button {
                    Task { await manager.startScan() }
                } label: {
                    Text("Tekrar Tara")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(.white, in: Capsule())
                }

                Button {
                    showManualEntry = true
                } label: {
                    Text("IP Gir")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .tvGlassCapsule(interactive: true)
                }
            }
            .padding(.horizontal, 28)
            Spacer()
        }
    }

    private var discoveredListView: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Bulunan Cihazlar")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    Task { await manager.startScan() }
                } label: {
                    Label("Yenile", systemImage: "arrow.clockwise")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(TVPalette.accentCyan)
                }
            }
            .padding(.horizontal, 20)

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(manager.discoveredTVs) { tv in
                        let isConnected = manager.connectionState.connectedTV?.id == tv.id
                        let paired = manager.isPaired(tv)

                        HStack(spacing: 12) {
                            Button {
                                Haptics.medium()
                                Task { await manager.connect(to: tv, autoTriggered: false) }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "tv.fill")
                                        .font(.title3)
                                        .foregroundStyle(isConnected ? TVPalette.accentGreen : TVPalette.accentCyan)
                                        .frame(width: 42, height: 42)
                                        .background(TVPalette.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(tv.displayName)
                                            .font(.subheadline.weight(.bold))
                                            .foregroundStyle(.white)
                                        Text("\(tv.modelName) • \(tv.ip)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer(minLength: 4)

                                    if isConnected {
                                        Text("Bağlı")
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(TVPalette.accentGreen.opacity(0.22), in: Capsule())
                                            .foregroundStyle(TVPalette.accentGreen)
                                    } else if paired {
                                        Text("Eşleşmiş")
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(TVPalette.accentCyan.opacity(0.2), in: Capsule())
                                            .foregroundStyle(TVPalette.accentCyan)
                                    } else {
                                        Text("PIN Gerekli")
                                            .font(.caption2.weight(.bold))
                                            .padding(.horizontal, 9)
                                            .padding(.vertical, 4)
                                            .background(Color.orange.opacity(0.22), in: Capsule())
                                            .foregroundStyle(.orange)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if paired && tv.supportsPinPairing {
                                Button {
                                    Haptics.light()
                                    Task { await manager.beginPinPairing(for: tv, notice: "Yeni PIN kodu TV'ye gönderildi.") }
                                } label: {
                                    Image(systemName: "key.fill")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.orange)
                                        .frame(width: 32, height: 32)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    manager.forgetPairing(for: tv)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 32, height: 32)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(12)
                        .tvGlassCard(cornerRadius: 18, interactive: true)
                    }
                }
                .padding(.horizontal, 16)
            }

            Button {
                showManualEntry.toggle()
            } label: {
                Text(showManualEntry ? "Elle IP Girişini Gizle" : "Bağlanamıyorum • IP ile Bağlan")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            }
        }
    }

    private func statusLoadingView(title: String, subtitle: String) -> some View {
        VStack(spacing: 18) {
            ProgressView()
                .scaleEffect(1.3)
                .tint(TVPalette.accentCyan)
            Text(title)
                .font(.headline)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
    }
}

// MARK: - 4-Digit PIN Pairing Screen

struct PinPairingView: View {
    @EnvironmentObject var manager: TVConnectionManager
    let tv: DiscoveredTV
    let errorMessage: String?

    @State private var digits: [String] = []

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(TVPalette.accentCyan)
                Text("\(tv.displayName) Eşleştirme")
                    .font(.title3.bold())
                Text("TV ekranında beliren 4 haneli PIN kodunu girin.\nBir kez eşleştirdiğinizde sonraki açılışlarda otomatik bağlanır.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            if let err = errorMessage, !err.isEmpty {
                Text(err)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(TVPalette.accentPink)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            // 4 glowing PIN digit boxes
            HStack(spacing: 14) {
                ForEach(0..<4, id: \.self) { idx in
                    let val = idx < digits.count ? digits[idx] : ""
                    let active = idx == digits.count
                    Text(val)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 58, height: 68)
                        .background(TVPalette.surfaceElevated, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(active ? TVPalette.accentCyan : Color.white.opacity(0.14), lineWidth: active ? 2 : 1)
                        )
                }
            }

            // Custom large numeric keypad
            VStack(spacing: 10) {
                let grid = [
                    ["1", "2", "3"],
                    ["4", "5", "6"],
                    ["7", "8", "9"],
                    ["RESEND", "0", "DEL"]
                ]
                ForEach(0..<grid.count, id: \.self) { r in
                    HStack(spacing: 12) {
                        ForEach(grid[r], id: \.self) { item in
                            pinKeyButton(item)
                        }
                    }
                }
            }
            .padding(.horizontal, 28)

            Button {
                manager.connectionState = .idle
            } label: {
                Text("Başka TV Seç")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private func pinKeyButton(_ code: String) -> some View {
        Button {
            Haptics.light()
            if code == "DEL" {
                if !digits.isEmpty { digits.removeLast() }
            } else if code == "RESEND" {
                digits.removeAll()
                Task { await manager.beginPinPairing(for: tv, notice: "Yeni PIN kodu TV ekranına gönderildi.") }
            } else if digits.count < 4 {
                digits.append(code)
                if digits.count == 4 {
                    let pin = digits.joined()
                    Task { await manager.submitPin(pin, for: tv) }
                }
            }
        } label: {
            Group {
                if code == "DEL" {
                    Image(systemName: "delete.left.fill")
                        .font(.title3)
                } else if code == "RESEND" {
                    Text("Tekrar")
                        .font(.caption.weight(.bold))
                } else {
                    Text(code)
                        .font(.title2.weight(.bold))
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .tvGlassCard(cornerRadius: 16, interactive: true)
        }
        .buttonStyle(TactilePressStyle())
    }
}
