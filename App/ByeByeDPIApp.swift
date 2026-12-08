import SwiftUI
import Combine
import UIKit
import AVFoundation
import UniformTypeIdentifiers
import NetworkExtension
import Darwin
import ByeDPIKit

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

// MARK: - Adaptive Material You Palette (Dark & Light)

private struct BBDPalette {
    let bg: Color
    let bgElevated: Color
    let surface: Color
    let surfaceHi: Color
    let track: Color
    let dialog: Color
    let menuBg: Color
    let accent: Color
    let connectedGreen: Color
    let powerIconIdle: Color
    let textPrimary: Color
    let textSecondary: Color
    let textMuted: Color
    let divider: Color
    let danger: Color

    static func forScheme(_ scheme: ColorScheme) -> BBDPalette {
        if scheme == .light {
            return BBDPalette(
                bg: Color(hex: 0xF5F8F8),
                bgElevated: Color(hex: 0xEAEFF0),
                surface: Color(hex: 0xE1E8EA),
                surfaceHi: Color(hex: 0xD3DFE2),
                track: Color(hex: 0xCFD8DA),
                dialog: Color(hex: 0xEFF4F5),
                menuBg: Color(hex: 0xEFF4F5),
                accent: Color(hex: 0x73C7CE),
                connectedGreen: Color(hex: 0x4CAF50),
                powerIconIdle: Color(hex: 0x111415),
                textPrimary: Color(hex: 0x181C1D),
                textSecondary: Color(hex: 0x525B5D),
                textMuted: Color(hex: 0x919A9C),
                divider: Color.black.opacity(0.08),
                danger: Color(hex: 0xD32F2F)
            )
        }
        return BBDPalette(
            bg: Color(hex: 0x111415),
            bgElevated: Color(hex: 0x181D1E),
            surface: Color(hex: 0x1C2122),
            surfaceHi: Color(hex: 0x242A2C),
            track: Color(hex: 0x2A3133),
            dialog: Color(hex: 0x1E2425),
            menuBg: Color(hex: 0x1E2425),
            accent: Color(hex: 0x88D1D7),
            connectedGreen: Color(hex: 0x4CAF50),
            powerIconIdle: Color(hex: 0x111415),
            textPrimary: Color(hex: 0xE5E9EA),
            textSecondary: Color(hex: 0x91999B),
            textMuted: Color(hex: 0x5E6668),
            divider: Color.white.opacity(0.08),
            danger: Color(hex: 0xE57373)
        )
    }
}

// MARK: - Models & Enums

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

    var ipValue: String {
        switch self {
        case .system:     return "Системный"
        case .google:     return "8.8.8.8"
        case .cloudflare: return "1.1.1.1"
        case .quad9:      return "9.9.9.9"
        case .yandex:     return "77.88.8.8"
        case .custom:     return "1.1.1.1"
        }
    }
}

enum FilterMode: String, CaseIterable, Codable, Identifiable {
    case none      = "Нет"
    case blacklist = "Черный список"
    case whitelist = "Белый список"
    var id: String { rawValue }
}

enum DesyncMethod: String, CaseIterable, Codable, Identifiable {
    case none     = "Нет"
    case split    = "Split"
    case disorder = "Disorder"
    case fake     = "Fake"
    case oob      = "OOB"
    case disoob   = "DisOOB"
    var id: String { rawValue }
}

enum StrategySource: String, CaseIterable, Codable, Identifiable {
    case official   = "Официальный (romanvht)"
    case unofficial = "Неофициальный (Returner-w0wer)"
    case local      = "Локальный (*.strats / буфер)"
    var id: String { rawValue }
}

struct DomainListGroup: Identifiable, Codable, Hashable {
    let id: String
    var name: String
    var domains: [String]
    var isEnabled: Bool
    var isBuiltIn: Bool = true
}

struct DomainProbeResult: Identifiable, Hashable {
    let id = UUID()
    let domain: String
    var successCount: Int
    var totalCount: Int
}

struct StrategyTestItem: Identifiable, Hashable {
    let id = UUID()
    let index: Int
    let strategy: String
    var effectiveStrategy: String? = nil
    var successCount: Int
    var totalCount: Int
    var avgLatencyMs: Int
    var domainResults: [DomainProbeResult] = []
    var errorNote: String? = nil

    var progressFraction: Double {
        guard totalCount > 0 else { return 0 }
        return min(1.0, max(0.0, Double(successCount) / Double(totalCount)))
    }
}

struct StandardUIConfig: Codable, Equatable {
    var maxConnections: String = "512"
    var bufferSize: String = "16384"
    var noDomain: Bool = false
    var defaultTTL: String = "0"
    var customTTL: Bool = false
    var desyncHttp: Bool = true
    var desyncHttps: Bool = true
    var desyncUdp: Bool = true
    var desyncMethod: DesyncMethod = .oob
    var splitPosition: String = "1"
    var splitAtHost: Bool = false
    var dropSack: Bool = false
    var fakeTTL: String = "8"
    var fakeOffset: String = "0"
    var fakeSNI: String = "www.iana.org"
    var oobData: String = "a"
    var hostMixedCase: Bool = false
    var domainMixedCase: Bool = false
    var hostRemoveSpaces: Bool = false
    var tlsRecordSplit: Bool = true
    var tlsRecordSplitPosition: String = "-5+se"
    var tlsRecordSplitAtSNI: Bool = false
    var udpFakeCount: String = "1"

    func toCommandLineArgs(hostsMode: FilterMode, enabledDomains: [String]) -> String {
        var parts: [String] = []
        if let mc = Int(maxConnections), mc != 512 && mc > 0 { parts.append("-c\(mc)") }
        if let bs = Int(bufferSize), bs != 16384 && bs > 0 { parts.append("-b\(bs)") }
        if noDomain { parts.append("-N") }
        if customTTL, let dt = Int(defaultTTL), dt > 0 { parts.append("-g\(dt)") }

        var protos: [String] = []
        if desyncHttp { protos.append("h") }
        if desyncHttps { protos.append("t") }
        if desyncUdp { protos.append("u") }
        if !protos.isEmpty {
            parts.append("-K\(protos.joined(separator: ","))")
        }

        if hostsMode != .none && !enabledDomains.isEmpty {
            let slds = CommandLineParser.extractSLDs(from: enabledDomains).joined(separator: " ")
            if !slds.isEmpty {
                parts.append("-H:\"\(slds)\"")
            }
        }

        let pos = splitPosition.trimmingCharacters(in: .whitespacesAndNewlines)
        let hostSuffix = splitAtHost ? "+h" : ""
        switch desyncMethod {
        case .none:
            break
        case .split:
            parts.append("-s\(pos.isEmpty ? "1" : pos)\(hostSuffix)")
        case .disorder:
            parts.append("-d\(pos.isEmpty ? "1" : pos)\(hostSuffix)")
        case .fake, .oob:
            parts.append("-o\(pos.isEmpty ? "1" : pos)\(hostSuffix)")
        case .disoob:
            parts.append("-q\(pos.isEmpty ? "1" : pos)\(hostSuffix)")
        }

        if !oobData.isEmpty && oobData != "a" && (desyncMethod == .oob || desyncMethod == .disoob) {
            parts.append("-e\(oobData)")
        }

        var mods: [String] = []
        if hostMixedCase { mods.append("h") }
        if domainMixedCase { mods.append("d") }
        if hostRemoveSpaces { mods.append("r") }
        if !mods.isEmpty { parts.append("-M\(mods.joined(separator: ","))") }

        if tlsRecordSplit {
            let tpos = tlsRecordSplitPosition.trimmingCharacters(in: .whitespacesAndNewlines)
            let sniFlag = tlsRecordSplitAtSNI ? "+s" : ""
            parts.append("-r\(tpos.isEmpty ? "1" : tpos)\(sniFlag)")
        }
        if desyncUdp, let uf = Int(udpFakeCount), uf > 0 {
            parts.append("-a\(uf)")
        }
        parts.append("-At,r,s")
        return parts.joined(separator: " ")
    }
}

struct ExportableSettings: Codable {
    var language: AppLanguage
    var theme: AppColorTheme
    var mode: EngineMode?
    var dnsProvider: DNSProvider
    var customDNS: String
    var ipv6Enabled: Bool
    var blockQUIC: Bool?
    var filterMode: FilterMode
    var backgroundKeepalive: Bool
    var autoConnectOnLaunch: Bool
    var useCommandLine: Bool
    var commandLineArgs: String
    var standardUI: StandardUIConfig
    var listenIP: String
    var port: Int
    var strategySource: StrategySource
    var localStrategiesText: String
    var domainLists: [DomainListGroup]
    var testDelaySec: Int
    var testRequestsPerDomain: Int
    var testMaxParallel: Int
    var testTimeoutSec: Int
    var testFakeSNI: String
    var useCustomTestStrategies: Bool
    var customTestStrategiesText: String
}

// MARK: - Presets

private enum DefaultPresets {
    static let unofficialStrategies: [String] = [
        #"-b32768 -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -r-5+se -At,r,s -Kt,h -s1+s -r1+s -At,r,s"#,
        #"-b40960 -Ku -V443 -a5 -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -r-9+se -At,r,s"#,
        #"-b32768 -Ku -V443 -a5 -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -s1+s -r-8+se -At,r,s"#,
        #"-b32768 -Ku -V443 -a5 -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -d1+s -r-9+se -At,r,s -Kt,h -o1 -r-9+se -At,r,s -Kt,h -d1 -s1+s -s3+s -s6+s -s9+s -s12+s -s15+s -s20+s -s30+s -An"#,
        #"-b40960 -Ku -V443 -a5 -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -s1+s -r-8+se -At,r,s -Kt,h -o1 -r-9+se -At,r,s -Kt,h -d1 -s1+s -s3+s -s6+s -s9+s -s12+s -s15+s -s20+s -s30+s -An"#,
        #"-b32768 -Ku -V443 -a5 -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -r-9+se -At,r,s -Kt,h -o1 -d1+s -r-5+se -At,r,s -Kt,h -d1 -s1+s -s3+s -s6+s -s9+s -s12+s -s15+s -s20+s -s30+s -An"#,
        #"-b40960 -Ku -V443 -a5 -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -s1+s -r-8+se -At,r,s"#,
        #"-b32768 -Ku -V443 -a5 -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -s1+s -r-9+se -At,r,s"#,
        #"-b49152 -Ku -V443 -a5 -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -d1+s -r-9+se -At,r,s"#,
        #"-b32768 -Ku -V443 -a3 -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -s1+s -r-5+se -At,r,s"#,
        #"-b32768 -Ku -V443 -a3 -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -r-6+se -At,r,s"#,
        #"-b40960 -Ku -V443 -a5 -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -d1 -s1+s -s3+s -s6+s -s9+s -s12+s -s15+s -s20+s -s30+s -At,r,s -Kt,h -o1 -r-9+se -An"#,
        #"-b32768 -Ku -V443 -a5 -An -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -d1+s -r-9+se -At,r,s -Kt,h -o1 -r-9+se -At,r,s -Kt,h -s1 -q1 -An"#,
        #"-b40960 -Kt,h -H:"youtube.com youtu.be youtubei.googleapis.com" -o1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -An -Kt,h -o1 -r-9+se -At,r,s"#
    ]

    static let officialRomanvhtStrategies: [String] = [
        "-s3:5:2+sm -a1 -At,r,s,c -d1 -s4+sm -s8+sm -d10:3:4+sm -a1 -At,r,s,c -o2 -At,r,s,c -Mh -r6+s -s2:7:2+sm -s16:6:3+sm -a1 -At,r,s,c -s3+sm -s6+sm -s7+sm -q30+sm -a1",
        "-d1 -d3:5:3+s -r1+s -a1",
        "-q2 -s4 -s3+s -r3+s -s5+s -s6+s -s7+s -s9+s -Mh,d,r -a1 -At,r,s,c -s2+s -r2+s -d4+s -d5+s -s6+s -s7+s -d8+s -a1",
        "-o1 -a1 -At,r,s,c -s1 -s5+s -s10+s -s15+s -s20+s -r1+s -a1 -At,r,s,c -s1 -s5+s -s10+s -s15+s -s20+s -a1",
        "-s1+sm -a1 -At,r,s,c -d1 -s3+s -s5+s -a1 -At,r,s,c -o2 -At,r,s,c -r6 -Mh -s1+s -s3+sm -a1",
        "-d1+s -s50+s -a1 -At,r,s,c -r2+s -a1 -At,r,s,c -d2 -s1+s -s5+s -s10+s -s15+s -s25+s -s35+s -s50+s -s60+s -a1",
        "-o1 -a1 -At,r,s,c -d1+sm -a1 -At,r,s,c -d1+sm -s2+sm -a1",
        "-d1 -q2 -a1 -At,r,s,c -s5 -o1+s -d3+s -s6+s -d9+s -s12+s -d15+s -s20+s -d25+s -s30+s -d35+s -a1",
        "-d1 -s1+s -d3+s -s6+s -d9+s -s12+s -d15+s -s20+s -d25+s -s30+s -d35+s -a1",
        "-d1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -a1",
        "-o1 -a1 -At,r,s,c -r1+s -a1",
        "-d1 -s1+s -s3+s -s6+s -s9+s -s12+s -s15+s -s20+s -s30+s -a1",
        "-d1 -d3+s -s5+s -d6+s -s7+s -d8+s -s10+s -a1 -At,r,s,c -r6",
        "-q1 -q3+h -r1+s -a1",
        "-o2 -d2:5:2+h -o50+s -r2+s -a1",
        "-r-1+s -s3:7:2+sm -d16:3:1+sm -o20+sm -a1",
        "-o2 -a1 -At,r,s,c -s5 -o1+s -r20+s -a1",
        "-o1 -r-5+se -a1 -At,r,s,c -d1 -a1",
        "-r5+s -s25+s -a1 -At,r,s,c -s50 -r5+s -s50+s -a1",
        "-d1 -d3+s -s6+s -d9+s -s20+s -d25+s -s30+s -a1",
        "-d9+s -q20+s -s25+s -a1 -At,r,s,c -r1+s -a1",
        "-q1+s -o5+s -s14+s -s29+s -s30+s -a1",
        "-d1 -s1+s -o2+s -r1+s -e1 -m1 -a1",
        "-d1 -o2 -a1 -At,r,s,c -o1 -a1 -At,r,s,c -r1+s -a1",
        "-d1 -s4 -d8 -s1+s -d5+s -s10+s -d20+s -a1",
        "-d5+sm -a1",
        "-o1 -a1 -At,r,s,c -q1 -a1 -At,r,s,c -r1+s -a1",
        "-q1 -a1 -At,r,s,c -o1 -a1 -At,r,s,c -r1+s -a1",
        "-s4+s -r9+s -a1",
        "-o1 -r1+s -s1+s -d3+s -a1",
        "-q1+s -o5+s -s29+s -a1",
        "-d1 -s1+s -r1+s -a1",
        "-s1 -d3+s -a1 -At,r,s,c -r1+s -a1",
        "-o1 -a1 -At,r,s,c -d1 -a1",
        "-d1+s -r6 -a1",
        "-r8 -o2 -s7 -q4+s -a1",
        "-o1 -r-5+se -a1",
        "-o2 -d6+s -q5+hm -a1",
        "-s5+s -s35+s -m3 -a1",
        "-o1+s -d3+s -a1",
        "-o1 -s4 -s6 -a1",
        "-q1 -r25+s -a1",
        "-d1 -s3+s -a1",
        "-o3 -d7 -a1",
        "-d7 -a1"
    ]

