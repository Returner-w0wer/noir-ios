import SwiftUI
import Combine
import UIKit
import AVFoundation
import UniformTypeIdentifiers
import ByeDPIKit
#if HAS_PACKET_TUNNEL
import NetworkExtension
#endif

// MARK: - App Entry

@main
struct ByeByeDPIApp: App {
    @StateObject private var store = AppStore()

    var body: some Scene {
        WindowGroup {
            RootContainerView()
                .environmentObject(store)
                .preferredColorScheme(store.preferredScheme)
                .task {
                    await store.bootstrap()
                }
        }
    }
}

// MARK: - Theme Palette (Material Charcoal + Mint Cyan #88D1D7)

private enum BBDTheme {
    static let bg           = Color(hex: 0x111415)
    static let bgElevated   = Color(hex: 0x181D1E)
    static let surface      = Color(hex: 0x1C2122)
    static let surfaceHi    = Color(hex: 0x242A2C)
    static let dialog       = Color(hex: 0x1E2425)
    static let accent       = Color(hex: 0x88D1D7)
    static let accentDark   = Color(hex: 0x16383B)
    static let textPrimary  = Color(hex: 0xE5E9EA)
    static let textSecondary = Color(hex: 0x91999B)
    static let textMuted    = Color(hex: 0x5E6668)
    static let divider      = Color.white.opacity(0.08)
    static let danger       = Color(hex: 0xE57373)
    static let success      = Color(hex: 0x81C784)
}

// MARK: - Models & Constants

enum AppLanguage: String, CaseIterable, Codable, Identifiable {
    case auto = "Автоматически"
    case ru   = "Русский"
    case en   = "English"
    case tr   = "Türkçe"
    case kk   = "Қазақша"
    case vi   = "Tiếng Việt"
    var id: String { rawValue }
}

enum AppColorTheme: String, CaseIterable, Codable, Identifiable {
    case system = "Системная"
    case light  = "Светлая"
    case dark   = "Темная"
    var id: String { rawValue }
}

enum EngineMode: String, CaseIterable, Codable, Identifiable {
    case vpn   = "VPN"
    case proxy = "Proxy"
    var id: String { rawValue }
}

enum DNSProvider: String, CaseIterable, Codable, Identifiable {
    case system     = "Системный"
    case google     = "Google"
    case cloudflare = "Cloudflare"
    case quad9      = "Quad9"
    case yandex     = "Яндекс"
    case custom     = "Свой"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .system:     return "Системный"
        case .google:     return "Google (8.8.8.8)"
        case .cloudflare: return "Cloudflare (1.1.1.1)"
        case .quad9:      return "Quad9 (9.9.9.9)"
        case .yandex:     return "Яндекс (77.88.8.8)"
        case .custom:     return "Свой DNS"
        }
    }

    var primaryIP: String? {
        switch self {
        case .system:     return nil
        case .google:     return "8.8.8.8"
        case .cloudflare: return "1.1.1.1"
        case .quad9:      return "9.9.9.9"
        case .yandex:     return "77.88.8.8"
        case .custom:     return nil
        }
    }
}

enum FilterMode: String, CaseIterable, Codable, Identifiable {
    case none      = "Нет"
    case blacklist = "Черный список"
    case whitelist = "Белый список"
    var id: String { rawValue }
}

struct DomainListGroup: Identifiable, Codable, Hashable {
    let id: String
    var name: String
    var domains: [String]
    var isEnabled: Bool
    var isBuiltIn: Bool = true
}

struct StrategyTestItem: Identifiable, Hashable {
    let id = UUID()
    let index: Int
    let strategy: String
    var successCount: Int
    var totalCount: Int
    var avgLatencyMs: Int
    var errorNote: String?

    var scorePercent: Int {
        guard totalCount > 0 else { return 0 }
        return Int((Double(successCount) / Double(totalCount)) * 100.0)
    }
}

struct ExportableSettings: Codable {
    var language: AppLanguage
    var theme: AppColorTheme
    var mode: EngineMode
    var dnsProvider: DNSProvider
    var customDNS: String
    var ipv6Enabled: Bool
    var filterMode: FilterMode
    var autoStartBackground: Bool
    var autoConnectOnLaunch: Bool
    var useCommandLine: Bool
    var commandLineArgs: String
    var listenIP: String
    var port: Int
    var blockQUIC: Bool
    var iOSCompatFallback: Bool
    var domainLists: [DomainListGroup]
    var testDelaySec: Int
    var testRequestsPerDomain: Int
    var testMaxParallel: Int
    var testTimeoutSec: Int
    var testFakeSNI: String
    var useCustomTestStrategies: Bool
    var customTestStrategiesText: String
}

private enum DefaultPresets {
    static let strategies: [String] = [
        #"-b40960 -Ku -V443 -a5 -t6 -n "www.google.com" -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -r-9+se -An"#,
        #"-b32768 -Ku -V443 -a5 -t6 -n "www.google.com" -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -s1+s -r-8+se -An"#,
        #"-T1 -b32768 -Ku -V443 -a5 -t6 -n "www.google.com" -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -d1+s -r-9+se -At,r,s -Kt,h -o1 -r-9+se -At,r,s -Kt,h -d1 -s1+s -s3+s -s6+s -s9+s -s12+s -s15+s -s20+s -s30+s -An"#,
        #"-T1 -b40960 -Ku -V443 -a5 -t6 -n "www.google.com" -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -s1+s -r-8+se -At,r,s -Kt,h -o1 -r-9+se -At,r,s -Kt,h -d1 -s1+s -s3+s -s6+s -s9+s -s12+s -s15+s -s20+s -s30+s -An"#,
        #"-T1 -b32768 -Ku -V443 -a5 -t6 -n "www.google.com" -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -r-9+se -At,r,s -Kt,h -o1 -d1+s -r-5+se -At,r,s -Kt,h -d1 -s1+s -s3+s -s6+s -s9+s -s12+s -s15+s -s20+s -s30+s -An"#,
        #"-b40960 -Ku -V443 -a5 -t6 -n "www.google.com" -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -s1+s -r-8+se -An"#,
        #"-b32768 -Ku -V443 -a5 -t6 -n "www.google.com" -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -s1+s -r-9+se -An"#,
        #"-b49152 -Ku -V443 -a5 -t6 -n "www.google.com" -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -d1+s -r-9+se -An"#,
        #"-b32768 -Ku -V443 -a3 -t4 -n "www.google.com" -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -s1+s -r-5+se -An"#,
        #"-b32768 -Ku -V443 -a3 -t4 -n "www.google.com" -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -r-6+se -An"#,
        #"-T1 -b40960 -Ku -V443 -a5 -t6 -n "www.google.com" -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -d1 -s1+s -s3+s -s6+s -s9+s -s12+s -s15+s -s20+s -s30+s -At,r,s -Kt,h -o1 -r-9+se -An"#,
        #"-T1 -b32768 -Ku -V443 -a5 -t6 -n "www.google.com" -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -d1+s -r-9+se -At,r,s -Kt,h -o1 -r-9+se -At,r,s -Kt,h -s1 -q1 -Y -An"#,
        #"-b40960 -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -r-9+se -An"#
    ]

    static let domainLists: [DomainListGroup] = [
        DomainListGroup(
            id: "cloudflare",
            name: "Cloudflare",
            domains: ["cloudflare.net", "cloudflare.com", "cloudflarecn.net", "cloudflare-ech.com"],
            isEnabled: false
        ),
        DomainListGroup(
            id: "discord",
            name: "Discord",
            domains: ["dis.gd", "discord.co", "discord.gg", "discord.app", "discord.com", "discordapp.com", "discordapp.net", "discord.media"],
            isEnabled: false
        ),
        DomainListGroup(
            id: "general",
            name: "General",
            domains: ["rutracker.org", "nyaa.si", "rutor.org", "nnmclub.to", "speedtest.net"],
            isEnabled: false
        ),
        DomainListGroup(
            id: "googlevideo",
            name: "Googlevideo",
            domains: [
                "rr1---sn-4axm-n8vs.googlevideo.com",
                "rr1---sn-gvnuxaxjvh-o8ge.googlevideo.com",
                "rr1---sn-ug5onuxaxjvh-p3ul.googlevideo.com",
                "rr1---sn-ug5onuxaxjvh-n8v6.googlevideo.com",
                "rr4---sn-q4flrnsl.googlevideo.com"
            ],
            isEnabled: true
        ),
        DomainListGroup(
            id: "social",
            name: "Social",
            domains: ["snapchat.com", "snap.com", "linkedin.com", "facebook.com", "fb.com"],
            isEnabled: false
        ),
        DomainListGroup(
            id: "telegram",
            name: "Telegram",
            domains: ["telegram.org", "core.telegram.org", "web.telegram.org", "webk.telegram.org", "my.telegram.org"],
            isEnabled: false
        ),
        DomainListGroup(
            id: "turkiye",
            name: "Türkiye",
            domains: ["roblox.com", "wattpad.com", "pastebin.com", "4shared.com", "wikileaks.org"],
            isEnabled: false
        ),
        DomainListGroup(
            id: "youtube",
            name: "Youtube",
            domains: ["youtu.be", "youtube.com", "i.ytimg.com", "i9.ytimg.com", "yt3.ggpht.com", "youtubei.googleapis.com"],
            isEnabled: true
        )
    ]
}

// MARK: - Command-line Tokenizer & iOS Compatibility Helper

