import Foundation
import CommonCrypto
import CryptoKit

// MARK: - Samsung SmartView2 Constants (H/J Series Encrypted Pairing)

enum SmartCryptoKeys {
    static let publicKeyHex = "2cb12bb2cbf7cec713c0fff7b59ae68a96784ae517f41d259a45d20556177c0ffe951ca60ec03a990c9412619d1bee30adc7773088c5721664cffcedacf6d251cb4b76e2fd7aef09b3ae9f9496ac8d94ed2b262eee37291c8b237e880cc7c021fb1be0881f3d0bffa4234d3b8e6a61530c00473ce169c025f47fcc001d9b8051"
    static let privateKeyHex = "2fd6334713816fae018cdee4656c5033a8d6b00e8eaea07b3624999242e96247112dcd019c4191f4643c3ce1605002b2e506e7f1d1ef8d9b8044e46d37c0d5263216a87cd783aa185490436c4a0cb2c524e15bc1bfeae703bcbc4b74a0540202e8d79cadaae85c6f9c218bc1107d1f5b4b9bd87160e782f4e436eeb17485ab4d"
    static let wbKeyHex = "abbb120c09e7114243d1fa0102163b27"
    static let transKeyHex = "6c9474469ddf7578f3e5ad8a4c703d99"
    static let primeHex = "b361eb0ab01c3439f2c16ffda7b05e3e320701ebee3e249123c3586765fd5bf6c1dfa88bb6bb5da3fde74737cd88b6a26c5ca31d81d18e3515533d08df619317063224cf0943a2f29a5fe60c1c31ddf28334ed76a6478a1122fb24c4a94c8711617ddfe90cf02e643cd82d4748d6d4a7ca2f47d88563aa2baf6482e124acd7dd"
}

// MARK: - Hex Helpers

extension Data {
    init?(hexString: String) {
        let clean = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count % 2 == 0 else { return nil }
        var data = Data()
        data.reserveCapacity(clean.count / 2)
        var idx = clean.startIndex
        while idx < clean.endIndex {
            let nextIdx = clean.index(idx, offsetBy: 2)
            guard let byte = UInt8(clean[idx..<nextIdx], radix: 16) else { return nil }
            data.append(byte)
            idx = nextIdx
        }
        self = data
    }

    var hexUpper: String {
        map { String(format: "%02X", $0) }.joined()
    }

    var hexLower: String {
        map { String(format: "%02x", $0) }.joined()
    }
}

// MARK: - Unsigned Big Integer (Base 2^32, Least-Significant Limb First) for 1024-bit DH ModPow

struct BigUInt: Comparable {
    // Limbs stored little-endian: limbs[0] is least significant 32 bits.
    private(set) var limbs: [UInt32]

    init(bigEndianData data: Data) {
        var bytes = [UInt8](data)
        while let first = bytes.first, first == 0 {
            bytes.removeFirst()
        }
        if bytes.isEmpty {
            self.limbs = []
            return
        }
        var out: [UInt32] = []
        var i = bytes.count
        while i > 0 {
            let start = max(0, i - 4)
            var word: UInt32 = 0
            for idx in start..<i {
                word = (word << 8) | UInt32(bytes[idx])
            }
            out.append(word)
            i = start
        }
        self.limbs = out
        trim()
    }

    init(limbs: [UInt32]) {
        self.limbs = limbs
        trim()
    }

    static let zero = BigUInt(limbs: [])
    static let one = BigUInt(limbs: [1])

    private mutating func trim() {
        while limbs.last == 0 {
            limbs.removeLast()
        }
    }

    var isZero: Bool { limbs.isEmpty }

    var bitCount: Int {
        guard let top = limbs.last else { return 0 }
        return (limbs.count - 1) * 32 + (32 - top.leadingZeroBitCount)
    }

    func bit(at index: Int) -> Bool {
        let limbIdx = index / 32
        let bitIdx = index % 32
        guard limbIdx < limbs.count else { return false }
        return ((limbs[limbIdx] >> bitIdx) & 1) == 1
    }