    static let domainLists: [DomainListGroup] = [
        DomainListGroup(
            id: "cloudflare",
            name: "Cloudflare",
            domains: [
                "cloudflare.net", "cloudflare.com", "cloudflarecn.net", "cloudflare-ech.com"
            ],
            isEnabled: false
        ),
        DomainListGroup(
            id: "discord",
            name: "Discord",
            domains: [
                "dis.gd", "discord.co", "discord.gg", "discord.app", "discord.com",
                "discord.dev", "discord.new", "discord.gift", "discord.gifts", "discord.media",
                "discord.store", "discord.design", "discordapp.com", "discordcdn.com", "discordsez.com",
                "discordsays.com", "discordmerch.com", "discordpartygames.com", "discordactivities.com",
                "stable.dl2.discordapp.net", "discord-attachments-uploads-prd.storage.googleapis.com"
            ],
            isEnabled: false
        ),
        DomainListGroup(
            id: "general",
            name: "General",
            domains: [
                "rutracker.org", "nyaa.si", "rutor.org", "nnmclub.to", "speedtest.net", "ookla.com"
            ],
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
                "rr4---sn-q4flrnsl.googlevideo.com",
                "rr10---sn-gvnuxaxjvh-304z.googlevideo.com",
                "rr14---sn-n8v7kn7r.googlevideo.com",
                "rr16---sn-axq7sn76.googlevideo.com",
                "rr1---sn-8ph2xajvh-5xge.googlevideo.com",
                "rr1---sn-gvnuxaxjvh-5gie.googlevideo.com",
                "rr12---sn-gvnuxaxjvh-bvwz.googlevideo.com",
                "rr5---sn-n8v7knez.googlevideo.com",
                "rr1---sn-u5uuxaxjvhg0-ocje.googlevideo.com",
                "rr2---sn-q4fl6ndl.googlevideo.com",
                "rr5---sn-gvnuxaxjvh-n8vk.googlevideo.com",
                "rr4---sn-jvhnu5g-c35d.googlevideo.com",
                "rr1---sn-q4fl6n6y.googlevideo.com",
                "rr2---sn-hgn7ynek.googlevideo.com",
                "rr1---sn-xguxaxjvh-gufl.googlevideo.com"
            ],
            isEnabled: true
        ),
        DomainListGroup(
            id: "social",
            name: "Social",
            domains: [
                "snapchat.com", "snap.com", "linkedin.com", "facebook.com", "fb.com",
                "fb.me", "fbcdn.net", "messenger.com", "meta.com", "instagram.com",
                "static.cdninstagram.com", "proton.me", "medium.com", "x.com", "twitter.com", "soundcloud.com"
            ],
            isEnabled: false
        ),
        DomainListGroup(
            id: "telegram",
            name: "Telegram",
            domains: [
                "telegram.org", "core.telegram.org", "web.telegram.org", "webk.telegram.org", "my.telegram.org",
                "translations.telegram.org", "instantview.telegram.org", "blog.telegram.org", "comments.telegram.org",
                "verify.telegram.org", "login.telegram.org", "auth.telegram.org", "api.telegram.org",
                "promo.telegram.org", "desktop.telegram.org", "macos.telegram.org", "ios.telegram.org",
                "android.telegram.org", "reactions.telegram.org", "claims.telegram.org", "x.telegram.org",
                "help.telegram.org", "docs.telegram.org", "schema.telegram.org", "dev.telegram.org",
                "contest.telegram.org", "premium.telegram.org", "settings.telegram.org", "qr.telegram.org",
                "stickers.telegram.org", "emoji.telegram.org", "themes.telegram.org", "donate.telegram.org",
                "fragment.telegram.org", "ton.telegram.org", "wallet.telegram.org", "pay.telegram.org",
                "telegram.me", "telegram.dog", "telegra.ph", "telesco.pe", "web.telegram.me",
                "zws1.web.telegram.org", "zws2.web.telegram.org", "zws1.web.telegram.me", "zws2.web.telegram.me",
                "venus.web.telegram.org", "pluto.web.telegram.org", "aurora.web.telegram.org", "vesta.web.telegram.org",
                "voice.telegram.org", "cdn.telegram.org"
            ],
            isEnabled: false
        ),
        DomainListGroup(
            id: "turkiye",
            name: "Türkiye",
            domains: [
                "roblox.com", "wattpad.com", "pastebin.com", "4shared.com",
                "wikileaks.org", "bitly.com", "cutt.ly", "t2m.io"
            ],
            isEnabled: false
        ),
        DomainListGroup(
            id: "youtube",
            name: "Youtube",
            domains: [
                "youtu.be", "youtube.com", "i.ytimg.com", "i9.ytimg.com",
                "yt3.ggpht.com", "yt4.ggpht.com", "googleapis.com", "jnn-pa.googleapis.com",
                "googleusercontent.com", "signaler-pa.youtube.com", "youtubei.googleapis.com",
                "manifest.googlevideo.com", "yt3.googleusercontent.com"
            ],
            isEnabled: true
        )
    ]
}

// MARK: - Command-Line Tokenizer & Darwin Strategy Normalizer

enum CommandLineParser {
    static func resolvePlaceholders(_ strategy: String, fakeSNI: String) -> String {
        strategy.replacingOccurrences(of: "{sni}", with: fakeSNI.isEmpty ? "google.com" : fakeSNI)
    }

    static func tokenize(_ input: String) -> [String] {
        var rawTokens: [String] = []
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
                    rawTokens.append(current)
                    current.removeAll(keepingCapacity: true)
                }
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty {
            rawTokens.append(current)
        }

        // Merge unquoted bare host tokens right after -H: / -j: (e.g. if pasted from logs)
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

    enum SanitizeLevel {
        case none
        case darwinBasic
        case darwinSafeTCP
    }

    private static let darwinUnsupportedShortFlags: Set<Character> = [
        "f", "t", "n", "O", "l", "Q", "T", "S", "Y", "F", "k", "E", "D", "P", "w"
    ]
    private static let darwinUnsupportedFlagsWithValue: Set<Character> = [
        "f", "t", "n", "O", "l", "Q", "T", "P", "w"
    ]
    private static let darwinUnsupportedLongNames: Set<String> = [
        "--fake", "--ttl", "--fake-sni", "--fake-offset", "--fake-data",
        "--fake-tls-mod", "--timeout", "--tls-timeout", "--md5sig",
        "--drop-sack", "--tfo", "--ip-opt", "--transparent",
        "--daemon", "--protect-path", "--pidfile"
    ]
    private static let darwinUnsupportedLongWithValue: Set<String> = [
        "--fake", "--ttl", "--fake-sni", "--fake-offset", "--fake-data",
        "--fake-tls-mod", "--timeout", "--tls-timeout", "--protect-path", "--pidfile"
    ]

    static func sanitizeTokens(_ tokens: [String], level: SanitizeLevel) -> [String] {
        if level == .none { return tokens }
        var result: [String] = []
        var i = 0

        while i < tokens.count {
            let tok = tokens[i]

            if tok.hasPrefix("--") {
                let eqParts = tok.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let baseName = String(eqParts[0])
                if darwinUnsupportedLongNames.contains(baseName) {
                    if eqParts.count == 1 && darwinUnsupportedLongWithValue.contains(baseName) && i + 1 < tokens.count && !tokens[i + 1].hasPrefix("-") {
                        i += 2
                    } else {
                        i += 1
                    }
                    continue
                }
                if level == .darwinSafeTCP && baseName == "--proto" && eqParts.count > 1 && eqParts[1] == "u" {
                    i += 1
                    continue
                }
                if level == .darwinSafeTCP && (baseName == "--udp-fake" || baseName == "--pf" || baseName == "--disoob" || baseName == "--oob-data" || baseName == "--tlsrec") {
                    if eqParts.count == 1 && i + 1 < tokens.count && !tokens[i + 1].hasPrefix("-") {
                        i += 2
                    } else {
                        i += 1
                    }
                    continue
                }
                result.append(tok)
                i += 1
                continue
            }

            if tok.hasPrefix("-") && tok.count >= 2 && !tok.hasPrefix("--") {
                let flag = tok[tok.index(after: tok.startIndex)]
                if darwinUnsupportedShortFlags.contains(flag) {
                    if tok.count == 2 && darwinUnsupportedFlagsWithValue.contains(flag) && i + 1 < tokens.count && !tokens[i + 1].hasPrefix("-") {
                        i += 2
                    } else {
                        i += 1
                    }
                    continue
                }
                if level == .darwinSafeTCP {
                    if tok == "-Ku" {
                        i += 1
                        continue
                    }
                    let safeDropFlags: Set<Character> = ["V", "a", "q", "e", "m"]
                    if safeDropFlags.contains(flag) {
                        if tok.count == 2 && i + 1 < tokens.count && !tokens[i + 1].hasPrefix("-") {
                            i += 2
                        } else {
                            i += 1
                        }
                        continue
                    }
                }
            }

            result.append(tok)
            i += 1
        }

        // Hoist global options before -A groups so dropping -f/-t never leaves an empty global-only group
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
            let hasAction = grp.contains { tok in
                actionPrefixes.contains { tok.hasPrefix($0) }
            }
            if hasAction {
                cleanedGroups.append(contentsOf: grp)
            }
        }

