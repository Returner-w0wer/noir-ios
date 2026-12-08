import Foundation
import NetworkExtension
import ByeDPIKit
import Tun2SocksKit
import Darwin

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private static let appGroupID = "group.dev.byebyedpi.vpn"

    private final class ErrorBox: @unchecked Sendable {
        private let lock = NSLock()
        private var storage: String?

        var value: String? {
            get {
                lock.lock()
                defer { lock.unlock() }
                return storage
            }
            set {
                lock.lock()
                storage = newValue
                lock.unlock()
            }
        }
    }

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        signal(SIGPIPE, SIG_IGN)

        let protoCfg = (protocolConfiguration as? NETunnelProviderProtocol)?.providerConfiguration
        let shared = UserDefaults(suiteName: Self.appGroupID)

        func readString(_ key: String) -> String? {
            (options?[key] as? String) ?? (protoCfg?[key] as? String) ?? shared?.string(forKey: "bbdpi.\(key)")
        }
        func readInt(_ key: String) -> Int? {
            (options?[key] as? Int) ?? (protoCfg?[key] as? Int) ?? {
                let v = shared?.integer(forKey: "bbdpi.\(key)") ?? 0
                return v > 0 ? v : nil
            }()
        }
        func readBool(_ key: String) -> Bool? {
            (options?[key] as? Bool) ?? (protoCfg?[key] as? Bool) ?? (shared?.object(forKey: "bbdpi.\(key)") as? Bool)
        }
        func readStringArray(_ key: String) -> [String]? {
            (options?[key] as? [String]) ?? (protoCfg?[key] as? [String]) ?? shared?.stringArray(forKey: "bbdpi.\(key)")
        }

        let configIP = readString("listenIP") ?? "127.0.0.1"
        let port = readInt("port") ?? 1080
        let strategy = readString("strategy")
            ?? #"-b32768 -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -r-5+se -At,r,s -Kt,h -s1+s -r1+s -At,r,s"#

        let useIPv6 = readBool("ipv6") ?? false
        let blockQUIC = readBool("blockQUIC") ?? true
        let useSystemDNS = readBool("dnsSystem") ?? false
        let dnsIP = readString("dnsIP") ?? "1.1.1.1"
        let filterMode = readString("filterMode") ?? "Нет"
        let enabledDomains = readStringArray("enabledDomains") ?? []

        let bindIP: String
        if ["127.0.0.1", "::1", "0.0.0.0", "::"].contains(configIP) {
            if ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 18, minorVersion: 0, patchVersion: 0)) {
                bindIP = "127.0.0.1"
            } else {
                bindIP = Self.detectInterfaceIPv4() ?? "198.18.0.1"
            }
        } else {
            bindIP = configIP
        }

        setenv("BYEBYEDPI_IN_TUNNEL", "1", 1)
        setenv("BYEBYEDPI_BLOCK_QUIC", blockQUIC ? "1" : "0", 1)
        if !useSystemDNS && !dnsIP.isEmpty && dnsIP != "Системный" {
            setenv("BYEBYEDPI_DNS_IP", dnsIP, 1)
        }

        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "198.18.0.2")
        settings.mtu = 1500

        let ipv4 = NEIPv4Settings(addresses: ["198.18.0.1"], subnetMasks: ["255.255.255.0"])
        ipv4.includedRoutes = [NEIPv4Route.default()]
        ipv4.excludedRoutes = [
            NEIPv4Route(destinationAddress: "127.0.0.0", subnetMask: "255.0.0.0"),
            NEIPv4Route(destinationAddress: "10.0.0.0", subnetMask: "255.0.0.0"),
            NEIPv4Route(destinationAddress: "100.64.0.0", subnetMask: "255.192.0.0"),
            NEIPv4Route(destinationAddress: "169.254.0.0", subnetMask: "255.255.0.0"),
            NEIPv4Route(destinationAddress: "172.16.0.0", subnetMask: "255.240.0.0"),
            NEIPv4Route(destinationAddress: "192.168.0.0", subnetMask: "255.255.0.0")
        ]
        settings.ipv4Settings = ipv4

        if useIPv6 {
            let ipv6 = NEIPv6Settings(addresses: ["fd00::1"], networkPrefixLengths: [64])
            ipv6.includedRoutes = [NEIPv6Route.default()]
            ipv6.excludedRoutes = [
                NEIPv6Route(destinationAddress: "::1", networkPrefixLength: 128),
                NEIPv6Route(destinationAddress: "fc00::", networkPrefixLength: 7),
                NEIPv6Route(destinationAddress: "fe80::", networkPrefixLength: 10)
            ]
            settings.ipv6Settings = ipv6
        }

        if !useSystemDNS && !dnsIP.isEmpty && dnsIP != "Системный" {
            let dnsSettings = NEDNSSettings(servers: [dnsIP])
            dnsSettings.matchDomains = [""]
            settings.dnsSettings = dnsSettings
        } else {
            settings.dnsSettings = nil
        }

        setTunnelNetworkSettings(settings) { error in
            if let error {
                completionHandler(error)
                return
            }

            let bbdArgs = self.buildByeDPIArgs(
                bindIP: bindIP,
                port: port,
                strategy: strategy,
                useIPv6: useIPv6,
                filterMode: filterMode,
                enabledDomains: enabledDomains
            )

            let errorBox = ErrorBox()
            let engineThread = Thread {
                ByeDPI.start(args: bbdArgs) { rawErr in
                    let mirror = Mirror(reflecting: rawErr)
                    if mirror.displayStyle == .optional && mirror.children.isEmpty { return }
                    errorBox.value = String(describing: rawErr)
                }
            }
            engineThread.name = "dev.byebyedpi.tunnel.engine"
            engineThread.stackSize = 512 * 1024
            engineThread.start()

            DispatchQueue.global(qos: .userInitiated).async {
                var ready = false
                for _ in 0..<25 {
                    if errorBox.value != nil { break }
                    if Self.isPortOpen(host: bindIP, port: port) {
                        ready = true
                        break
                    }
                    Thread.sleep(forTimeInterval: 0.025)
                }

                if let err = errorBox.value {
                    _ = ByeDPI.forceStop()
                    completionHandler(NSError(domain: "ByeByeDPI", code: 1, userInfo: [NSLocalizedDescriptionKey: err]))
                    return
                }
                if !ready {
                    _ = ByeDPI.forceStop()
                    completionHandler(NSError(domain: "ByeByeDPI", code: 2, userInfo: [NSLocalizedDescriptionKey: "ByeDPI local SOCKS5 port \(bindIP):\(port) failed to open"]))
                    return
                }

                // Всегда оставляем udp: 'udp', чтобы работал DNS (порт 53); QUIC (UDP:443) режется в proxy.c через BYEBYEDPI_BLOCK_QUIC=1
                let yaml = """
                tunnel:
                  mtu: 1500
                socks5:
                  port: \(port)
                  address: \(bindIP)
                  udp: 'udp'
                misc:
                  task-stack-size: 16384
                  tcp-buffer-size: 4096
                  max-session-count: 256
                  connect-timeout: 5000
                  read-write-timeout: 60000
                  log-level: error
                  limit-nofile: 65535
                """

                DispatchQueue.global(qos: .userInitiated).async {
                    Socks5Tunnel.run(withConfig: .string(content: yaml)) { _ in }
                }
                completionHandler(nil)
            }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        Socks5Tunnel.quit()
        _ = ByeDPI.stop()
        Thread.sleep(forTimeInterval: 0.1)
        _ = ByeDPI.forceStop()
        completionHandler()
    }

    private func buildByeDPIArgs(
        bindIP: String,
        port: Int,
        strategy: String,
        useIPv6: Bool,
        filterMode: String,
        enabledDomains: [String]
    ) -> [String] {
        var args = ["ciadpi", "-i", bindIP, "-p", "\(port)", "-c", "256"]

        let tokens = sanitizeDarwinTokens(tokenize(strategy))
        if !useIPv6 {
            if !tokens.contains("-X") && !tokens.contains("--no-ipv6") {
                args.append("-X")
            }
            if !tokens.contains(where: { $0 == "-I" || $0.hasPrefix("-I") || $0.hasPrefix("--conn-ip") }) {
                args.append(contentsOf: ["-I", "0.0.0.0"])
            }
        }

        if (filterMode == "Черный список" || filterMode == "Белый список") && !enabledDomains.isEmpty {
            let slds = extractSLDs(from: enabledDomains).joined(separator: " ")
            if !slds.isEmpty {
                args.append("-H:\(slds)")
                if filterMode == "Черный список" {
                    args.append("-An")
                }
            }
        }

        args.append(contentsOf: tokens)
        return args
    }

    private func sanitizeDarwinTokens(_ tokens: [String]) -> [String] {
        let badShort: Set<Character> = ["f", "t", "n", "O", "l", "Q", "T", "S", "Y", "F", "k", "E", "D", "P", "w"]
        let badShortVal: Set<Character> = ["f", "t", "n", "O", "l", "Q", "T", "P", "w"]
        let badLong: Set<String> = [
            "--fake", "--ttl", "--fake-sni", "--fake-offset", "--fake-data",
            "--fake-tls-mod", "--timeout", "--tls-timeout", "--md5sig",
            "--drop-sack", "--tfo", "--ip-opt", "--transparent", "--daemon", "--protect-path", "--pidfile"
        ]
        let badLongVal: Set<String> = [
            "--fake", "--ttl", "--fake-sni", "--fake-offset", "--fake-data",
            "--fake-tls-mod", "--timeout", "--tls-timeout", "--protect-path", "--pidfile"
        ]

        var result: [String] = []
        var i = 0
        while i < tokens.count {
            let tok = tokens[i]
            if tok.hasPrefix("--") {
                let parts = tok.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let base = String(parts[0])
                if badLong.contains(base) {
                    if parts.count == 1 && badLongVal.contains(base) && i + 1 < tokens.count && !tokens[i + 1].hasPrefix("-") {
                        i += 2
                    } else {
                        i += 1
                    }
                    continue
                }
            } else if tok.hasPrefix("-") && tok.count >= 2 {
                let flag = tok[tok.index(after: tok.startIndex)]
                if badShort.contains(flag) {
                    if tok.count == 2 && badShortVal.contains(flag) && i + 1 < tokens.count && !tokens[i + 1].hasPrefix("-") {
                        i += 2
                    } else {
                        i += 1
                    }
                    continue
                }
            }
            result.append(tok)
            i += 1
        }

        let globalPrefixes = ["-b", "-c", "-g", "-I", "--buf-size", "--max-conn", "--def-ttl", "--conn-ip"]
        let globalExact: Set<String> = ["-N", "--no-domain", "-X", "--no-ipv6", "-W", "--wait-send"]
        var globals: [String] = []
        var groupedTokens: [String] = []
        var k = 0
        while k < result.count {
            let tok = result[k]
            if globalExact.contains(tok) {
                globals.append(tok)
                k += 1
            } else if globalPrefixes.contains(where: { tok.hasPrefix($0) }) {
                globals.append(tok)
                if (tok == "-b" || tok == "-c" || tok == "-g" || tok == "-I") && k + 1 < result.count && !result[k + 1].hasPrefix("-") {
                    globals.append(result[k + 1])
                    k += 2
                } else {
                    k += 1
                }
            } else {
                groupedTokens.append(tok)
                k += 1
            }
        }

        var groups: [[String]] = [[]]
        for tok in groupedTokens {
            if tok.hasPrefix("-A") || tok.hasPrefix("--auto") {
                groups[groups.count - 1].append(tok)
                groups.append([])
            } else {
                groups[groups.count - 1].append(tok)
            }
        }
        let actionPrefixes = ["-s", "-d", "-o", "-q", "-r", "-M", "-e", "-m", "-a", "--split", "--disorder", "--oob", "--disoob", "--tlsrec", "--mod-http", "--oob-data", "--tlsminor", "--udp-fake"]
        var cleanedGroups: [String] = []
        for grp in groups where !grp.isEmpty {
            let hasAction = grp.contains { tok in actionPrefixes.contains { tok.hasPrefix($0) } }
            if hasAction {
                cleanedGroups.append(contentsOf: grp)
            }
        }
        while let first = cleanedGroups.first, first.hasPrefix("-A") || first.hasPrefix("--auto") {
            cleanedGroups.removeFirst()
        }
        return globals + cleanedGroups
    }

    private func extractSLDs(from domains: [String]) -> [String] {
        let twoPartTLDs: Set<String> = ["co.uk", "org.uk", "me.uk", "com.tr", "org.tr", "net.tr", "com.au", "net.au", "org.ru", "net.ru", "com.ru", "co.jp", "ne.jp", "com.br"]
        var seen = Set<String>()
        var out: [String] = []
        for raw in domains {
            let host = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let parts = host.split(separator: ".")
            let sld: String
            if parts.count >= 3 {
                let tail2 = "\(parts[parts.count - 2]).\(parts[parts.count - 1])"
                sld = twoPartTLDs.contains(tail2) ? "\(parts[parts.count - 3]).\(tail2)" : tail2
            } else {
                sld = host
            }
            if !sld.isEmpty && seen.insert(sld).inserted {
                out.append(sld)
            }
        }
        return out
    }

    private func tokenize(_ input: String) -> [String] {
        var rawTokens: [String] = []
        var current = ""
        var quote: Character? = nil
        var escaped = false
        for ch in input {
            if escaped { current.append(ch); escaped = false; continue }
            if ch == "\\" { escaped = true; continue }
            if let q = quote {
                if ch == q { quote = nil } else { current.append(ch) }
                continue
            }
            if ch == "\"" || ch == "'" { quote = ch; continue }
            if ch.isWhitespace {
                if !current.isEmpty { rawTokens.append(current); current.removeAll() }
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty { rawTokens.append(current) }

        var merged: [String] = []
        var idx = 0
        while idx < rawTokens.count {
            var tok = rawTokens[idx]
            if tok.hasPrefix("-H:") || tok.hasPrefix("-j:") {
                var j = idx + 1
                while j < rawTokens.count && !rawTokens[j].hasPrefix("-") {
                    tok += " " + rawTokens[j]
                    j += 1
                }
                merged.append(tok)
                idx = j
                continue
            }
            merged.append(tok)
            idx += 1
        }
        return merged
    }

    private static func isPortOpen(host: String, port: Int) -> Bool {
        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }
        var tv = timeval(tv_sec: 0, tv_usec: 60_000)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(UInt16(port).bigEndian)
        guard inet_pton(AF_INET, host, &addr.sin_addr) == 1 else { return false }
        return withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) == 0
            }
        }
    }

    private static func detectInterfaceIPv4() -> String? {
        var addrList: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrList) == 0, let firstAddr = addrList else { return nil }
        defer { freeifaddrs(addrList) }

        var fallbackCell: String? = nil
        var ptr = Optional(firstAddr)
        while let current = ptr {
            let interface = current.pointee
            if let addr = interface.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                getnameinfo(addr, socklen_t(addr.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST)
                let ip = String(cString: hostname)
                if name == "en0" { return ip }
                if name.hasPrefix("pdp_ip") && fallbackCell == nil { fallbackCell = ip }
            }
            ptr = interface.ifa_next
        }
        return fallbackCell
    }
}