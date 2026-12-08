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
        let shared = UserDefaults(suiteName: Self.appGroupID)
        let configIP = (options?["listenIP"] as? String) ?? shared?.string(forKey: "bbdpi.listenIP") ?? "127.0.0.1"
        let port = (options?["port"] as? Int) ?? {
            let p = shared?.integer(forKey: "bbdpi.port") ?? 0
            return p > 0 ? p : 1080
        }()
        let strategy = (options?["strategy"] as? String)
            ?? shared?.string(forKey: "bbdpi.strategy")
            ?? #"-b40960 -Ku -V443 -a5 -t6 -n "www.google.com" -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -r-9+se -An"#

        let useIPv6 = shared?.bool(forKey: "bbdpi.ipv6") ?? false
        let blockQUIC = shared?.object(forKey: "bbdpi.blockQUIC") as? Bool ?? true
        let useSystemDNS = shared?.bool(forKey: "bbdpi.dnsSystem") ?? false
        let dnsIP = shared?.string(forKey: "bbdpi.dnsIP") ?? "1.1.1.1"
        let compatFallback = shared?.object(forKey: "bbdpi.compatFallback") as? Bool ?? true
        let filterMode = shared?.string(forKey: "bbdpi.filterMode") ?? "Нет"
        let enabledDomains = shared?.stringArray(forKey: "bbdpi.enabledDomains") ?? []

        // NetworkExtension на iOS сбрасывает пакеты на 127.0.0.1, поэтому подставляем локальный IP интерфейса
        let physicalIP = Self.detectInterfaceIPv4()
        let bindIP: String
        if ["127.0.0.1", "::1", "0.0.0.0", "::"].contains(configIP) {
            bindIP = physicalIP ?? "198.18.0.1"
        } else {
            bindIP = configIP
        }

        let bbdArgs = buildByeDPIArgs(
            bindIP: bindIP,
            outboundIP: physicalIP,
            port: port,
            strategy: strategy,
            useIPv6: useIPv6,
            filterMode: filterMode,
            enabledDomains: enabledDomains,
            sanitizeDarwin: compatFallback
        )

        let errorBox = ErrorBox()
        DispatchQueue.global(qos: .userInitiated).async {
            ByeDPI.start(args: bbdArgs) { rawErr in
                let mirror = Mirror(reflecting: rawErr)
                if mirror.displayStyle == .optional && mirror.children.isEmpty { return }
                errorBox.value = String(describing: rawErr)
            }
        }

        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self else { return }
            if let err = errorBox.value {
                _ = ByeDPI.forceStop()
                completionHandler(NSError(domain: "ByeByeDPI", code: 1, userInfo: [NSLocalizedDescriptionKey: err]))
                return
            }

            let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "198.18.0.1")
            settings.mtu = 1500

            let ipv4 = NEIPv4Settings(addresses: ["198.18.0.1"], subnetMasks: ["255.255.255.0"])
            ipv4.includedRoutes = [NEIPv4Route.default()]
            ipv4.excludedRoutes = [
                NEIPv4Route(destinationAddress: "127.0.0.0", subnetMask: "255.0.0.0"),
                NEIPv4Route(destinationAddress: "10.0.0.0", subnetMask: "255.0.0.0"),
                NEIPv4Route(destinationAddress: "172.16.0.0", subnetMask: "255.240.0.0"),
                NEIPv4Route(destinationAddress: "192.168.0.0", subnetMask: "255.255.0.0")
            ]
            settings.ipv4Settings = ipv4

            if useIPv6 {
                let ipv6 = NEIPv6Settings(addresses: ["fd00::1"], networkPrefixLengths: [64])
                ipv6.includedRoutes = [NEIPv6Route.default()]
                settings.ipv6Settings = ipv6
            }

            let resolvedDNS = useSystemDNS ? ["1.1.1.1", "8.8.8.8"] : [dnsIP]
            let dnsSettings = NEDNSSettings(servers: resolvedDNS)
            dnsSettings.matchDomains = [""]
            settings.dnsSettings = dnsSettings

            self.setTunnelNetworkSettings(settings) { error in
                if let error {
                    _ = ByeDPI.stop()
                    completionHandler(error)
                    return
                }

                // При blockQUIC убираем UDP-релей, чтобы Safari/YouTube сразу переходили на TCP-стратегию
                let udpLine = blockQUIC ? "" : "  udp: 'udp'\n"
                let yaml = """
                tunnel:
                  mtu: 1500
                socks5:
                  port: \(port)
                  address: \(bindIP)
                \(udpLine)misc:
                  task-stack-size: 20480
                  tcp-buffer-size: 4096
                  max-session-count: 512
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
        completionHandler()
    }

    private func buildByeDPIArgs(
        bindIP: String,
        outboundIP: String?,
        port: Int,
        strategy: String,
        useIPv6: Bool,
        filterMode: String,
        enabledDomains: [String],
        sanitizeDarwin: Bool
    ) -> [String] {
        var args = ["-i", bindIP, "-p", "\(port)"]
        if let outIP = outboundIP, !useIPv6 {
            args.append(contentsOf: ["-I", outIP])
        }
        if (filterMode == "Черный список" || filterMode == "Белый список") && !enabledDomains.isEmpty {
            let slds = Set(enabledDomains.compactMap { dom -> String? in
                let parts = dom.lowercased().split(separator: ".")
                return parts.count >= 2 ? "\(parts[parts.count - 2]).\(parts[parts.count - 1])" : nil
            }).sorted().joined(separator: " ")
            if !slds.isEmpty {
                args.append("-H:\(slds)")
                if filterMode == "Черный список" { args.append("-An") }
            }
        }
        var tokens = tokenize(strategy)
        if sanitizeDarwin {
            let unsupported: Set<String> = ["-Y", "--drop-sack", "-S", "--md5sig", "-F", "--tfo"]
            tokens = tokens.filter { !unsupported.contains($0) }
        }
        args.append(contentsOf: tokens)
        return args
    }

    private func tokenize(_ input: String) -> [String] {
        var tokens: [String] = []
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
                if !current.isEmpty { tokens.append(current); current.removeAll() }
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty { tokens.append(current) }
        return tokens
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