        while let first = cleanedGroups.first, first.hasPrefix("-A") || first.hasPrefix("--auto") {
            cleanedGroups.removeFirst()
        }
        return globals + cleanedGroups
    }

    static func buildArgs(
        listenIP: String,
        port: Int,
        strategy: String,
        fakeSNI: String,
        ipv6Enabled: Bool,
        filterMode: FilterMode,
        enabledDomains: [String],
        level: SanitizeLevel
    ) -> [String] {
        var args: [String] = ["ciadpi", "-i", listenIP, "-p", String(port)]

        // Verbose engine logging; stderr is captured into the in-app engine log
        if !strategy.contains("-x") && !strategy.contains("--debug") {
            args.append("-x1")
        }

        let resolved = resolvePlaceholders(strategy, fakeSNI: fakeSNI)
        let stratTokens = sanitizeTokens(tokenize(resolved), level: level)

        if !ipv6Enabled {
            if !stratTokens.contains("-X") && !stratTokens.contains("--no-ipv6") {
                args.append("-X")
            }
            let hasBindOut = stratTokens.contains { $0 == "-I" || $0.hasPrefix("-I") || $0.hasPrefix("--conn-ip") }
            if !hasBindOut {
                args.append(contentsOf: ["-I", "0.0.0.0"])
            }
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

        args.append(contentsOf: stratTokens)
        return args
    }

    static func extractSLDs(from domains: [String]) -> [String] {
        let twoPartTLDs: Set<String> = [
            "co.uk", "org.uk", "me.uk", "com.tr", "org.tr", "net.tr",
            "com.au", "net.au", "org.ru", "net.ru", "com.ru", "co.jp", "ne.jp", "com.br"
        ]
        var seen = Set<String>()
        var result: [String] = []
        for raw in domains {
            let host = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !host.isEmpty else { continue }
            let parts = host.split(separator: ".")
            let sld: String
            if parts.count >= 3 {
                let tail2 = "\(parts[parts.count - 2]).\(parts[parts.count - 1])"
                if twoPartTLDs.contains(tail2) {
                    sld = "\(parts[parts.count - 3]).\(tail2)"
                } else {
                    sld = tail2
                }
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

// MARK: - Resilient Background Audio Keepalive

final class BackgroundAudioKeepalive {
    private var player: AVAudioPlayer?
    private(set) var isActive = false
    private var shouldStayActive = false
    private var observers: [NSObjectProtocol] = []

    init() {
        let nc = NotificationCenter.default
        observers.append(
            nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
                guard let self, self.shouldStayActive else { return }
                if let typeVal = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                   let type = AVAudioSession.InterruptionType(rawValue: typeVal),
                   type == .ended {
                    self.resumeAfterInterruption()
                }
            }
        )
        observers.append(
            nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self, self.shouldStayActive else { return }
                self.isActive = false
                self.start()
            }
        )
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    func start() {
        shouldStayActive = true
        guard !isActive else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, options: [.mixWithOthers])
            try session.setActive(true)
            let wav = makeSilentWavData()
            let audioPlayer = try AVAudioPlayer(data: wav)
            audioPlayer.numberOfLoops = -1
            audioPlayer.volume = 0.001
            audioPlayer.prepareToPlay()
            audioPlayer.play()
            player = audioPlayer
            isActive = true
        } catch {
            isActive = false
        }
    }

    func stop() {
        shouldStayActive = false
        player?.stop()
        player = nil
        isActive = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func resumeAfterInterruption() {
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            player?.play()
            isActive = player?.isPlaying ?? false
        } catch {
            isActive = false
            start()
        }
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

// MARK: - Isolated Serial ByeDPI Engine Actor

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

actor ByeDPIEngine {
    static let shared = ByeDPIEngine()

    private var activeIP: String = "127.0.0.1"
    private var activePort: Int = 1080
    private var running: Bool = false
    private var logs: [String] = []

    func getLogs() -> [String] {
        harvestEngineOutput()
        return logs
    }
    func clearLogs() { logs.removeAll() }

    private func log(_ line: String) {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm:ss.SSS"
        logs.append("[\(fmt.string(from: Date()))] \(line)")
        if logs.count > 800 {
            logs.removeFirst(logs.count - 800)
        }
    }

    // MARK: - Engine stderr capture

    private var engineCapturePath: String?
    nonisolated(unsafe) private static var engineCaptureInstalled = false

    /// Redirects process-wide stdout/stderr into a file so ciadpi's own
    /// diagnostics (LOG / perror output) show up in the in-app engine log.
    private func installEngineCapture() {
        if engineCapturePath == nil {
            let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            engineCapturePath = dir.appendingPathComponent("ciadpi-engine.log").path
        }
        guard !Self.engineCaptureInstalled, let path = engineCapturePath else { return }
        Self.engineCaptureInstalled = true
        let fd = Darwin.open(path, O_WRONLY | O_CREAT | O_APPEND, 0o600)
        guard fd >= 0 else { return }
        _ = Darwin.dup2(fd, STDOUT_FILENO)
        _ = Darwin.dup2(fd, STDERR_FILENO)
        if fd > STDERR_FILENO { Darwin.close(fd) }
    }

    /// Moves freshly written engine output into the in-app log.
    private func harvestEngineOutput() {
        guard let path = engineCapturePath,
              let data = FileManager.default.contents(atPath: path), !data.isEmpty else { return }
        path.withCString { _ = Darwin.truncate($0, 0) }
        let text = String(decoding: data, as: UTF8.self)
        let lines = text
            .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        for line in lines.suffix(200) {
            log("ciadpi: \(line)")
        }
    }

    func start(
        listenIP: String,
        port: Int,
        strategy: String,
        fakeSNI: String,
        ipv6Enabled: Bool,
        dnsIP: String,
        blockQUIC: Bool,
        filterMode: FilterMode,
        enabledDomains: [String]
    ) async -> (error: String?, adaptedStrategy: String?) {
        signal(SIGPIPE, SIG_IGN)
        unsetenv("BYEBYEDPI_IN_TUNNEL")
        setenv("BYEBYEDPI_BLOCK_QUIC", blockQUIC ? "1" : "0", 1)
        if !dnsIP.isEmpty && dnsIP != "Системный" {
            setenv("BYEBYEDPI_DNS_IP", dnsIP, 1)
        } else {
            unsetenv("BYEBYEDPI_DNS_IP")
        }

        installEngineCapture()
        harvestEngineOutput()

        let checkHost = (listenIP == "0.0.0.0" || listenIP == "::") ? "127.0.0.1" : listenIP

        if running {
            log("Stopping active ByeDPI session before restart")
            await stop()
        } else if Self.isPortOpen(host: checkHost, port: port) {
            log("Port \(listenIP):\(port) is already occupied by another process")
            return ("Порт \(port) уже занят. Выберите другой порт (например, 5545).", nil)
        }

        let basicArgs = CommandLineParser.buildArgs(
            listenIP: listenIP,
            port: port,
            strategy: strategy,
            fakeSNI: fakeSNI,
            ipv6Enabled: ipv6Enabled,
            filterMode: filterMode,
            enabledDomains: enabledDomains,
            level: .darwinBasic
        )

        log("Starting ByeDPI on \(listenIP):\(port) args=\(basicArgs.joined(separator: " "))")
        var firstErr = await tryStartAndVerify(args: basicArgs, host: checkHost, port: port)
        if firstErr == nil {
            running = true
            activeIP = listenIP
            activePort = port
            log("Started cleanly on \(listenIP):\(port)")
            return (nil, nil)
        }

        log("Attempt 1 failed: \(firstErr ?? "unknown")")

        if let e = firstErr, e.contains("-1") || e.localizedCaseInsensitiveContains("already") {
            _ = ByeDPI.stop()
            try? await Task.sleep(nanoseconds: 150_000_000)
            _ = ByeDPI.forceStop()
            try? await Task.sleep(nanoseconds: 200_000_000)
            firstErr = await tryStartAndVerify(args: basicArgs, host: checkHost, port: port)
            if firstErr == nil {
                running = true
                activeIP = listenIP
                activePort = port
                log("Recovered and started on \(listenIP):\(port)")
                return (nil, nil)
            }
            log("Attempt 1 recovery failed: \(firstErr ?? "unknown")")
        }

        if let e = firstErr, (e.contains("-2") || e.contains("-1")) {
            _ = ByeDPI.stop()
            try? await Task.sleep(nanoseconds: 150_000_000)
            let safeArgs = CommandLineParser.buildArgs(
                listenIP: listenIP,
                port: port,
                strategy: strategy,
                fakeSNI: fakeSNI,
                ipv6Enabled: ipv6Enabled,
                filterMode: filterMode,
                enabledDomains: enabledDomains,
                level: .darwinSafeTCP
            )
            if safeArgs.count > 5 {
                log("Retrying with safe TCP args: \(safeArgs.joined(separator: " "))")
                var secondErr = await tryStartAndVerify(args: safeArgs, host: checkHost, port: port)
                if let e2 = secondErr, e2.contains("-1") || e2.localizedCaseInsensitiveContains("already") {
                    _ = ByeDPI.forceStop()
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    secondErr = await tryStartAndVerify(args: safeArgs, host: checkHost, port: port)
                }
                if secondErr == nil {
                    running = true
                    activeIP = listenIP
                    activePort = port
                    let adaptedTokens = CommandLineParser.sanitizeTokens(
                        CommandLineParser.tokenize(CommandLineParser.resolvePlaceholders(strategy, fakeSNI: fakeSNI)),
                        level: .darwinSafeTCP
                    )
                    log("Started safe TCP strategy on \(listenIP):\(port)")
                    return (nil, adaptedTokens.joined(separator: " "))
                }
                log("Safe TCP failed: \(secondErr ?? "unknown")")
                return (secondErr, nil)
            }
        }

        return (firstErr, nil)
    }

    func stop() async {
        log("Stopping ByeDPI on \(activeIP):\(activePort)")
        _ = ByeDPI.stop()
        let checkHost = (activeIP == "0.0.0.0" || activeIP == "::") ? "127.0.0.1" : activeIP
        let deadline = Date().addingTimeInterval(0.6)
        while Date() < deadline {
            if !Self.isPortOpen(host: checkHost, port: activePort) {
                break
            }
            try? await Task.sleep(nanoseconds: 30_000_000)
        }
        if Self.isPortOpen(host: checkHost, port: activePort) {
            _ = ByeDPI.forceStop()
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        running = false
        harvestEngineOutput()
        log("Stopped")
    }

    private func tryStartAndVerify(args: [String], host: String, port: Int) async -> String? {
        let box = ErrorBox()
        let worker = Thread {
            ByeDPI.start(args: args) { rawError in
                let mirror = Mirror(reflecting: rawError)
                if mirror.displayStyle == .optional && mirror.children.isEmpty { return }
                box.value = String(describing: rawError)
            }
        }
        worker.name = "dev.byebyedpi.engine"
        worker.stackSize = 512 * 1024
        worker.start()

        for _ in 0..<20 {
            if let err = box.value {
                return err
            }
            if Self.isPortOpen(host: host, port: port) {
                try? await Task.sleep(nanoseconds: 40_000_000)
                return box.value
            }
            try? await Task.sleep(nanoseconds: 30_000_000)
        }
        return box.value
    }

    private static func isPortOpen(host: String, port: Int) -> Bool {
        if host.contains(":") {
            let fd = Darwin.socket(AF_INET6, SOCK_STREAM, 0)
            guard fd >= 0 else { return false }
            defer { Darwin.close(fd) }
            var tv = timeval(tv_sec: 0, tv_usec: 80_000)
            setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
            setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
            var addr = sockaddr_in6()
            addr.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
            addr.sin6_family = sa_family_t(AF_INET6)
            addr.sin6_port = in_port_t(UInt16(port).bigEndian)
            guard inet_pton(AF_INET6, host, &addr.sin6_addr) == 1 else { return false }
            let res = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in6>.size))
                }
            }
            return res == 0
        }

        let fd = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { Darwin.close(fd) }

        var tv = timeval(tv_sec: 0, tv_usec: 80_000)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = in_port_t(UInt16(port).bigEndian)
        guard inet_pton(AF_INET, host, &addr.sin_addr) == 1 else { return false }

        let res = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return res == 0
    }
}

// MARK: - App State Store

@MainActor
final class AppStore: ObservableObject {
    static let appGroupID = "group.dev.byebyedpi.vpn"

    @Published var language: AppLanguage = .auto { didSet { persist() } }
    @Published var theme: AppColorTheme = .system { didSet { persist() } }
    @Published var mode: EngineMode = .proxy { didSet { persist() } }
    @Published var dnsProvider: DNSProvider = .cloudflare { didSet { persist() } }
    @Published var customDNS: String = "1.1.1.1" { didSet { persist() } }
    @Published var ipv6Enabled: Bool = false { didSet { persist() } }
    @Published var blockQUIC: Bool = true { didSet { persist() } }
    @Published var filterMode: FilterMode = .none { didSet { persist() } }

    @Published var backgroundKeepalive: Bool = true { didSet { persist() } }
    @Published var autoConnectOnLaunch: Bool = false { didSet { persist() } }

    @Published var useCommandLine: Bool = true { didSet { persist() } }
    @Published var commandLineArgs: String = DefaultPresets.unofficialStrategies[0] { didSet { persist() } }
    @Published var standardUI: StandardUIConfig = StandardUIConfig() { didSet { syncStdToCLIIfNeeded(); persist() } }

    @Published var listenIP: String = "127.0.0.1" { didSet { persist() } }
    @Published var port: Int = 1080 { didSet { persist() } }

    @Published var strategySource: StrategySource = .unofficial { didSet { persist() } }
    @Published var localStrategiesText: String = DefaultPresets.unofficialStrategies.joined(separator: "\n") { didSet { persist() } }

    @Published var domainLists: [DomainListGroup] = DefaultPresets.domainLists { didSet { persist() } }

    // Tester settings
    @Published var testDelaySec: Int = 1 { didSet { persist() } }
    @Published var testRequestsPerDomain: Int = 1 { didSet { persist() } }
    @Published var testMaxParallel: Int = 20 { didSet { persist() } }
    @Published var testTimeoutSec: Int = 5 { didSet { persist() } }
    @Published var testFakeSNI: String = "google.com" { didSet { persist() } }
    @Published var useCustomTestStrategies: Bool = false { didSet { persist() } }
    @Published var customTestStrategiesText: String = DefaultPresets.officialRomanvhtStrategies.joined(separator: "\n") { didSet { persist() } }

    // Runtime state
    @Published var isConnected: Bool = false
    @Published var isTransitioning: Bool = false

    // Live Tester state
    @Published var isTesting: Bool = false
    @Published var testCompletedOnce: Bool = false
    @Published var testCurrentIndex: Int = 0
    @Published var testTotalCount: Int = 0
    @Published var testResults: [StrategyTestItem] = []

    @Published var bannerNotice: String? = nil

    private let keepalive = BackgroundAudioKeepalive()
    private var testerTask: Task<Void, Never>? = nil
    private var vpnManager: NETunnelProviderManager? = nil
    private var vpnObserver: NSObjectProtocol? = nil
    private var didBootstrap = false

    var hasTunnelExtension: Bool {
        guard let plugIns = Bundle.main.builtInPlugInsURL else { return false }
        return FileManager.default.fileExists(atPath: plugIns.appendingPathComponent("ByeByeDPITunnel.appex").path)
    }

    var resolvedDNSIP: String {
        switch dnsProvider {
        case .system: return "Системный"
        case .custom: return customDNS.trimmingCharacters(in: .whitespacesAndNewlines)
        default: return dnsProvider.ipValue
        }
    }

    var isEnglish: Bool {
        if language == .en { return true }
        if language == .ru || language == .kk { return false }
        return Locale.preferredLanguages.first?.hasPrefix("en") ?? false
    }

    func t(_ ru: String, _ en: String) -> String {
        isEnglish ? en : ru
    }

    var preferredScheme: ColorScheme? {
        switch theme {
        case .system: return nil
        case .dark:   return .dark
        case .light:  return .light
        }
    }

    var statusHeadline: String {
        if isTransitioning { return t("Подключение...", "Connecting...") }
        return isConnected ? t("Подключено (\(mode.rawValue))", "Connected (\(mode.rawValue))") : t("Отключено (\(mode.rawValue))", "Disconnected (\(mode.rawValue))")
    }

    var enabledDomains: [String] {
        domainLists.filter(\.isEnabled).flatMap(\.domains)
    }

    var enabledDomainListNames: String {
        let names = domainLists.filter(\.isEnabled).map(\.name)
        return names.isEmpty ? t("Не выбрано", "None") : names.joined(separator: ", ")
    }

    var activeSourceStrategies: [String] {
        if useCustomTestStrategies {
            let parsed = Self.parseStrategiesText(customTestStrategiesText)
            if !parsed.isEmpty { return parsed }
        }
        switch strategySource {
        case .official:
            return DefaultPresets.officialRomanvhtStrategies
        case .unofficial:
            return DefaultPresets.unofficialStrategies
        case .local:
            let parsed = Self.parseStrategiesText(localStrategiesText)
            return parsed.isEmpty ? DefaultPresets.unofficialStrategies : parsed
        }
    }

    static func parseStrategiesText(_ text: String) -> [String] {
        text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") && !$0.hasPrefix("//") }
    }

