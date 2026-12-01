import Foundation

struct DiscoveredTV: Identifiable, Codable, Equatable, Hashable {
    let id: String
    var name: String
    var modelName: String
    var ip: String
    var wifiMac: String
    var supportsPinPairing: Bool

    var displayName: String {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Samsung TV (\(ip))"
        }
        return name
    }
}

struct PairedCredentials: Codable, Equatable {
    let tvId: String
    let ctxHex: String
    let sessionId: Int
    let tizenToken: String?
    let updatedAt: Date
}

struct TVChannel: Identifiable, Codable, Equatable, Hashable {
    var id: String { "\(majorCh)_\(ptc)_\(progNum)" }
    let chTypeNum: Int
    let majorCh: Int
    let minorCh: Int
    let ptc: Int
    let progNum: Int
    let name: String

    var isHD: Bool {
        let up = name.uppercased()
        return up.contains("HD") || up.contains("4K") || up.contains("UHD")
    }
}

enum ConnectionState: Equatable {
    case idle
    case scanning
    case connecting(String)
    case needsPin(DiscoveredTV, String?)
    case pairing(String)
    case connected(DiscoveredTV)
    case error(String)

    var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }

    var connectedTV: DiscoveredTV? {
        if case .connected(let tv) = self { return tv }
        return nil
    }
}

enum ChannelSwitchMode: String, CaseIterable, Codable, Identifiable {
    case auto = "Otomatik"
    case digits = "Rakam Tuşlama"
    var id: String { rawValue }
}

enum RemoteKey: String {
    case powerOff = "KEY_POWEROFF"
    case power = "KEY_POWER"
    case source = "KEY_SOURCE"
    case tv = "KEY_TV"
    case menu = "KEY_MENU"
    case home = "KEY_HOME"
    case guide = "KEY_GUIDE"
    case tools = "KEY_TOOLS"
    case info = "KEY_INFO"
    case up = "KEY_UP"
    case down = "KEY_DOWN"
    case left = "KEY_LEFT"
    case right = "KEY_RIGHT"
    case enter = "KEY_ENTER"
    case returnKey = "KEY_RETURN"
    case exitKey = "KEY_EXIT"
    case volUp = "KEY_VOLUP"
    case volDown = "KEY_VOLDOWN"
    case mute = "KEY_MUTE"
    case chUp = "KEY_CHUP"
    case chDown = "KEY_CHDOWN"
    case preCh = "KEY_PRECH"
    case chList = "KEY_CH_LIST"
    case num0 = "KEY_0"
    case num1 = "KEY_1"
    case num2 = "KEY_2"
    case num3 = "KEY_3"
    case num4 = "KEY_4"
    case num5 = "KEY_5"
    case num6 = "KEY_6"
    case num7 = "KEY_7"
    case num8 = "KEY_8"
    case num9 = "KEY_9"
    case red = "KEY_RED"
    case green = "KEY_GREEN"
    case yellow = "KEY_YELLOW"
    case blue = "KEY_BLUE"
    case play = "KEY_PLAY"
    case pause = "KEY_PAUSE"
    case stop = "KEY_STOP"
    case rewind = "KEY_REWIND"
    case ff = "KEY_FF"
    case backspace = "KEY_BACKSPACE"
    case clear = "KEY_CLEAR"

    static func digit(_ d: Int) -> RemoteKey {
        switch d {
        case 0: return .num0
        case 1: return .num1
        case 2: return .num2
        case 3: return .num3
        case 4: return .num4
        case 5: return .num5
        case 6: return .num6
        case 7: return .num7
        case 8: return .num8
        case 9: return .num9
        default: return .num0
        }
    }
}