enum CommandLineParser {
    static func tokenize(_ input: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var quoteChar: Character? = nil
        var escaped = false

        for ch in input {
            if escaped {
                current.append(ch)
                escaped = false
                continue
            }
            if ch == "\\" {
                escaped = true
                continue
            }
            if let q = quoteChar {
                if ch == q {
                    quoteChar = nil
                } else {
                    current.append(ch)
                }
                continue
            }
            if ch == "\"" || ch == "'" {
                quoteChar = ch
                continue
            }
            if ch.isWhitespace {
                if !current.isEmpty {
                    tokens.append(current)
                    current.removeAll(keepingCapacity: true)
                }
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty {
            tokens.append(current)
        }
        return tokens
    }

    static func sanitizeForIOS(_ tokens: [String]) -> [String] {
        // -Y (--drop-sack), -S (--md5sig), -F (--tfo) can fail on Darwin BSD sockets
        let unsupportedFlags: Set<String> = ["-Y", "--drop-sack", "-S", "--md5sig", "-F", "--tfo"]
        return tokens.filter { !unsupportedFlags.contains($0) }
    }

    static func buildArgs(
        listenIP: String,
        port: Int,
        strategy: String,
        ipv6: Bool,
        filterMode: FilterMode,
        enabledDomains: [String],
        sanitizeDarwinFlags: Bool,
        isTunnelMode: Bool
    ) -> [String] {
        var args: [String] = ["-i", listenIP, "-p", "\(port)"]

        if !ipv6 && !isTunnelMode {
            args.append(contentsOf: ["-I", "0.0.0.0"])
        }

        if filterMode == .blacklist && !enabledDomains.isEmpty {
            let slds = extractSLDs(from: enabledDomains).joined(separator: " ")
            if !slds.isEmpty {
                args.append("-H:\(slds)")
                args.append("-An")
            }
        } else if filterMode == .whitelist && !enabledDomains.isEmpty {
            let slds = extractSLDs(from: enabledDomains).joined(separator: " ")
            if !slds.isEmpty {
                args.append("-H:\(slds)")
            }
        }

        var stratTokens = tokenize(strategy)
        if sanitizeDarwinFlags {
            stratTokens = sanitizeForIOS(stratTokens)
        }
        args.append(contentsOf: stratTokens)
        return args
    }

    static func extractSLDs(from domains: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in domains {
            let host = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !host.isEmpty else { continue }
            let parts = host.split(separator: ".")
            let sld: String
            if parts.count >= 2 {
                sld = "\(parts[parts.count - 2]).\(parts[parts.count - 1])"
            } else {
                sld = host
            }
            if seen.insert(sld).inserted {
                result.append(sld)
            }
        }
        return result
    }
}

// MARK: - Background Silent Audio Keepalive (for iOS Proxy Mode)

final class SilentAudioKeepalive {
    private var player: AVAudioPlayer?
    private(set) var isActive = false

    func start() {
        guard !isActive else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, options: [.mixWithOthers])
            try session.setActive(true)
            let wav = makeSilentWavData()
            let audioPlayer = try AVAudioPlayer(data: wav)
            audioPlayer.numberOfLoops = -1
            audioPlayer.volume = 0.0
            audioPlayer.prepareToPlay()
            audioPlayer.play()
            player = audioPlayer
            isActive = true
        } catch {
            isActive = false
        }
    }

    func stop() {
        player?.stop()
        player = nil
        isActive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func makeSilentWavData() -> Data {
        let sampleRate: UInt32 = 8000
        let channels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let numSamples: UInt32 = 8000
        let dataSize = numSamples * UInt32(channels) * UInt32(bitsPerSample / 8)
        let chunkSize = 36 + dataSize
        let byteRate = sampleRate * UInt32(channels) * UInt32(bitsPerSample / 8)
        let blockAlign = channels * (bitsPerSample / 8)

        var data = Data()
        data.append(contentsOf: "RIFF".utf8)
        data.appendLE(chunkSize)
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        data.appendLE(UInt32(16))
        data.appendLE(UInt16(1))
        data.appendLE(channels)
        data.appendLE(sampleRate)
        data.appendLE(byteRate)
        data.appendLE(blockAlign)
        data.appendLE(bitsPerSample)
        data.append(contentsOf: "data".utf8)
        data.appendLE(dataSize)
        data.append(Data(count: Int(dataSize)))
        return data
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }
}

// MARK: - ByeDPI Engine Wrapper

enum ByeDPIBridge {
    static func start(args: [String], onError: @escaping @Sendable (String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            ByeDPI.start(args: args) { rawError in
                let mirror = Mirror(reflecting: rawError)
                if mirror.displayStyle == .optional && mirror.children.isEmpty {
                    return
                }
                onError(String(describing: rawError))
            }
        }
    }

    static func stop(force: Bool = false) {
        _ = ByeDPI.stop()
        if force {
            _ = ByeDPI.forceStop()
        }
    }
}

// MARK: - App State Store

@MainActor
final class AppStore: ObservableObject {
    static let appGroupID = "group.dev.byebyedpi.vpn"

    @Published var language: AppLanguage = .auto { didSet { persist() } }
    @Published var theme: AppColorTheme = .system { didSet { persist() } }
    @Published var mode: EngineMode = {
        #if HAS_PACKET_TUNNEL
        return .vpn
        #else
        return .proxy
        #endif
    }() { didSet { persist() } }

    @Published var dnsProvider: DNSProvider = .cloudflare { didSet { persist() } }
    @Published var customDNS: String = "1.1.1.1" { didSet { persist() } }
    @Published var ipv6Enabled: Bool = false { didSet { persist() } }
    @Published var filterMode: FilterMode = .none { didSet { persist() } }

    @Published var autoStartBackground: Bool = false { didSet { persist() } }
    @Published var autoConnectOnLaunch: Bool = false { didSet { persist() } }

    @Published var useCommandLine: Bool = true { didSet { persist() } }
    @Published var commandLineArgs: String = DefaultPresets.strategies[0] { didSet { persist() } }

    // Standard GUI Editor fields (active when useCommandLine == false)
    @Published var stdSplitPos: String = "1+s" { didSet { syncStdToCLIIfNeeded() } }
    @Published var stdDisorderPos: String = "2+s" { didSet { syncStdToCLIIfNeeded() } }
    @Published var stdOobPos: String = "1" { didSet { syncStdToCLIIfNeeded() } }
    @Published var stdTlsRecPos: String = "-9+se" { didSet { syncStdToCLIIfNeeded() } }
    @Published var stdFakeTTL: String = "6" { didSet { syncStdToCLIIfNeeded() } }
    @Published var stdFakeSNI: String = "www.google.com" { didSet { syncStdToCLIIfNeeded() } }

    @Published var listenIP: String = "127.0.0.1" { didSet { persist() } }
    @Published var port: Int = 1080 { didSet { persist() } }
    @Published var blockQUIC: Bool = true { didSet { persist() } }
    @Published var iOSCompatFallback: Bool = true { didSet { persist() } }

    @Published var domainLists: [DomainListGroup] = DefaultPresets.domainLists { didSet { persist() } }

    // Tester settings
    @Published var testDelaySec: Int = 1 { didSet { persist() } }
    @Published var testRequestsPerDomain: Int = 1 { didSet { persist() } }
    @Published var testMaxParallel: Int = 20 { didSet { persist() } }
    @Published var testTimeoutSec: Int = 5 { didSet { persist() } }
    @Published var testFakeSNI: String = "google.com" { didSet { persist() } }
    @Published var useCustomTestStrategies: Bool = false { didSet { persist() } }
    @Published var customTestStrategiesText: String = DefaultPresets.strategies.joined(separator: "\n") { didSet { persist() } }

    // Runtime state
    @Published var isConnected: Bool = false
    @Published var isTransitioning: Bool = false
    @Published var statusMessage: String? = nil
    @Published var isKeepaliveRunning: Bool = false

    // Tester runtime
    @Published var isTesting: Bool = false
    @Published var testProgress: Double = 0
    @Published var testCurrentIndex: Int = 0
    @Published var testTotalCount: Int = 0
    @Published var testResults: [StrategyTestItem] = []

    // UI Alerts & Sheets
    @Published var bannerNotice: String? = nil

    private let keepalive = SilentAudioKeepalive()
    private var testerTask: Task<Void, Never>? = nil
    private var didBootstrap = false

    #if HAS_PACKET_TUNNEL
    private var vpnManager: NETunnelProviderManager?
    private var statusObserver: NSObjectProtocol?
    #endif

    var hasPacketTunnelCapability: Bool {
        #if HAS_PACKET_TUNNEL
        return true
        #else
        return false
        #endif
    }

    var preferredScheme: ColorScheme? {
        switch theme {
        case .system: return .dark // Match Android ByeByeDPI dark aesthetic by default
        case .dark:   return .dark
        case .light:  return .light
        }
    }

    var statusHeadline: String {
        if isTransitioning {
            return "Подключение..."
        }
        let suffix = mode == .vpn ? "(VPN)" : "(Proxy)"
        return isConnected ? "Подключено \(suffix)" : "Отключено \(suffix)"
    }

    var enabledDomains: [String] {
        domainLists.filter(\.isEnabled).flatMap(\.domains)
    }

    var testCandidateStrategies: [String] {
        if useCustomTestStrategies {
            let lines = customTestStrategiesText
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if !lines.isEmpty { return lines }
        }
        return DefaultPresets.strategies
    }

    init() {
        loadPersisted()
    }

    func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        syncToAppGroup()

        #if HAS_PACKET_TUNNEL
        await refreshVPNManager()
        #endif

        if autoConnectOnLaunch && !isConnected {
            await toggleConnection()
        }
    }