    init() {
        loadPersisted()
        if !hasTunnelExtension {
            mode = .proxy
        }
    }

    func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        if hasTunnelExtension {
            await loadAndObserveVPN()
        }
        syncSharedDefaults()
        if autoConnectOnLaunch && !isConnected {
            await toggleConnection()
        }
    }

    func syncStdToCLIIfNeeded() {
        if !useCommandLine {
            commandLineArgs = standardUI.toCommandLineArgs(hostsMode: filterMode, enabledDomains: enabledDomains)
        }
    }

    func toggleConnection() async {
        guard !isTransitioning && !isTesting else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if isConnected {
            await disconnect()
        } else {
            await connect()
        }
    }

    func connect() async {
        if mode == .vpn && !hasTunnelExtension {
            mode = .proxy
            showBanner(t("VPN-расширение отсутствует в этой сборке, выбран режим Proxy", "VPN extension missing in this build, switched to Proxy"))
        }

        if mode == .vpn {
            await connectVPN()
            return
        }

        isTransitioning = true
        let outcome = await ByeDPIEngine.shared.start(
            listenIP: listenIP,
            port: port,
            strategy: commandLineArgs,
            fakeSNI: testFakeSNI,
            ipv6Enabled: ipv6Enabled,
            dnsIP: resolvedDNSIP,
            blockQUIC: blockQUIC,
            filterMode: filterMode,
            enabledDomains: enabledDomains
        )

        if let err = outcome.error {
            isConnected = false
            isTransitioning = false
            showBanner("\(t("Ошибка запуска ByeDPI", "ByeDPI start error")): \(err)")
            return
        }

        if backgroundKeepalive {
            keepalive.start()
        }

        isConnected = true
        isTransitioning = false
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func disconnect() async {
        if mode == .vpn {
            isTransitioning = true
            vpnManager?.connection.stopVPNTunnel()
            try? await Task.sleep(nanoseconds: 250_000_000)
            refreshVPNStatus()
            isTransitioning = false
            return
        }

        isTransitioning = true
        await ByeDPIEngine.shared.stop()
        keepalive.stop()
        isConnected = false
        isTransitioning = false
    }

    func stopAllFromMenu() async {
        if isTesting { stopTesting() }
        if isConnected { await disconnect() }
        vpnManager?.connection.stopVPNTunnel()
        await ByeDPIEngine.shared.stop()
        keepalive.stop()
        isConnected = false
        isTransitioning = false
        showBanner(t("Сервис остановлен", "Service stopped"))
    }

    // MARK: - VPN Manager (NetworkExtension)

    private func loadAndObserveVPN() async {
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            let bundlePrefix = Bundle.main.bundleIdentifier ?? "dev.byebyedpi.vpn"
            let expectedTunnelID = bundlePrefix + ".tunnel"
            let mgr = managers.first {
                ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == expectedTunnelID
            } ?? managers.first ?? NETunnelProviderManager()

            self.vpnManager = mgr
            refreshVPNStatus()

            if vpnObserver == nil {
                vpnObserver = NotificationCenter.default.addObserver(
                    forName: .NEVPNStatusDidChange,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        self?.refreshVPNStatus()
                    }
                }
            }
        } catch {
            // Silent ignore if entitlements not signed (Proxy mode still works)
        }
    }

    private func refreshVPNStatus() {
        guard mode == .vpn, let status = vpnManager?.connection.status else { return }
        switch status {
        case .connected:
            isConnected = true
            isTransitioning = false
        case .connecting, .reasserting, .disconnecting:
            isTransitioning = true
        case .disconnected, .invalid:
            isConnected = false
            isTransitioning = false
        @unknown default:
            isConnected = false
            isTransitioning = false
        }
    }

    private func buildProviderConfigDict() -> [String: Any] {
        [
            "listenIP": listenIP,
            "port": port,
            "strategy": CommandLineParser.resolvePlaceholders(commandLineArgs, fakeSNI: testFakeSNI),
            "ipv6": ipv6Enabled,
            "blockQUIC": blockQUIC,
            "dnsSystem": dnsProvider == .system,
            "dnsIP": resolvedDNSIP,
            "filterMode": filterMode.rawValue,
            "enabledDomains": enabledDomains
        ]
    }

    private func connectVPN() async {
        isTransitioning = true
        syncSharedDefaults()

        do {
            let bundlePrefix = Bundle.main.bundleIdentifier ?? "dev.byebyedpi.vpn"
            let expectedTunnelID = bundlePrefix + ".tunnel"
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            let mgr = managers.first {
                ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == expectedTunnelID
            } ?? managers.first ?? NETunnelProviderManager()

            let proto = (mgr.protocolConfiguration as? NETunnelProviderProtocol) ?? NETunnelProviderProtocol()
            proto.providerBundleIdentifier = expectedTunnelID
            proto.serverAddress = "ByeByeDPI"
            proto.providerConfiguration = buildProviderConfigDict()

            mgr.protocolConfiguration = proto
            mgr.localizedDescription = "ByeByeDPI"
            mgr.isEnabled = true

            try await mgr.saveToPreferences()
            try await mgr.loadFromPreferences()
            self.vpnManager = mgr

            var options: [String: NSObject] = [:]
            for (k, v) in buildProviderConfigDict() {
                if let obj = v as? NSObject {
                    options[k] = obj
                }
            }
            try mgr.connection.startVPNTunnel(options: options)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            isConnected = false
            isTransitioning = false
            showBanner("\(t("Ошибка VPN (переключитесь на Proxy при бесплатной подписи)", "VPN error (use Proxy if sideloaded with free cert)")): \(error.localizedDescription)")
        }
    }

    func buildDiagnosticsReport() async -> String {
        let engineLogs = await ByeDPIEngine.shared.getLogs()
        let device = UIDevice.current
        var lines: [String] = [
            "Устройство: \(device.model)",
            "Версия iOS: \(device.systemVersion)",
            "Версия приложения: 1.8.3",
            "Tunnel-расширение: \(hasTunnelExtension ? "встроено" : "нет (Proxy-сборка)")",
            "",
            "Настройки приложения",
            "Командная строка: \(useCommandLine ? "вкл" : "выкл")",
            "Стратегия: \(commandLineArgs)",
            "Режим: \(mode.rawValue)",
            "DNS: \(resolvedDNSIP)",
            "IPv6: \(ipv6Enabled ? "вкл" : "выкл")",
            "Блокировка QUIC (UDP 443): \(blockQUIC ? "вкл" : "выкл")",
            "Фильтр доменов: \(filterMode.rawValue)",
            "Прослушиваемый IP: \(listenIP)",
            "Порт: \(port)",
            "Состояние: \(statusHeadline)",
            "",
            "Настройки подбора",
            "Ожидание между проверками: \(testDelaySec)с",
            "Количество запросов к домену: \(testRequestsPerDomain)",
            "Максимум параллельных запросов: \(testMaxParallel)",
            "Таймаут ответа домена: \(testTimeoutSec)с",
            "SNI фейк пакетов: \(testFakeSNI)",
            "Источник стратегий: \(strategySource.rawValue)",
            "Списки доменов: \(enabledDomainListNames)"
        ]
        if !engineLogs.isEmpty {
            lines.append("")
            lines.append("Логи движка (последние записи):")
            lines.append(contentsOf: engineLogs.suffix(40))
        }
        return lines.joined(separator: "\n")
    }

    func buildLogExportText() async -> String {
        let report = await buildDiagnosticsReport()
        let allLogs = await ByeDPIEngine.shared.getLogs()
        return report + "\n\n=== FULL ENGINE LOG ===\n" + allLogs.joined(separator: "\n")
    }

    // MARK: - Isolated Serial Strategy Tester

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
        Task {
            await ByeDPIEngine.shared.stop()
            isTesting = false
        }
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
        let candidates = activeSourceStrategies
        let domainsToTest = enabledDomains.isEmpty
            ? ["youtube.com", "youtu.be", "googlevideo.com"]
            : enabledDomains

        let reqPerDomain = max(1, testRequestsPerDomain)
        let totalPerStrat = domainsToTest.count * reqPerDomain

        testResults = candidates.enumerated().map { idx, raw in
            let resolved = CommandLineParser.resolvePlaceholders(raw, fakeSNI: testFakeSNI)
            return StrategyTestItem(
                index: idx + 1,
                strategy: resolved,
                effectiveStrategy: nil,
                successCount: 0,
                totalCount: totalPerStrat,
                avgLatencyMs: 0,
                domainResults: domainsToTest.map { DomainProbeResult(domain: $0, successCount: 0, totalCount: reqPerDomain) },
                errorNote: nil
            )
        }

        testCompletedOnce = false
        testCurrentIndex = 0
        testTotalCount = candidates.count
        isTesting = true

        let baseTestPort = (port >= 11000 && port < 11200) ? 12080 : 11080
        let timeoutSec = TimeInterval(max(2, testTimeoutSec))
        let delayNs = UInt64(max(0, testDelaySec)) * 300_000_000
        let maxParallel = max(1, min(24, testMaxParallel))
        let fakeSNI = testFakeSNI
        let v6 = ipv6Enabled
        let dns = resolvedDNSIP
        let bq = blockQUIC

        testerTask = Task {
            for idx in candidates.indices {
                if Task.isCancelled { break }

                let rawStrat = candidates[idx]
                let resolvedStrat = CommandLineParser.resolvePlaceholders(rawStrat, fakeSNI: fakeSNI)
                let cardID = testResults.first(where: { $0.index == idx + 1 })?.id

                testCurrentIndex = idx + 1

                let currentPort = baseTestPort + (idx % 50)
                let startOutcome = await ByeDPIEngine.shared.start(
                    listenIP: "127.0.0.1",
                    port: currentPort,
                    strategy: resolvedStrat,
                    fakeSNI: fakeSNI,
                    ipv6Enabled: v6,
                    dnsIP: dns,
                    blockQUIC: bq,
                    filterMode: .none,
                    enabledDomains: []
                )

                if let err = startOutcome.error {
                    await ByeDPIEngine.shared.stop()
                    if let cid = cardID, let pos = testResults.firstIndex(where: { $0.id == cid }) {
                        testResults[pos].errorNote = err
                    }
                    continue
                }

                if Task.isCancelled {
                    await ByeDPIEngine.shared.stop()
                    break
                }

                if let cid = cardID, let pos = testResults.firstIndex(where: { $0.id == cid }) {
                    testResults[pos].effectiveStrategy = startOutcome.adaptedStrategy
                }

                let avgMs = await probeDomainsIsolated(
                    cardID: cardID,
                    domains: domainsToTest,
                    requestsPerDomain: reqPerDomain,
                    proxyPort: currentPort,
                    timeout: timeoutSec,
                    maxConcurrent: maxParallel
                )

                await ByeDPIEngine.shared.stop()

                if Task.isCancelled { break }

                if let cid = cardID, let pos = testResults.firstIndex(where: { $0.id == cid }) {
                    testResults[pos].avgLatencyMs = avgMs
                }

                withAnimation(.easeInOut(duration: 0.2)) {
                    let testedPrefix = testResults.filter { $0.index <= idx + 1 }.sorted { lhs, rhs in
                        if lhs.successCount != rhs.successCount {
                            return lhs.successCount > rhs.successCount
                        }
                        return lhs.avgLatencyMs < rhs.avgLatencyMs
                    }
                    let untestedSuffix = testResults.filter { $0.index > idx + 1 }.sorted { $0.index < $1.index }
                    testResults = testedPrefix + untestedSuffix
                }

                if delayNs > 0 && idx + 1 < candidates.count {
                    try? await Task.sleep(nanoseconds: delayNs)
                }
            }

            await ByeDPIEngine.shared.stop()
            testCompletedOnce = true
            isTesting = false
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    private func probeDomainsIsolated(
        cardID: UUID?,
        domains: [String],
        requestsPerDomain: Int,
        proxyPort: Int,
        timeout: TimeInterval,
        maxConcurrent: Int
    ) async -> Int {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.httpMaximumConnectionsPerHost = 1
        config.connectionProxyDictionary = [
            "SOCKSEnable": 1,
            kCFStreamPropertySOCKSProxyHost as String: "127.0.0.1",
            kCFStreamPropertySOCKSProxyPort as String: proxyPort,
            kCFStreamPropertySOCKSVersion as String: kCFStreamSocketSOCKSVersion5
        ]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        var jobs: [(domainIndex: Int, domain: String)] = []
        for (dIdx, dom) in domains.enumerated() {
            for _ in 0..<requestsPerDomain {
                jobs.append((dIdx, dom))
            }
        }

        var totalSuccess = 0
        var totalLatencyMs = 0

        await withTaskGroup(of: (Int, Bool, Int).self) { group in
            var nextJob = 0
            let initial = min(maxConcurrent, jobs.count)
            for _ in 0..<initial {
                let job = jobs[nextJob]
                nextJob += 1
                group.addTask {
                    let res = await Self.singleProbe(domain: job.domain, session: session)
                    return (job.domainIndex, res.0, res.1)
                }
            }

            while let (dIdx, ok, ms) = await group.next() {
                if Task.isCancelled { break }
                if ok {
                    totalSuccess += 1
                    totalLatencyMs += ms
                    if let cid = cardID, let pos = testResults.firstIndex(where: { $0.id == cid }) {
                        testResults[pos].successCount += 1
                        if dIdx < testResults[pos].domainResults.count {
                            testResults[pos].domainResults[dIdx].successCount += 1
                        }
                    }
                }
                if nextJob < jobs.count && !Task.isCancelled {
                    let job = jobs[nextJob]
                    nextJob += 1
                    group.addTask {
                        let res = await Self.singleProbe(domain: job.domain, session: session)
                        return (job.domainIndex, res.0, res.1)
                    }
                }
            }
        }

        return totalSuccess > 0 ? totalLatencyMs / totalSuccess : 0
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

    // MARK: - Actions & Persistence

    func applyStrategy(_ strategy: String, restartIfConnected: Bool = true) {
        useCommandLine = true
        commandLineArgs = CommandLineParser.resolvePlaceholders(strategy, fakeSNI: testFakeSNI)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        showBanner(t("Стратегия применена", "Strategy applied"))
        if restartIfConnected && isConnected {
            Task {
                await disconnect()
                await connect()
            }
        }
    }

    func importLocalStrategiesFromText(_ raw: String) {
        let parsed = Self.parseStrategiesText(raw)
        guard !parsed.isEmpty else {
            showBanner(t("Список стратегий пуст", "Strategy list is empty"))
            return
        }
        localStrategiesText = parsed.joined(separator: "\n")
        strategySource = .local
        useCustomTestStrategies = false
        showBanner("\(t("Загружено стратегий", "Loaded strategies")): \(parsed.count)")
    }

    func resetToDefaults() {
        language = .auto
        theme = .system
        mode = hasTunnelExtension ? .vpn : .proxy
        dnsProvider = .cloudflare
        customDNS = "1.1.1.1"
        ipv6Enabled = false
        blockQUIC = true
        filterMode = .none
        backgroundKeepalive = true
        autoConnectOnLaunch = false
        useCommandLine = true
        standardUI = StandardUIConfig()
        strategySource = .unofficial
        commandLineArgs = DefaultPresets.unofficialStrategies[0]
        localStrategiesText = DefaultPresets.unofficialStrategies.joined(separator: "\n")
        listenIP = "127.0.0.1"
        port = 1080
        domainLists = DefaultPresets.domainLists
        testDelaySec = 1
        testRequestsPerDomain = 1
        testMaxParallel = 20
        testTimeoutSec = 5
        testFakeSNI = "google.com"
        useCustomTestStrategies = false
        customTestStrategiesText = DefaultPresets.officialRomanvhtStrategies.joined(separator: "\n")
        showBanner(t("Настройки сброшены", "Settings reset"))
    }

    func makeExportData() -> ExportableSettings {
        ExportableSettings(
            language: language,
            theme: theme,
            mode: mode,
            dnsProvider: dnsProvider,
            customDNS: customDNS,
            ipv6Enabled: ipv6Enabled,
            blockQUIC: blockQUIC,
            filterMode: filterMode,
            backgroundKeepalive: backgroundKeepalive,
            autoConnectOnLaunch: autoConnectOnLaunch,
            useCommandLine: useCommandLine,
            commandLineArgs: commandLineArgs,
            standardUI: standardUI,
            listenIP: listenIP,
            port: port,
            strategySource: strategySource,
            localStrategiesText: localStrategiesText,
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
        if let m = s.mode { mode = hasTunnelExtension ? m : .proxy }
        dnsProvider = s.dnsProvider
        customDNS = s.customDNS
        ipv6Enabled = s.ipv6Enabled
        blockQUIC = s.blockQUIC ?? true
        filterMode = s.filterMode
        backgroundKeepalive = s.backgroundKeepalive
        autoConnectOnLaunch = s.autoConnectOnLaunch
        useCommandLine = s.useCommandLine
        commandLineArgs = s.commandLineArgs
        standardUI = s.standardUI
        listenIP = s.listenIP
        port = s.port
        strategySource = s.strategySource
        localStrategiesText = s.localStrategiesText
        domainLists = s.domainLists
        testDelaySec = s.testDelaySec
        testRequestsPerDomain = s.testRequestsPerDomain
        testMaxParallel = s.testMaxParallel
        testTimeoutSec = s.testTimeoutSec
        testFakeSNI = s.testFakeSNI
        useCustomTestStrategies = s.useCustomTestStrategies
        customTestStrategiesText = s.customTestStrategiesText
        showBanner(t("Настройки импортированы", "Settings imported"))
    }

    func showBanner(_ message: String) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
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

    private func syncSharedDefaults() {
        guard let shared = UserDefaults(suiteName: Self.appGroupID) else { return }
        shared.set(listenIP, forKey: "bbdpi.listenIP")
        shared.set(port, forKey: "bbdpi.port")
        shared.set(CommandLineParser.resolvePlaceholders(commandLineArgs, fakeSNI: testFakeSNI), forKey: "bbdpi.strategy")
        shared.set(ipv6Enabled, forKey: "bbdpi.ipv6")
        shared.set(blockQUIC, forKey: "bbdpi.blockQUIC")
        shared.set(dnsProvider == .system, forKey: "bbdpi.dnsSystem")
        shared.set(resolvedDNSIP, forKey: "bbdpi.dnsIP")
        shared.set(true, forKey: "bbdpi.compatFallback")
        shared.set(filterMode.rawValue, forKey: "bbdpi.filterMode")
        shared.set(enabledDomains, forKey: "bbdpi.enabledDomains")
    }

    private func persist() {
        guard didBootstrap else { return }
        if let data = try? JSONEncoder().encode(makeExportData()) {
            UserDefaults.standard.set(data, forKey: "bbdpi.settings.v4")
        }
        syncSharedDefaults()
    }

    private func loadPersisted() {
        let data = UserDefaults.standard.data(forKey: "bbdpi.settings.v4")
            ?? UserDefaults.standard.data(forKey: "bbdpi.settings.v3")
        guard let data, let saved = try? JSONDecoder().decode(ExportableSettings.self, from: data) else {
            mode = hasTunnelExtension ? .vpn : .proxy
            return
        }
        language = saved.language
        theme = saved.theme
        mode = saved.mode ?? (hasTunnelExtension ? .vpn : .proxy)
        dnsProvider = saved.dnsProvider
        customDNS = saved.customDNS
        ipv6Enabled = saved.ipv6Enabled
        blockQUIC = saved.blockQUIC ?? true
        filterMode = saved.filterMode
        backgroundKeepalive = saved.backgroundKeepalive
        autoConnectOnLaunch = saved.autoConnectOnLaunch
        useCommandLine = saved.useCommandLine
        commandLineArgs = saved.commandLineArgs
        standardUI = saved.standardUI
        listenIP = saved.listenIP
        port = saved.port
        strategySource = saved.strategySource
        localStrategiesText = saved.localStrategiesText
        domainLists = saved.domainLists
        testDelaySec = saved.testDelaySec
        testRequestsPerDomain = saved.testRequestsPerDomain
        testMaxParallel = saved.testMaxParallel
        testTimeoutSec = saved.testTimeoutSec
        testFakeSNI = saved.testFakeSNI
        useCustomTestStrategies = saved.useCustomTestStrategies
        customTestStrategiesText = saved.customTestStrategiesText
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
    @Environment(\.colorScheme) private var colorScheme
    @State private var path: [AppRoute] = []
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var showLogExporter = false
    @State private var exportedLogText = ""

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        ZStack(alignment: .bottom) {
            NavigationStack(path: $path) {
                HomeScreen(
                    path: $path,
                    onSaveLogs: {
                        Task {
                            exportedLogText = await store.buildLogExportText()
                            showLogExporter = true
                        }
                    }
                )
                .navigationDestination(for: AppRoute.self) { route in
                    switch route {
                    case .editor:
                        CommandLineEditorScreen(
                            onExport: { showExporter = true },
                            onImport: { showImporter = true }
                        )
                    case .settings:
                        SettingsScreen(
                            path: $path,
                            onExport: { showExporter = true },
                            onImport: { showImporter = true }
                        )
                    case .tester:
                        StrategyTesterScreen(path: $path)
                    case .testerSettings:
                        TesterSettingsScreen(path: $path)
                    case .domainLists:
                        DomainListsScreen()
                    case .standardEditor:
                        StandardEditorScreen(
                            onExport: { showExporter = true },
                            onImport: { showImporter = true }
                        )
                    }
                }
            }
            .tint(pal.textPrimary)

            if let notice = store.bannerNotice {
                Text(notice)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(pal.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(pal.surfaceHi)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(pal.accent.opacity(0.45), lineWidth: 0.75)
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
                store.showBanner(store.t("Настройки экспортированы", "Settings exported"))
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
                    store.showBanner(store.t("Неверный формат JSON", "Invalid JSON format"))
                }
            }
        }
        .fileExporter(
            isPresented: $showLogExporter,
            document: PlainTextDocument(text: exportedLogText),
            contentType: .plainText,
            defaultFilename: "byebyedpi-logs"
        ) { result in
            if case .success = result {
                store.showBanner(store.t("Логи сохранены", "Logs saved"))
            }
        }
    }
}

private struct SettingsDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var settings: ExportableSettings

    init(settings: ExportableSettings) { self.settings = settings }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        settings = try JSONDecoder().decode(ExportableSettings.self, from: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return FileWrapper(regularFileWithContents: try encoder.encode(settings))
    }
}

private struct PlainTextDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    var text: String

    init(text: String) { self.text = text }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let str = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        text = str
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

// MARK: - Home Screen

private struct HomeScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.colorScheme) private var colorScheme
    @Binding var path: [AppRoute]
    let onSaveLogs: () -> Void

    @State private var showStrategyPicker = false
    @State private var showDiagnostics = false
    @State private var diagnosticsText = ""

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        ZStack {
            pal.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Text("ByeByeDPI")
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(pal.textPrimary)

                    Spacer()

                    Menu {
                        Button(store.t("Диагностика", "Diagnostics")) {
                            Task {
                                diagnosticsText = await store.buildDiagnosticsReport()
                                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                    showDiagnostics = true
                                }
                            }
                        }
                        Button(store.t("Сохранить логи", "Save logs"), action: onSaveLogs)
                        Button(store.t("Остановить", "Stop")) {
                            Task { await store.stopAllFromMenu() }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .rotationEffect(.degrees(90))
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(pal.textPrimary)
                            .frame(width: 36, height: 36)
                            .contentShape(Rectangle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 12)

                Spacer()

                VStack(spacing: 14) {
                    Button {
                        Task { await store.toggleConnection() }
                    } label: {
                        ZStack {
                            if store.isConnected {
                                Circle()
                                    .stroke(pal.connectedGreen.opacity(0.24), lineWidth: 10)
                                    .frame(width: 150, height: 150)
                                    .transition(.scale.combined(with: .opacity))
                            }

                            Circle()
                                .fill(store.isConnected ? pal.connectedGreen : pal.accent)
                                .frame(width: 136, height: 136)
                                .shadow(
                                    color: store.isConnected ? pal.connectedGreen.opacity(0.32) : .clear,
                                    radius: 20
                                )

                            if store.isTransitioning {
                                ProgressView()
                                    .tint(store.isConnected ? .white : pal.powerIconIdle)
                                    .scaleEffect(1.3)
                            } else {
                                Image(systemName: "power")
                                    .font(.system(size: 52, weight: .regular))
                                    .foregroundStyle(store.isConnected ? Color.white : pal.powerIconIdle)
                            }
                        }
                        .scaleEffect(store.isTransitioning ? 0.96 : 1.0)
                    }
                    .buttonStyle(.plain)
                    .animation(.spring(response: 0.34, dampingFraction: 0.78), value: store.isConnected)
                    .animation(.easeInOut(duration: 0.2), value: store.isTransitioning)

                    Text(store.statusHeadline)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(store.isConnected ? pal.textPrimary : pal.textSecondary)
                        .padding(.top, 6)

                    Text(verbatim: "\(store.listenIP):\(String(store.port))")
                        .font(.system(size: 14, weight: .regular))
                        .monospacedDigit()
                        .foregroundStyle(pal.textSecondary)

                    Button {
                        showStrategyPicker = true
                    } label: {
                        Text(verbatim: store.commandLineArgs)
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(pal.textPrimary.opacity(0.92))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .frame(maxWidth: 276)
                            .background(
                                Capsule()
                                    .fill(pal.surface)
                            )
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 4)
                }

                Spacer()

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 14),
                        GridItem(.flexible(), spacing: 14)
                    ],
                    spacing: 14
                ) {
                    HomeTileButton(icon: "slider.horizontal.3", title: store.t("Редактор", "Editor")) {
                        path.append(store.useCommandLine ? .editor : .standardEditor)
                    }
                    HomeTileButton(icon: "gearshape.fill", title: store.t("Настройки", "Settings")) {
                        path.append(.settings)
                    }
                    HomeTileButton(icon: "speedometer", title: store.t("Подбор", "Test")) {
                        path.append(.tester)
                    }
                    HomeTileButton(icon: "line.3.horizontal.decrease", title: store.t("Списки", "Lists")) {
                        path.append(.domainLists)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 22)
            }

            if showDiagnostics {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.18)) { showDiagnostics = false }
                    }

                VStack(alignment: .leading, spacing: 16) {
                    Text(store.t("Диагностика", "Diagnostics"))
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(pal.textPrimary)

                    ScrollView {
                        Text(verbatim: diagnosticsText)
                            .font(.system(size: 13))
                            .foregroundStyle(pal.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 380)

                    HStack(spacing: 22) {
                        Spacer()
                        Button(store.t("Отмена", "Cancel")) {
                            withAnimation(.easeInOut(duration: 0.18)) { showDiagnostics = false }
                        }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(pal.accent)

                        Button(store.t("Копировать", "Copy")) {
                            UIPasteboard.general.string = diagnosticsText
                            withAnimation(.easeInOut(duration: 0.18)) { showDiagnostics = false }
                            store.showBanner(store.t("Диагностика скопирована", "Diagnostics copied"))
                        }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(pal.accent)
                    }
                }
                .padding(24)
                .frame(maxWidth: 340)
                .background(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(pal.dialog)
                )
                .padding(.horizontal, 20)
                .transition(.scale(scale: 0.94).combined(with: .opacity))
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
    @Environment(\.colorScheme) private var colorScheme
    let icon: String
    let title: String
    let action: () -> Void

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            VStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(pal.accent)

                Text(title)
                    .font(.system(size: 14, weight: .regular))
                    .foregroundStyle(pal.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 108)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(pal.bgElevated)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct StrategyQuickPickerSheet: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @State private var showStratsImporter = false

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        NavigationStack {
            ZStack {
                pal.bg.ignoresSafeArea()
                VStack(spacing: 0) {
                    Picker("Источник", selection: $store.strategySource) {
                        Text("romanvht").tag(StrategySource.official)
                        Text("Returner-w0wer").tag(StrategySource.unofficial)
                        Text(store.t("Локальный", "Local")).tag(StrategySource.local)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)

                    if store.strategySource == .local {
                        HStack(spacing: 12) {
                            Button {
                                showStratsImporter = true
                            } label: {
                                Label(store.t("Файл *.strats", "*.strats file"), systemImage: "doc")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(pal.accent)
                            }
                            Spacer()
                            Button {
                                if let clip = UIPasteboard.general.string {
                                    store.importLocalStrategiesFromText(clip)
                                }
                            } label: {
                                Label(store.t("Из буфера", "From clipboard"), systemImage: "doc.on.clipboard")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(pal.accent)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                    }

                    ScrollView {
                        VStack(spacing: 10) {
                            ForEach(Array(store.activeSourceStrategies.enumerated()), id: \.offset) { idx, rawStrat in
                                let resolved = CommandLineParser.resolvePlaceholders(rawStrat, fakeSNI: store.testFakeSNI)
                                let isSelected = store.commandLineArgs == resolved
                                Button {
                                    store.applyStrategy(resolved)
                                    dismiss()
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text("#\(idx + 1)")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(isSelected ? pal.accent : pal.textPrimary)
                                            Spacer()
                                            if isSelected {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundStyle(pal.accent)
                                            }
                                        }
                                        Text(verbatim: resolved)
                                            .font(.system(size: 12, design: .monospaced))
                                            .foregroundStyle(pal.textSecondary)
                                            .multilineTextAlignment(.leading)
                                    }
                                    .padding(14)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(pal.surface)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                    .strokeBorder(isSelected ? pal.accent.opacity(0.6) : .clear, lineWidth: 1)
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .navigationTitle(store.t("Выбор стратегии", "Select strategy"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(store.t("Готово", "Done")) { dismiss() }
                        .foregroundStyle(pal.accent)
                }
            }
            .fileImporter(
                isPresented: $showStratsImporter,
                allowedContentTypes: [.data, .plainText]
            ) { result in
                if case .success(let url) = result {
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    if let text = try? String(contentsOf: url, encoding: .utf8) {
                        store.importLocalStrategiesFromText(text)
                    } else {
                        store.showBanner(store.t("Не удалось прочитать файл", "Failed to read file"))
                    }
                }
            }
        }
    }
}

// MARK: - Command-Line Editor

private struct CommandLineEditorScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    let onExport: () -> Void
    let onImport: () -> Void

    @State private var showEditDialog = false
    @State private var draftArgs = ""

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        ZStack {
            pal.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                BBDNavHeader(title: store.t("Настройки", "Settings"), onBack: { dismiss() }) {
                    Menu {
                        Button(store.t("Экспорт настроек", "Export settings"), action: onExport)
                        Button(store.t("Импорт настроек", "Import settings"), action: onImport)
                        Button(store.t("Сбросить настройки", "Reset settings"), role: .destructive) {
                            store.resetToDefaults()
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .rotationEffect(.degrees(90))
                            .foregroundStyle(pal.textPrimary)
                            .frame(width: 34, height: 34)
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Button {
                            draftArgs = store.commandLineArgs
                            withAnimation(.easeInOut(duration: 0.18)) { showEditDialog = true }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(store.t("Аргументы командной строки", "Command line arguments"))
                                    .font(.system(size: 16, weight: .regular))
                                    .foregroundStyle(pal.textPrimary)

                                Text(verbatim: store.commandLineArgs.isEmpty ? store.t("Не задано", "Not set") : store.commandLineArgs)
                                    .font(.system(size: 14))
                                    .foregroundStyle(pal.textSecondary)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 28) {
                            Button(store.t("Очистить", "Clear")) {
                                store.commandLineArgs = ""
                            }
                            .font(.system(size: 15))
                            .foregroundStyle(pal.textSecondary)

                            Button(store.t("Вставить", "Paste")) {
                                if let pasted = UIPasteboard.general.string {
                                    store.applyStrategy(pasted)
                                }
                            }
                            .font(.system(size: 15))
                            .foregroundStyle(pal.textSecondary)

                            Spacer()
                        }
                        .padding(.top, 2)

                        Divider().overlay(pal.divider).padding(.vertical, 8)

                        Text("\(store.strategySource.rawValue) (\(store.activeSourceStrategies.count))")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(pal.accent)

                        ForEach(Array(store.activeSourceStrategies.enumerated()), id: \.offset) { idx, rawStrat in
                            let strat = CommandLineParser.resolvePlaceholders(rawStrat, fakeSNI: store.testFakeSNI)
                            let selected = store.commandLineArgs == strat
                            Button {
                                store.applyStrategy(strat)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("#\(idx + 1)")
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(selected ? pal.accent : pal.textPrimary)
                                        Spacer()
                                        if selected {
                                            Text(store.t("Активна", "Active"))
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(pal.accent)
                                        }
                                    }
                                    Text(verbatim: strat)
                                        .font(.system(size: 12, design: .monospaced))
                                        .foregroundStyle(pal.textSecondary)
                                        .lineLimit(3)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(selected ? pal.surfaceHi : pal.bgElevated)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .strokeBorder(selected ? pal.accent.opacity(0.5) : .clear, lineWidth: 1)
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

            if showEditDialog {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation(.easeInOut(duration: 0.18)) { showEditDialog = false } }

                TextInputDialogCard(
                    title: store.t("Аргументы командной строки", "Command line arguments"),
                    placeholder: "-o1 -s1+s -r-5+se",
                    text: $draftArgs,
                    keyboard: .asciiCapable,
                    onSave: {
                        store.applyStrategy(draftArgs)
                        withAnimation(.easeInOut(duration: 0.18)) { showEditDialog = false }
                    },
                    onCancel: {
                        withAnimation(.easeInOut(duration: 0.18)) { showEditDialog = false }
                    }
                )
                .transition(.scale(scale: 0.94).combined(with: .opacity))
            }
        }
        .navigationBarHidden(true)
    }
}

// MARK: - Standard UI Editor

private enum StandardDialogField: Identifiable {
    case maxConn, bufferSize, defaultTTL, desyncMethod, splitPos, fakeTTL, fakeOffset, fakeSNI, oobData, tlsPos
    var id: Int { hashValue }
}

private struct StandardEditorScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    let onExport: () -> Void
    let onImport: () -> Void

    @State private var activeDialog: StandardDialogField? = nil
    @State private var inputBuffer: String = ""

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        ZStack {
            pal.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                BBDNavHeader(title: store.t("Настройки", "Settings"), onBack: { dismiss() }) {
                    Menu {
                        Button(store.t("Экспорт настроек", "Export settings"), action: onExport)
                        Button(store.t("Импорт настроек", "Import settings"), action: onImport)
                        Button(store.t("Сбросить настройки", "Reset settings"), role: .destructive) {
                            store.standardUI = StandardUIConfig()
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .rotationEffect(.degrees(90))
                            .foregroundStyle(pal.textPrimary)
                            .frame(width: 34, height: 34)
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHeader("ByeDPI")

                        SettingsRow(icon: nil, title: store.t("Макс. соединений", "Max connections"), subtitle: store.standardUI.maxConnections) {
                            inputBuffer = store.standardUI.maxConnections
                            activeDialog = .maxConn
                        }
                        SettingsRow(icon: nil, title: store.t("Размер буфера", "Buffer size"), subtitle: store.standardUI.bufferSize) {
                            inputBuffer = store.standardUI.bufferSize
                            activeDialog = .bufferSize
                        }
                        SettingsToggleRow(icon: nil, title: store.t("Без домена (-N)", "No domain (-N)"), isOn: $store.standardUI.noDomain)
                        SettingsToggleRow(icon: nil, title: store.t("Свой TTL", "Custom TTL"), isOn: $store.standardUI.customTTL)
                        SettingsRow(icon: nil, title: store.t("TTL по умолчанию", "Default TTL"), subtitle: store.standardUI.defaultTTL, disabled: !store.standardUI.customTTL) {
                            inputBuffer = store.standardUI.defaultTTL
                            activeDialog = .defaultTTL
                        }

                        Divider().overlay(pal.divider).padding(.vertical, 8)
                        SectionHeader(store.t("Десинхронизация", "Desync"))

                        SettingsToggleRow(icon: nil, title: "HTTP", isOn: $store.standardUI.desyncHttp)
                        SettingsToggleRow(icon: nil, title: "HTTPS (TLS)", isOn: $store.standardUI.desyncHttps)
                        SettingsToggleRow(icon: nil, title: "UDP", isOn: $store.standardUI.desyncUdp)

                        SettingsRow(icon: nil, title: store.t("Метод десинхронизации", "Desync method"), subtitle: store.standardUI.desyncMethod.rawValue) {
                            activeDialog = .desyncMethod
                        }
                        SettingsRow(icon: nil, title: store.t("Позиция разделения", "Split position"), subtitle: store.standardUI.splitPosition) {
                            inputBuffer = store.standardUI.splitPosition
                            activeDialog = .splitPos
                        }
                        SettingsToggleRow(icon: nil, title: store.t("Разделение в хосте (+h)", "Split at host (+h)"), isOn: $store.standardUI.splitAtHost)
                        SettingsRow(icon: nil, title: "OOB data", subtitle: store.standardUI.oobData) {
                            inputBuffer = store.standardUI.oobData
                            activeDialog = .oobData
                        }

                        Divider().overlay(pal.divider).padding(.vertical, 8)
                        SectionHeader("HTTP / TLS")

                        SettingsToggleRow(icon: nil, title: store.t("Смешанный регистр Host", "Mixed case Host"), isOn: $store.standardUI.hostMixedCase)
                        SettingsToggleRow(icon: nil, title: store.t("Смешанный регистр домена", "Mixed case Domain"), isOn: $store.standardUI.domainMixedCase)
                        SettingsToggleRow(icon: nil, title: store.t("Удалить пробелы в Host", "Remove Host spaces"), isOn: $store.standardUI.hostRemoveSpaces)
                        SettingsToggleRow(icon: nil, title: store.t("Разделение TLS-записи", "TLS record split"), isOn: $store.standardUI.tlsRecordSplit)
                        SettingsRow(icon: nil, title: store.t("Позиция TLS-записи", "TLS record split pos"), subtitle: store.standardUI.tlsRecordSplitPosition, disabled: !store.standardUI.tlsRecordSplit) {
                            inputBuffer = store.standardUI.tlsRecordSplitPosition
                            activeDialog = .tlsPos
                        }
                        SettingsToggleRow(icon: nil, title: store.t("Разделение TLS в SNI (+s)", "TLS split at SNI (+s)"), isOn: $store.standardUI.tlsRecordSplitAtSNI)
                    }
                    .padding(.bottom, 28)
                }
            }

            if let field = activeDialog {
                Color.black.opacity(0.55)
                    .ignoresSafeArea()
                    .onTapGesture { activeDialog = nil }

                if field == .desyncMethod {
                    RadioDialogCard(
                        title: store.t("Метод десинхронизации", "Desync method"),
                        options: DesyncMethod.allCases,
                        selected: store.standardUI.desyncMethod,
                        label: { $0.rawValue },
                        onSelect: { method in
                            store.standardUI.desyncMethod = method
                            activeDialog = nil
                        },
                        onCancel: { activeDialog = nil }
                    )
                } else {
                    TextInputDialogCard(
                        title: titleFor(field),
                        placeholder: "",
                        text: $inputBuffer,
                        keyboard: field == .fakeSNI || field == .splitPos || field == .tlsPos || field == .oobData ? .asciiCapable : .numberPad,
                        onSave: {
                            applyStandard(field)
                            activeDialog = nil
                        },
                        onCancel: { activeDialog = nil }
                    )
                }
            }
        }
        .navigationBarHidden(true)
    }

    private func titleFor(_ f: StandardDialogField) -> String {
        switch f {
        case .maxConn: return store.t("Макс. соединений", "Max connections")
        case .bufferSize: return store.t("Размер буфера", "Buffer size")
        case .defaultTTL: return "TTL"
        case .splitPos: return store.t("Позиция разделения", "Split position")
        case .fakeTTL: return "Fake TTL"
        case .fakeOffset: return "Fake offset"
        case .fakeSNI: return "Fake SNI"
        case .oobData: return "OOB data"
        case .tlsPos: return store.t("Позиция TLS-записи", "TLS split position")
        default: return ""
        }
    }

    private func applyStandard(_ f: StandardDialogField) {
        let t = inputBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        switch f {
        case .maxConn: store.standardUI.maxConnections = t
        case .bufferSize: store.standardUI.bufferSize = t
        case .defaultTTL: store.standardUI.defaultTTL = t
        case .splitPos: store.standardUI.splitPosition = t
        case .fakeTTL: store.standardUI.fakeTTL = t
        case .fakeOffset: store.standardUI.fakeOffset = t
        case .fakeSNI: store.standardUI.fakeSNI = t
        case .oobData: store.standardUI.oobData = t
        case .tlsPos: store.standardUI.tlsRecordSplitPosition = t
        default: break
        }
    }
}

// MARK: - Settings Screen

private enum ActiveSettingsDialog: Identifiable {
    case language
    case theme
    case mode
    case dns
    case customDNS
    case filter
    case strategySource
    case localSourceMenu
    case listenIP
    case port

    var id: Int { hashValue }
}

private struct SettingsScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Binding var path: [AppRoute]
    let onExport: () -> Void
    let onImport: () -> Void

    @State private var dialog: ActiveSettingsDialog? = nil
    @State private var textInput: String = ""
    @State private var showStratsImporter = false

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        ZStack {
            pal.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                BBDNavHeader(title: store.t("Настройки", "Settings"), onBack: { dismiss() }) {
                    Menu {
                        Button(store.t("Экспорт настроек", "Export settings"), action: onExport)
                        Button(store.t("Импорт настроек", "Import settings"), action: onImport)
                        Button(store.t("Сбросить настройки", "Reset settings"), role: .destructive) {
                            store.resetToDefaults()
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .rotationEffect(.degrees(90))
                            .foregroundStyle(pal.textPrimary)
                            .frame(width: 34, height: 34)
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        SectionHeader(store.t("Общие", "General"))

                        SettingsRow(icon: "globe", title: store.t("Язык", "Language"), subtitle: store.language.rawValue) {
                            dialog = .language
                        }
                        SettingsRow(icon: "paintpalette.fill", title: store.t("Тема", "Theme"), subtitle: store.theme.rawValue) {
                            dialog = .theme
                        }
                        SettingsRow(
                            icon: "key.fill",
                            title: store.t("Режим", "Mode"),
                            subtitle: store.hasTunnelExtension ? store.mode.rawValue : "\(store.mode.rawValue) (\(store.t("только прокси-сборка", "proxy-only build")))"
                        ) {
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
                        SettingsToggleRow(
                            icon: "shield.slash.fill",
                            title: store.t("Блокировать QUIC (UDP 443)", "Block QUIC (UDP 443)"),
                            subtitle: store.t("Переключает Safari и YouTube на TCP", "Forces Safari and YouTube onto TCP"),
                            isOn: $store.blockQUIC
                        )
                        SettingsRow(
                            icon: "line.3.horizontal.decrease",
                            title: store.t("Фильтр доменов", "Domain filter"),
                            subtitle: store.filterMode == .none ? store.t("Нет", "None") : "\(store.filterMode.rawValue) (\(store.enabledDomains.count))"
                        ) {
                            dialog = .filter
                        }

                        Divider().overlay(pal.divider).padding(.vertical, 8)
                        SectionHeader(store.t("Автоматизация", "Automation"))

                        SettingsToggleRow(
                            icon: "power",
                            title: store.t("Работа в фоне (аудио keep-alive)", "Background keepalive"),
                            isOn: $store.backgroundKeepalive
                        )
                        SettingsToggleRow(
                            icon: "arrow.triangle.2.circlepath",
                            title: store.t("Автоматическое подключение при открытии ByeByeDPI", "Auto-connect on launch"),
                            isOn: $store.autoConnectOnLaunch
                        )

                        Divider().overlay(pal.divider).padding(.vertical, 8)
                        SectionHeader("ByeDPI")

                        SettingsToggleRow(
                            icon: "terminal.fill",
                            title: store.t("Использовать командную строку", "Use command line"),
                            isOn: $store.useCommandLine
                        )
                        SettingsRow(
                            icon: "slider.horizontal.3",
                            title: store.t("Стандартный редактор", "Standard editor"),
                            subtitle: nil,
                            disabled: store.useCommandLine
                        ) {
                            path.append(.standardEditor)
                        }
                        SettingsRow(
                            icon: "chevron.left.forwardslash.chevron.right",
                            title: store.t("Редактор командной строки", "Command line editor"),
                            subtitle: nil,
                            disabled: !store.useCommandLine
                        ) {
                            path.append(.editor)
                        }
                        SettingsRow(
                            icon: "speedometer",
                            title: store.t("Подбор стратегий", "Strategy test"),
                            subtitle: store.t("Тестирование работы подготовленных аргументов командной строки", "Test prepared command-line strategies")
                        ) {
                            path.append(.tester)
                        }
                        SettingsRow(
                            icon: "tray.full.fill",
                            title: store.t("Источник стратегий", "Strategy source"),
                            subtitle: store.strategySource.rawValue
                        ) {
                            dialog = .strategySource
                        }

                        Divider().overlay(pal.divider).padding(.vertical, 8)
                        SectionHeader(store.t("Прокси", "Proxy"))

                        SettingsRow(icon: "laptopcomputer", title: store.t("Прослушиваемый IP", "Listen IP"), subtitle: store.listenIP) {
                            textInput = store.listenIP
                            dialog = .listenIP
                        }
                        SettingsRow(icon: "clock", title: store.t("Порт", "Port"), subtitle: String(store.port)) {
                            textInput = String(store.port)
                            dialog = .port
                        }

                        Divider().overlay(pal.divider).padding(.vertical, 8)
                        SectionHeader(store.t("Списки", "Lists"))

                        SettingsRow(
                            icon: "folder.fill",
                            title: store.t("Списки доменов", "Domain lists"),
                            subtitle: store.enabledDomainListNames
                        ) {
                            path.append(.domainLists)
                        }

                        Divider().overlay(pal.divider).padding(.vertical, 8)
                        SectionHeader(store.t("О программе", "About"))

                        if let tgURL = URL(string: "https://t.me/byebyedpi_group") {
                            Link(destination: tgURL) {
                                SettingsRowContent(icon: "paperplane.fill", title: store.t("Группа Telegram", "Telegram group"), subtitle: nil)
                            }
                        }
                        if let ghURL = URL(string: "https://github.com/romanvht/ByeByeDPI") {
                            Link(destination: ghURL) {
                                SettingsRowContent(icon: "chevron.left.forwardslash.chevron.right", title: store.t("Исходный код", "Source code"), subtitle: nil)
                            }
                        }
                        if let guideURL = URL(string: "https://github.com/romanvht/ByeByeDPI#readme") {
                            Link(destination: guideURL) {
                                SettingsRowContent(icon: "book.fill", title: store.t("Инструкция", "Manual"), subtitle: nil)
                            }
                        }
                        SettingsRowContent(icon: "info.circle", title: "ByeByeDPI", subtitle: "1.8.2")
                        SettingsRowContent(icon: "info.circle", title: "ByeDPI", subtitle: "0.17.3")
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
        .fileImporter(
            isPresented: $showStratsImporter,
            allowedContentTypes: [.data, .plainText]
        ) { result in
            if case .success(let url) = result {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let text = try? String(contentsOf: url, encoding: .utf8) {
                    store.importLocalStrategiesFromText(text)
                } else {
                    store.showBanner(store.t("Не удалось прочитать файл", "Failed to read file"))
                }
            }
        }
    }

    @ViewBuilder
    private func dialogOverlay(for item: ActiveSettingsDialog) -> some View {
        switch item {
        case .language:
            RadioDialogCard(
                title: store.t("Язык", "Language"),
                options: AppLanguage.allCases,
                selected: store.language,
                label: { $0.rawValue },
                onSelect: { store.language = $0; dialog = nil },
                onCancel: { dialog = nil }
            )
        case .theme:
            RadioDialogCard(
                title: store.t("Тема", "Theme"),
                options: AppColorTheme.allCases,
                selected: store.theme,
                label: { $0.rawValue },
                onSelect: { store.theme = $0; dialog = nil },
                onCancel: { dialog = nil }
            )
        case .mode:
            RadioDialogCard(
                title: store.t("Режим", "Mode"),
                subtitle: store.hasTunnelExtension ? nil : store.t("VPN требует TrollStore или платный сертификат", "VPN requires TrollStore or paid cert"),
                options: store.hasTunnelExtension ? EngineMode.allCases : [.proxy],
                selected: store.mode,
                label: { $0.rawValue },
                onSelect: { newMode in
                    if newMode != store.mode && store.isConnected {
                        Task { await store.disconnect() }
                    }
                    store.mode = newMode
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
                title: store.t("Фильтр доменов", "Domain filter"),
                options: FilterMode.allCases,
                selected: store.filterMode,
                label: { $0.rawValue },
                onSelect: { store.filterMode = $0; dialog = nil },
                onCancel: { dialog = nil }
            )
        case .strategySource:
            RadioDialogCard(
                title: store.t("Источник стратегий", "Strategy source"),
                options: StrategySource.allCases,
                selected: store.strategySource,
                label: { $0.rawValue },
                onSelect: { src in
                    store.strategySource = src
                    store.useCustomTestStrategies = false
                    if src == .local {
                        dialog = .localSourceMenu
                    } else {
                        dialog = nil
                    }
                },
                onCancel: { dialog = nil }
            )
        case .localSourceMenu:
            VStack(alignment: .leading, spacing: 16) {
                Text(store.t("Локальный список стратегий", "Local strategy list"))
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(pal.textPrimary)

                Button {
                    dialog = nil
                    showStratsImporter = true
                } label: {
                    Label(store.t("Открыть файл *.strats", "Open *.strats file"), systemImage: "doc.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(pal.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                }

                Button {
                    if let clip = UIPasteboard.general.string {
                        store.importLocalStrategiesFromText(clip)
                    } else {
                        store.showBanner(store.t("Буфер обмена пуст", "Clipboard is empty"))
                    }
                    dialog = nil
                } label: {
                    Label(store.t("Вставить из буфера обмена", "Paste from clipboard"), systemImage: "doc.on.clipboard")
                        .font(.system(size: 15))
                        .foregroundStyle(pal.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                }

                HStack {
                    Spacer()
                    Button(store.t("Закрыть", "Close")) { dialog = nil }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(pal.textSecondary)
                }
            }
            .padding(24)
            .frame(maxWidth: 330)
            .background(RoundedRectangle(cornerRadius: 24).fill(pal.dialog))
            .padding(.horizontal, 24)
        case .customDNS:
            TextInputDialogCard(
                title: "DNS",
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
                title: store.t("Прослушиваемый IP", "Listen IP"),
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
                title: store.t("Порт", "Port"),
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

// MARK: - Material You Dialog Cards

private struct RadioDialogCard<T: Identifiable & Equatable>: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var store: AppStore
    let title: String
    var subtitle: String? = nil
    let options: [T]
    let selected: T
    let label: (T) -> String
    let onSelect: (T) -> Void
    let onCancel: () -> Void

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(pal.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(pal.textSecondary)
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
                                    .stroke(isSelected ? pal.accent : pal.textSecondary, lineWidth: 2)
                                    .frame(width: 20, height: 20)
                                if isSelected {
                                    Circle()
                                        .fill(pal.accent)
                                        .frame(width: 10, height: 10)
                                }
                            }
                            Text(label(option))
                                .font(.system(size: 16))
                                .foregroundStyle(pal.textPrimary)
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
                Button(store.t("Отмена", "Cancel")) { onCancel() }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(pal.accent)
            }
        }
        .padding(24)
        .frame(maxWidth: 330)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(pal.dialog)
        )
        .padding(.horizontal, 24)
    }
}

private struct TextInputDialogCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var store: AppStore
    let title: String
    let placeholder: String
    @Binding var text: String
    let keyboard: UIKeyboardType
    let onSave: () -> Void
    let onCancel: () -> Void

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title)
                .font(.system(size: 20, weight: .regular))
                .foregroundStyle(pal.textPrimary)

            VStack(spacing: 6) {
                TextField(placeholder, text: $text)
                    .keyboardType(keyboard)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .font(.system(size: 16))
                    .foregroundStyle(pal.textPrimary)
                    .padding(.vertical, 6)

                Rectangle()
                    .fill(pal.accent)
                    .frame(height: 1.5)
            }

            HStack(spacing: 20) {
                Spacer()
                Button(store.t("Отмена", "Cancel")) { onCancel() }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(pal.accent)
                Button(store.t("ОК", "OK")) { onSave() }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(pal.accent)
            }
        }
        .padding(24)
        .frame(maxWidth: 330)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(pal.dialog)
        )
        .padding(.horizontal, 24)
    }
}

// MARK: - Strategy Tester Screen

private struct StrategyTesterScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Binding var path: [AppRoute]
    @State private var expandedIds: Set<UUID> = []

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        ZStack {
            pal.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                BBDNavHeader(title: store.t("Подбор стратегий", "Strategy test"), onBack: {
                    if store.isTesting { store.stopTesting() }
                    dismiss()
                }) {
                    HStack(spacing: 14) {
                        Button {
                            let summary = store.testResults.map {
                                "[\($0.successCount)/\($0.totalCount)] \($0.effectiveStrategy ?? $0.strategy)"
                            }.joined(separator: "\n")
                            if !summary.isEmpty {
                                UIPasteboard.general.string = summary
                                store.showBanner(store.t("Результаты скопированы", "Results copied"))
                            }
                        } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 17))
                                .foregroundStyle(pal.textPrimary)
                        }

                        Button {
                            path.append(.testerSettings)
                        } label: {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(pal.textPrimary)
                        }
                    }
                }

                Button {
                    store.toggleTesting()
                } label: {
                    Text(store.isTesting ? store.t("ОСТАНОВИТЬ ПРОВЕРКУ", "STOP TEST") : store.t("НАЧАТЬ ПРОВЕРКУ", "START TEST"))
                        .font(.system(size: 14, weight: .medium))
                        .tracking(0.6)
                        .foregroundStyle(pal.powerIconIdle)
                        .padding(.horizontal, 26)
                        .frame(height: 44)
                        .background(
                            Capsule()
                                .fill(pal.accent)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 16)
                .padding(.bottom, 10)

                if store.isTesting {
                    Text("\(store.t("Проверка", "Checking")) \(store.testCurrentIndex)/\(store.testTotalCount)")
                        .font(.system(size: 14))
                        .monospacedDigit()
                        .foregroundStyle(pal.textSecondary)
                        .padding(.bottom, 10)
                } else if store.testCompletedOnce {
                    Text(store.t("Проверка завершена", "Test completed"))
                        .font(.system(size: 14))
                        .foregroundStyle(pal.textSecondary)
                        .padding(.bottom, 10)
                }

                if store.testResults.isEmpty {
                    Spacer()
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Данный раздел предоставляет возможность протестировать работу приложения с помощью набора заранее подготовленных команд.\nВ процессе тестирования система проверяет доступность различных сайтов через прокси, и вы можете наблюдать за ходом выполнения в режиме реального времени.")
                        Text("Обратите внимание, что результаты тестов могут быть полезны для предварительной оценки работы прокси, однако их успешное прохождение не гарантирует безупречную работу в реальных условиях.")
                    }
                    .font(.system(size: 14))
                    .foregroundStyle(pal.textSecondary)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 26)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(store.testResults) { item in
                                let isExpanded = expandedIds.contains(item.id)
                                let isActiveCard = store.isTesting && item.index == store.testCurrentIndex
                                let hasProgress = item.index <= store.testCurrentIndex || store.testCompletedOnce

                                VStack(alignment: .leading, spacing: 12) {
                                    Text(verbatim: item.effectiveStrategy ?? item.strategy)
                                        .font(.system(size: 14))
                                        .foregroundStyle(pal.textPrimary)
                                        .multilineTextAlignment(.leading)

                                    if hasProgress {
                                        HStack(spacing: 12) {
                                            GeometryReader { geo in
                                                ZStack(alignment: .leading) {
                                                    Capsule()
                                                        .fill(pal.track)
                                                        .frame(height: 4)
                                                    Capsule()
                                                        .fill(pal.accent)
                                                        .frame(
                                                            width: max(0, geo.size.width * item.progressFraction),
                                                            height: 4
                                                        )
                                                        .animation(.easeOut(duration: 0.2), value: item.progressFraction)
                                                }
                                            }
                                            .frame(height: 4)

                                            Text("\(item.successCount)/\(item.totalCount)")
                                                .font(.system(size: 14))
                                                .monospacedDigit()
                                                .foregroundStyle(pal.textPrimary)
                                        }

                                        if let err = item.errorNote {
                                            Text(err)
                                                .font(.system(size: 11))
                                                .foregroundStyle(pal.danger)
                                        }

                                        Button {
                                            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                                                if isExpanded {
                                                    expandedIds.remove(item.id)
                                                } else {
                                                    expandedIds.insert(item.id)
                                                }
                                            }
                                        } label: {
                                            HStack {
                                                Text(isExpanded ? store.t("Скрыть детали", "Hide details") : store.t("Показать детали", "Show details"))
                                                    .font(.system(size: 14))
                                                    .foregroundStyle(pal.accent)
                                                Spacer()
                                                Image(systemName: isExpanded ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(pal.textSecondary)
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)

                                        if isExpanded {
                                            VStack(spacing: 6) {
                                                ForEach(item.domainResults) { dom in
                                                    HStack {
                                                        Text(dom.domain)
                                                            .font(.system(size: 14))
                                                            .foregroundStyle(pal.textSecondary)
                                                            .lineLimit(1)
                                                        Spacer()
                                                        Text("\(dom.successCount)/\(dom.totalCount)")
                                                            .font(.system(size: 14))
                                                            .monospacedDigit()
                                                            .foregroundStyle(pal.textSecondary)
                                                    }
                                                }
                                            }
                                            .padding(.top, 2)

                                            HStack {
                                                Spacer()
                                                Button(store.t("Применить", "Apply")) {
                                                    store.applyStrategy(item.effectiveStrategy ?? item.strategy)
                                                }
                                                .font(.system(size: 14, weight: .medium))
                                                .foregroundStyle(pal.accent)
                                                .padding(.top, 4)
                                            }
                                        }
                                    }
                                }
                                .padding(16)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(pal.bgElevated)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                .strokeBorder(isActiveCard ? pal.accent.opacity(0.45) : .clear, lineWidth: 1)
                                        )
                                )
                                .onTapGesture {
                                    store.applyStrategy(item.effectiveStrategy ?? item.strategy)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 24)
                    }
                }
            }
        }
        .navigationBarHidden(true)
    }
}

