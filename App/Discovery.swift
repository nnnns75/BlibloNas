import Core
import Foundation

struct FoundServer: Identifiable, Hashable {
    let name: String
    let host: String
    let port: Int
    let proto: Source.Proto
    var id: String { proto.rawValue + "/" + name }
}

/// Serveurs qui s'annoncent sur le réseau local (Bonjour). Les rappels arrivent sur le fil principal.
final class Discovery: NSObject, ObservableObject, NetServiceBrowserDelegate, NetServiceDelegate {
    @Published private(set) var servers: [FoundServer] = []

    private static let types: [(type: String, proto: Source.Proto, port: Int)] = [
        ("_smb._tcp.", .smb, 445), ("_ftp._tcp.", .ftp, 21), ("_sftp-ssh._tcp.", .sftp, 22),
    ]
    private var browsers: [NetServiceBrowser] = []
    private var pending: [NetService] = []

    func start() {
        stop()
        servers = []
        browsers = Self.types.map { entry in
            let browser = NetServiceBrowser()
            browser.delegate = self
            browser.searchForServices(ofType: entry.type, inDomain: "local.")
            return browser
        }
    }

    func stop() {
        browsers.forEach { $0.stop() }
        pending.forEach { $0.stop() }
        browsers = []
        pending = []
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        pending.append(service)
        service.delegate = self
        service.resolve(withTimeout: 5)
    }

    func netServiceDidResolveAddress(_ service: NetService) {
        guard let entry = Self.types.first(where: { $0.type == service.type }),
              let host = Self.ipv4(service.addresses) ?? service.hostName?.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        else { return }
        let server = FoundServer(name: service.name, host: host,
                                 port: service.port == entry.port ? 0 : service.port, proto: entry.proto)
        servers.removeAll { $0.id == server.id }
        servers.append(server)
        // SMB d'abord : c'est le protocole conseillé.
        servers.sort { ($0.proto == .smb ? 0 : 1, $0.name) < ($1.proto == .smb ? 0 : 1, $1.name) }
    }

    private static func ipv4(_ addresses: [Data]?) -> String? {
        for data in addresses ?? [] {
            let text: String? = data.withUnsafeBytes { raw in
                guard let base = raw.baseAddress?.assumingMemoryBound(to: sockaddr.self),
                      base.pointee.sa_family == sa_family_t(AF_INET) else { return nil }
                var buffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                guard getnameinfo(base, socklen_t(data.count), &buffer, socklen_t(buffer.count),
                                  nil, 0, NI_NUMERICHOST) == 0 else { return nil }
                return String(cString: buffer)
            }
            if let text { return text }
        }
        return nil
    }
}
