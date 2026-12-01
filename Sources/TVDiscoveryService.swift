import Foundation
import Darwin

enum TVDiscoveryService {
    private static let fastSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 0.65
        cfg.timeoutIntervalForResource = 0.90
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    static func getLocalWiFiIPv4() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var en0Candidate: String?
        var fallbackCandidate: String?

        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let interface = ptr.pointee
            let addrFamily = interface.ifa_addr.pointee.sa_family
            guard addrFamily == UInt8(AF_INET) else { continue }

            let flags = Int32(interface.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 else { continue }

            let name = String(cString: interface.ifa_name)
            var addr = interface.ifa_addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                $0.pointee.sin_addr
            }
            var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            inet_ntop(AF_INET, &addr, &buffer, socklen_t(INET_ADDRSTRLEN))
            let ip = String(cString: buffer)

            if name == "en0" {
                en0Candidate = ip
                break
            } else if ip.hasPrefix("192.168.") || ip.hasPrefix("10.") || isRFC1918_172(ip) {
                if fallbackCandidate == nil {
                    fallbackCandidate = ip
                }
            }
        }

        return en0Candidate ?? fallbackCandidate
    }

    private static func isRFC1918_172(_ ip: String) -> Bool {
        let parts = ip.split(separator: ".")
        guard parts.count == 4, parts[0] == "172", let second = Int(parts[1]) else { return false }
        return (16...31).contains(second)
    }

    static func probeTV(ip: String, timeout: TimeInterval = 0.70) async -> DiscoveredTV? {
        let cleanIP = ip.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanIP.isEmpty else { return nil }

        // 1. Try Samsung /api/v2/ info endpoint on port 8001
        if let url = URL(string: "http://\(cleanIP):8001/api/v2/") {
            var req = URLRequest(url: url, timeoutInterval: timeout)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            if let (data, resp) = try? await fastSession.data(for: req),
               let http = resp as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               let tv = await parseApiV2JSON(data: data, ip: cleanIP, timeout: timeout) {
                return tv
            }
        }

        // 2. Fallback: Try Samsung DLNA/DMR XML on port 9197
        if let dmrUrl = URL(string: "http://\(cleanIP):9197/dmr") {
            var req = URLRequest(url: dmrUrl, timeoutInterval: timeout)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            if let (data, resp) = try? await fastSession.data(for: req),
               let http = resp as? HTTPURLResponse,
               (200...299).contains(http.statusCode),
               let xml = String(data: data, encoding: .utf8),
               xml.lowercased().contains("samsung") {
                let name = extractXMLTag("friendlyName", from: xml) ?? "Samsung TV"
                let model = extractXMLTag("modelName", from: xml) ?? "Samsung SmartTV"
                let udn = extractXMLTag("UDN", from: xml) ?? "dmr:\(cleanIP)"
                let supportsPin = await checkCloudPINPageSupported(ip: cleanIP, timeout: timeout)
                return DiscoveredTV(
                    id: udn,
                    name: name,
                    modelName: model,
                    ip: cleanIP,
                    wifiMac: "",
                    supportsPinPairing: supportsPin
                )
            }
        }

        return nil
    }

    private static func parseApiV2JSON(data: Data, ip: String, timeout: TimeInterval) async -> DiscoveredTV? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let dev = obj["device"] as? [String: Any] ?? [:]
        let tvId = (obj["id"] as? String)
            ?? (dev["duid"] as? String)
            ?? (dev["id"] as? String)
            ?? "samsung:\(ip)"
        let name = (obj["name"] as? String)
            ?? (dev["name"] as? String)
            ?? "Samsung Smart TV"
        let modelName = (dev["modelName"] as? String)
            ?? (dev["model"] as? String)
            ?? "Samsung SmartTV"
        let mac = (dev["wifiMac"] as? String) ?? ""

        let supportsPin = await checkCloudPINPageSupported(ip: ip, timeout: timeout)
        return DiscoveredTV(
            id: tvId,
            name: name,
            modelName: modelName,
            ip: ip,
            wifiMac: mac,
            supportsPinPairing: supportsPin
        )
    }

    private static func checkCloudPINPageSupported(ip: String, timeout: TimeInterval) async -> Bool {
        guard let url = URL(string: "http://\(ip):8080/ws/apps/CloudPINPage") else { return false }
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        if let (_, resp) = try? await fastSession.data(for: req),
           let http = resp as? HTTPURLResponse {
            return (200...299).contains(http.statusCode)
        }
        return false
    }

    static func scanSubnet(progress: @escaping @Sendable (Double) -> Void) async -> [DiscoveredTV] {
        guard let localIP = getLocalWiFiIPv4() else {
            progress(1.0)
            return []
        }
        let parts = localIP.split(separator: ".")
        guard parts.count == 4 else {
            progress(1.0)
            return []
        }
        let prefix = "\(parts[0]).\(parts[1]).\(parts[2])"
        let candidates = (1...254).map { "\(prefix).\($0)" }.filter { $0 != localIP }

        var found: [DiscoveredTV] = []
        var completed = 0
        let total = Double(candidates.count)
        let maxConcurrency = 48

        await withTaskGroup(of: DiscoveredTV?.self) { group in
            var index = 0
            while index < min(maxConcurrency, candidates.count) {
                let ip = candidates[index]
                index += 1
                group.addTask {
                    await probeTV(ip: ip, timeout: 0.65)
                }
            }

            while let result = await group.next() {
                completed += 1
                if completed % 10 == 0 || completed == candidates.count {
                    progress(Double(completed) / total)
                }
                if let tv = result {
                    found.append(tv)
                }
                if index < candidates.count {
                    let nextIP = candidates[index]
                    index += 1
                    group.addTask {
                        await probeTV(ip: nextIP, timeout: 0.65)
                    }
                }
            }
        }

        progress(1.0)
        return found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private static func extractXMLTag(_ tag: String, from xml: String) -> String? {
        let pattern = "<\(tag)>(.*?)</\(tag)>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]),
              let match = regex.firstMatch(in: xml, range: NSRange(xml.startIndex..., in: xml)),
              let range = Range(match.range(at: 1), in: xml) else {
            return nil
        }
        let val = String(xml[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        return val.isEmpty ? nil : val
    }

    static func sendWakeOnLAN(mac: String, subnetIP: String) {
        let hexPairs = mac
            .replacingOccurrences(of: ":", with: "")
            .replacingOccurrences(of: "-", with: "")
        guard hexPairs.count == 12, let macData = Data(hexString: hexPairs) else { return }

        var packet = [UInt8](repeating: 0xFF, count: 6)
        let macBytes = [UInt8](macData)
        for _ in 0..<16 {
            packet.append(contentsOf: macBytes)
        }

        let parts = subnetIP.split(separator: ".")
        let broadcastStr = parts.count == 4 ? "\(parts[0]).\(parts[1]).\(parts[2]).255" : "255.255.255.255"

        let fd = Darwin.socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return }
        defer { Darwin.close(fd) }

        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = CFSwapInt16HostToBig(9)
        inet_pton(AF_INET, broadcastStr, &addr.sin_addr)

        packet.withUnsafeBytes { rawBuf in
            withUnsafePointer(to: &addr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    _ = sendto(fd, rawBuf.baseAddress, packet.count, 0, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
    }
}