// MARK: - Tester Settings Screen

private enum TesterFieldDialog: Identifiable {
    case delay, requests, parallel, timeout, sni, sourceSelect, customStrategies
    var id: Int { hashValue }
}

private struct TesterSettingsScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @Binding var path: [AppRoute]

    @State private var activeField: TesterFieldDialog? = nil
    @State private var textValue: String = ""
    @State private var showStratsImporter = false

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        ZStack {
            pal.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                BBDNavHeader(title: store.t("Настройки", "Settings"), onBack: { dismiss() })

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        SettingsRow(
                            icon: nil,
                            title: store.t("Ожидание между проверками", "Delay between checks"),
                            subtitle: "\(store.testDelaySec) - \(store.t("Увеличение значения повышает стабильность", "Higher value improves stability"))"
                        ) {
                            textValue = "\(store.testDelaySec)"
                            activeField = .delay
                        }

                        SettingsRow(
                            icon: nil,
                            title: store.t("Количество запросов к домену", "Requests per domain"),
                            subtitle: "\(store.testRequestsPerDomain) - \(store.t("Увеличение значения повышает точность, но может снизить стабильность", "Higher value improves accuracy"))"
                        ) {
                            textValue = "\(store.testRequestsPerDomain)"
                            activeField = .requests
                        }

                        SettingsRow(
                            icon: nil,
                            title: store.t("Максимум параллельных запросов", "Max parallel requests"),
                            subtitle: "\(store.testMaxParallel) - \(store.t("Увеличение значения ускоряет тест, но может снизить стабильность", "Higher value speeds up test"))"
                        ) {
                            textValue = "\(store.testMaxParallel)"
                            activeField = .parallel
                        }

                        SettingsRow(
                            icon: nil,
                            title: store.t("Таймаут ответа домена", "Domain timeout"),
                            subtitle: "\(store.testTimeoutSec) - \(store.t("Увеличение значения замедляет тест, но повышает стабильность и точность", "Higher value improves accuracy"))"
                        ) {
                            textValue = "\(store.testTimeoutSec)"
                            activeField = .timeout
                        }

                        SettingsRow(
                            icon: nil,
                            title: store.t("SNI фейк пакетов", "Fake packet SNI"),
                            subtitle: store.testFakeSNI
                        ) {
                            textValue = store.testFakeSNI
                            activeField = .sni
                        }

                        SettingsRow(
                            icon: nil,
                            title: store.t("Списки доменов", "Domain lists"),
                            subtitle: store.enabledDomainListNames
                        ) {
                            path.append(.domainLists)
                        }

                        SettingsRow(
                            icon: nil,
                            title: store.t("Источник стратегий", "Strategy source"),
                            subtitle: "\(store.strategySource.rawValue) (\(store.activeSourceStrategies.count))"
                        ) {
                            activeField = .sourceSelect
                        }

                        SettingsToggleRow(
                            icon: nil,
                            title: store.t("Свой список стратегий", "Custom strategy list"),
                            isOn: $store.useCustomTestStrategies
                        )

                        SettingsRow(
                            icon: nil,
                            title: store.t("Список стратегий", "Strategy list"),
                            subtitle: store.useCustomTestStrategies
                                ? "\(store.activeSourceStrategies.count) (\(store.t("редактировать / *.strats", "edit / *.strats")))"
                                : store.t("Не указано", "Not specified"),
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
                if field == .sourceSelect {
                    RadioDialogCard(
                        title: store.t("Источник стратегий", "Strategy source"),
                        options: StrategySource.allCases,
                        selected: store.strategySource,
                        label: { $0.rawValue },
                        onSelect: { src in
                            store.strategySource = src
                            store.useCustomTestStrategies = false
                            activeField = nil
                        },
                        onCancel: { activeField = nil }
                    )
                } else if field == .customStrategies {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(store.t("Список стратегий (*.strats)", "Strategy list (*.strats)"))
                            .font(.system(size: 18))
                            .foregroundStyle(pal.textPrimary)

                        HStack(spacing: 14) {
                            Button(store.t("Файл *.strats", "*.strats file")) {
                                showStratsImporter = true
                            }
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(pal.accent)

                            Button(store.t("Из буфера", "From clipboard")) {
                                if let clip = UIPasteboard.general.string {
                                    textValue = clip
                                }
                            }
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(pal.accent)
                        }

                        TextEditor(text: $textValue)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(pal.textPrimary)
                            .scrollContentBackground(.hidden)
                            .frame(height: 210)
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(pal.bg))

                        HStack {
                            Spacer()
                            Button(store.t("Отмена", "Cancel")) { activeField = nil }.foregroundStyle(pal.textSecondary)
                            Button(store.t("Сохранить", "Save")) {
                                store.customTestStrategiesText = textValue
                                store.localStrategiesText = textValue
                                activeField = nil
                            }.foregroundStyle(pal.accent)
                        }
                    }
                    .padding(20)
                    .background(RoundedRectangle(cornerRadius: 22).fill(pal.dialog))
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
        .fileImporter(
            isPresented: $showStratsImporter,
            allowedContentTypes: [.data, .plainText]
        ) { result in
            if case .success(let url) = result {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let text = try? String(contentsOf: url, encoding: .utf8) {
                    textValue = text
                    store.customTestStrategiesText = text
                    store.importLocalStrategiesFromText(text)
                    activeField = nil
                } else {
                    store.showBanner(store.t("Не удалось прочитать файл", "Failed to read file"))
                }
            }
        }
    }

    private func fieldTitle(_ f: TesterFieldDialog) -> String {
        switch f {
        case .delay: return store.t("Ожидание (сек)", "Delay (sec)")
        case .requests: return store.t("Запросов к домену", "Requests per domain")
        case .parallel: return store.t("Макс. параллельных", "Max parallel")
        case .timeout: return store.t("Таймаут (сек)", "Timeout (sec)")
        case .sni: return store.t("SNI фейк пакетов", "Fake SNI")
        default: return ""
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
        default:
            break
        }
    }
}