    var bigEndianData: Data {
        if limbs.isEmpty { return Data([0]) }
        var bytes: [UInt8] = []
        let top = limbs[limbs.count - 1]
        var started = false
        for shift in stride(from: 24, through: 0, by: -8) {
            let b = UInt8((top >> shift) & 0xFF)
            if started || b != 0 {
                bytes.append(b)
                started = true
            }
        }
        if limbs.count >= 2 {
            for idx in stride(from: limbs.count - 2, through: 0, by: -1) {
                let w = limbs[idx]
                bytes.append(UInt8((w >> 24) & 0xFF))
                bytes.append(UInt8((w >> 16) & 0xFF))
                bytes.append(UInt8((w >> 8) & 0xFF))
                bytes.append(UInt8(w & 0xFF))
            }
        }
        return Data(bytes)
    }

    func bigEndianData(paddedTo byteCount: Int) -> Data {
        let d = bigEndianData
        if d.count >= byteCount { return d }
        return Data(repeating: 0, count: byteCount - d.count) + d
    }

    static func < (lhs: BigUInt, rhs: BigUInt) -> Bool {
        if lhs.limbs.count != rhs.limbs.count {
            return lhs.limbs.count < rhs.limbs.count
        }
        for i in stride(from: lhs.limbs.count - 1, through: 0, by: -1) {
            if lhs.limbs[i] != rhs.limbs[i] {
                return lhs.limbs[i] < rhs.limbs[i]
            }
        }
        return false
    }

    static func == (lhs: BigUInt, rhs: BigUInt) -> Bool {
        lhs.limbs == rhs.limbs
    }

    func shiftedLeftOneAndSetLSB(_ bit: Bool) -> BigUInt {
        var res = [UInt32](repeating: 0, count: limbs.count + 1)
        var carry: UInt32 = bit ? 1 : 0
        for i in 0..<limbs.count {
            let w = limbs[i]
            res[i] = (w << 1) | carry
            carry = (w >> 31) & 1
        }
        if carry != 0 {
            res[limbs.count] = carry
        }
        return BigUInt(limbs: res)
    }

    static func - (lhs: BigUInt, rhs: BigUInt) -> BigUInt {
        var res = [UInt32](repeating: 0, count: lhs.limbs.count)
        var borrow: Int64 = 0
        for i in 0..<lhs.limbs.count {
            let a = Int64(lhs.limbs[i])
            let b = i < rhs.limbs.count ? Int64(rhs.limbs[i]) : 0
            var diff = a - b - borrow
            if diff < 0 {
                diff += Int64(1) << 32
                borrow = 1
            } else {
                borrow = 0
            }
            res[i] = UInt32(diff & 0xFFFF_FFFF)
        }
        return BigUInt(limbs: res)
    }

    static func * (lhs: BigUInt, rhs: BigUInt) -> BigUInt {
        if lhs.isZero || rhs.isZero { return .zero }
        var res = [UInt64](repeating: 0, count: lhs.limbs.count + rhs.limbs.count)
        for i in 0..<lhs.limbs.count {
            var carry: UInt64 = 0
            let a = UInt64(lhs.limbs[i])
            for j in 0..<rhs.limbs.count {
                let prod = a * UInt64(rhs.limbs[j]) + res[i + j] + carry
                res[i + j] = prod & 0xFFFF_FFFF
                carry = prod >> 32
            }
            res[i + rhs.limbs.count] += carry
        }
        return BigUInt(limbs: res.map { UInt32($0 & 0xFFFF_FFFF) })
    }

    func modulo(_ mod: BigUInt) -> BigUInt {
        if self < mod { return self }
        var rem = BigUInt.zero
        for i in stride(from: bitCount - 1, through: 0, by: -1) {
            rem = rem.shiftedLeftOneAndSetLSB(self.bit(at: i))
            if rem >= mod {
                rem = rem - mod
            }
        }
        return rem
    }

    static func modPow(base: BigUInt, exponent: BigUInt, modulus: BigUInt) -> BigUInt {
        var result = BigUInt.one.modulo(modulus)
        var b = base.modulo(modulus)
        for i in 0..<exponent.bitCount {
            if exponent.bit(at: i) {
                result = (result * b).modulo(modulus)
            }
            if i + 1 < exponent.bitCount {
                b = (b * b).modulo(modulus)
            }
        }
        return result
    }
}

// MARK: - 3-Round Rijndael-128 (Matches py3rijndael num_rounds[16][16] == 3)

struct Rijndael3Round {
    private static let aLog: [UInt8] = {
        var arr = [UInt8](repeating: 0, count: 256)
        var cur: Int = 1
        arr[0] = 1
        for i in 1..<255 {
            cur = (cur << 1) ^ cur
            if (cur & 0x100) != 0 {
                cur ^= 0x11B
            }
            arr[i] = UInt8(cur & 0xFF)
        }
        arr[255] = 0
        return arr
    }()

