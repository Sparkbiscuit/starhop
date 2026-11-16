import Testing
@testable import StarhopCore

@Suite("SHA-256")
struct SHA256Tests {
    // FIPS 180-4 example vectors (NIST CSRC "Example Values", SHA-256).

    @Test("NIST: the empty message")
    func empty() {
        #expect(SHA256.hexDigest("") == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    }

    @Test("NIST: \"abc\", one block")
    func abc() {
        #expect(SHA256.hexDigest("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    @Test("NIST: the 448-bit message, two blocks")
    func twoBlocks() {
        let message = "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
        #expect(message.utf8.count * 8 == 448)
        #expect(SHA256.hexDigest(message) == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
    }

    @Test("NIST: the 896-bit message")
    func longMessage() {
        let message = "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu"
        #expect(SHA256.hexDigest(message) == "cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1")
    }

    @Test("NIST: one million \"a\"")
    func millionA() {
        let message = [UInt8](repeating: UInt8(ascii: "a"), count: 1_000_000)
        #expect(SHA256.hexDigest(message) == "cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0")
    }

    // Padding boundaries, checked against `shasum -a 256` on this Mac. 55 bytes is the longest message whose
    // length still fits in its last block; 56 spills into a second.
    @Test("Padding boundaries match shasum", arguments: [
        (55, "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318"),
        (56, "b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a"),
        (63, "7d3e74a05d7db15bce4ad9ec0658ea98e3f06eeecf16b4c6fff2da457ddc2f34"),
        (64, "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb"),
        (65, "635361c48bb9eab14198e76ea8ab7f1a41685d6ad62aa9146d301d4f17eb0ae0"),
        (119, "31eba51c313a5c08226adf18d4a359cfdfd8d2e816b13f4af952f7ea6584dcfb"),
        (120, "2f3d335432c70b580af0e8e1b3674a7c020d683aa5f73aaaedfdc55af904c21c"),
    ])
    func padding(length: Int, expected: String) {
        #expect(SHA256.hexDigest(String(repeating: "a", count: length)) == expected)
    }

    @Test("Strings hash as their UTF-8 bytes")
    func utf8() {
        // printf '%s' 'Łaszewo 3am ♫ Größe' | shasum -a 256
        #expect(SHA256.hexDigest("Łaszewo 3am ♫ Größe") == "81e0ecc31d45e78668d36f65df1ebc6089c620f50176cb5cde89f1c7362e909b")
    }

    @Test("A digest is 32 bytes and its hex is 64 lowercase characters")
    func shape() {
        let digest = SHA256.hash("abc")
        #expect(digest.count == SHA256.digestByteCount)
        #expect(digest.prefix(4) == [0xba, 0x78, 0x16, 0xbf])
        let hex = SHA256.hex(digest)
        #expect(hex.count == 64)
        #expect(hex.allSatisfy { "0123456789abcdef".contains($0) })
    }
}