// MARK: - Domain Lists Screen

private struct DomainListsScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    @State private var showAddDialog = false
    @State private var newName = ""
    @State private var newDomains = ""

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        ZStack {
            pal.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                BBDNavHeader(title: store.t("Настройки", "Settings"), onBack: { dismiss() }) {
                    Button {
                        store.domainLists = DefaultPresets.domainLists
                        store.showBanner(store.t("Списки доменов обновлены", "Domain lists reset"))
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 17))
                            .foregroundStyle(pal.textPrimary)
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Button {
                            newName = ""
                            newDomains = ""
                            withAnimation(.easeInOut(duration: 0.18)) { showAddDialog = true }
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(store.t("Добавить список", "Add list"))
                                    .font(.system(size: 17))
                                    .foregroundStyle(pal.textPrimary)
                                Text(store.t("Создать пользовательский список доменов для тестирования", "Create custom domain list for testing"))
                                    .font(.system(size: 13))
                                    .foregroundStyle(pal.textSecondary)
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
                                            .foregroundStyle(pal.textPrimary)

                                        VStack(alignment: .leading, spacing: 2) {
                                            ForEach(group.domains.prefix(5), id: \.self) { domain in
                                                Text(domain)
                                                    .font(.system(size: 14))
                                                    .foregroundStyle(pal.textSecondary)
                                                    .multilineTextAlignment(.leading)
                                            }
                                            if group.domains.count > 5 {
                                                Text("...")
                                                    .font(.system(size: 14))
                                                    .foregroundStyle(pal.textSecondary)
                                            }
                                        }
                                    }

                                    Spacer()

                                    ZStack {
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .fill(group.isEnabled ? pal.accent : Color.clear)
                                            .frame(width: 20, height: 20)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                    .strokeBorder(group.isEnabled ? pal.accent : pal.textSecondary, lineWidth: 2)
                                            )
                                        if group.isEnabled {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 12, weight: .bold))
                                                .foregroundStyle(pal.powerIconIdle)
                                        }
                                    }
                                }
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(pal.bgElevated)
                                )
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                if !group.isBuiltIn {
                                    Button(store.t("Удалить список", "Delete list"), role: .destructive) {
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
                VStack(alignment: .leading, spacing: 18) {
                    Text(store.t("Добавить список", "Add list"))
                        .font(.system(size: 21))
                        .foregroundStyle(pal.textPrimary)

                    VStack(spacing: 4) {
                        TextField(store.t("Название списка", "List name"), text: $newName)
                            .foregroundStyle(pal.textPrimary)
                        Rectangle().fill(pal.accent).frame(height: 1.5)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        ZStack(alignment: .topLeading) {
                            if newDomains.isEmpty {
                                Text(store.t("Домены, каждый с новой строки", "Domains, one per line"))
                                    .foregroundStyle(pal.textSecondary)
                                    .padding(.top, 8)
                                    .padding(.leading, 4)
                            }
                            TextEditor(text: $newDomains)
                                .font(.system(size: 14))
                                .foregroundStyle(pal.textPrimary)
                                .scrollContentBackground(.hidden)
                                .frame(height: 90)
                        }
                        Rectangle().fill(pal.textSecondary.opacity(0.5)).frame(height: 1)
                    }

                    HStack(spacing: 20) {
                        Spacer()
                        Button(store.t("Отмена", "Cancel")) { showAddDialog = false }
                            .foregroundStyle(pal.accent)
                        Button(store.t("ОК", "OK")) {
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
                        .foregroundStyle(pal.accent)
                    }
                }
                .padding(24)
                .background(RoundedRectangle(cornerRadius: 24).fill(pal.dialog))
                .padding(24)
                .transition(.scale(scale: 0.94).combined(with: .opacity))
            }
        }
        .navigationBarHidden(true)
    }
}

