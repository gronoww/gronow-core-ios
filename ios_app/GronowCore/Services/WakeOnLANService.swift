import Foundation
import Darwin

enum WakeOnLANError: LocalizedError {
    case invalidMacAddress(String)
    case socketCreationFailed(Int32)
    case broadcastOptionFailed(Int32)
    case sendFailed(Int32)

    var errorDescription: String? {
        switch self {
        case .invalidMacAddress(let mac):
            return "Endereço MAC inválido: \(mac)"
        case .socketCreationFailed(let code):
            return "Falha ao criar socket UDP (errno \(code))."
        case .broadcastOptionFailed(let code):
            return "Falha ao habilitar broadcast UDP (errno \(code))."
        case .sendFailed(let code):
            return "Falha ao enviar pacote Wake-on-LAN (errno \(code))."
        }
    }
}

struct WakeOnLANResult {
    let packetsSent: Int
    let targets: [String]
}

enum WakeOnLANService {
    /// Parses a MAC address like "38-7A-0E-E0-54-6B" or "38:7a:0e:e0:54:6b" into 6 bytes.
    static func parseMac(_ raw: String) throws -> [UInt8] {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: ":", with: "")
        guard cleaned.count == 12 else {
            throw WakeOnLANError.invalidMacAddress(raw)
        }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(6)
        var idx = cleaned.startIndex
        for _ in 0..<6 {
            let next = cleaned.index(idx, offsetBy: 2)
            let hexPair = cleaned[idx..<next]
            guard let byte = UInt8(hexPair, radix: 16) else {
                throw WakeOnLANError.invalidMacAddress(raw)
            }
            bytes.append(byte)
            idx = next
        }
        return bytes
    }

    /// Builds the standard 102-byte Wake-on-LAN Magic Packet: 6x 0xFF followed by 16x MAC.
    static func buildMagicPacket(macAddress: String) throws -> [UInt8] {
        let macBytes = try parseMac(macAddress)
        var packet = [UInt8](repeating: 0xFF, count: 6)
        packet.reserveCapacity(102)
        for _ in 0..<16 {
            packet.append(contentsOf: macBytes)
        }
        return packet
    }

    /// Sends UDP Magic Packets over BSD sockets with SO_BROADCAST to subnet + global broadcast on ports 9 & 7.
    static func wake(macAddresses: [String], broadcastIP: String = "192.168.0.255") throws -> WakeOnLANResult {
        let validMacs = macAddresses
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !validMacs.isEmpty else {
            throw WakeOnLANError.invalidMacAddress("nenhum MAC configurado")
        }

        let sock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard sock >= 0 else {
            throw WakeOnLANError.socketCreationFailed(errno)
        }
        defer { close(sock) }

        var broadcastEnable: Int32 = 1
        let optRes = setsockopt(
            sock,
            SOL_SOCKET,
            SO_BROADCAST,
            &broadcastEnable,
            socklen_t(MemoryLayout<Int32>.size)
        )
        guard optRes >= 0 else {
            throw WakeOnLANError.broadcastOptionFailed(errno)
        }

        var hosts = [String]()
        let cleanBroadcast = broadcastIP.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanBroadcast.isEmpty {
            hosts.append(cleanBroadcast)
        }
        if !hosts.contains("255.255.255.255") {
            hosts.append("255.255.255.255")
        }
        let ports: [UInt16] = [9, 7]

        var sentCount = 0
        var lastErrno: Int32 = 0
        var targets: [String] = []

        for mac in validMacs {
            let packet = try buildMagicPacket(macAddress: mac)
            for host in hosts {
                for port in ports {
                    var addr = sockaddr_in()
                    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                    addr.sin_family = sa_family_t(AF_INET)
                    addr.sin_port = port.bigEndian
                    guard inet_pton(AF_INET, host, &addr.sin_addr) == 1 else {
                        continue
                    }
                    let sent = packet.withUnsafeBytes { rawBuf in
                        withUnsafePointer(to: &addr) { ptr in
                            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                                sendto(
                                    sock,
                                    rawBuf.baseAddress,
                                    packet.count,
                                    0,
                                    sockPtr,
                                    socklen_t(MemoryLayout<sockaddr_in>.size)
                                )
                            }
                        }
                    }
                    if sent == packet.count {
                        sentCount += 1
                        targets.append("\(mac) -> \(host):\(port)")
                    } else {
                        lastErrno = errno
                    }
                }
            }
        }

        guard sentCount > 0 else {
            throw WakeOnLANError.sendFailed(lastErrno)
        }
        return WakeOnLANResult(packetsSent: sentCount, targets: targets)
    }
}
