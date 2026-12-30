import Foundation
import SystemConfiguration

// This Mac's addresses. Its own are had from macOS, and nothing is sent for them. The one others see it by is
// known only to them: it is asked of Cloudflare's 1.1.1.1, and only when public ip is typed, or the panel opened that has
// it on a map.
enum Addresses {
    struct Address { var text: String, six: Bool, prefix: Int?
        var linkLocal: Bool { text.hasPrefix("169.254.") || text.lowercased().hasPrefix("fe80") }
        var isPrivate: Bool {
            guard !six else { return false }
            let p = text.split(separator: ".").compactMap { Int($0) }
            return p.count == 4 && (p[0] == 10 || p[0] == 172 && (16...31).contains(p[1]) || p[0] == 192 && p[1] == 168 || p[0] == 100 && (64...127).contains(p[1]))
        }
    }
    struct Interface { var name: String, title: String, addresses: [Address] }

    // Set by the tests, which are neither to depend on the network they are run on nor to ask anything of it.
    nonisolated(unsafe) static var interfaces: () -> [Interface] = { found() }
    nonisolated(unsafe) static var used: () -> (four: String?, six: String?) = { (source(AF_INET, "1.1.1.1"), source(AF_INET6, "2606:4700:4700::1111")) }

    private static func text(_ a: UnsafePointer<sockaddr>) -> String? {
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(a, socklen_t(a.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { return nil }
        return String(cString: host).components(separatedBy: "%")[0]
    }

    private static func found() -> [Interface] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [] }
        defer { freeifaddrs(list) }
        // Wi-Fi for en0, as System Settings has it.
        var titles: [String: String] = [:]
        for case let i as SCNetworkInterface in SCNetworkInterfaceCopyAll() as NSArray {
            if let b = SCNetworkInterfaceGetBSDName(i) as String?, let n = SCNetworkInterfaceGetLocalizedDisplayName(i) as String? { titles[b] = n }
        }
        var out: [Interface] = []
        var next = list
        while let i = next?.pointee {
            next = i.ifa_next
            let flags = Int32(i.ifa_flags), name = String(cString: i.ifa_name)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0, let a = i.ifa_addr, [AF_INET, AF_INET6].contains(Int32(a.pointee.sa_family)), let said = text(a) else { continue }
            let six = Int32(a.pointee.sa_family) == AF_INET6
            var prefix: Int?
            if !six, let mask = i.ifa_netmask { prefix = mask.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr.nonzeroBitCount } }
            let address = Address(text: said, six: six, prefix: prefix)
            if let k = out.firstIndex(where: { $0.name == name }) { out[k].addresses.append(address) } else {
                out.append(Interface(name: name, title: titles[name] ?? (name.hasPrefix("utun") || name.hasPrefix("ppp") || name.hasPrefix("ipsec") ? "VPN" : name), addresses: [address]))
            }
        }
        // Those with nothing but an address for the wire itself are no connection to speak of.
        return out.filter { $0.addresses.contains { !$0.linkLocal } }
    }

    // The address it would send from to somewhere far off: a socket for datagrams pointed there, on which nothing
    // is then sent, is given it by macOS.
    private static func source(_ family: Int32, _ far: String) -> String? {
        var hints = addrinfo(), result: UnsafeMutablePointer<addrinfo>?
        hints.ai_family = family; hints.ai_socktype = SOCK_DGRAM; hints.ai_flags = AI_NUMERICHOST
        guard getaddrinfo(far, "53", &hints, &result) == 0, let to = result?.pointee else { return nil }
        defer { freeaddrinfo(result) }
        let s = socket(family, SOCK_DGRAM, 0)
        guard s >= 0 else { return nil }
        defer { close(s) }
        guard connect(s, to.ai_addr, to.ai_addrlen) == 0 else { return nil }
        var own = sockaddr_storage(), size = socklen_t(MemoryLayout<sockaddr_storage>.size)
        return withUnsafeMutablePointer(to: &own) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { q in getsockname(s, q, &size) == 0 ? text(q) : nil }
        }
    }

    // MARK: As others see it

    static let changed = Notification.Name("SpotlightAddonsAddressChanged")
    // country and centre: of what country it is taken to be, TW, and which data centre answered, TPE.
    struct Outside: Equatable { var done = false, four: String?, six: String?, country: String?, centre: String? }
    nonisolated(unsafe) static var outside = Outside()
    nonisolated(unsafe) private static var asked: Date?
    nonisolated(unsafe) static var transport: (URLRequest, @escaping (Data?) -> Void) -> Void = { request, done in
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 5
        URLSession(configuration: c).dataTask(with: request) { data, _, _ in done(data) }.resume()
    }

    // What comes back is so many lines of name=value: ip, loc and colo.
    static func value(_ name: String, in data: Data?) -> String? {
        data.flatMap { String(data: $0, encoding: .utf8) }?.components(separatedBy: "\n").first { $0.hasPrefix(name + "=") }.map { String($0.dropFirst(name.count + 1)) }.flatMap { $0.isEmpty ? nil : $0 }
    }

    // Asked again only after a minute, however often the card is made; after no answer, sooner.
    static func ask() {
        if let asked, Date().timeIntervalSince(asked) < (outside.done && outside.four == nil && outside.six == nil ? 8 : 60) { return }
        asked = Date()
        outside = Outside()
        let group = DispatchGroup()
        var had = Outside(done: true)
        for (host, isSix) in [("1.1.1.1", false), ("[2606:4700:4700::1111]", true)] {
            group.enter()
            transport(URLRequest(url: URL(string: "https://\(host)/cdn-cgi/trace")!, cachePolicy: .reloadIgnoringLocalCacheData)) { data in
                DispatchQueue.main.async {
                    if isSix { had.six = value("ip", in: data) } else { had.four = value("ip", in: data) }
                    // XX, or T1 of Tor, is of no country.
                    if had.country == nil || !isSix { had.country = value("loc", in: data).flatMap { $0.range(of: "^[A-Z]{2}$", options: .regularExpression) != nil && $0 != "XX" ? $0 : nil } ?? had.country; had.centre = value("colo", in: data) ?? had.centre }
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) {
            outside = had
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }
}
