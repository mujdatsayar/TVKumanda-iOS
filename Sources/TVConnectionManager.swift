import Foundation
import Combine

@MainActor
final class TVConnectionManager: ObservableObject {
    @Published var connectionState: ConnectionState = .idle
    @Published var discoveredTVs: [DiscoveredTV] = []
    @Published var scanProgress: Double = 0.0
    @Published var localIP: String = TVDiscoveryService.getLocalWiFiIPv4() ?? ""

    @Published var volume: Int = 15
    @Published var isMuted: Bool = false
    @Published var channels: [TVChannel] = []
    @Published var currentChannelMajor: Int?
    @Published var favoriteChannels: Set<Int> = []
    @Published var isLoadingChannels: Bool = false
    @Published var channelSwitchMode: ChannelSwitchMode = .auto

    @Published var showConnectionSheet: Bool = false
    @Published var toastMessage: String?

    private let client = SamsungTVClient()
    private var channelListType: String = "0x01"
    private var hasStartedInitial = false
    private var toastTask: Task<Void, Never>?

    private let deviceIdKey = "tvkumanda_device_id"
    private let savedTVKey = "tvkumanda_saved_tv"
    private let credsKey = "tvkumanda_paired_creds"
    private let favChKey = "tvkumanda_fav_channels"
    private let switchModeKey = "tvkumanda_switch_mode"

    var deviceId: String {
        if let existing = UserDefaults.standard.string(forKey: deviceIdKey), !existing.isEmpty {
            return existing
        }
        let fresh = UUID().uuidString.lowercased()
        UserDefaults.standard.set(fresh, forKey: deviceIdKey)
        return fresh
    }

    var savedTV: DiscoveredTV? {
        get {
            guard let data = UserDefaults.standard.data(forKey: savedTVKey) else { return nil }
            return try? JSONDecoder().decode(DiscoveredTV.self, from: data)
        }
        set {
            if let v = newValue, let data = try? JSONEncoder().encode(v) {
                UserDefaults.standard.set(data, forKey: savedTVKey)
            } else {
                UserDefaults.standard.removeObject(forKey: savedTVKey)
            }
        }
    }

