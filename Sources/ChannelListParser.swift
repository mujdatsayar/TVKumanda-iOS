import Foundation

enum ChannelListParser {
    /// Parses Samsung 2015 J-Series MainTVAgent2 binary `ChannelList.dat`.
    /// Verified format on UE40JU6070:
    /// - 4-byte header: bytes[2..3] = UInt16LE channel count
    /// - 124-byte records:
    ///   - +0: chTypeNum (UInt16LE)
    ///   - +2: majorCh (UInt16LE)
    ///   - +4: minorCh (UInt16LE)
    ///   - +6: ptc (UInt16LE)
    ///   - +8: progNum (UInt16LE)
    ///   - +24..<+88: null-terminated UTF-8 channel name
    static func parse(data: Data) -> [TVChannel] {
        guard data.count >= 4 + 124 else { return [] }
        let recordSize = 124
        let headerCount = Int(readUInt16LE(data, at: 2))
        let maxPossible = (data.count - 4) / recordSize
        let count = min(headerCount > 0 ? headerCount : maxPossible, maxPossible)

        var channels: [TVChannel] = []
        channels.reserveCapacity(count)

        for i in 0..<count {
            let r = 4 + i * recordSize
            let chTypeNum = Int(readUInt16LE(data, at: r))
            let majorCh = Int(readUInt16LE(data, at: r + 2))
            let minorCh = Int(readUInt16LE(data, at: r + 4))
            let ptc = Int(readUInt16LE(data, at: r + 6))
            let progNum = Int(readUInt16LE(data, at: r + 8))

            let nameStart = r + 24
            let nameLimit = min(r + 88, r + recordSize)
            var nameEnd = nameStart
            while nameEnd < nameLimit && data[nameEnd] != 0 {
                nameEnd += 1
            }

            let rawBytes = data.subdata(in: nameStart..<nameEnd)
            let rawName = String(data: rawBytes, encoding: .utf8)
                ?? String(data: rawBytes, encoding: .isoLatin1)
                ?? "Kanal \(majorCh)"

            let cleanName = sanitizeChannelName(rawName, fallbackNumber: majorCh)
            if majorCh > 0 {
                channels.append(TVChannel(
                    chTypeNum: chTypeNum,
                    majorCh: majorCh,
                    minorCh: minorCh,
                    ptc: ptc,
                    progNum: progNum,
                    name: cleanName
                ))
            }
        }

        return channels.sorted { $0.majorCh < $1.majorCh }
    }

    static func sanitizeChannelName(_ raw: String, fallbackNumber: Int) -> String {
        // Samsung DVB Turkish encoding maps Ü/İ quirks such as U+FDFF (EF B7 BF) in "CNN TÜRK"
        var s = raw.replacingOccurrences(of: "\u{FDFF}", with: "Ü")
            .replacingOccurrences(of: "\u{FFFD}", with: "")
        s = String(s.unicodeScalars.filter { $0.value >= 32 })
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Kanal \(fallbackNumber)" : trimmed
    }

    private static func readUInt16LE(_ data: Data, at offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }
}
