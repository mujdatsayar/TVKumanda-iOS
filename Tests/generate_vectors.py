import hashlib
import json
import struct
from Crypto.Cipher import AES

publicKeyHex = '2cb12bb2cbf7cec713c0fff7b59ae68a96784ae517f41d259a45d20556177c0ffe951ca60ec03a990c9412619d1bee30adc7773088c5721664cffcedacf6d251cb4b76e2fd7aef09b3ae9f9496ac8d94ed2b262eee37291c8b237e880cc7c021fb1be0881f3d0bffa4234d3b8e6a61530c00473ce169c025f47fcc001d9b8051'
privateKeyHex = '2fd6334713816fae018cdee4656c5033a8d6b00e8eaea07b3624999242e96247112dcd019c4191f4643c3ce1605002b2e506e7f1d1ef8d9b8044e46d37c0d5263216a87cd783aa185490436c4a0cb2c524e15bc1bfeae703bcbc4b74a0540202e8d79cadaae85c6f9c218bc1107d1f5b4b9bd87160e782f4e436eeb17485ab4d'
wbKeyHex = 'abbb120c09e7114243d1fa0102163b27'
transKeyHex = '6c9474469ddf7578f3e5ad8a4c703d99'
primeHex = 'b361eb0ab01c3439f2c16ffda7b05e3e320701ebee3e249123c3586765fd5bf6c1dfa88bb6bb5da3fde74737cd88b6a26c5ca31d81d18e3515533d08df619317063224cf0943a2f29a5fe60c1c31ddf28334ed76a6478a1122fb24c4a94c8711617ddfe90cf02e643cd82d4748d6d4a7ca2f47d88563aa2baf6482e124acd7dd'

# Exact py3rijndael 3-round implementation for 16-byte block/key
S = [
    0x63,0x7c,0x77,0x7b,0xf2,0x6b,0x6f,0xc5,0x30,0x01,0x67,0x2b,0xfe,0xd7,0xab,0x76,
    0xca,0x82,0xc9,0x7d,0xfa,0x59,0x47,0xf0,0xad,0xd4,0xa2,0xaf,0x9c,0xa4,0x72,0xc0,
    0xb7,0xfd,0x93,0x26,0x36,0x3f,0xf7,0xcc,0x34,0xa5,0xe5,0xf1,0x71,0xd8,0x31,0x15,
    0x04,0xc7,0x23,0xc3,0x18,0x96,0x05,0x9a,0x07,0x12,0x80,0xe2,0xeb,0x27,0xb2,0x75,
    0x09,0x83,0x2c,0x1a,0x1b,0x6e,0x5a,0xa0,0x52,0x3b,0xd6,0xb3,0x29,0xe3,0x2f,0x84,
    0x53,0xd1,0x00,0xed,0x20,0xfc,0xb1,0x5b,0x6a,0xcb,0xbe,0x39,0x4a,0x4c,0x58,0xcf,
    0xd0,0xef,0xaa,0xfb,0x43,0x4d,0x33,0x85,0x45,0xf9,0x02,0x7f,0x50,0x3c,0x9f,0xa8,
    0x51,0xa3,0x40,0x8f,0x92,0x9d,0x38,0xf5,0xbc,0xb6,0xda,0x21,0x10,0xff,0xf3,0xd2,
    0xcd,0x0c,0x13,0xec,0x5f,0x97,0x44,0x17,0xc4,0xa7,0x7e,0x3d,0x64,0x5d,0x19,0x73,
    0x60,0x81,0x4f,0xdc,0x22,0x2a,0x90,0x88,0x46,0xee,0xb8,0x14,0xde,0x5e,0x0b,0xdb,
    0xe0,0x32,0x3a,0x0a,0x49,0x06,0x24,0x5c,0xc2,0xd3,0xac,0x62,0x91,0x95,0xe4,0x79,
    0xe7,0xc8,0x37,0x6d,0x8d,0xd5,0x4e,0xa9,0x6c,0x56,0xf4,0xea,0x65,0x7a,0xae,0x08,
    0xba,0x78,0x25,0x2e,0x1c,0xa6,0xb4,0xc6,0xe8,0xdd,0x74,0x1f,0x4b,0xbd,0x8b,0x8a,
    0x70,0x3e,0xb5,0x66,0x48,0x03,0xf6,0x0e,0x61,0x35,0x57,0xb9,0x86,0xc1,0x1d,0x9e,
    0xe1,0xf8,0x98,0x11,0x69,0xd9,0x8e,0x94,0x9b,0x1e,0x87,0xe9,0xce,0x55,0x28,0xdf,
    0x8c,0xa1,0x89,0x0d,0xbf,0xe6,0x42,0x68,0x41,0x99,0x2d,0x0f,0xb0,0x54,0xbb,0x16,
]