    func syncStdToCLIIfNeeded() {
        if !useCommandLine {
            commandLineArgs = "-o\(stdOobPos) -s\(stdSplitPos) -d\(stdDisorderPos) -r\(stdTlsRecPos) -t\(stdFakeTTL) -n \"\(stdFakeSNI)\" -An"
        }
    }

    func toggleConnection() async {
        guard !isTransitioning && !isTesting else { return }
        let haptic = UIImpactFeedbackGenerator(style: .medium)
        haptic.impactOccurred()

        if isConnected {
            await disconnect()
        } else {
            await connect()
        }
    }

    func connect() async {
        isTransitioning = true
        statusMessage = nil
        syncToAppGroup()

        if mode == .vpn {
            #if HAS_PACKET_TUNNEL
            await startVPNTunnel()
            #else
            // Free Apple ID build fallback notice + auto-offer Proxy mode
            isTransitioning = false
            showBanner("Режим VPN требует сертификат NetworkExtension. Переключи «Режим → Proxy» в Настройках или установи VPN-сборку.")
            #endif
        } else {
            await startLocalProxy()
        }
    }

    func disconnect() async {
        isTransitioning = true
        if mode == .vpn {
            #if HAS_PACKET_TUNNEL
            vpnManager?.connection.stopVPNTunnel()
            try? await Task.sleep(nanoseconds: 250_000_000)
            isConnected = false
            isTransitioning = false
            #else
            isConnected = false
            isTransitioning = false
            #endif
        } else {
            ByeDPIBridge.stop(force: false)
            keepalive.stop()
            isKeepaliveRunning = false
            try? await Task.sleep(nanoseconds: 150_000_000)
            isConnected = false
            isTransitioning = false
        }
    }

    private func startLocalProxy() async {
        let args = CommandLineParser.buildArgs(
            listenIP: listenIP,
            port: port,
            strategy: commandLineArgs,
            ipv6: ipv6Enabled,
            filterMode: filterMode,
            enabledDomains: enabledDomains,
            sanitizeDarwinFlags: iOSCompatFallback,
            isTunnelMode: false
        )

        var errorText: String? = nil
        ByeDPIBridge.start(args: args) { err in
            errorText = err
        }

        try? await Task.sleep(nanoseconds: 220_000_000)
        if let err = errorText {
            ByeDPIBridge.stop(force: true)
            try? await Task.sleep(nanoseconds: 120_000_000)
            // Retry with Darwin sanitized flags
            let safeArgs = CommandLineParser.buildArgs(
                listenIP: listenIP,
                port: port,
                strategy: commandLineArgs,
                ipv6: ipv6Enabled,
                filterMode: filterMode,
                enabledDomains: enabledDomains,
                sanitizeDarwinFlags: true,
                isTunnelMode: false
            )
            var retryErr: String? = nil
            ByeDPIBridge.start(args: safeArgs) { e in retryErr = e }
            try? await Task.sleep(nanoseconds: 200_000_000)
            if let retryErr {
                isConnected = false
                isTransitioning = false
                showBanner("Ошибка запуска ByeDPI: \(retryErr) (\(err))")
                return
            }
        }

        if autoStartBackground {
            keepalive.start()
            isKeepaliveRunning = keepalive.isActive
        }

        isConnected = true
        isTransitioning = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    #if HAS_PACKET_TUNNEL
    private func refreshVPNManager() async {
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            let manager = managers.first ?? NETunnelProviderManager()
            self.vpnManager = manager
            observeVPNStatus(manager)
            syncVPNState(manager.connection.status)
        } catch {
            // Ignored on first launch before saving config
        }
    }