    var pairedCredsMap: [String: PairedCredentials] {
        get {
            guard let data = UserDefaults.standard.data(forKey: credsKey),
                  let map = try? JSONDecoder().decode([String: PairedCredentials].self, from: data) else {
                return [:]
            }
            return map
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                UserDefaults.standard.set(data, forKey: credsKey)
            }
        }
    }

    private var channelsCacheURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("tv_channels_cache.json")
    }

    init() {
        let favs = UserDefaults.standard.array(forKey: favChKey) as? [Int] ?? []
        self.favoriteChannels = Set(favs)
        if let modeRaw = UserDefaults.standard.string(forKey: switchModeKey),
           let mode = ChannelSwitchMode(rawValue: modeRaw) {
            self.channelSwitchMode = mode
        }
        loadCachedChannels()

        client.onSocketDisconnected = { [weak self] in
            Task { @MainActor in
                guard let self = self else { return }
                if case .connected(let tv) = self.connectionState {
                    self.connectionState = .connecting("Yeniden bağlanıyor...")
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    await self.connect(to: tv, autoTriggered: true)
                }
            }
        }

        client.onTizenTokenReceived = { [weak self] token in
            Task { @MainActor in
                guard let self = self, let tv = self.connectionState.connectedTV else { return }
                var map = self.pairedCredsMap
                map[tv.id] = PairedCredentials(
                    tvId: tv.id,
                    ctxHex: "",
                    sessionId: 0,
                    tizenToken: token,
                    updatedAt: Date()
                )
                self.pairedCredsMap = map
            }
        }
    }

    func startInitialConnection() {
        guard !hasStartedInitial else { return }
        hasStartedInitial = true
        localIP = TVDiscoveryService.getLocalWiFiIPv4() ?? ""

        Task {
            // Fast reconnect (< 450ms) to previously paired TV
            if let last = savedTV {
                connectionState = .connecting("\(last.displayName) bağlanıyor...")
                if let live = await TVDiscoveryService.probeTV(ip: last.ip, timeout: 0.9) {
                    savedTV = live
                    if !live.supportsPinPairing || pairedCredsMap[live.id] != nil {
                        await connect(to: live, autoTriggered: true)
                        if connectionState.isConnected { return }
                    }
                }
            }

            // Otherwise show connection sheet & run fast Wi-Fi subnet scan
            showConnectionSheet = true
            await startScan()
        }
    }

    func refreshIfNeeded() {
        localIP = TVDiscoveryService.getLocalWiFiIPv4() ?? ""
        guard let target = connectionState.connectedTV ?? savedTV else { return }
        // Only reconnect if we are not already actively connected or pairing
        if case .needsPin = connectionState { return }
        if case .pairing = connectionState { return }
        Task {
            // Give iOS Wi-Fi 350ms to wake up after returning from background
            try? await Task.sleep(nanoseconds: 350_000_000)
            if let live = await TVDiscoveryService.probeTV(ip: target.ip, timeout: 1.2) {
                savedTV = live
                if !live.supportsPinPairing || pairedCredsMap[live.id] != nil {
                    await connect(to: live, autoTriggered: true)
                }
            }
        }
    }

    func startScan() async {
        localIP = TVDiscoveryService.getLocalWiFiIPv4() ?? ""
        scanProgress = 0.0
        if !connectionState.isConnected {
            connectionState = .scanning
        }

        let found = await TVDiscoveryService.scanSubnet { prog in
            Task { @MainActor in
                self.scanProgress = prog
            }
        }
        self.discoveredTVs = found

        if let last = savedTV,
           let matched = found.first(where: { $0.id == last.id || $0.ip == last.ip }),
           (!matched.supportsPinPairing || pairedCredsMap[matched.id] != nil),
           !connectionState.isConnected {
            await connect(to: matched, autoTriggered: true)
        } else if found.isEmpty && !connectionState.isConnected {
            connectionState = .idle
        } else if !connectionState.isConnected {
            connectionState = .idle
        }
    }

    func connectManualIP(_ ip: String) async {
        let trimmed = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        connectionState = .connecting("\(trimmed) kontrol ediliyor...")
        if let tv = await TVDiscoveryService.probeTV(ip: trimmed, timeout: 2.0) {
            if !discoveredTVs.contains(where: { $0.id == tv.id }) {
                discoveredTVs.insert(tv, at: 0)
            }
            await connect(to: tv, autoTriggered: false)
        } else {
            connectionState = .error("\(trimmed) adresinde Samsung TV bulunamadı.")
            showToast("TV bulunamadı: Aynı Wi-Fi ağında ve TV'nin açık olduğundan emin olun.")
        }
    }

    func connect(to tv: DiscoveredTV, autoTriggered: Bool) async {
        savedTV = tv
        let creds = pairedCredsMap[tv.id]

        if tv.supportsPinPairing && creds == nil {
            await beginPinPairing(for: tv)
            return
        }

        connectionState = .connecting("\(tv.displayName) bağlanıyor...")
        do {
            try await client.connect(tv: tv, credentials: creds, deviceId: deviceId)
            connectionState = .connected(tv)
            showConnectionSheet = false
            Haptics.success()
            if !autoTriggered {
                showToast("\(tv.displayName) bağlandı")
            }
            await loadTVLiveState(ip: tv.ip)
        } catch {
            // NEVER wipe saved PIN credentials on transient Wi-Fi/socket drops!
            // Keep credentials intact and let user retry or manually re-pair if needed.
            if !autoTriggered {
                connectionState = .error("Bağlantı kurulamadı. TV açıksa tekrar deneyin.")
                showToast("Bağlantı kurulamadı, tekrar denenebilir")
            } else {
                connectionState = .idle
            }
        }
    }

    func beginPinPairing(for tv: DiscoveredTV, notice: String? = nil) async {
        connectionState = .connecting("TV ekranında PIN hazırlanıyor...")
        do {
            try await client.requestPinOnTV(ip: tv.ip, deviceId: deviceId)
            connectionState = .needsPin(tv, notice)
            showConnectionSheet = true
        } catch {
            connectionState = .error("PIN isteği başarısız: \(error.localizedDescription)")
        }
    }

    func submitPin(_ pin: String, for tv: DiscoveredTV) async {
        connectionState = .pairing("PIN doğrulanıyor...")
        do {
            let res = try await client.verifyPin(ip: tv.ip, deviceId: deviceId, pin: pin)
            let creds = PairedCredentials(
                tvId: tv.id,
                ctxHex: res.ctxHex,
                sessionId: res.sessionId,
                tizenToken: nil,
                updatedAt: Date()
            )
            var map = pairedCredsMap
            map[tv.id] = creds
            pairedCredsMap = map
            savedTV = tv

            try await client.connect(tv: tv, credentials: creds, deviceId: deviceId)
            connectionState = .connected(tv)
            showConnectionSheet = false
            Haptics.success()
            showToast("Eşleştirme başarılı! \(tv.displayName) bağlandı.")
            await loadTVLiveState(ip: tv.ip)
        } catch {
            Haptics.error()
            connectionState = .needsPin(tv, error.localizedDescription)
        }
    }

    func forgetPairing(for tv: DiscoveredTV) {
        var map = pairedCredsMap
        map.removeValue(forKey: tv.id)
        pairedCredsMap = map
        if connectionState.connectedTV?.id == tv.id {
            client.disconnect()
            connectionState = .idle
        }
        showToast("\(tv.displayName) eşleştirmesi kaldırıldı")
    }

    func isPaired(_ tv: DiscoveredTV) -> Bool {
        !tv.supportsPinPairing || pairedCredsMap[tv.id] != nil
    }

    // MARK: - Live TV State & Controls

    func loadTVLiveState(ip: String) async {
        async let volTask = client.getVolume(ip: ip)
        async let muteTask = client.getMute(ip: ip)
        async let curChTask = client.fetchCurrentChannelMajor(ip: ip)
        async let chListTask = client.fetchChannelList(ip: ip)

        if let v = await volTask { self.volume = v }
        if let m = await muteTask { self.isMuted = m }
        if let ch = await curChTask { self.currentChannelMajor = ch }

        let listRes = await chListTask
        if !listRes.channels.isEmpty {
            self.channels = listRes.channels
            self.channelListType = listRes.listType
            saveCachedChannels(listRes.channels)
        }
    }

    func refreshChannels() async {
        guard let tv = connectionState.connectedTV else {
            showToast("Önce TV bağlantısını kurun")
            showConnectionSheet = true
            return
        }
        isLoadingChannels = true
        defer { isLoadingChannels = false }
        let listRes = await client.fetchChannelList(ip: tv.ip)
        if !listRes.channels.isEmpty {
            self.channels = listRes.channels
            self.channelListType = listRes.listType
            saveCachedChannels(listRes.channels)
            showToast("\(listRes.channels.count) kanal güncellendi")
        }
        if let cur = await client.fetchCurrentChannelMajor(ip: tv.ip) {
            self.currentChannelMajor = cur
        }
    }

    func sendKey(_ key: RemoteKey) {
        Haptics.medium()
        if (key == .power || key == .powerOff), !connectionState.isConnected, let last = savedTV, !last.wifiMac.isEmpty {
            TVDiscoveryService.sendWakeOnLAN(mac: last.wifiMac, broadcastSafeIP: last.ip)
            showToast("TV açma sinyali gönderildi (WoL)")
            return
        }

        Task {
            do {
                try await client.sendKey(key)
                if key == .volUp || key == .volDown || key == .mute,
                   let ip = connectionState.connectedTV?.ip {
                    try? await Task.sleep(nanoseconds: 140_000_000)
                    if let v = await client.getVolume(ip: ip) { self.volume = v }
                    if let m = await client.getMute(ip: ip) { self.isMuted = m }
                } else if key == .chUp || key == .chDown || key == .preCh,
                          let ip = connectionState.connectedTV?.ip {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    if let cur = await client.fetchCurrentChannelMajor(ip: ip) {
                        self.currentChannelMajor = cur
                    }
                }
            } catch {
                showToast("Komut gönderilemedi: TV bağlantısını kontrol edin")
            }
        }
    }

    func applyVolumeSlider(_ newVolume: Int) {
        self.volume = max(0, min(100, newVolume))
        guard let ip = connectionState.connectedTV?.ip else { return }
        Task {
            await client.setVolume(ip: ip, volume: self.volume)
        }
    }

    func toggleMute() {
        Haptics.medium()
        if let ip = connectionState.connectedTV?.ip {
            let nextMute = !isMuted
            isMuted = nextMute
            Task {
                await client.setMute(ip: ip, mute: nextMute)
            }
        } else {
            sendKey(.mute)
        }
    }

    func switchChannel(to channel: TVChannel) {
        Haptics.medium()
        guard let tv = connectionState.connectedTV else {
            showConnectionSheet = true
            return
        }
        currentChannelMajor = channel.majorCh
        showToast("Kanal \(channel.majorCh): \(channel.name)")
        Task {
            try? await client.switchChannel(
                ip: tv.ip,
                channel: channel,
                listType: channelListType,
                mode: channelSwitchMode
            )
        }
    }

    func setChannelSwitchMode(_ mode: ChannelSwitchMode) {
        channelSwitchMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: switchModeKey)
    }

    func toggleFavoriteChannel(_ major: Int) {
        Haptics.light()
        if favoriteChannels.contains(major) {
            favoriteChannels.remove(major)
        } else {
            favoriteChannels.insert(major)
        }
        UserDefaults.standard.set(Array(favoriteChannels), forKey: favChKey)
    }

    func sendText(_ text: String, pressEnter: Bool = true) {
        Haptics.light()
        let clean = text
        guard !clean.isEmpty else { return }
        Task {
            do {
                try await client.sendText(clean, pressEnter: pressEnter)
                showToast("Metin TV'ye gönderildi")
            } catch {
                showToast("Metin gönderilemedi: TV bağlantısını kontrol edin")
            }
        }
    }

    func launchApp(_ appName: String, title: String) {
        Haptics.medium()
        guard let tv = connectionState.connectedTV else {
            showConnectionSheet = true
            return
        }
        Task {
            let ok = await client.launchApp(ip: tv.ip, appName: appName)
            showToast(ok ? "\(title) açılıyor..." : "\(title) başlatılamadı")
        }
    }

    func openBrowser(_ urlOrSearch: String) {
        Haptics.medium()
        guard let tv = connectionState.connectedTV else {
            showConnectionSheet = true
            return
        }
        Task {
            let ok = await client.openBrowser(ip: tv.ip, targetUrl: urlOrSearch)
            showToast(ok ? "TV Tarayıcısı açılıyor..." : "Tarayıcı komutu desteklenmedi")
        }
    }

    func showToast(_ message: String) {
        toastTask?.cancel()
        toastMessage = message
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if !Task.isCancelled {
                toastMessage = nil
            }
        }
    }

    private func loadCachedChannels() {
        guard let data = try? Data(contentsOf: channelsCacheURL),
              let decoded = try? JSONDecoder().decode([TVChannel].self, from: data) else {
            return
        }
        self.channels = decoded
    }

    private func saveCachedChannels(_ list: [TVChannel]) {
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: channelsCacheURL, options: .atomic)
        }
    }
}

private extension TVDiscoveryService {
    static func sendWakeOnLAN(mac: String, broadcastSafeIP: String) {
        sendWakeOnLAN(mac: mac, subnetIP: broadcastSafeIP)
    }
}
