import Foundation

struct TestVectors: Decodable {
    let pin: String
    let userId: String
    let expectedServerHelloHex: String
    let expectedAesKeyHex: String
    let clientHelloHex: String
    let expectedCtxHex: String
    let expectedSkPrimeHex: String
    let expectedServerAck: String
    let clientAck: String
    let expectedFrame: String
    let channelBlobHex: String
}

func assertEqual<T: Equatable>(_ actual: T, _ expected: T, _ label: String) {
    if actual != expected {
        fputs("FAIL [\(label)]:\n  actual:   \(actual)\n  expected: \(expected)\n", stderr)
        exit(1)
    }
}

@main
struct VerifyCore {
    static func main() throws {
        guard CommandLine.arguments.count >= 2 else {
            fputs("Usage: verify_core <vectors.json>\n", stderr)
            exit(1)
        }
        let path = CommandLine.arguments[1]
        let data = try Data(contentsOf: URL(fileURLWithPath: path))
        let vec = try JSONDecoder().decode(TestVectors.self, from: data)

        // 1. generateServerHello
        let hello = try SmartCrypto.generateServerHello(userId: vec.userId, pin: vec.pin)
        assertEqual(hello.aesKey.hexUpper, vec.expectedAesKeyHex, "AES key")
        assertEqual(hello.serverHello.hexUpper, vec.expectedServerHelloHex, "ServerHello")

        // 2. parseClientHello + 3-round Rijndael + 1024-bit DH ModPow
        let parsed = try SmartCrypto.parseClientHello(
            clientHelloHex: vec.clientHelloHex,
            aesKey: hello.aesKey,
            gUserId: vec.userId
        )
        assertEqual(parsed.skPrime.hexUpper, vec.expectedSkPrimeHex, "SKPrime")
        assertEqual(parsed.ctx.hexUpper, vec.expectedCtxHex, "CTX")

        // 3. Wrong PIN must be rejected
        let wrongHello = try SmartCrypto.generateServerHello(userId: vec.userId, pin: "0000")
        var rejected = false
        do {
            _ = try SmartCrypto.parseClientHello(
                clientHelloHex: vec.clientHelloHex,
                aesKey: wrongHello.aesKey,
                gUserId: vec.userId
            )
        } catch {
            rejected = true
        }
        assertEqual(rejected, true, "Wrong PIN rejected")

        // 4. ServerAck & ClientAck
        let sAck = SmartCrypto.generateServerAcknowledge(skPrime: parsed.skPrime)
        assertEqual(sAck, vec.expectedServerAck, "ServerAckMsg")
        assertEqual(SmartCrypto.parseClientAcknowledge(clientAckHex: vec.clientAck, skPrime: parsed.skPrime), true, "ClientAckMsg")

        // 5. Encrypted command frame
        let jsonCmd = SmartCrypto.remoteKeyJSON(RemoteKey.volDown.rawValue)
        let frame = try SmartCrypto.encryptedCompanionFrame(jsonBody: jsonCmd, ctxHex: parsed.ctx.hexUpper, sessionId: 42)
        assertEqual(frame, vec.expectedFrame, "Encrypted KEY_VOLDOWN Socket.IO Frame")

        // 6. ChannelList.dat binary parser + Turkish U+FDFF fix
        guard let blob = Data(hexString: vec.channelBlobHex) else {
            fputs("FAIL: invalid channelBlobHex\n", stderr)
            exit(1)
        }
        let channels = ChannelListParser.parse(data: blob)
        assertEqual(channels.count, 2, "Channel count")
        assertEqual(channels[0].majorCh, 1, "Ch0 major")
        assertEqual(channels[0].name, "TRT 1 HD", "Ch0 name")
        assertEqual(channels[1].majorCh, 35, "Ch1 major")
        assertEqual(channels[1].name, "CNN TÜRK HD", "Ch1 Turkish U+FDFF cleanup")

        print("ALL CRYPTO & PARSER VECTORS VERIFIED 100% BIT-FOR-BIT")
    }
}