def xtime(a):
    return ((a << 1) ^ 0x1B) & 0xFF if (a & 0x80) else (a << 1)

def rijndael_3round(key, block16):
    rcon = [1, 2, 4, 8]
    tk = [int.from_bytes(key[i*4:(i+1)*4], 'big') for i in range(4)]
    ke = [[0]*4 for _ in range(4)]
    t = 0
    for j in range(4):
        ke[t//4][t%4] = tk[j]
        t += 1
    rp = 0
    while t < 16:
        tt = tk[3]
        tk[0] ^= (S[(tt >> 16) & 0xFF] << 24) ^ (S[(tt >> 8) & 0xFF] << 16) ^ (S[tt & 0xFF] << 8) ^ S[(tt >> 24) & 0xFF] ^ (rcon[rp] << 24)
        rp += 1
        for i in range(1, 4):
            tk[i] ^= tk[i-1]
        for j in range(4):
            if t < 16:
                ke[t//4][t%4] = tk[j]
                t += 1

    def shift_rows(state):
        # columns to matrix, shift row r by r left
        cols = [[(w >> 24)&0xFF, (w >> 16)&0xFF, (w >> 8)&0xFF, w&0xFF] for w in state]
        out = [[0]*4 for _ in range(4)]
        for c in range(4):
            for r in range(4):
                out[c][r] = S[cols[(c + r) % 4][r]]
        return out

    def mix_col(col):
        t0, t1, t2, t3 = col
        u = t0 ^ t1 ^ t2 ^ t3
        return [
            t0 ^ u ^ xtime(t0 ^ t1),
            t1 ^ u ^ xtime(t1 ^ t2),
            t2 ^ u ^ xtime(t2 ^ t3),
            t3 ^ u ^ xtime(t3 ^ t0),
        ]

    state = [int.from_bytes(block16[i*4:(i+1)*4], 'big') ^ ke[0][i] for i in range(4)]
    for rnd in range(1, 3):
        cols = shift_rows(state)
        next_state = []
        for c in range(4):
            mc = mix_col(cols[c])
            w = (mc[0] << 24) | (mc[1] << 16) | (mc[2] << 8) | mc[3]
            next_state.append(w ^ ke[rnd][c])
        state = next_state

    cols = shift_rows(state)
    res = bytearray()
    for c in range(4):
        w = ((cols[c][0] << 24) | (cols[c][1] << 16) | (cols[c][2] << 8) | cols[c][3]) ^ ke[3][c]
        res.extend(w.to_bytes(4, 'big'))
    return bytes(res)

def enc_param_wb(buf):
    iv = b"\x00" * 16
    out = b""
    for n in range(0, 128, 16):
        out += AES.new(bytes.fromhex(wbKeyHex), AES.MODE_CBC, iv).encrypt(buf[n:n+16])
    return out

pin = "4829"
user_id = "654321"
aes_key = hashlib.sha1(pin.encode()).digest()[:16]
encrypted_pub = AES.new(aes_key, AES.MODE_CBC, b"\x00"*16).encrypt(bytes.fromhex(publicKeyHex))
swapped = enc_param_wb(encrypted_pub)
data_buf = struct.pack(">I", len(user_id)) + user_id.encode() + swapped
server_hello = b"\x01\x02" + b"\x00"*5 + struct.pack(">I", len(user_id)+132) + data_buf + b"\x00"*5

# Synthetic ClientHello with deterministic pGx (128 bytes)
tv_uid = b"tv-host-01"
pGx = bytes((i * 7 + 13) & 0xFF for i in range(128))
secret_int = pow(int.from_bytes(pGx, 'big'), int(privateKeyHex, 16), int(primeHex, 16))
secret_hex = hex(secret_int)[2:]
if len(secret_hex) % 2 == 1:
    secret_hex = "0" + secret_hex
secret_bytes = bytes.fromhex(secret_hex)
data_hash2 = hashlib.sha1(tv_uid + secret_bytes).digest()
pEncGx = AES.new(aes_key, AES.MODE_CBC, b"\x00"*16).encrypt(pGx)
pEncWBGx = enc_param_wb(pEncGx)
client_hello = (
    b"\x01\x02" + b"\x00"*5 +
    struct.pack(">I", len(tv_uid) + 132 + 20) +
    struct.pack(">I", len(tv_uid)) +
    tv_uid + pEncWBGx + data_hash2 + b"\x00"*5
)

final_buf = tv_uid + user_id.encode() + pGx + bytes.fromhex(publicKeyHex) + secret_bytes
sk_prime = hashlib.sha1(final_buf).digest()
sk_prime_hash0 = hashlib.sha1(sk_prime + b"\x00").digest()[:16]
ctx = rijndael_3round(bytes.fromhex(transKeyHex), sk_prime_hash0)

server_ack = "0103000000000000000014" + hashlib.sha1(sk_prime + b"\x01").digest().hex().upper() + "0000000000"
client_ack = "0104000000000000000014" + hashlib.sha1(sk_prime + b"\x02").digest().hex().upper() + "0000000000"

cmd_json = '{"method":"POST","body":{"plugin":"RemoteControl","param1":"uuid:12345","param2":"Click","param3":"KEY_VOLDOWN","param4":false,"api":"SendRemoteKey","version":"1.000"}}'
raw = cmd_json.encode('utf-8')
pad_len = 16 - (len(raw) % 16)
padded = raw + bytes([pad_len] * pad_len)
enc_cmd = AES.new(ctx, AES.MODE_ECB).encrypt(padded)
frame = f'5::/com.samsung.companion:{{"name":"callCommon","args":[{{"Session_Id":42,"body":"[{",".join(str(b) for b in enc_cmd)}]"}}]}}'

# Synthetic 2-record ChannelList.dat matching UE40JU6070 format
def make_ch(major, ch_type, ptc, prog, name_bytes):
    rec = bytearray(124)
    struct.pack_into("<HHHHH", rec, 0, ch_type, major, 65534, ptc, prog)
    rec[24:24+len(name_bytes)] = name_bytes
    return bytes(rec)

ch_blob = bytearray(struct.pack("<HH", 0x03C7, 2))
ch_blob.extend(make_ch(1, 7, 1050, 10500, b"TRT 1 HD"))
ch_blob.extend(make_ch(35, 7, 2451, 10602, b"CNN T\xef\xb7\xbfRK HD"))

vectors = {
    "pin": pin,
    "userId": user_id,
    "expectedServerHelloHex": server_hello.hex().upper(),
    "expectedAesKeyHex": aes_key.hex().upper(),
    "clientHelloHex": client_hello.hex().upper(),
    "expectedCtxHex": ctx.hex().upper(),
    "expectedSkPrimeHex": sk_prime.hex().upper(),
    "expectedServerAck": server_ack,
    "clientAck": client_ack,
    "expectedFrame": frame,
    "channelBlobHex": bytes(ch_blob).hex().upper(),
}

with open("vectors.json", "w") as f:
    json.dump(vectors, f, indent=2)
print("Generated vectors.json OK")
