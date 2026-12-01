import Foundation

enum SamsungClientError: Error, LocalizedError {
    case invalidURL
    case pairingRequestFailed(String)
    case socketNotConnected
    case authExpired

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "Geçersiz televizyon adresi."
        case .pairingRequestFailed(let msg): return msg
        case .socketNotConnected: return "Televizyon bağlantısı kurulu değil."
        case .authExpired: return "TV oturumu sona erdi, yeniden PIN doğrulaması gerekiyor."
        }
    }
}

final class SamsungTVClient: NSObject, URLSessionWebSocketDelegate {
    private let appId = "12345"
    private let userId = "654321"

    private lazy var wsSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 8
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    private lazy var httpSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 6
        cfg.timeoutIntervalForResource = 12
        return URLSession(configuration: cfg)
    }()

    private var webSocketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var lastRequestId: Int = 0
    private var activeTV: DiscoveredTV?
    private var activeCredentials: PairedCredentials?
    private var activeDeviceId: String = ""
    private var lastSendDate: Date = .distantPast
    private let sendLock = NSLock()

    var onSocketDisconnected: (() -> Void)?
    var onTizenTokenReceived: ((String) -> Void)?

    // MARK: - 1. J-Series CloudPINPage Pairing (:8080)

    func requestPinOnTV(ip: String, deviceId: String) async throws {
        lastRequestId = 0

        guard let statusUrl = URL(string: "http://\(ip):8080/ws/apps/CloudPINPage") else {
            throw SamsungClientError.invalidURL
        }
        var getReq = URLRequest(url: statusUrl)
        getReq.cachePolicy = .reloadIgnoringLocalCacheData
        let (statusData, _) = try await httpSession.data(for: getReq)
        let statusXml = String(data: statusData, encoding: .utf8) ?? ""

        if statusXml.lowercased().contains("stopped") {
            var postReq = URLRequest(url: statusUrl)
            postReq.httpMethod = "POST"
            postReq.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
            postReq.httpBody = Data("pin4".utf8)
            _ = try await httpSession.data(for: postReq)
        }

        guard let step0Url = URL(string: "http://\(ip):8080/ws/pairing?step=0&app_id=\(appId)&device_id=\(deviceId)&type=1") else {
            throw SamsungClientError.invalidURL
        }
        var step0Req = URLRequest(url: step0Url)
        step0Req.cachePolicy = .reloadIgnoringLocalCacheData
        _ = try await httpSession.data(for: step0Req)
    }

    func verifyPin(ip: String, deviceId: String, pin: String) async throws -> (ctxHex: String, sessionId: Int) {
        let cleanPin = pin.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanPin.count == 4 else {
            throw SamsungClientError.pairingRequestFailed("Lütfen 4 haneli PIN kodunu girin.")
        }

        // Re-ensure step=0 before step=1
        if let step0Url = URL(string: "http://\(ip):8080/ws/pairing?step=0&app_id=\(appId)&device_id=\(deviceId)&type=1") {
            _ = try? await httpSession.data(from: step0Url)
        }

        // Step 1: ServerHello
        let hello = try SmartCrypto.generateServerHello(userId: userId, pin: cleanPin)
        guard let step1Url = URL(string: "http://\(ip):8080/ws/pairing?step=1&app_id=\(appId)&device_id=\(deviceId)") else {
            throw SamsungClientError.invalidURL
        }
        var step1Req = URLRequest(url: step1Url)
        step1Req.httpMethod = "POST"
        step1Req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let step1Body = "{\"auth_Data\":{\"auth_type\":\"SPC\",\"GeneratorServerHello\":\"\(hello.serverHello.hexUpper)\"}}"
        step1Req.httpBody = Data(step1Body.utf8)

        let (step1Data, _) = try await httpSession.data(for: step1Req)
        let step1Text = String(data: step1Data, encoding: .utf8) ?? ""

        guard let reqIdStr = firstMatch(pattern: "request_id.*?(\\d+)", in: step1Text),
              let reqId = Int(reqIdStr),
              let clientHelloHex = firstMatch(pattern: "GeneratorClientHello.*?([0-9A-Fa-f]{40,})", in: step1Text) else {
            throw SamsungClientError.pairingRequestFailed("TV'den geçerli PIN yanıtı alınamadı.")
        }
        lastRequestId = reqId

        let parsed = try SmartCrypto.parseClientHello(clientHelloHex: clientHelloHex, aesKey: hello.aesKey, gUserId: userId)

        // Step 2: Acknowledge
        let serverAck = SmartCrypto.generateServerAcknowledge(skPrime: parsed.skPrime)
        guard let step2Url = URL(string: "http://\(ip):8080/ws/pairing?step=2&app_id=\(appId)&device_id=\(deviceId)") else {
            throw SamsungClientError.invalidURL
        }
        var step2Req = URLRequest(url: step2Url)
        step2Req.httpMethod = "POST"
        step2Req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let step2Body = "{\"auth_Data\":{\"auth_type\":\"SPC\",\"request_id\":\"\(reqId)\",\"ServerAckMsg\":\"\(serverAck)\"}}"
        step2Req.httpBody = Data(step2Body.utf8)

        let (step2Data, _) = try await httpSession.data(for: step2Req)
        let step2Text = String(data: step2Data, encoding: .utf8) ?? ""

        guard let clientAckHex = firstMatch(pattern: "ClientAckMsg.*?([0-9A-Fa-f]{20,})", in: step2Text),
              let sessStr = firstMatch(pattern: "session_id.*?(\\d+)", in: step2Text),
              let sessionId = Int(sessStr) else {
            throw SamsungClientError.pairingRequestFailed("Oturum anahtarı alınamadı.")
        }

        guard SmartCrypto.parseClientAcknowledge(clientAckHex: clientAckHex, skPrime: parsed.skPrime) else {
            throw SamsungClientError.pairingRequestFailed("PIN doğrulama imzası uyuşmadı.")
        }

        // Dismiss PIN popup on TV (best-effort)
        if let closeUrl = URL(string: "http://\(ip):8080/ws/apps/CloudPINPage/run") {
            var delReq = URLRequest(url: closeUrl)
            delReq.httpMethod = "DELETE"
            _ = try? await httpSession.data(for: delReq)
        }

        return (parsed.ctx.hexUpper, sessionId)
    }

    // MARK: - 2. Persistent Control WebSocket

    func connect(tv: DiscoveredTV, credentials: PairedCredentials?, deviceId: String) async throws {
        disconnect()
        self.activeTV = tv
        self.activeCredentials = credentials
        self.activeDeviceId = deviceId

        if tv.supportsPinPairing {
            guard let creds = credentials, !creds.ctxHex.isEmpty else {
                throw SamsungClientError.authExpired
            }
            try await connectJSeriesSocket(ip: tv.ip)
        } else {
            try await connectModernTizenSocket(ip: tv.ip, token: credentials?.tizenToken)
        }
    }

    private func connectJSeriesSocket(ip: String) async throws {
        let millis = Int64(Date().timeIntervalSince1970 * 1000)
        guard let handshakeUrl = URL(string: "http://\(ip):8000/socket.io/1/?t=\(millis)") else {
            throw SamsungClientError.invalidURL
        }
        var hsReq = URLRequest(url: handshakeUrl)
        hsReq.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, _) = try await httpSession.data(for: hsReq)
        let hsText = String(data: data, encoding: .utf8) ?? ""
        guard let socketToken = hsText.split(separator: ":").first, !socketToken.isEmpty,
              let wsUrl = URL(string: "ws://\(ip):8000/socket.io/1/websocket/\(socketToken)") else {
            throw SamsungClientError.socketNotConnected
        }

        let task = wsSession.webSocketTask(with: wsUrl)
        self.webSocketTask = task
        task.resume()

        // Socket.IO v0.9 requires subscribing to /com.samsung.companion namespace
        try await task.send(.string("1::/com.samsung.companion"))
        try await Task.sleep(nanoseconds: 250_000_000)

        startReceiveLoop(task: task, isJSeries: true)
    }

    private func connectModernTizenSocket(ip: String, token: String?) async throws {
        let nameB64 = Data("TVKumanda".utf8).base64EncodedString()
        var urlStr = "ws://\(ip):8001/api/v2/channels/samsung.remote.control?name=\(nameB64)"
        if let token = token, !token.isEmpty {
            urlStr += "&token=\(token)"
        }
        guard let wsUrl = URL(string: urlStr) else {
            throw SamsungClientError.invalidURL
        }
        let task = wsSession.webSocketTask(with: wsUrl)
        self.webSocketTask = task
        task.resume()
        startReceiveLoop(task: task, isJSeries: false)
    }

    private func startReceiveLoop(task: URLSessionWebSocketTask, isJSeries: Bool) {
        receiveTask?.cancel()
        receiveTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    let msg = try await task.receive()
                    guard let self = self else { return }
                    if case .string(let text) = msg {
                        if isJSeries {
                            if text == "2::" || text.hasPrefix("2::") {
                                try? await task.send(.string("2::"))
                            }
                        } else if text.contains("ms.channel.connect"),
                                  let tok = self.firstMatch(pattern: "\"token\"\\s*:\\s*\"([^\"]+)\"", in: text) {
                            self.onTizenTokenReceived?(tok)
                        }
                    }
                } catch {
                    self?.onSocketDisconnected?()
                    break
                }
            }
        }
    }

    func disconnect() {
        receiveTask?.cancel()
        receiveTask = nil
        webSocketTask?.cancel(with: .normalClosure, reason: nil)
        webSocketTask = nil
    }

    func sendKey(_ key: RemoteKey, cmd: String = "Click") async throws {
        try await ensureConnected()
        guard let tv = activeTV, let task = webSocketTask else {
            throw SamsungClientError.socketNotConnected
        }

        try await throttleSendSpacing()

        if tv.supportsPinPairing {
            guard let creds = activeCredentials else {
                throw SamsungClientError.authExpired
            }
            let json = SmartCrypto.remoteKeyJSON(key.rawValue, cmd: cmd)
            let frame = try SmartCrypto.encryptedCompanionFrame(jsonBody: json, ctxHex: creds.ctxHex, sessionId: creds.sessionId)
            try await task.send(.string(frame))
        } else {
            let payload = "{\"method\":\"ms.remote.control\",\"params\":{\"Cmd\":\"\(cmd)\",\"DataOfCmd\":\"\(key.rawValue)\",\"Option\":\"false\",\"TypeOfRemote\":\"SendRemoteKey\"}}"
            try await task.send(.string(payload))
        }
    }

    func sendText(_ text: String, pressEnter: Bool) async throws {
        try await ensureConnected()
        guard let tv = activeTV, let task = webSocketTask else {
            throw SamsungClientError.socketNotConnected
        }

        if tv.supportsPinPairing {
            guard let creds = activeCredentials else {
                throw SamsungClientError.authExpired
            }
            // Send SmartText encrypted companion event (Base64 encoded + plain fallback for compatibility)
            let b64 = Data(text.utf8).base64EncodedString()
            let jsonSmartText = "{\"method\":\"POST\",\"body\":{\"plugin\":\"SmartText\",\"param1\":\"uuid:12345\",\"param2\":\"\(b64)\",\"param3\":\"true\",\"api\":\"SendText\",\"version\":\"1.000\"}}"
            let frame1 = try SmartCrypto.encryptedCompanionFrame(jsonBody: jsonSmartText, ctxHex: creds.ctxHex, sessionId: creds.sessionId)
            try await task.send(.string(frame1))

            // Also dispatch SendInputString format wrapped for companion IME
            let escaped = jsonEscape(text)
            let jsonIme = "{\"method\":\"POST\",\"body\":{\"plugin\":\"RemoteControl\",\"param1\":\"uuid:12345\",\"param2\":\"SendInputString\",\"param3\":\"\(escaped)\",\"param4\":false,\"api\":\"SendInputString\",\"version\":\"1.000\"}}"
            let frame2 = try SmartCrypto.encryptedCompanionFrame(jsonBody: jsonIme, ctxHex: creds.ctxHex, sessionId: creds.sessionId)
            try? await Task.sleep(nanoseconds: 50_000_000)
            try? await task.send(.string(frame2))
        } else {
            let b64 = Data(text.utf8).base64EncodedString()
            let payload = "{\"method\":\"ms.remote.control\",\"params\":{\"Cmd\":\"\(b64)\",\"DataOfCmd\":\"base64\",\"TypeOfRemote\":\"SendInputString\"}}"
            try await task.send(.string(payload))
        }

        if pressEnter {
            try? await Task.sleep(nanoseconds: 80_000_000)
            try await sendKey(.enter)
        }
    }

    func sendDigitSequence(number: Int, pressEnter: Bool = true) async throws {
        let digits = String(number).compactMap { Int(String($0)) }
        for (idx, d) in digits.enumerated() {
            try await sendKey(.digit(d))
            if idx + 1 < digits.count {
                try await Task.sleep(nanoseconds: 130_000_000)
            }
        }
        if pressEnter {
            try await Task.sleep(nanoseconds: 150_000_000)
            try await sendKey(.enter)
        }
    }

    private func ensureConnected() async throws {
        if webSocketTask != nil { return }
        guard let tv = activeTV else {
            throw SamsungClientError.socketNotConnected
        }
        try await connect(tv: tv, credentials: activeCredentials, deviceId: activeDeviceId)
    }

    private func throttleSendSpacing() async throws {
        let waitNs: UInt64 = sendLock.withLock {
            let elapsed = Date().timeIntervalSince(lastSendDate)
            let target = 0.045
            if elapsed < target {
                let rem = target - elapsed
                lastSendDate = Date().addingTimeInterval(rem)
                return UInt64(rem * 1_000_000_000)
            } else {
                lastSendDate = Date()
                return 0
            }
        }
        if waitNs > 0 {
            try await Task.sleep(nanoseconds: waitNs)
        }
    }

    // MARK: - 3. UPnP Live Volume & Mute (:9197 RenderingControl1)

    func getVolume(ip: String) async -> Int? {
        let body = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
          <s:Body>
            <u:GetVolume xmlns:u="urn:schemas-upnp-org:service:RenderingControl:1">
              <InstanceID>0</InstanceID>
              <Channel>Master</Channel>
            </u:GetVolume>
          </s:Body>
        </s:Envelope>
        """
        guard let resp = try? await postSOAP(
            urlStr: "http://\(ip):9197/upnp/control/RenderingControl1",
            soapAction: "urn:schemas-upnp-org:service:RenderingControl:1#GetVolume",
            xmlBody: body
        ),
              let valStr = firstMatch(pattern: "<CurrentVolume>(\\d+)</CurrentVolume>", in: resp) else {
            return nil
        }
        return Int(valStr)
    }

    func getMute(ip: String) async -> Bool? {
        let body = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
          <s:Body>
            <u:GetMute xmlns:u="urn:schemas-upnp-org:service:RenderingControl:1">
              <InstanceID>0</InstanceID>
              <Channel>Master</Channel>
            </u:GetMute>
          </s:Body>
        </s:Envelope>
        """
        guard let resp = try? await postSOAP(
            urlStr: "http://\(ip):9197/upnp/control/RenderingControl1",
            soapAction: "urn:schemas-upnp-org:service:RenderingControl:1#GetMute",
            xmlBody: body
        ),
              let valStr = firstMatch(pattern: "<CurrentMute>([01]|true|false)</CurrentMute>", in: resp) else {
            return nil
        }
        return valStr == "1" || valStr.lowercased() == "true"
    }

    func setVolume(ip: String, volume: Int) async {
        let clamped = max(0, min(100, volume))
        let body = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
          <s:Body>
            <u:SetVolume xmlns:u="urn:schemas-upnp-org:service:RenderingControl:1">
              <InstanceID>0</InstanceID>
              <Channel>Master</Channel>
              <DesiredVolume>\(clamped)</DesiredVolume>
            </u:SetVolume>
          </s:Body>
        </s:Envelope>
        """
        _ = try? await postSOAP(
            urlStr: "http://\(ip):9197/upnp/control/RenderingControl1",
            soapAction: "urn:schemas-upnp-org:service:RenderingControl:1#SetVolume",
            xmlBody: body
        )
    }

    func setMute(ip: String, mute: Bool) async {
        let flag = mute ? "1" : "0"
        let body = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
          <s:Body>
            <u:SetMute xmlns:u="urn:schemas-upnp-org:service:RenderingControl:1">
              <InstanceID>0</InstanceID>
              <Channel>Master</Channel>
              <DesiredMute>\(flag)</DesiredMute>
            </u:SetMute>
          </s:Body>
        </s:Envelope>
        """
        _ = try? await postSOAP(
            urlStr: "http://\(ip):9197/upnp/control/RenderingControl1",
            soapAction: "urn:schemas-upnp-org:service:RenderingControl:1#SetMute",
            xmlBody: body
        )
    }

    // MARK: - 4. UPnP Live Channel List & Switching (:7677 MainTVAgent2)

    func fetchChannelList(ip: String) async -> (channels: [TVChannel], listType: String) {
        let body = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
          <s:Body>
            <u:GetChannelListURL xmlns:u="urn:samsung.com:service:MainTVAgent2:1"></u:GetChannelListURL>
          </s:Body>
        </s:Envelope>
        """
        guard let resp = try? await postSOAP(
            urlStr: "http://\(ip):7677/MainTVServer2/control/MainTVAgent2",
            soapAction: "urn:samsung.com:service:MainTVAgent2:1#GetChannelListURL",
            xmlBody: body
        ),
              let urlStr = firstMatch(pattern: "<ChannelListURL>([^<]+)</ChannelListURL>", in: resp),
              let url = URL(string: urlStr) else {
            return ([], "0x01")
        }
        let listType = firstMatch(pattern: "<ChannelListType>([^<]+)</ChannelListType>", in: resp) ?? "0x01"

        var req = URLRequest(url: url, timeoutInterval: 6)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (blobData, _) = try? await httpSession.data(for: req) else {
            return ([], listType)
        }
        return (ChannelListParser.parse(data: blobData), listType)
    }

    func fetchCurrentChannelMajor(ip: String) async -> Int? {
        let body = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
          <s:Body>
            <u:GetCurrentMainTVChannel xmlns:u="urn:samsung.com:service:MainTVAgent2:1"></u:GetCurrentMainTVChannel>
          </s:Body>
        </s:Envelope>
        """
        guard let resp = try? await postSOAP(
            urlStr: "http://\(ip):7677/MainTVServer2/control/MainTVAgent2",
            soapAction: "urn:samsung.com:service:MainTVAgent2:1#GetCurrentMainTVChannel",
            xmlBody: body
        ) else {
            return nil
        }
        let unescaped = resp
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
        guard let numStr = firstMatch(pattern: "<MajorCh>(\\d+)</MajorCh>", in: unescaped) else {
            return nil
        }
        return Int(numStr)
    }

    func switchChannel(ip: String, channel: TVChannel, listType: String, mode: ChannelSwitchMode) async throws {
        if mode == .auto {
            let channelXml = "<Channel><ChType>SDTV</ChType><MajorCh>\(channel.majorCh)</MajorCh><MinorCh>\(channel.minorCh)</MinorCh><PTC>\(channel.ptc)</PTC><ProgNum>\(channel.progNum)</ProgNum></Channel>"
            let escapedXml = channelXml
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            let soap = """
            <?xml version="1.0" encoding="utf-8"?>
            <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
              <s:Body>
                <u:SetMainTVChannel xmlns:u="urn:samsung.com:service:MainTVAgent2:1">
                  <ChannelListType>\(listType)</ChannelListType>
                  <SatelliteID>0</SatelliteID>
                  <Channel>\(escapedXml)</Channel>
                </u:SetMainTVChannel>
              </s:Body>
            </s:Envelope>
            """
            if let resp = try? await postSOAP(
                urlStr: "http://\(ip):7677/MainTVServer2/control/MainTVAgent2",
                soapAction: "urn:samsung.com:service:MainTVAgent2:1#SetMainTVChannel",
                xmlBody: soap
            ),
               resp.contains("<Result>OK</Result>") {
                return
            }
        }

        // Reliable digit-key fallback (works in every TV menu / satellite mode)
        try await sendDigitSequence(number: channel.majorCh, pressEnter: true)
    }

    // MARK: - 5. DIAL Apps & TV Web Browser

    func launchApp(ip: String, appName: String) async -> Bool {
        guard let encoded = appName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "http://\(ip):8080/ws/apps/\(encoded)") else {
            return false
        }
        var req = URLRequest(url: url, timeoutInterval: 4)
        req.httpMethod = "POST"
        req.setValue("text/plain; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data()
        if let (_, resp) = try? await httpSession.data(for: req),
           let http = resp as? HTTPURLResponse {
            return (200...299).contains(http.statusCode)
        }
        return false
    }

    func openBrowser(ip: String, targetUrl: String) async -> Bool {
        let trimmed = targetUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let urlToOpen: String
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            urlToOpen = trimmed
        } else if trimmed.contains(".") && !trimmed.contains(" ") {
            urlToOpen = "https://" + trimmed
        } else {
            let q = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? trimmed
            urlToOpen = "https://www.google.com/search?q=\(q)"
        }
        let xmlEscaped = urlToOpen
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        let soap = """
        <?xml version="1.0" encoding="utf-8"?>
        <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
          <s:Body>
            <u:RunBrowser xmlns:u="urn:samsung.com:service:MainTVAgent2:1">
              <BrowserURL>\(xmlEscaped)</BrowserURL>
            </u:RunBrowser>
          </s:Body>
        </s:Envelope>
        """
        if let resp = try? await postSOAP(
            urlStr: "http://\(ip):7677/MainTVServer2/control/MainTVAgent2",
            soapAction: "urn:samsung.com:service:MainTVAgent2:1#RunBrowser",
            xmlBody: soap
        ) {
            return resp.contains("<Result>OK</Result>")
        }
        return false
    }

    // MARK: - Helpers

    private func postSOAP(urlStr: String, soapAction: String, xmlBody: String) async throws -> String {
        guard let url = URL(string: urlStr) else {
            throw SamsungClientError.invalidURL
        }
        var req = URLRequest(url: url, timeoutInterval: 4)
        req.httpMethod = "POST"
        req.setValue("text/xml; charset=\"utf-8\"", forHTTPHeaderField: "Content-Type")
        req.setValue("\"\(soapAction)\"", forHTTPHeaderField: "SOAPAction")
        req.httpBody = Data(xmlBody.utf8)

        let (data, _) = try await httpSession.data(for: req)
        return String(data: data, encoding: .utf8) ?? ""
    }

    private func firstMatch(pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[range])
    }

    private func jsonEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }
}
