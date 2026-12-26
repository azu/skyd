import Foundation
import SystemConfiguration

struct ConnectionInfo: Codable, Equatable {
    static let prefix = "skyd-v1:"
    let host: String
    let port: String
    let mac: String
    let key: Data

    static var hostName: String {
        guard let name = SCDynamicStoreCopyLocalHostName(nil) as String? else {
            return ProcessInfo.processInfo.hostName
        }
        return name + ".local"
    }

    // Exclude Wi-Fi, inactive adapters and unnumbered Thunderbolt ports.
    static func ethernetAddress() -> String {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0, let first else { return "" }
        defer { freeifaddrs(first) }
        var active = Set<String>()
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let node = cursor {
            let interface = node.pointee
            cursor = interface.ifa_next
            let flags = Int32(interface.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0,
                  let address = interface.ifa_addr,
                  [AF_INET, AF_INET6].contains(Int32(address.pointee.sa_family)) else { continue }
            active.insert(String(cString: interface.ifa_name))
        }
        let interfaces = SCNetworkInterfaceCopyAll() as! [SCNetworkInterface]
        let addresses = Set(interfaces.compactMap { interface -> String? in
            guard SCNetworkInterfaceGetInterfaceType(interface) == kSCNetworkInterfaceTypeEthernet,
                  let name = SCNetworkInterfaceGetBSDName(interface) as String?, active.contains(name),
                  let mac = SCNetworkInterfaceGetHardwareAddressString(interface) as String?,
                  WakePacket.make(mac) != nil else { return nil }
            return mac
        })
        return addresses.count == 1 ? addresses.first ?? "" : ""
    }

    func clipboardText() throws -> String {
        Self.prefix + (try JSONEncoder().encode(self)).base64EncodedString()
    }

    static func parse(_ text: String) -> Self? {
        guard text.utf8.count <= 2048, text.hasPrefix(prefix),
              let data = Data(base64Encoded: String(text.dropFirst(prefix.count))),
              let info = try? JSONDecoder().decode(Self.self, from: data),
              info.key.count == 32,
              RemoteConfig(mode: .send, host: info.host, port: info.port, mac: info.mac)
                .endpointProblem == nil else { return nil }
        return info
    }

    func apply(to config: inout RemoteConfig) {
        config.host = host
        config.port = port
        config.mac = mac
    }
}