    private func observeVPNStatus(_ manager: NETunnelProviderManager) {
        if let observer = statusObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: manager.connection,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.syncVPNState(manager.connection.status)
            }
        }
    }

    private func syncVPNState(_ status: NEVPNStatus) {
        switch status {
        case .connected:
            isConnected = true
            isTransitioning = false
        case .connecting, .reasserting:
            isTransitioning = true
        case .disconnecting:
            isTransitioning = true
        case .disconnected, .invalid:
            isConnected = false
            isTransitioning = false
        @unknown default:
            isConnected = false
            isTransitioning = false
        }
    }

    private func startVPNTunnel() async {
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            let manager = managers.first ?? NETunnelProviderManager()

            let proto = NETunnelProviderProtocol()
            proto.providerBundleIdentifier = (Bundle.main.bundleIdentifier ?? "dev.byebyedpi.vpn") + ".tunnel"
            proto.serverAddress = "ByeByeDPI Local"
            proto.providerConfiguration = [
                "listenIP": listenIP,
                "port": port,
                "strategy": commandLineArgs
            ]

            manager.protocolConfiguration = proto
            manager.localizedDescription = "ByeByeDPI"
            manager.isEnabled = true
            manager.isOnDemandEnabled = autoStartBackground
            if autoStartBackground {
                let rule = NEOnDemandRuleConnect()
                rule.interfaceTypeMatch = .any
                manager.onDemandRules = [rule]
            } else {
                manager.onDemandRules = []
            }

            try await manager.saveToPreferences()
            try await manager.loadFromPreferences()

            self.vpnManager = manager
            observeVPNStatus(manager)

            try manager.connection.startVPNTunnel()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            isConnected = false
            isTransitioning = false
            showBanner("Не удалось запустить VPN-туннель: \(error.localizedDescription)")
        }
    }
    #endif

    // MARK: - Strategy Tester (Real SOCKS5 Testing via ByeDPI C Core)

    func toggleTesting() {
        if isTesting {
            stopTesting()
        } else {
            startTesting()
        }
    }

    func stopTesting() {
        testerTask?.cancel()
        testerTask = nil
        ByeDPIBridge.stop(force: true)
        isTesting = false
    }

    func startTesting() {
        guard !isTesting else { return }
        if isConnected {
            Task {
                await disconnect()
                launchTesterTask()
            }
        } else {
            launchTesterTask()
        }
    }

    private func launchTesterTask() {
        let candidates = testCandidateStrategies
        let domainsToTest = enabledDomains.isEmpty
            ? ["youtube.com", "youtu.be", "googlevideo.com"]
            : enabledDomains

        testResults = []
        testCurrentIndex = 0
        testTotalCount = candidates.count
        testProgress = 0
        isTesting = true

        let testPort = port == 1080 ? 11080 : (port + 1)
        let reqPerDomain = max(1, testRequestsPerDomain)
        let timeoutSec = TimeInterval(max(2, testTimeoutSec))
        let delayNs = UInt64(max(0, testDelaySec)) * 350_000_000
        let maxParallel = max(1, min(32, testMaxParallel))
        let compatFallback = iOSCompatFallback

        testerTask = Task {
            for (idx, strat) in candidates.enumerated() {
                if Task.isCancelled { break }
                testCurrentIndex = idx + 1
                testProgress = Double(idx) / Double(max(1, candidates.count))

                ByeDPIBridge.stop(force: true)
                try? await Task.sleep(nanoseconds: 140_000_000)

                let args = CommandLineParser.buildArgs(
                    listenIP: "127.0.0.1",
                    port: testPort,
                    strategy: strat,
                    ipv6: false,
                    filterMode: .none,
                    enabledDomains: [],
                    sanitizeDarwinFlags: compatFallback,
                    isTunnelMode: false
                )

                var startErr: String? = nil
                ByeDPIBridge.start(args: args) { err in startErr = err }
                try? await Task.sleep(nanoseconds: 180_000_000)

                if let err = startErr {
                    testResults.append(
                        StrategyTestItem(
                            index: idx + 1,
                            strategy: strat,
                            successCount: 0,
                            totalCount: domainsToTest.count * reqPerDomain,
                            avgLatencyMs: 0,
                            errorNote: err
                        )
                    )
                    continue
                }

                let outcome = await Self.probeDomains(
                    domains: domainsToTest,
                    requestsPerDomain: reqPerDomain,
                    proxyPort: testPort,
                    timeout: timeoutSec,
                    maxConcurrent: maxParallel
                )

                testResults.append(
                    StrategyTestItem(
                        index: idx + 1,
                        strategy: strat,
                        successCount: outcome.success,
                        totalCount: outcome.total,
                        avgLatencyMs: outcome.avgMs,
                        errorNote: nil
                    )
                )
                testResults.sort { lhs, rhs in
                    if lhs.successCount != rhs.successCount {
                        return lhs.successCount > rhs.successCount
                    }
                    return lhs.avgLatencyMs < rhs.avgLatencyMs
                }

                if delayNs > 0 {
                    try? await Task.sleep(nanoseconds: delayNs)
                }
            }

            ByeDPIBridge.stop(force: true)
            testProgress = 1.0
            isTesting = false
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    private static func probeDomains(
        domains: [String],
        requestsPerDomain: Int,
        proxyPort: Int,
        timeout: TimeInterval,
        maxConcurrent: Int
    ) async -> (success: Int, total: Int, avgMs: Int) {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.httpMaximumConnectionsPerHost = 2
        config.connectionProxyDictionary = [
            "SOCKSEnable": 1,
            kCFStreamPropertySOCKSProxyHost as String: "127.0.0.1",
            kCFStreamPropertySOCKSProxyPort as String: proxyPort,
            kCFStreamPropertySOCKSVersion as String: kCFStreamSocketSOCKSVersion5
        ]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        var targets: [String] = []
        for domain in domains {
            for _ in 0..<requestsPerDomain {
                targets.append(domain)
            }
        }

        var successCount = 0
        var totalLatencyMs = 0

        await withTaskGroup(of: (Bool, Int).self) { group in
            var nextIndex = 0
            let initial = min(maxConcurrent, targets.count)
            for _ in 0..<initial {
                let dom = targets[nextIndex]
                nextIndex += 1
                group.addTask {
                    await singleProbe(domain: dom, session: session)
                }
            }
            while let (ok, ms) = await group.next() {
                if ok {
                    successCount += 1
                    totalLatencyMs += ms
                }
                if nextIndex < targets.count && !Task.isCancelled {
                    let dom = targets[nextIndex]
                    nextIndex += 1
                    group.addTask {
                        await singleProbe(domain: dom, session: session)
                    }
                }
            }
        }

        let avg = successCount > 0 ? totalLatencyMs / successCount : 0
        return (successCount, targets.count, avg)
    }

    private static func singleProbe(domain: String, session: URLSession) async -> (Bool, Int) {
        let cleaned = domain
            .replacingOccurrences(of: "https://", with: "")
            .replacingOccurrences(of: "http://", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: "https://\(cleaned)/") else { return (false, 0) }

        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)", forHTTPHeaderField: "User-Agent")

        let start = DispatchTime.now().uptimeNanoseconds
        do {
            let (_, response) = try await session.data(for: request)
            let elapsedMs = Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
            if let http = response as? HTTPURLResponse {
                let hasContentLength = http.value(forHTTPHeaderField: "Content-Length") != nil
                let ok = (200...499).contains(http.statusCode) || hasContentLength
                return (ok, elapsedMs)
            }
            return (false, 0)
        } catch {
            return (false, 0)
        }
    }

    // MARK: - Persistence & Import/Export

    func applyStrategy(_ strategy: String) {
        useCommandLine = true
        commandLineArgs = strategy.trimmingCharacters(in: .whitespacesAndNewlines)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        showBanner("Стратегия применена")
    }

    func resetToDefaults() {
        language = .auto
        theme = .system
        mode = hasPacketTunnelCapability ? .vpn : .proxy
        dnsProvider = .cloudflare
        customDNS = "1.1.1.1"
        ipv6Enabled = false
        filterMode = .none
        autoStartBackground = false
        autoConnectOnLaunch = false
        useCommandLine = true
        commandLineArgs = DefaultPresets.strategies[0]
        listenIP = "127.0.0.1"
        port = 1080
        blockQUIC = true
        iOSCompatFallback = true
        domainLists = DefaultPresets.domainLists
        testDelaySec = 1
        testRequestsPerDomain = 1
        testMaxParallel = 20
        testTimeoutSec = 5
        testFakeSNI = "google.com"
        useCustomTestStrategies = false
        customTestStrategiesText = DefaultPresets.strategies.joined(separator: "\n")
        showBanner("Настройки сброшены")
    }

    func makeExportData() -> ExportableSettings {
        ExportableSettings(
            language: language,
            theme: theme,
            mode: mode,
            dnsProvider: dnsProvider,
            customDNS: customDNS,
            ipv6Enabled: ipv6Enabled,
            filterMode: filterMode,
            autoStartBackground: autoStartBackground,
            autoConnectOnLaunch: autoConnectOnLaunch,
            useCommandLine: useCommandLine,
            commandLineArgs: commandLineArgs,
            listenIP: listenIP,
            port: port,
            blockQUIC: blockQUIC,
            iOSCompatFallback: iOSCompatFallback,
            domainLists: domainLists,
            testDelaySec: testDelaySec,
            testRequestsPerDomain: testRequestsPerDomain,
            testMaxParallel: testMaxParallel,
            testTimeoutSec: testTimeoutSec,
            testFakeSNI: testFakeSNI,
            useCustomTestStrategies: useCustomTestStrategies,
            customTestStrategiesText: customTestStrategiesText
        )
    }

    func importSettings(_ s: ExportableSettings) {
        language = s.language
        theme = s.theme
        mode = s.mode
        dnsProvider = s.dnsProvider
        customDNS = s.customDNS
        ipv6Enabled = s.ipv6Enabled
        filterMode = s.filterMode
        autoStartBackground = s.autoStartBackground
        autoConnectOnLaunch = s.autoConnectOnLaunch
        useCommandLine = s.useCommandLine
        commandLineArgs = s.commandLineArgs
        listenIP = s.listenIP
        port = s.port
        blockQUIC = s.blockQUIC
        iOSCompatFallback = s.iOSCompatFallback
        domainLists = s.domainLists
        testDelaySec = s.testDelaySec
        testRequestsPerDomain = s.testRequestsPerDomain
        testMaxParallel = s.testMaxParallel
        testTimeoutSec = s.testTimeoutSec
        testFakeSNI = s.testFakeSNI
        useCustomTestStrategies = s.useCustomTestStrategies
        customTestStrategiesText = s.customTestStrategiesText
        showBanner("Настройки импортированы")
    }

    func showBanner(_ message: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            bannerNotice = message
        }
        Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            if bannerNotice == message {
                withAnimation(.easeInOut(duration: 0.2)) {
                    bannerNotice = nil
                }
            }
        }
    }

    private func persist() {
        guard didBootstrap else { return }
        if let data = try? JSONEncoder().encode(makeExportData()) {
            UserDefaults.standard.set(data, forKey: "bbdpi.settings.v1")
        }
        syncToAppGroup()
    }

    private func loadPersisted() {
        guard let data = UserDefaults.standard.data(forKey: "bbdpi.settings.v1"),
              let saved = try? JSONDecoder().decode(ExportableSettings.self, from: data) else {
            return
        }
        language = saved.language
        theme = saved.theme
        mode = saved.mode
        dnsProvider = saved.dnsProvider
        customDNS = saved.customDNS
        ipv6Enabled = saved.ipv6Enabled
        filterMode = saved.filterMode
        autoStartBackground = saved.autoStartBackground
        autoConnectOnLaunch = saved.autoConnectOnLaunch
        useCommandLine = saved.useCommandLine
        commandLineArgs = saved.commandLineArgs
        listenIP = saved.listenIP
        port = saved.port
        blockQUIC = saved.blockQUIC
        iOSCompatFallback = saved.iOSCompatFallback
        domainLists = saved.domainLists
        testDelaySec = saved.testDelaySec
        testRequestsPerDomain = saved.testRequestsPerDomain
        testMaxParallel = saved.testMaxParallel
        testTimeoutSec = saved.testTimeoutSec
        testFakeSNI = saved.testFakeSNI
        useCustomTestStrategies = saved.useCustomTestStrategies
        customTestStrategiesText = saved.customTestStrategiesText
    }

    private func syncToAppGroup() {
        guard let shared = UserDefaults(suiteName: Self.appGroupID) else { return }
        shared.set(listenIP, forKey: "bbdpi.listenIP")
        shared.set(port, forKey: "bbdpi.port")
        shared.set(commandLineArgs, forKey: "bbdpi.strategy")
        shared.set(dnsProvider.primaryIP ?? customDNS, forKey: "bbdpi.dnsIP")
        shared.set(dnsProvider == .system, forKey: "bbdpi.dnsSystem")
        shared.set(ipv6Enabled, forKey: "bbdpi.ipv6")
        shared.set(blockQUIC, forKey: "bbdpi.blockQUIC")
        shared.set(iOSCompatFallback, forKey: "bbdpi.compatFallback")
        shared.set(filterMode.rawValue, forKey: "bbdpi.filterMode")
        shared.set(enabledDomains, forKey: "bbdpi.enabledDomains")
    }
}

// MARK: - Navigation & Root Container

private enum AppRoute: Hashable {
    case editor
    case settings
    case tester
    case testerSettings
    case domainLists
    case standardEditor
}

private struct RootContainerView: View {
    @EnvironmentObject private var store: AppStore
    @State private var path: [AppRoute] = []
    @State private var showExporter = false
    @State private var showImporter = false

    var body: some View {
        ZStack(alignment: .bottom) {
            NavigationStack(path: $path) {
                HomeScreen(
                    path: $path,
                    onExport: { showExporter = true },
                    onImport: { showImporter = true }
                )
                .navigationDestination(for: AppRoute.self) { route in
                    switch route {
                    case .editor:
                        CommandLineEditorScreen()
                    case .settings:
                        SettingsScreen(path: $path)
                    case .tester:
                        StrategyTesterScreen(path: $path)
                    case .testerSettings:
                        TesterSettingsScreen(path: $path)
                    case .domainLists:
                        DomainListsScreen()
                    case .standardEditor:
                        StandardEditorScreen()
                    }
                }
            }
            .tint(BBDTheme.textPrimary)

            if let notice = store.bannerNotice {
                Text(notice)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(BBDTheme.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(BBDTheme.surfaceHi)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(BBDTheme.accent.opacity(0.35), lineWidth: 0.75)
                            )
                    )
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .fileExporter(
            isPresented: $showExporter,
            document: SettingsDocument(settings: store.makeExportData()),
            contentType: .json,
            defaultFilename: "byebyedpi-settings"
        ) { result in
            if case .success = result {
                store.showBanner("Настройки экспортированы")
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json]
        ) { result in
            if case .success(let url) = result {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url),
                   let decoded = try? JSONDecoder().decode(ExportableSettings.self, from: data) {
                    store.importSettings(decoded)
                } else {
                    store.showBanner("Неверный формат JSON")
                }
            }
        }
    }
}