    private static let logTbl: [Int] = {
        var arr = [Int](repeating: 0, count: 256)
        for i in 1..<255 {
            arr[Int(aLog[i])] = i
        }
        return arr
    }()

    private static func mul(_ a: UInt8, _ b: UInt8) -> UInt8 {
        if a == 0 || b == 0 { return 0 }
        let idx = (logTbl[Int(a)] + logTbl[Int(b)]) % 255
        return aLog[idx]
    }

    private static func mul4(_ a: UInt8, _ bs: [UInt8]) -> UInt32 {
        if a == 0 { return 0 }
        var rr: UInt32 = 0
        for b in bs {
            rr <<= 8
            if b != 0 {
                rr |= UInt32(mul(a, b))
            }
        }
        return rr
    }

    private static let sBox: [UInt8] = {
        let aMat: [[UInt8]] = [
            [1, 1, 1, 1, 1, 0, 0, 0],
            [0, 1, 1, 1, 1, 1, 0, 0],
            [0, 0, 1, 1, 1, 1, 1, 0],
            [0, 0, 0, 1, 1, 1, 1, 1],
            [1, 0, 0, 0, 1, 1, 1, 1],
            [1, 1, 0, 0, 0, 1, 1, 1],
            [1, 1, 1, 0, 0, 0, 1, 1],
            [1, 1, 1, 1, 0, 0, 0, 1]
        ]
        let bVec: [UInt8] = [0, 1, 1, 0, 0, 0, 1, 1]
        var box = [[UInt8]](repeating: [UInt8](repeating: 0, count: 8), count: 256)
        box[1][7] = 1
        for i in 2..<256 {
            let j = aLog[255 - logTbl[i]]
            for t in 0..<8 {
                box[i][t] = (j >> (7 - t)) & 1
            }
        }
        var out = [UInt8](repeating: 0, count: 256)
        for i in 0..<256 {
            var byteVal: UInt8 = 0
            for t in 0..<8 {
                var bit = bVec[t]
                for j in 0..<8 {
                    bit ^= aMat[t][j] * box[i][j]
                }
                byteVal ^= (bit << (7 - t))
            }
            out[i] = byteVal
        }
        return out
    }()

    private static let t1: [UInt32] = (0..<256).map { mul4(sBox[$0], [2, 1, 1, 3]) }
    private static let t2: [UInt32] = (0..<256).map { mul4(sBox[$0], [3, 2, 1, 1]) }
    private static let t3: [UInt32] = (0..<256).map { mul4(sBox[$0], [1, 3, 2, 1]) }
    private static let t4: [UInt32] = (0..<256).map { mul4(sBox[$0], [1, 1, 3, 2]) }

    private static let rCon: [UInt32] = {
        var list: [UInt32] = [1]
        var r: UInt8 = 1
        for _ in 1..<30 {
            r = mul(2, r)
            list.append(UInt32(r))
        }
        return list
    }()

    private let ke: [[UInt32]]

    init(key: Data) {
        let rounds = 3
        let bc = 4
        let kc = key.count / 4
        var keGrid = [[UInt32]](repeating: [UInt32](repeating: 0, count: bc), count: rounds + 1)
        let roundKeyCount = (rounds + 1) * bc

        var tk = [UInt32](repeating: 0, count: kc)
        let bytes = [UInt8](key)
        for i in 0..<kc {
            tk[i] = (UInt32(bytes[i * 4]) << 24) |
                    (UInt32(bytes[i * 4 + 1]) << 16) |
                    (UInt32(bytes[i * 4 + 2]) << 8) |
                    UInt32(bytes[i * 4 + 3])
        }

        var t = 0
        var j = 0
        while j < kc && t < roundKeyCount {
            keGrid[t / bc][t % bc] = tk[j]
            j += 1
            t += 1
        }
        var rConPtr = 0
        while t < roundKeyCount {
            let tt = tk[kc - 1]
            let s0 = UInt32(Self.sBox[Int((tt >> 16) & 0xFF)]) << 24
            let s1 = UInt32(Self.sBox[Int((tt >> 8) & 0xFF)]) << 16
            let s2 = UInt32(Self.sBox[Int(tt & 0xFF)]) << 8
            let s3 = UInt32(Self.sBox[Int((tt >> 24) & 0xFF)])
            let rc = (Self.rCon[rConPtr] & 0xFF) << 24
            tk[0] ^= s0 ^ s1 ^ s2 ^ s3 ^ rc
            rConPtr += 1

            for i in 1..<kc {
                tk[i] ^= tk[i - 1]
            }
            var jj = 0
            while jj < kc && t < roundKeyCount {
                keGrid[t / bc][t % bc] = tk[jj]
                jj += 1
                t += 1
            }
        }
        self.ke = keGrid
    }

