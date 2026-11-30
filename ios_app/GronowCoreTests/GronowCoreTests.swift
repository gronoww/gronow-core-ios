import XCTest
@testable import GronowCore

final class GronowCoreTests: XCTestCase {
    func testWakeOnLanMagicPacketLengthAndBytes() throws {
        let packet = try WakeOnLANService.buildMagicPacket(macAddress: "38-7A-0E-E0-54-6B")
        XCTAssertEqual(packet.count, 102)
        // First 6 bytes must be 0xFF
        XCTAssertEqual(Array(packet.prefix(6)), [0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF])
        // Remaining 96 bytes must repeat the 6-byte MAC 16 times
        let expectedMac: [UInt8] = [0x38, 0x7A, 0x0E, 0xE0, 0x54, 0x6B]
        for i in 0..<16 {
            let start = 6 + i * 6
            XCTAssertEqual(Array(packet[start..<(start + 6)]), expectedMac)
        }
    }

    func testWakeOnLanColonSeparatorAndInvalidMac() throws {
        let bytes = try WakeOnLANService.parseMac("84:47:09:1d:17:a4")
        XCTAssertEqual(bytes, [0x84, 0x47, 0x09, 0x1D, 0x17, 0xA4])

        XCTAssertThrowsError(try WakeOnLANService.parseMac("INVALID-MAC"))
    }

    func testCandidateServerURLsOrderTailscaleFirst() {
        let client = GronowAPIClient()
        let cfg = ServerConfigModel()
        let urls = client.candidateServerURLs(config: cfg)
        XCTAssertEqual(urls.count, 2)
        XCTAssertEqual(urls[0].0, .tailscale)
        XCTAssertEqual(urls[0].1, "https://desktop-par50gj.tail8f0c7e.ts.net")
        XCTAssertEqual(urls[1].0, .lan)
        XCTAssertEqual(urls[1].1, "http://192.168.0.68:8766")
    }

    func testPairingPayloadDecoding() throws {
        let json = """
        {
          "hostname": "DESKTOP-PAR50GJ",
          "tailscale_url": "https://desktop-par50gj.tail8f0c7e.ts.net",
          "lan_url": "http://192.168.0.68:8766",
          "watchdog_port": 8767,
          "token": "grn_0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
          "mac_wifi": "38-7A-0E-E0-54-6B",
          "mac_ethernet": "84-47-09-1D-17-A4"
        }
        """
        let decoded = try JSONDecoder().decode(PairingPayload.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.hostname, "DESKTOP-PAR50GJ")
        XCTAssertEqual(decoded.watchdog_port, 8767)
        XCTAssertTrue(decoded.token.hasPrefix("grn_"))
    }
}