private struct SettingsDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var settings: ExportableSettings

    init(settings: ExportableSettings) {
        self.settings = settings
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        settings = try JSONDecoder().decode(ExportableSettings.self, from: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(settings)
        return FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - Screenshot 1: Main Home Screen

private struct HomeScreen: View {
    @EnvironmentObject private var store: AppStore
    @Binding var path: [AppRoute]
    let onExport: () -> Void
    let onImport: () -> Void

    @State private var showStrategyPicker = false

    var body: some View {
        ZStack {
            BBDTheme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                // Top Bar adapted cleanly below iPhone 15 Dynamic Island
                HStack {
                    Text("ByeByeDPI")
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(BBDTheme.textPrimary)

                    Spacer()

                    Menu {
                        Button {
                            UIPasteboard.general.string = "\(store.listenIP):\(store.port)"
                            store.showBanner("Адрес \(store.listenIP):\(store.port) скопирован")
                        } label: {
                            Label("Копировать прокси", systemImage: "doc.on.doc")
                        }

                        Button {
                            showStrategyPicker = true
                        } label: {
                            Label("Выбрать стратегию (13)", systemImage: "list.bullet")
                        }

                        Divider()

                        Button {
                            onImport()
                        } label: {
                            Label("Импорт настроек", systemImage: "square.and.arrow.down")
                        }

                        Button {
                            onExport()
                        } label: {
                            Label("Экспорт настроек", systemImage: "square.and.arrow.up")
                        }

                        Divider()

                        Button(role: .destructive) {
                            store.resetToDefaults()
                        } label: {
                            Label("Сбросить настройки", systemImage: "arrow.counterclockwise")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .rotationEffect(.degrees(90))
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(BBDTheme.textPrimary)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 12)

                Spacer()

                // Power Button Circle
                VStack(spacing: 14) {
                    Button {
                        Task { await store.toggleConnection() }
                    } label: {
                        ZStack {
                            if store.isConnected {
                                Circle()
                                    .stroke(BBDTheme.accent.opacity(0.28), lineWidth: 10)
                                    .frame(width: 152, height: 152)
                            }

                            Circle()
                                .fill(store.isConnected ? BBDTheme.accent : BBDTheme.accent.opacity(0.92))
                                .frame(width: 138, height: 138)
                                .shadow(
                                    color: store.isConnected ? BBDTheme.accent.opacity(0.30) : .clear,
                                    radius: 22
                                )

                            if store.isTransitioning {
                                ProgressView()
                                    .tint(BBDTheme.bg)
                                    .scaleEffect(1.3)
                            } else {
                                Image(systemName: "power")
                                    .font(.system(size: 52, weight: .regular))
                                    .foregroundStyle(BBDTheme.bg)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .animation(.spring(response: 0.32, dampingFraction: 0.8), value: store.isConnected)

                    Text(store.statusHeadline)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(store.isConnected ? BBDTheme.accent : BBDTheme.textSecondary)
                        .padding(.top, 6)

                    Text("\(store.listenIP):\(store.port)")
                        .font(.system(size: 14, weight: .regular))
                        .monospacedDigit()
                        .foregroundStyle(BBDTheme.textSecondary)

                    // Strategy Pill directly under IP:Port
                    Button {
                        showStrategyPicker = true
                    } label: {
                        Text(store.commandLineArgs)
                            .font(.system(size: 13, weight: .regular, design: .monospaced))
                            .foregroundStyle(BBDTheme.textPrimary.opacity(0.92))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .frame(maxWidth: 276)
                            .background(
                                Capsule()
                                    .fill(BBDTheme.surface)
                            )
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)

                    if store.mode == .proxy && store.isConnected && store.isKeepaliveRunning {
                        Text("Фоновый режим активен (Proxy)")
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(BBDTheme.accent.opacity(0.85))
                    }
                }

                Spacer()

                // 2x2 Material You Grid
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 14),
                        GridItem(.flexible(), spacing: 14)
                    ],
                    spacing: 14
                ) {
                    HomeTileButton(icon: "slider.horizontal.3", title: "Редактор") {
                        path.append(store.useCommandLine ? .editor : .standardEditor)
                    }
                    HomeTileButton(icon: "gearshape.fill", title: "Настройки") {
                        path.append(.settings)
                    }
                    HomeTileButton(icon: "speedometer", title: "Подбор") {
                        path.append(.tester)
                    }
                    HomeTileButton(icon: "line.3.horizontal.decrease", title: "Списки") {
                        path.append(.domainLists)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 22)
            }
        }
        .navigationBarHidden(true)
        .sheet(isPresented: $showStrategyPicker) {
            StrategyQuickPickerSheet()
                .environmentObject(store)
        }
    }
}

private struct HomeTileButton: View {
    let icon: String
    let title: String
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            VStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(BBDTheme.accent)

                Text(title)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(BBDTheme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 108)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(BBDTheme.bgElevated)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct StrategyQuickPickerSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                BBDTheme.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(Array(DefaultPresets.strategies.enumerated()), id: \.offset) { idx, strat in
                            let isSelected = store.commandLineArgs == strat
                            Button {
                                store.applyStrategy(strat)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text("Стратегия #\(idx + 1)")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(isSelected ? BBDTheme.accent : BBDTheme.textPrimary)
                                        Spacer()
                                        if isSelected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(BBDTheme.accent)
                                        }
                                    }
                                    Text(strat)
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundStyle(BBDTheme.textSecondary)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(BBDTheme.surface)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .strokeBorder(isSelected ? BBDTheme.accent.opacity(0.6) : .clear, lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Выбор стратегии")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                        .foregroundStyle(BBDTheme.accent)
                }
            }
        }
    }
}

// MARK: - Screenshot 2 & 10: Command-Line Editor

private struct CommandLineEditorScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var draftArgs: String = ""

    var body: some View {
        ZStack {
            BBDTheme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                BBDNavHeader(title: "Настройки", onBack: {
                    store.commandLineArgs = draftArgs.trimmingCharacters(in: .whitespacesAndNewlines)
                    dismiss()
                }) {
                    Menu {
                        Button("Восстановить стратегию #1") {
                            draftArgs = DefaultPresets.strategies[0]
                            store.commandLineArgs = draftArgs
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .rotationEffect(.degrees(90))
                            .foregroundStyle(BBDTheme.textPrimary)
                            .frame(width: 34, height: 34)
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Аргументы командной строки")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(BBDTheme.textPrimary)

                        TextEditor(text: $draftArgs)
                            .font(.system(size: 14, design: .monospaced))
                            .foregroundStyle(BBDTheme.textSecondary)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 110)
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(BBDTheme.bgElevated)
                            )
                            .onChange(of: draftArgs) { newValue in
                                store.commandLineArgs = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                            }

                        HStack(spacing: 28) {
                            Button("Очистить") {
                                draftArgs = ""
                                store.commandLineArgs = ""
                            }
                            .font(.system(size: 15))
                            .foregroundStyle(BBDTheme.textSecondary)

                            Button("Вставить") {
                                if let pasted = UIPasteboard.general.string {
                                    draftArgs = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                                    store.commandLineArgs = draftArgs
                                }
                            }
                            .font(.system(size: 15))
                            .foregroundStyle(BBDTheme.textSecondary)

                            Spacer()

                            Button("Применить") {
                                store.applyStrategy(draftArgs)
                                dismiss()
                            }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(BBDTheme.accent)
                        }
                        .padding(.top, 2)

                        Divider().overlay(BBDTheme.divider).padding(.vertical, 8)

                        Text("Встроенные стратегии (13)")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(BBDTheme.accent)

                        ForEach(Array(DefaultPresets.strategies.enumerated()), id: \.offset) { idx, strat in
                            let selected = draftArgs.trimmingCharacters(in: .whitespacesAndNewlines) == strat
                            Button {
                                draftArgs = strat
                                store.applyStrategy(strat)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("#\(idx + 1)")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(selected ? BBDTheme.accent : BBDTheme.textPrimary)
                                        Spacer()
                                        if selected {
                                            Text("Активна")
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(BBDTheme.accent)
                                        }
                                    }
                                    Text(strat)
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundStyle(BBDTheme.textSecondary)
                                        .lineLimit(3)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(selected ? BBDTheme.surfaceHi : BBDTheme.bgElevated)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(selected ? BBDTheme.accent.opacity(0.5) : .clear, lineWidth: 1)
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 28)
                }
            }
        }
        .navigationBarHidden(true)
        .onAppear {
            draftArgs = store.commandLineArgs
        }
    }
}

// MARK: - Standard GUI Editor (when CLI mode is toggled OFF)

private struct StandardEditorScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            BBDTheme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                BBDNavHeader(title: "Стандартный редактор", onBack: { dismiss() })

                ScrollView {
                    VStack(spacing: 16) {
                        StdField(title: "OOB позиция (-o)", text: $store.stdOobPos)
                        StdField(title: "Split позиция (-s)", text: $store.stdSplitPos)
                        StdField(title: "Disorder позиция (-d)", text: $store.stdDisorderPos)
                        StdField(title: "TLS Record (-r)", text: $store.stdTlsRecPos)
                        StdField(title: "Fake TTL (-t)", text: $store.stdFakeTTL)
                        StdField(title: "Fake SNI (-n)", text: $store.stdFakeSNI)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Сгенерированная команда")
                                .font(.system(size: 12))
                                .foregroundStyle(BBDTheme.accent)
                            Text(store.commandLineArgs)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(BBDTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 12).fill(BBDTheme.surface))
                    }
                    .padding(18)
                }
            }
        }
        .navigationBarHidden(true)
    }
}

private struct StdField: View {
    let title: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(BBDTheme.textSecondary)
            TextField("", text: $text)
                .font(.system(size: 15, design: .monospaced))
                .foregroundStyle(BBDTheme.textPrimary)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(BBDTheme.surface))
        }
    }
}

// MARK: - Screenshots 3–9 & 11: Settings Screen