    func encrypt(block16: Data) -> Data {
        let bytes = [UInt8](block16)
        precondition(bytes.count == 16)
        let rounds = 3
        let bc = 4
        let s1 = 1, s2 = 2, s3 = 3

        var t = [UInt32](repeating: 0, count: bc)
        var a = [UInt32](repeating: 0, count: bc)
        for i in 0..<bc {
            let w = (UInt32(bytes[i * 4]) << 24) |
                    (UInt32(bytes[i * 4 + 1]) << 16) |
                    (UInt32(bytes[i * 4 + 2]) << 8) |
                    UInt32(bytes[i * 4 + 3])
            t[i] = w ^ ke[0][i]
        }

        for r in 1..<rounds {
            for i in 0..<bc {
                a[i] = (Self.t1[Int((t[i] >> 24) & 0xFF)] ^
                        Self.t2[Int((t[(i + s1) % bc] >> 16) & 0xFF)] ^
                        Self.t3[Int((t[(i + s2) % bc] >> 8) & 0xFF)] ^
                        Self.t4[Int(t[(i + s3) % bc] & 0xFF)]) ^ ke[r][i]
            }
            t = a
        }

        var out = [UInt8]()
        out.reserveCapacity(16)
        for i in 0..<bc {
            let tt = ke[rounds][i]
            out.append(Self.sBox[Int((t[i] >> 24) & 0xFF)] ^ UInt8((tt >> 24) & 0xFF))
            out.append(Self.sBox[Int((t[(i + s1) % bc] >> 16) & 0xFF)] ^ UInt8((tt >> 16) & 0xFF))
            out.append(Self.sBox[Int((t[(i + s2) % bc] >> 8) & 0xFF)] ^ UInt8((tt >> 8) & 0xFF))
            out.append(Self.sBox[Int(t[(i + s3) % bc] & 0xFF)] ^ UInt8(tt & 0xFF))
        }
        return Data(out)
    }
}

// MARK: - SmartCrypto Implementation

enum SmartCryptoError: Error, LocalizedError {
    case cryptoFailure
    case invalidHelloPayload
    case invalidPinOrHashMismatch

    var errorDescription: String? {
        switch self {
        case .cryptoFailure: return "Şifreleme işlemi başarısız oldu."
        case .invalidHelloPayload: return "TV eşleştirme yanıtı çözümlenemedi."
        case .invalidPinOrHashMismatch: return "Girilen PIN kodu hatalı veya reddedildi."
        }
    }
}

struct ServerHelloResult {
    let serverHello: Data
    let dataHash: Data
    let aesKey: Data
}

struct ClientHelloResult {
    let ctx: Data
    let skPrime: Data
}

enum SmartCrypto {
    static func sha1(_ data: Data) -> Data {
        Data(Insecure.SHA1.hash(data: data))
    }

    static func aes128(operation: CCOperation, ecb: Bool, key: Data, iv: Data?, input: Data) throws -> Data {
        var outLength = 0
        var outBytes = [UInt8](repeating: 0, count: input.count + kCCBlockSizeAES128)
        let outCap = outBytes.count
        let options: CCOptions = ecb ? CCOptions(kCCOptionECBMode) : 0

        let status: CCCryptorStatus = outBytes.withUnsafeMutableBytes { outPtr in
            input.withUnsafeBytes { inPtr in
                key.withUnsafeBytes { keyPtr in
                    if let iv = iv {
                        return iv.withUnsafeBytes { ivPtr in
                            CCCrypt(
                                operation,
                                CCAlgorithm(kCCAlgorithmAES128),
                                options,
                                keyPtr.baseAddress,
                                key.count,
                                ivPtr.baseAddress,
                                inPtr.baseAddress,
                                input.count,
                                outPtr.baseAddress,
                                outCap,
                                &outLength
                            )
                        }
                    } else {
                        return CCCrypt(
                            operation,
                            CCAlgorithm(kCCAlgorithmAES128),
                            options,
                            keyPtr.baseAddress,
                            key.count,
                            nil,
                            inPtr.baseAddress,
                            input.count,
                            outPtr.baseAddress,
                            outCap,
                            &outLength
                        )
                    }
                }
            }
        }

        guard status == kCCSuccess else {
            throw SmartCryptoError.cryptoFailure
        }
        return Data(outBytes[0..<outLength])
    }