// MARK: - Shared Reusable UI Components

private struct BBDNavHeader<Trailing: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let onBack: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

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
                    .foregroundStyle(pal.textPrimary)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Text(title)
                .font(.system(size: 21, weight: .regular))
                .foregroundStyle(pal.textPrimary)

            Spacer()

            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(pal.bg)
    }
}

private struct SectionHeader: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    init(_ title: String) { self.title = title }

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: .regular))
            .foregroundStyle(pal.textSecondary)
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
    @Environment(\.colorScheme) private var colorScheme
    let icon: String?
    let title: String
    let subtitle: String?
    var disabled: Bool = false

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        HStack(spacing: 20) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(disabled ? pal.textMuted : pal.textSecondary)
                    .frame(width: 28)
            } else {
                Spacer().frame(width: 28)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(disabled ? pal.textMuted : pal.textPrimary)
                    .multilineTextAlignment(.leading)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(disabled ? pal.textMuted : pal.textSecondary)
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
    @Environment(\.colorScheme) private var colorScheme
    let icon: String?
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    private var pal: BBDPalette { BBDPalette.forScheme(colorScheme) }

    var body: some View {
        HStack(spacing: 20) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(pal.textSecondary)
                    .frame(width: 28)
            } else {
                Spacer().frame(width: 28)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(pal.textPrimary)
                    .multilineTextAlignment(.leading)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 13))
                        .foregroundStyle(pal.textSecondary)
                        .multilineTextAlignment(.leading)
                }
            }

            Spacer()

            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(pal.accent)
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