private enum ActiveSettingsDialog: Identifiable {
    case language
    case theme
    case mode
    case dns
    case customDNS
    case filter
    case listenIP
    case port

    var id: Int { hashValue }
}

private struct SettingsScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Binding var path: [AppRoute]

    @State private var dialog: ActiveSettingsDialog? = nil
    @State private var textInput: String = ""

    var body: some View {
        ZStack {
            BBDTheme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                BBDNavHeader(title: "Настройки", onBack: { dismiss() }) {
                    Menu {
                        Button("Сбросить по умолчанию", role: .destructive) {
                            store.resetToDefaults()
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .rotationEffect(.degrees(90))
                            .foregroundStyle(BBDTheme.textPrimary)
                            .frame(width: 34, height: 34)
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHeader("Общие")

                        SettingsRow(icon: "globe", title: "Язык", subtitle: store.language.rawValue) {
                            dialog = .language
                        }
                        SettingsRow(icon: "paintpalette.fill", title: "Тема", subtitle: store.theme.rawValue) {
                            dialog = .theme
                        }
                        SettingsRow(icon: "key.fill", title: "Режим", subtitle: store.mode.rawValue) {
                            dialog = .mode
                        }
                        SettingsRow(
                            icon: "server.rack",
                            title: "DNS",
                            subtitle: store.dnsProvider == .custom ? store.customDNS : store.dnsProvider.subtitle
                        ) {
                            dialog = .dns
                        }
                        SettingsToggleRow(icon: "point.3.connected.trianglepath.dotted", title: "IPv6", isOn: $store.ipv6Enabled)
                        SettingsRow(
                            icon: "line.3.horizontal.decrease",
                            title: "Фильтр приложений",
                            subtitle: store.filterMode == .none ? "Нет (доменный фильтр iOS: \(store.enabledDomains.count) доменов)" : "\(store.filterMode.rawValue) (\(store.enabledDomains.count) доменов)"
                        ) {
                            dialog = .filter
                        }

                        Divider().overlay(BBDTheme.divider).padding(.vertical, 8)
                        SectionHeader("Автоматизация")

                        SettingsToggleRow(
                            icon: "power",
                            title: store.mode == .vpn
                                ? "Автозапуск VPN (On-Demand)"
                                : "Фоновая работа (iOS Keepalive)",
                            isOn: $store.autoStartBackground
                        )
                        SettingsToggleRow(
                            icon: "arrow.triangle.2.circlepath",
                            title: "Автоматическое подключение при открытии ByeByeDPI",
                            isOn: $store.autoConnectOnLaunch
                        )

                        Divider().overlay(BBDTheme.divider).padding(.vertical, 8)
                        SectionHeader("ByeDPI")

                        SettingsToggleRow(
                            icon: "terminal.fill",
                            title: "Использовать командную строку",
                            isOn: $store.useCommandLine
                        )
                        SettingsRow(
                            icon: "slider.horizontal.3",
                            title: "Стандартный редактор",
                            subtitle: nil,
                            disabled: store.useCommandLine
                        ) {
                            path.append(.standardEditor)
                        }
                        SettingsRow(
                            icon: "chevron.left.forwardslash.chevron.right",
                            title: "Редактор командной строки",
                            subtitle: nil,
                            disabled: !store.useCommandLine
                        ) {
                            path.append(.editor)
                        }
                        SettingsRow(
                            icon: "speedometer",
                            title: "Подбор стратегий",
                            subtitle: "Тестирование работы подготовленных аргументов командной строки"
                        ) {
                            path.append(.tester)
                        }

                        Divider().overlay(BBDTheme.divider).padding(.vertical, 8)
                        SectionHeader("Прокси")

                        SettingsRow(icon: "laptopcomputer", title: "Прослушиваемый IP", subtitle: store.listenIP) {
                            textInput = store.listenIP
                            dialog = .listenIP
                        }
                        SettingsRow(icon: "clock", title: "Порт", subtitle: "\(store.port)") {
                            textInput = "\(store.port)"
                            dialog = .port
                        }
                        SettingsToggleRow(
                            icon: "bolt.slash.fill",
                            title: "Блокировать QUIC (UDP 443)",
                            subtitle: "Заставляет YouTube и Safari на iOS переходить на TCP-стратегию",
                            isOn: $store.blockQUIC
                        )

                        Divider().overlay(BBDTheme.divider).padding(.vertical, 8)
                        SectionHeader("Адаптация iOS")

                        SettingsToggleRow(
                            icon: "iphone.gen3",
                            title: "Совместимость сокетов Darwin",
                            subtitle: "Автоматически убирает Linux-флаги (-Y/-S/-F) при ошибке запуска",
                            isOn: $store.iOSCompatFallback
                        )
                        SettingsRow(
                            icon: "folder.fill",
                            title: "Списки доменов",
                            subtitle: "Выбрано доменов: \(store.enabledDomains.count)"
                        ) {
                            path.append(.domainLists)
                        }

                        Divider().overlay(BBDTheme.divider).padding(.vertical, 8)
                        SectionHeader("О программе")

                        if let ghURL = URL(string: "https://github.com/hufrea/byedpi") {
                            Link(destination: ghURL) {
                                SettingsRowContent(icon: "chevron.left.forwardslash.chevron.right", title: "Исходный код (ByeDPI)", subtitle: "github.com/hufrea/byedpi")
                            }
                        }
                        SettingsRowContent(icon: "info.circle", title: "ByeByeDPI (iOS)", subtitle: "1.8.2-ios")
                        SettingsRowContent(icon: "info.circle", title: "ByeDPI", subtitle: "0.17.3 (SwByeDPI)")
                        SettingsRowContent(
                            icon: "shield.lefthalf.filled",
                            title: "Режим сборки",
                            subtitle: store.hasPacketTunnelCapability ? "VPN + Proxy (NetworkExtension)" : "Local Proxy + Audio Keepalive (Free Apple ID)"
                        )
                    }
                    .padding(.bottom, 32)
                }
            }

            if let activeDialog = dialog {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
                    .onTapGesture { dialog = nil }

                dialogOverlay(for: activeDialog)
                    .transition(.scale(scale: 0.94).combined(with: .opacity))
            }
        }
        .navigationBarHidden(true)
        .animation(.easeInOut(duration: 0.18), value: dialog != nil)
    }

    @ViewBuilder
    private func dialogOverlay(for item: ActiveSettingsDialog) -> some View {
        switch item {
        case .language:
            RadioDialogCard(
                title: "Язык",
                options: AppLanguage.allCases,
                selected: store.language,
                label: { $0.rawValue },
                onSelect: { store.language = $0; dialog = nil },
                onCancel: { dialog = nil }
            )
        case .theme:
            RadioDialogCard(
                title: "Тема",
                options: AppColorTheme.allCases,
                selected: store.theme,
                label: { $0.rawValue },
                onSelect: { store.theme = $0; dialog = nil },
                onCancel: { dialog = nil }
            )
        case .mode:
            RadioDialogCard(
                title: "Режим",
                options: EngineMode.allCases,
                selected: store.mode,
                label: {
                    if $0 == .vpn && !store.hasPacketTunnelCapability {
                        return "VPN (нужна VPN-сборка / платный сертификат)"
                    }
                    return $0.rawValue
                },
                onSelect: { selected in
                    store.mode = selected
                    dialog = nil
                },
                onCancel: { dialog = nil }
            )
        case .dns:
            RadioDialogCard(
                title: "DNS",
                options: DNSProvider.allCases,
                selected: store.dnsProvider,
                label: { $0.rawValue },
                onSelect: { provider in
                    store.dnsProvider = provider
                    if provider == .custom {
                        textInput = store.customDNS
                        dialog = .customDNS
                    } else {
                        dialog = nil
                    }
                },
                onCancel: { dialog = nil }
            )
        case .filter:
            RadioDialogCard(
                title: "Фильтр приложений",
                subtitle: "На iOS применяется к доменам из раздела «Списки»",
                options: FilterMode.allCases,
                selected: store.filterMode,
                label: { $0.rawValue },
                onSelect: { store.filterMode = $0; dialog = nil },
                onCancel: { dialog = nil }
            )
        case .customDNS:
            TextInputDialogCard(
                title: "Свой DNS",
                placeholder: "1.1.1.1",
                text: $textInput,
                keyboard: .numbersAndPunctuation,
                onSave: {
                    let trimmed = textInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { store.customDNS = trimmed }
                    dialog = nil
                },
                onCancel: { dialog = nil }
            )
        case .listenIP:
            TextInputDialogCard(
                title: "Прослушиваемый IP",
                placeholder: "127.0.0.1",
                text: $textInput,
                keyboard: .numbersAndPunctuation,
                onSave: {
                    let trimmed = textInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { store.listenIP = trimmed }
                    dialog = nil
                },
                onCancel: { dialog = nil }
            )
        case .port:
            TextInputDialogCard(
                title: "Порт",
                placeholder: "1080",
                text: $textInput,
                keyboard: .numberPad,
                onSave: {
                    if let p = Int(textInput.trimmingCharacters(in: .whitespacesAndNewlines)), (1...65535).contains(p) {
                        store.port = p
                    }
                    dialog = nil
                },
                onCancel: { dialog = nil }
            )
        }
    }
}

// MARK: - Material You Dialog Cards (matching Screenshots 6-9, 11)