    static func encryptParameterDataWithAES(_ input: Data) throws -> Data {
        guard let wbKey = Data(hexString: SmartCryptoKeys.wbKeyHex) else {
            throw SmartCryptoError.cryptoFailure
        }
        // Matches 8 independent 16-byte AES-CBC-zero-IV chunks == AES-128-ECB no padding
        return try aes128(operation: CCOperation(kCCEncrypt), ecb: true, key: wbKey, iv: nil, input: input)
    }

    static func decryptParameterDataWithAES(_ input: Data) throws -> Data {
        guard let wbKey = Data(hexString: SmartCryptoKeys.wbKeyHex) else {
            throw SmartCryptoError.cryptoFailure
        }
        return try aes128(operation: CCOperation(kCCDecrypt), ecb: true, key: wbKey, iv: nil, input: input)
    }

    static func applySamyGOKeyTransform(_ input16: Data) throws -> Data {
        guard let transKey = Data(hexString: SmartCryptoKeys.transKeyHex) else {
            throw SmartCryptoError.cryptoFailure
        }
        let rijndael = Rijndael3Round(key: transKey)
        return rijndael.encrypt(block16: input16)
    }

    private static func uint32BigEndian(_ value: UInt32) -> Data {
        var be = value.bigEndian
        return Data(bytes: &be, count: 4)
    }

    private static func readUInt32BigEndian(_ data: Data, at offset: Int) -> UInt32 {
        (UInt32(data[offset]) << 24) |
        (UInt32(data[offset + 1]) << 16) |
        (UInt32(data[offset + 2]) << 8) |
        UInt32(data[offset + 3])
    }

    static func generateServerHello(userId: String, pin: String) throws -> ServerHelloResult {
        let pinData = Data(pin.utf8)
        let pinHash = sha1(pinData)
        let aesKey = pinHash.prefix(16)
        let zeroIV = Data(repeating: 0, count: 16)

        guard let publicKey = Data(hexString: SmartCryptoKeys.publicKeyHex) else {
            throw SmartCryptoError.cryptoFailure
        }
        let encrypted = try aes128(operation: CCOperation(kCCEncrypt), ecb: false, key: aesKey, iv: zeroIV, input: publicKey)
        let swapped = try encryptParameterDataWithAES(encrypted)

        let userIdBytes = Data(userId.utf8)
        var dataBuf = uint32BigEndian(UInt32(userIdBytes.count))
        dataBuf.append(userIdBytes)
        dataBuf.append(swapped)

        let dataHash = sha1(dataBuf)

        var serverHello = Data([0x01, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00])
        serverHello.append(uint32BigEndian(UInt32(userIdBytes.count + 132)))
        serverHello.append(dataBuf)
        serverHello.append(Data(repeating: 0, count: 5))

        return ServerHelloResult(serverHello: serverHello, dataHash: dataHash, aesKey: Data(aesKey))
    }