private struct RadioDialogCard<T: Identifiable & Equatable>: View {
    let title: String
    var subtitle: String? = nil
    let options: [T]
    let selected: T
    let label: (T) -> String
    let onSelect: (T) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(BBDTheme.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(BBDTheme.textSecondary)
                }
            }

            VStack(alignment: .leading, spacing: 18) {
                ForEach(options) { option in
                    let isSelected = option == selected
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        onSelect(option)
                    } label: {
                        HStack(spacing: 16) {
                            ZStack {
                                Circle()
                                    .stroke(isSelected ? BBDTheme.accent : BBDTheme.textSecondary, lineWidth: 2)
                                    .frame(width: 20, height: 20)
                                if isSelected {
                                    Circle()
                                        .fill(BBDTheme.accent)
                                        .frame(width: 10, height: 10)
                                }
                            }
                            Text(label(option))
                                .font(.system(size: 16))
                                .foregroundStyle(BBDTheme.textPrimary)
                                .multilineTextAlignment(.leading)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack {
                Spacer()
                Button("Отмена") { onCancel() }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(BBDTheme.accent)
            }
        }
        .padding(24)
        .frame(maxWidth: 330)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(BBDTheme.dialog)
        )
        .padding(.horizontal, 24)
    }
}

private struct TextInputDialogCard: View {
    let title: String
    let placeholder: String
    @Binding var text: String
    let keyboard: UIKeyboardType
    let onSave: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(BBDTheme.textPrimary)

            TextField(placeholder, text: $text)
                .keyboardType(keyboard)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .font(.system(size: 16, design: .monospaced))
                .foregroundStyle(BBDTheme.textPrimary)
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(BBDTheme.bg)
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(BBDTheme.accent.opacity(0.45), lineWidth: 1))
                )

            HStack(spacing: 20) {
                Spacer()
                Button("Отмена") { onCancel() }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(BBDTheme.textSecondary)
                Button("ОК") { onSave() }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(BBDTheme.accent)
            }
        }
        .padding(24)
        .frame(maxWidth: 330)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(BBDTheme.dialog)
        )
        .padding(.horizontal, 24)
    }
}

// MARK: - Screenshot 12: Strategy Tester Screen

private struct StrategyTesterScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Binding var path: [AppRoute]

    var body: some View {
        ZStack {
            BBDTheme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                BBDNavHeader(title: "Подбор стратегий", onBack: {
                    if store.isTesting { store.stopTesting() }
                    dismiss()
                }) {
                    HStack(spacing: 14) {
                        Button {
                            let summary = store.testResults.map {
                                "[\($0.successCount)/\($0.totalCount) · \($0.avgLatencyMs)ms] \($0.strategy)"
                            }.joined(separator: "\n")
                            if !summary.isEmpty {
                                UIPasteboard.general.string = summary
                                store.showBanner("Результаты скопированы")
                            }
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 17))
                                .foregroundStyle(BBDTheme.textPrimary)
                        }

                        Button {
                            path.append(.testerSettings)
                        } label: {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(BBDTheme.textPrimary)
                        }
                    }
                }

                // Start / Stop Pill
                Button {
                    store.toggleTesting()
                } label: {
                    Text(store.isTesting ? "ОСТАНОВИТЬ (\(store.testCurrentIndex)/\(store.testTotalCount))" : "НАЧАТЬ ПРОВЕРКУ")
                        .font(.system(size: 14, weight: .medium))
                        .tracking(0.6)
                        .foregroundStyle(BBDTheme.bg)
                        .padding(.horizontal, 24)
                        .frame(height: 44)
                        .background(
                            Capsule()
                                .fill(store.isTesting ? BBDTheme.danger : BBDTheme.accent)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 18)
                .padding(.bottom, 14)

                if store.isTesting {
                    ProgressView(value: store.testProgress)
                        .tint(BBDTheme.accent)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 12)
                }

                if store.testResults.isEmpty && !store.isTesting {
                    Spacer()
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Данный раздел предоставляет возможность протестировать работу приложения с помощью набора заранее подготовленных команд (включая твои 13 стратегий).\nВ процессе тестирования система проверяет доступность выбранных доменов через локальный SOCKS5-прокси ByeDPI, и вы можете наблюдать за ходом выполнения в режиме реального времени.")
                        Text("Активных доменов для проверки: \(max(1, store.enabledDomains.count))\nКандидатов стратегий: \(store.testCandidateStrategies.count)")
                            .foregroundStyle(BBDTheme.accent.opacity(0.85))
                    }
                    .font(.system(size: 14))
                    .foregroundStyle(BBDTheme.textSecondary)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 26)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(store.testResults) { item in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text("Стратегия #\(item.index)")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundStyle(BBDTheme.textPrimary)

                                        Spacer()

                                        Text("\(item.successCount)/\(item.totalCount) (\(item.scorePercent)%)")
                                            .font(.system(size: 12, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(item.successCount > 0 ? BBDTheme.accent : BBDTheme.danger)

                                        if item.avgLatencyMs > 0 {
                                            Text("· \(item.avgLatencyMs)ms")
                                                .font(.system(size: 12))
                                                .monospacedDigit()
                                                .foregroundStyle(BBDTheme.textSecondary)
                                        }
                                    }

                                    Text(item.strategy)
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundStyle(BBDTheme.textSecondary)
                                        .lineLimit(3)

                                    if let err = item.errorNote {
                                        Text(err)
                                            .font(.system(size: 11))
                                            .foregroundStyle(BBDTheme.danger)
                                    }

                                    HStack {
                                        Spacer()
                                        Button("Применить") {
                                            store.applyStrategy(item.strategy)
                                        }
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundStyle(BBDTheme.accent)
                                    }
                                }
                                .padding(14)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(BBDTheme.bgElevated)
                                )
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        .navigationBarHidden(true)
    }
}

// MARK: - Screenshot 13: Tester Settings Screen

private enum TesterFieldDialog: Identifiable {
    case delay, requests, parallel, timeout, sni, customStrategies
    var id: Int { hashValue }
}

private struct TesterSettingsScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Binding var path: [AppRoute]

    @State private var activeField: TesterFieldDialog? = nil
    @State private var textValue: String = ""

    var body: some View {
        ZStack {
            BBDTheme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                BBDNavHeader(title: "Настройки", onBack: { dismiss() })

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        SettingsRow(
                            icon: nil,
                            title: "Ожидание между проверками",
                            subtitle: "\(store.testDelaySec) - Увеличение значения повышает стабильность"
                        ) {
                            textValue = "\(store.testDelaySec)"
                            activeField = .delay
                        }

                        SettingsRow(
                            icon: nil,
                            title: "Количество запросов к домену",
                            subtitle: "\(store.testRequestsPerDomain) - Увеличение значения повышает точность, но может снизить стабильность"
                        ) {
                            textValue = "\(store.testRequestsPerDomain)"
                            activeField = .requests
                        }

                        SettingsRow(
                            icon: nil,
                            title: "Максимум параллельных запросов",
                            subtitle: "\(store.testMaxParallel) - Увеличение значения ускоряет тест, но может снизить стабильность"
                        ) {
                            textValue = "\(store.testMaxParallel)"
                            activeField = .parallel
                        }

                        SettingsRow(
                            icon: nil,
                            title: "Таймаут ответа домена",
                            subtitle: "\(store.testTimeoutSec) - Увеличение значения замедляет тест, но повышает стабильность и точность"
                        ) {
                            textValue = "\(store.testTimeoutSec)"
                            activeField = .timeout
                        }

                        SettingsRow(
                            icon: nil,
                            title: "SNI фейк пакетов",
                            subtitle: store.testFakeSNI
                        ) {
                            textValue = store.testFakeSNI
                            activeField = .sni
                        }

                        SettingsRow(
                            icon: nil,
                            title: "Списки доменов",
                            subtitle: "Управление списками доменов для тестирования"
                        ) {
                            path.append(.domainLists)
                        }

                        SettingsToggleRow(
                            icon: nil,
                            title: "Свой список стратегий",
                            isOn: $store.useCustomTestStrategies
                        )

                        SettingsRow(
                            icon: nil,
                            title: "Список стратегий",
                            subtitle: store.useCustomTestStrategies ? "Редактировать (\(store.testCandidateStrategies.count) строк)" : "Не указано (используются 13 встроенных)",
                            disabled: !store.useCustomTestStrategies
                        ) {
                            textValue = store.customTestStrategiesText
                            activeField = .customStrategies
                        }
                    }
                    .padding(.top, 8)
                }
            }

            if let field = activeField {
                Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { activeField = nil }
                if field == .customStrategies {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Список стратегий (по 1 на строку)")
                            .font(.system(size: 18))
                            .foregroundStyle(BBDTheme.textPrimary)
                        TextEditor(text: $textValue)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(BBDTheme.textPrimary)
                            .scrollContentBackground(.hidden)
                            .frame(height: 240)
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(BBDTheme.bg))
                        HStack {
                            Spacer()
                            Button("Отмена") { activeField = nil }.foregroundStyle(BBDTheme.textSecondary)
                            Button("Сохранить") {
                                store.customTestStrategiesText = textValue
                                activeField = nil
                            }.foregroundStyle(BBDTheme.accent)
                        }
                    }
                    .padding(20)
                    .background(RoundedRectangle(cornerRadius: 22).fill(BBDTheme.dialog))
                    .padding(20)
                } else {
                    TextInputDialogCard(
                        title: fieldTitle(field),
                        placeholder: "",
                        text: $textValue,
                        keyboard: field == .sni ? .URL : .numberPad,
                        onSave: {
                            applyField(field)
                            activeField = nil
                        },
                        onCancel: { activeField = nil }
                    )
                }
            }
        }
        .navigationBarHidden(true)
    }

    private func fieldTitle(_ f: TesterFieldDialog) -> String {
        switch f {
        case .delay: return "Ожидание (сек)"
        case .requests: return "Запросов к домену"
        case .parallel: return "Макс. параллельных"
        case .timeout: return "Таймаут (сек)"
        case .sni: return "SNI фейк пакетов"
        case .customStrategies: return "Список стратегий"
        }
    }

    private func applyField(_ f: TesterFieldDialog) {
        let trimmed = textValue.trimmingCharacters(in: .whitespacesAndNewlines)
        switch f {
        case .delay:
            if let v = Int(trimmed), v >= 0 { store.testDelaySec = v }
        case .requests:
            if let v = Int(trimmed), v >= 1 { store.testRequestsPerDomain = v }
        case .parallel:
            if let v = Int(trimmed), v >= 1 { store.testMaxParallel = v }
        case .timeout:
            if let v = Int(trimmed), v >= 1 { store.testTimeoutSec = v }
        case .sni:
            if !trimmed.isEmpty { store.testFakeSNI = trimmed }
        case .customStrategies:
            break
        }
    }
}