    static func parseClientHello(clientHelloHex: String, aesKey: Data, gUserId: String) throws -> ClientHelloResult {
        guard let data = Data(hexString: clientHelloHex), data.count >= 20 else {
            throw SmartCryptoError.invalidHelloPayload
        }

        let userIdLenPos = 11
        let userIdPos = 15
        let gxSize = 128
        let shaLen = 20

        let userIdLen = Int(readUInt32BigEndian(data, at: userIdLenPos))
        let requiredEnd = userIdPos + userIdLen + gxSize + shaLen + 5
        guard data.count >= requiredEnd else {
            throw SmartCryptoError.invalidHelloPayload
        }

        let tvUserId = data.subdata(in: userIdPos..<(userIdPos + userIdLen))
        let pEncWBGx = data.subdata(in: (userIdPos + userIdLen)..<(userIdPos + userIdLen + gxSize))
        let pEncGx = try decryptParameterDataWithAES(pEncWBGx)

        let zeroIV = Data(repeating: 0, count: 16)
        let pGx = try aes128(operation: CCOperation(kCCDecrypt), ecb: false, key: aesKey, iv: zeroIV, input: pEncGx)

        guard let primeData = Data(hexString: SmartCryptoKeys.primeHex),
              let privData = Data(hexString: SmartCryptoKeys.privateKeyHex),
              let pubData = Data(hexString: SmartCryptoKeys.publicKeyHex) else {
            throw SmartCryptoError.cryptoFailure
        }

        let bnPGx = BigUInt(bigEndianData: pGx)
        let bnPrime = BigUInt(bigEndianData: primeData)
        let bnPriv = BigUInt(bigEndianData: privData)
        let secretInt = BigUInt.modPow(base: bnPGx, exponent: bnPriv, modulus: bnPrime)

        let dataHash2 = data.subdata(in: (userIdPos + userIdLen + gxSize)..<(userIdPos + userIdLen + gxSize + shaLen))

        let secretMinimal = secretInt.bigEndianData
        let secretPadded = secretInt.bigEndianData(paddedTo: 128)
        let chosenSecret: Data
        if sha1(tvUserId + secretMinimal) == dataHash2 {
            chosenSecret = secretMinimal
        } else if sha1(tvUserId + secretPadded) == dataHash2 {
            chosenSecret = secretPadded
        } else {
            throw SmartCryptoError.invalidPinOrHashMismatch
        }

        let flagPos = userIdPos + userIdLen + gxSize + shaLen
        guard data[flagPos] == 0, readUInt32BigEndian(data, at: flagPos + 1) == 0 else {
            throw SmartCryptoError.invalidPinOrHashMismatch
        }

        var finalBuffer = Data()
        finalBuffer.append(tvUserId)
        finalBuffer.append(Data(gUserId.utf8))
        finalBuffer.append(pGx)
        finalBuffer.append(pubData)
        finalBuffer.append(chosenSecret)

        let skPrime = sha1(finalBuffer)
        let skPrimeHash = sha1(skPrime + Data([0x00]))
        let ctx = try applySamyGOKeyTransform(Data(skPrimeHash.prefix(16)))
        return ClientHelloResult(ctx: ctx, skPrime: skPrime)
    }

    static func generateServerAcknowledge(skPrime: Data) -> String {
        let skPrimeHash = sha1(skPrime + Data([0x01]))
        return "0103000000000000000014" + skPrimeHash.hexUpper + "0000000000"
    }

    static func parseClientAcknowledge(clientAckHex: String, skPrime: Data) -> Bool {
        let skPrimeHash = sha1(skPrime + Data([0x02]))
        let expected = "0104000000000000000014" + skPrimeHash.hexUpper + "0000000000"
        return clientAckHex.uppercased() == expected
    }

    static func pkcs7Pad(_ bytes: Data) -> Data {
        let blockSize = 16
        let padLen = blockSize - (bytes.count % blockSize)
        return bytes + Data(repeating: UInt8(padLen), count: padLen)
    }

    static func encryptPlaintext(_ plaintext: String, ctxHex: String) throws -> [UInt8] {
        guard let key = Data(hexString: ctxHex), key.count == 16 else {
            throw SmartCryptoError.cryptoFailure
        }
        let padded = pkcs7Pad(Data(plaintext.utf8))
        let encrypted = try aes128(operation: CCOperation(kCCEncrypt), ecb: true, key: key, iv: nil, input: padded)
        return [UInt8](encrypted)
    }

    static func encryptedCompanionFrame(jsonBody: String, ctxHex: String, sessionId: Int) throws -> String {
        let encryptedBytes = try encryptPlaintext(jsonBody, ctxHex: ctxHex)
        let intArrayStr = encryptedBytes.map { String($0) }.joined(separator: ",")
        return "5::/com.samsung.companion:{\"name\":\"callCommon\",\"args\":[{\"Session_Id\":\(sessionId),\"body\":\"[\(intArrayStr)]\"}]}"
    }

    static func remoteKeyJSON(_ keyCode: String, cmd: String = "Click") -> String {
        "{\"method\":\"POST\",\"body\":{\"plugin\":\"RemoteControl\",\"param1\":\"uuid:12345\",\"param2\":\"\(cmd)\",\"param3\":\"\(keyCode)\",\"param4\":false,\"api\":\"SendRemoteKey\",\"version\":\"1.000\"}}"
    }
}