// MARK: - Screenshots 14–16: Domain Lists Screen

private struct DomainListsScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var showAddDialog = false
    @State private var newName = ""
    @State private var newDomains = ""

    var body: some View {
        ZStack {
            BBDTheme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                BBDNavHeader(title: "Настройки", onBack: { dismiss() }) {
                    Button {
                        store.domainLists = DefaultPresets.domainLists
                        store.showBanner("Списки доменов обновлены")
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 17))
                            .foregroundStyle(BBDTheme.textPrimary)
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Button {
                            newName = ""
                            newDomains = ""
                            showAddDialog = true
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Добавить список")
                                    .font(.system(size: 17))
                                    .foregroundStyle(BBDTheme.textPrimary)
                                Text("Создать пользовательский список доменов для тестирования")
                                    .font(.system(size: 13))
                                    .foregroundStyle(BBDTheme.textSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 4)
                        }
                        .buttonStyle(.plain)

                        ForEach($store.domainLists) { $group in
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                group.isEnabled.toggle()
                            } label: {
                                HStack(spacing: 14) {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(group.name)
                                            .font(.system(size: 18, weight: .regular))
                                            .foregroundStyle(BBDTheme.textPrimary)

                                        VStack(alignment: .leading, spacing: 2) {
                                            ForEach(group.domains.prefix(5), id: \.self) { domain in
                                                Text(domain)
                                                    .font(.system(size: 14))
                                                    .foregroundStyle(BBDTheme.textSecondary)
                                                    .multilineTextAlignment(.leading)
                                            }
                                            if group.domains.count > 5 {
                                                Text("...")
                                                    .font(.system(size: 14))
                                                    .foregroundStyle(BBDTheme.textSecondary)
                                            }
                                        }
                                    }

                                    Spacer()

                                    ZStack {
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .fill(group.isEnabled ? BBDTheme.accent : Color.clear)
                                            .frame(width: 20, height: 20)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                    .strokeBorder(group.isEnabled ? BBDTheme.accent : BBDTheme.textSecondary, lineWidth: 2)
                                            )
                                        if group.isEnabled {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(BBDTheme.bg)
                                        }
                                    }
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(BBDTheme.bgElevated)
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                if !group.isBuiltIn {
                                    Button("Удалить список", role: .destructive) {
                                        store.domainLists.removeAll { $0.id == group.id }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }

            if showAddDialog {
                Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { showAddDialog = false }
                VStack(alignment: .leading, spacing: 14) {
                    Text("Новый список доменов")
                        .font(.system(size: 19))
                        .foregroundStyle(BBDTheme.textPrimary)

                    TextField("Название (напр. Gaming)", text: $newName)
                        .padding(10)
                        .foregroundStyle(BBDTheme.textPrimary)
                        .background(RoundedRectangle(cornerRadius: 10).fill(BBDTheme.bg))

                    TextEditor(text: $newDomains)
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(BBDTheme.textPrimary)
                        .scrollContentBackground(.hidden)
                        .frame(height: 120)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 10).fill(BBDTheme.bg))

                    Text("Домены по одному на строку")
                        .font(.system(size: 11))
                        .foregroundStyle(BBDTheme.textSecondary)

                    HStack {
                        Spacer()
                        Button("Отмена") { showAddDialog = false }
                            .foregroundStyle(BBDTheme.textSecondary)
                        Button("Добавить") {
                            let parsed = newDomains
                                .components(separatedBy: .newlines)
                                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                .filter { !$0.isEmpty }
                            let title = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !title.isEmpty && !parsed.isEmpty {
                                store.domainLists.insert(
                                    DomainListGroup(
                                        id: UUID().uuidString,
                                        name: title,
                                        domains: parsed,
                                        isEnabled: true,
                                        isBuiltIn: false
                                    ),
                                    at: 0
                                )
                                showAddDialog = false
                            }
                        }
                        .foregroundStyle(BBDTheme.accent)
                    }
                }
                .padding(20)
                .background(RoundedRectangle(cornerRadius: 22).fill(BBDTheme.dialog))
                .padding(20)
            }
        }
        .navigationBarHidden(true)
    }
}

// MARK: - Shared Reusable UI Components

private struct BBDNavHeader<Trailing: View>: View {
    let title: String
    let onBack: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    init(title: String, onBack: @escaping () -> Void, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title
        self.onBack = onBack
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: 16) {
            Button(action: onBack) {
                Image(systemName: "arrow.left")
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(BBDTheme.textPrimary)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Text(title)
                .font(.system(size: 21, weight: .regular))
                .foregroundStyle(BBDTheme.textPrimary)

            Spacer()

            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(BBDTheme.bg)
    }
}

private struct SectionHeader: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: .regular))
            .foregroundStyle(BBDTheme.textSecondary)
            .padding(.leading, 68)
            .padding(.top, 12)
            .padding(.bottom, 6)
    }
}

private struct SettingsRow: View {
    let icon: String?
    let title: String
    let subtitle: String?
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            if !disabled { action() }
        } label: {
            SettingsRowContent(icon: icon, title: title, subtitle: subtitle, disabled: disabled)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

private struct SettingsRowContent: View {
    let icon: String?
    let title: String
    let subtitle: String?
    var disabled: Bool = false

    var body: some View {
        HStack(spacing: 20) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(disabled ? BBDTheme.textMuted : BBDTheme.textSecondary)
                    .frame(width: 28)
            } else {
                Spacer().frame(width: 28)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(disabled ? BBDTheme.textMuted : BBDTheme.textPrimary)
                    .multilineTextAlignment(.leading)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(disabled ? BBDTheme.textMuted : BBDTheme.textSecondary)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }
}

private struct SettingsToggleRow: View {
    let icon: String?
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 20) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(BBDTheme.textSecondary)
                    .frame(width: 28)
            } else {
                Spacer().frame(width: 28)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(BBDTheme.textPrimary)
                    .multilineTextAlignment(.leading)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(BBDTheme.textSecondary)
                        .multilineTextAlignment(.leading)
                }
            }

            Spacer()

            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(BBDTheme.accent)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}

// MARK: - Color Hex

private extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}
```

Нажми **Commit changes**.

---

### Файл 2. `Tunnel/PacketTunnelProvider.swift`
Снова **Add file → Create new file**, введи путь **`Tunnel/PacketTunnelProvider.swift`** и вставь:

```swift
import Foundation
import NetworkExtension
import ByeDPIKit
import Tun2SocksKit
import Darwin

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private static let appGroupID = "group.dev.byebyedpi.vpn"

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        let shared = UserDefaults(suiteName: Self.appGroupID)
        let configIP = (options?["listenIP"] as? String) ?? shared?.string(forKey: "bbdpi.listenIP") ?? "127.0.0.1"
        let port = (options?["port"] as? Int) ?? {
            let p = shared?.integer(forKey: "bbdpi.port") ?? 0
            return p > 0 ? p : 1080
        }()
        let strategy = (options?["strategy"] as? String)
            ?? shared?.string(forKey: "bbdpi.strategy")
            ?? #"-b40960 -Ku -V443 -a5 -t6 -n "www.google.com" -An -Kt,h -o1 -s1+s -d2+s -s3+s -r-9+se -An"#

        let useIPv6 = shared?.bool(forKey: "bbdpi.ipv6") ?? false
        let blockQUIC = shared?.object(forKey: "bbdpi.blockQUIC") as? Bool ?? true
        let useSystemDNS = shared?.bool(forKey: "bbdpi.dnsSystem") ?? false
        let dnsIP = shared?.string(forKey: "bbdpi.dnsIP") ?? "1.1.1.1"
        let compatFallback = shared?.object(forKey: "bbdpi.compatFallback") as? Bool ?? true
        let filterMode = shared?.string(forKey: "bbdpi.filterMode") ?? "Нет"
        let enabledDomains = shared?.stringArray(forKey: "bbdpi.enabledDomains") ?? []

        // iOS NetworkExtension drops 127.0.0.1 packets; use physical interface IP if loopback is specified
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

        var bbdError: String? = nil
        DispatchQueue.global(qos: .userInitiated).async {
            ByeDPI.start(args: bbdArgs) { rawErr in
                let mirror = Mirror(reflecting: rawErr)
                if mirror.displayStyle == .optional && mirror.children.isEmpty { return }
                bbdError = String(describing: rawErr)
            }
        }

        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self else { return }
            if let err = bbdError {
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

                // When blockQUIC is ON, omit 'udp' line so hev-socks5-tunnel drops UDP 443 and forces TCP fallback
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
