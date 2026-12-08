import SwiftUI
import Combine
import UIKit
import AVFoundation
import UniformTypeIdentifiers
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

// MARK: - Theme Palette (Material Charcoal + Mint Cyan #88D1D7)

private enum BBDTheme {
    static let bg            = Color(hex: 0x111415)
    static let bgElevated    = Color(hex: 0x181D1E)
    static let surface       = Color(hex: 0x1C2122)
    static let surfaceHi     = Color(hex: 0x242A2C)
    static let track         = Color(hex: 0x2A3133)
    static let dialog        = Color(hex: 0x1E2425)
    static let accent        = Color(hex: 0x88D1D7)
    static let textPrimary   = Color(hex: 0xE5E9EA)
    static let textSecondary = Color(hex: 0x91999B)
    static let textMuted     = Color(hex: 0x5E6668)
    static let divider       = Color.white.opacity(0.08)
    static let danger        = Color(hex: 0xE57373)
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
}

enum FilterMode: String, CaseIterable, Codable, Identifiable {
    case none      = "Нет"
    case blacklist = "Черный список"
    case whitelist = "Белый список"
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

struct ExportableSettings: Codable {
    var language: AppLanguage
    var theme: AppColorTheme
    var dnsProvider: DNSProvider
    var customDNS: String
    var ipv6Enabled: Bool
    var filterMode: FilterMode
    var backgroundKeepalive: Bool
    var autoConnectOnLaunch: Bool
    var useCommandLine: Bool
    var commandLineArgs: String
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
}

// MARK: - Strategy & Domain Presets

private enum DefaultPresets {
    static let unofficialStrategies: [String] = [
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

    static let officialRomanvhtStrategies: [String] = [
        "-s3:5:2+sm -f-200 -Qr -a1 -At,r,s,c -d1 -s4+sm -s8+sm -d10:3:4+sm -a1 -At,r,s,c -o2 -f-30 -At,r,s,c -Mh -r6+s -s2:7:2+sm -s16:6:3+sm -f-250 -a1 -At,r,s,c -s3+sm -s6+sm -s7+sm -q30+sm -a1",
        "-d1 -d3:5:3+s -r1+s -a1",
        "-q2 -s4 -s3+s -r3+s -s5+s -s6+s -s7+s -s9+s -Mh,d,r -a1 -At,r,s,c -s2+s -r2+s -d4+s -d5+s -s6+s -s7+s -d8+s -a1",
        "-o1 -a1 -At,r,s,c -s1 -s5+s -s10+s -s15+s -s20+s -r1+s -a1 -At,r,s,c -s1 -s5+s -s10+s -s15+s -s20+s -a1",
        "-n {sni} -Qr -s1+sm -f-204 -a1 -At,r,s,c -d1 -s3+s -s5+s -a1 -At,r,s,c -o2 -f-43 -a1 -At,r,s,c -r6 -Mh -s1+s -s3+sm -a1",
        "-n {sni} -Qr -f-205 -a1 -At,r,s,c -s1:3:2+sm -a1 -At,r,s,c -s5:8:2+sm -a1 -At,r,s,c -d3 -q7 -r6 -Mh -f-43 -a1",
        "-d1+s -s50+s -a1 -At,r,s,c -f20 -r2+s -a1 -At,r,s,c -d2 -s1+s -s5+s -s10+s -s15+s -s25+s -s35+s -s50+s -s60+s -a1",
        "-o1 -a1 -At,r,s,c -f-1 -a1 -At,r,s,c -d1+sm -a1 -At,r,s,c -n {sni} -Qr -f1 -d1+sm -s2+sm -S -a1",
        "-d1 -q2 -a1 -At,r,s,c -s5 -o1+s -d3+s -s6+s -d9+s -s12+s -d15+s -s20+s -d25+s -s30+s -d35+s -a1",
        "-f1+nm -t6 -a1 -At,r,s,c -s1+sm -a1 -At,r,s,c -s5+sm -a1 -At,r,s,c -d3 -q7 -r6 -Mh -a1",
        "-d1 -s1+s -d3+s -s6+s -d9+s -s12+s -d15+s -s20+s -d25+s -s30+s -d35+s -a1",
        "-d1 -s1+s -d2+s -s3+s -d6+s -s12+s -d14+s -s20+s -d24+s -s30+s -a1",
        "-o1 -a1 -At,r,s,c -f-1 -a1 -At,r,s,c -o1 -a1 -At,r,s,c -r1+s -f-1 -t6 -a1",
        "-d1 -s1+s -s3+s -s6+s -s9+s -s12+s -s15+s -s20+s -s30+s -a1",
        "-d1 -d3+s -s5+s -d6+s -s7+s -d8+s -s10+s -a1 -t12 -At,r,s,c -r6",
        "-q1 -f2 -q3+h -n {sni} -Qr -r1+s -t15 -a1",
        "-n {sni} -o2 -d2:5:2+h -o50+s -f-4 -r2+s -a1",
        "-f-1 -Qr -a1 -At,r,s,c -r1+s -d8+s -a1",
        "-r-1+s -s3:7:2+sm -d16:3:1+sm -o20+sm -f300+s -f-1 -Qr -a1",
        "-o2 -O4 -a1 -At,r,s,c -s5 -o1+s -r20+s -a1",
        "-o1 -r-5+se -a1 -At,r,s,c -d1 -n {sni} -Qr -f-1 -a1",
        "-f-1 -a1",
        "-n {sni} -Qr -d2 -o3 -f6 -d11 -f9+hm -t7 -a1",
        "-r5+s -s25+s -a1 -At,r,s,c -s50 -r5+s -s50+s -a1",
        "-d1 -d3+s -s6+s -d9+s -s20+s -d25+s -s30+s -a1",
        "-d9+s -q20+s -s25+s -t5 -a1 -At,r,s,c -r1+s -a1",
        "-q1+s -o5+s -s14+s -s29+s -s30+s -f-1 -S -a1",
        "-d1 -s1+s -o2+s -r1+s -e1 -m1 -f-1 -t2 -a1",
        "-d1 -o2 -a1 -At,r,s,c -o1 -a1 -At,r,s,c -f-1 -r1+s -a1",
        "-d1 -s4 -d8 -s1+s -d5+s -s10+s -d20+s -a1",
        "-f-1 -n {sni} -Qr -r6 -t4 -a1",
        "-d5+sm -t4 -a1",
        "-o1 -a1 -At,r,s,c -q1 -a1 -At,r,s,c -f-1 -r1+s -a1",
        "-q1 -a1 -At,r,s,c -o1 -a1 -At,r,s,c -f-1 -r1+s -a1",
        "-s4+s -r9+s -a1",
        "-o1 -r1+s -s1+s -d3+s -a1",
        "-q1+s -o5+s -s29+s -f-1 -S -a1",
        "-n {sni} -Qr -m2 -f-1 -a1",
        "-d1 -s1+s -r1+s -f-1 -t8 -a1",
        "-o1 -a1 -At,r,s,c -f1+nm -t6 -a1",
        "-n {sni} -Qr -f-1 -r1+s -a1",
        "-n {sni} -Qr -d1 -f-1 -a1",
        "-s1 -d3+s -a1 -At,r,s,c -r1+s -a1",
        "-f-1 -t8 -n {sni} -a1",
        "-n {sni} -Qr -d1 -f-1 -a1",
        "-f64+se -n {sni} -t5 -a1",
        "-o1 -a1 -At,r,s,c -d1 -a1",
        "-d1+s -r6 -a1",
        "-r8 -o2 -s7 -q4+s -a1",
        "-o1 -f-1 -r-5+se -a1",
        "-o2 -d6+s -q5+hm -a1",
        "-s5+s -s35+s -m3 -a1",
        "-f-1+sm -t7 -m2 -a1",
        "-o1 -r-5+se -a1",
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
                "cloudflare.net",
                "cloudflare.com",
                "cloudflarecn.net",
                "cloudflare-ech.com"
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

// MARK: - Command-Line Tokenizer & Strategy Normalizer

enum CommandLineParser {
    static func resolvePlaceholders(_ strategy: String, fakeSNI: String) -> String {
        strategy.replacingOccurrences(of: "{sni}", with: fakeSNI.isEmpty ? "google.com" : fakeSNI)
    }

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

    enum SanitizeLevel {
        case none
        case darwinBasic
        case darwinSafeTCP
    }

    static func sanitizeTokens(_ tokens: [String], level: SanitizeLevel) -> [String] {
        if level == .none { return tokens }
        let linuxOnly: Set<String> = ["-Y", "--drop-sack", "-S", "--md5sig", "-F", "--tfo"]
        var result: [String] = []
        var i = 0

        while i < tokens.count {
            let tok = tokens[i]
            if linuxOnly.contains(tok) {
                i += 1
                continue
            }
            if level == .darwinSafeTCP {
                if tok == "-Ku" || tok == "--proto=u" || tok == "--proto=udp" {
                    i += 1
                    continue
                }
                if tok == "-n" || tok == "--tls-sni" || tok == "-t" || tok == "-a" || tok == "-V" || tok == "-f" || tok == "-T" || tok == "-q" || tok == "-O" || tok == "-e" || tok == "-m" {
                    i += 2
                    continue
                }
                if tok.hasPrefix("-V") || tok.hasPrefix("-a") || tok.hasPrefix("-t") || tok.hasPrefix("-n") || tok.hasPrefix("-f") || tok.hasPrefix("-T") || tok.hasPrefix("-q") || tok.hasPrefix("-Q") || tok.hasPrefix("-O") || tok.hasPrefix("-e") || tok.hasPrefix("-m") {
                    i += 1
                    continue
                }
            }
            result.append(tok)
            i += 1
        }

        // Collapse leading or empty -A... / -M... groups left after stripping fake/UDP blocks
        while let first = result.first, first.hasPrefix("-A") || first.hasPrefix("-M") {
            result.removeFirst()
        }

        var cleaned: [String] = []
        for tok in result {
            if tok.hasPrefix("-A"), let last = cleaned.last, (last.hasPrefix("-b") || last.hasPrefix("-A")) {
                continue
            }
            cleaned.append(tok)
        }
        while let last = cleaned.last, last.hasPrefix("-K") || last.hasPrefix("-M") {
            cleaned.removeLast()
        }
        return cleaned
    }

    static func buildArgs(
        listenIP: String,
        port: Int,
        strategy: String,
        fakeSNI: String,
        filterMode: FilterMode,
        enabledDomains: [String],
        level: SanitizeLevel
    ) -> [String] {
        var args: [String] = ["-i", listenIP, "-p", String(port)]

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

        let resolved = resolvePlaceholders(strategy, fakeSNI: fakeSNI)
        let stratTokens = sanitizeTokens(tokenize(resolved), level: level)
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

// MARK: - Background Audio Keepalive

final class BackgroundAudioKeepalive {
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

    func start(
        listenIP: String,
        port: Int,
        strategy: String,
        fakeSNI: String,
        filterMode: FilterMode,
        enabledDomains: [String]
    ) async -> (error: String?, adaptedStrategy: String?) {
        // Ensure clean slate before starting
        if running || Self.isPortOpen(host: listenIP, port: port) {
            await stop()
        }

        // Level 1: Exact or Darwin-basic (-S/-Y/-F removed)
        let basicArgs = CommandLineParser.buildArgs(
            listenIP: listenIP,
            port: port,
            strategy: strategy,
            fakeSNI: fakeSNI,
            filterMode: filterMode,
            enabledDomains: enabledDomains,
            level: .darwinBasic
        )

        var firstErr = await tryStartAndVerify(args: basicArgs, host: listenIP, port: port)
        if firstErr == nil {
            running = true
            activeIP = listenIP
            activePort = port
            return (nil, nil)
        }

        // If engine reported busy / socket state (-1), recover cleanly and retry
        if let e = firstErr, e.contains("-1") {
            _ = ByeDPI.stop()
            try? await Task.sleep(nanoseconds: 250_000_000)
            _ = ByeDPI.forceStop()
            try? await Task.sleep(nanoseconds: 350_000_000)
            firstErr = await tryStartAndVerify(args: basicArgs, host: listenIP, port: port)
            if firstErr == nil {
                running = true
                activeIP = listenIP
                activePort = port
                return (nil, nil)
            }
        }

        // Level 2: Strip Darwin-incompatible fake/UDP flags (-f/-t/-n/-a/-V/-Ku/-Q/-T) if errCode -2 or -1
        if let e = firstErr, (e.contains("-2") || e.contains("-1")) {
            _ = ByeDPI.stop()
            try? await Task.sleep(nanoseconds: 200_000_000)
            let safeArgs = CommandLineParser.buildArgs(
                listenIP: listenIP,
                port: port,
                strategy: strategy,
                fakeSNI: fakeSNI,
                filterMode: filterMode,
                enabledDomains: enabledDomains,
                level: .darwinSafeTCP
            )
            // Guard against empty strategy tokens after sanitization
            if safeArgs.count > 4 {
                var secondErr = await tryStartAndVerify(args: safeArgs, host: listenIP, port: port)
                if let e2 = secondErr, e2.contains("-1") {
                    _ = ByeDPI.forceStop()
                    try? await Task.sleep(nanoseconds: 350_000_000)
                    secondErr = await tryStartAndVerify(args: safeArgs, host: listenIP, port: port)
                }
                if secondErr == nil {
                    running = true
                    activeIP = listenIP
                    activePort = port
                    let adaptedTokens = CommandLineParser.sanitizeTokens(
                        CommandLineParser.tokenize(CommandLineParser.resolvePlaceholders(strategy, fakeSNI: fakeSNI)),
                        level: .darwinSafeTCP
                    )
                    return (nil, adaptedTokens.joined(separator: " "))
                }
                return (secondErr, nil)
            }
        }

        return (firstErr, nil)
    }

    func stop() async {
        _ = ByeDPI.stop()
        let deadline = Date().addingTimeInterval(0.6)
        while Date() < deadline {
            if !Self.isPortOpen(host: activeIP, port: activePort) {
                break
            }
            try? await Task.sleep(nanoseconds: 40_000_000)
        }
        if Self.isPortOpen(host: activeIP, port: activePort) {
            _ = ByeDPI.forceStop()
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        running = false
    }

    private func tryStartAndVerify(args: [String], host: String, port: Int) async -> String? {
        let box = ErrorBox()
        DispatchQueue.global(qos: .userInitiated).async {
            ByeDPI.start(args: args) { rawError in
                let mirror = Mirror(reflecting: rawError)
                if mirror.displayStyle == .optional && mirror.children.isEmpty { return }
                box.value = String(describing: rawError)
            }
        }

        // Poll until either error callback fires OR TCP port accepts connections
        let checkHost = (host == "0.0.0.0" || host == "::") ? "127.0.0.1" : host
        for _ in 0..<14 {
            if let err = box.value {
                return err
            }
            if Self.isPortOpen(host: checkHost, port: port) {
                // Give a brief settle window to make sure C core didn't abort right after bind
                try? await Task.sleep(nanoseconds: 60_000_000)
                return box.value
            }
            try? await Task.sleep(nanoseconds: 35_000_000)
        }
        return box.value
    }

    private static func isPortOpen(host: String, port: Int) -> Bool {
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
    @Published var language: AppLanguage = .auto { didSet { persist() } }
    @Published var theme: AppColorTheme = .system { didSet { persist() } }
    @Published var mode: EngineMode = .proxy
    @Published var dnsProvider: DNSProvider = .cloudflare { didSet { persist() } }
    @Published var customDNS: String = "1.1.1.1" { didSet { persist() } }
    @Published var ipv6Enabled: Bool = false { didSet { persist() } }
    @Published var filterMode: FilterMode = .none { didSet { persist() } }

    @Published var backgroundKeepalive: Bool = true { didSet { persist() } }
    @Published var autoConnectOnLaunch: Bool = false { didSet { persist() } }

    @Published var useCommandLine: Bool = true { didSet { persist() } }
    @Published var commandLineArgs: String = DefaultPresets.unofficialStrategies[0] { didSet { persist() } }

    // Standard GUI Editor fields
    @Published var stdSplitPos: String = "1+s" { didSet { syncStdToCLIIfNeeded() } }
    @Published var stdDisorderPos: String = "2+s" { didSet { syncStdToCLIIfNeeded() } }
    @Published var stdOobPos: String = "1" { didSet { syncStdToCLIIfNeeded() } }
    @Published var stdTlsRecPos: String = "-9+se" { didSet { syncStdToCLIIfNeeded() } }
    @Published var stdFakeTTL: String = "6" { didSet { syncStdToCLIIfNeeded() } }
    @Published var stdFakeSNI: String = "www.google.com" { didSet { syncStdToCLIIfNeeded() } }

    @Published var listenIP: String = "127.0.0.1" { didSet { persist() } }
    @Published var port: Int = 1080 { didSet { persist() } }

    @Published var strategySource: StrategySource = .unofficial { didSet { persist() } }
    @Published var localStrategiesText: String = DefaultPresets.unofficialStrategies.joined(separator: "\n") { didSet { persist() } }

    @Published var domainLists: [DomainListGroup] = DefaultPresets.domainLists { didSet { persist() } }

    // Tester settings
    @Published var testDelaySec: Int = 1 { didSet { persist() } }
    @Published var testRequestsPerDomain: Int = 1 { didSet { persist() } }
    @Published var testMaxParallel: Int = 16 { didSet { persist() } }
    @Published var testTimeoutSec: Int = 5 { didSet { persist() } }
    @Published var testFakeSNI: String = "google.com" { didSet { persist() } }

    // Runtime state
    @Published var isConnected: Bool = false
    @Published var isTransitioning: Bool = false

    // Live Tester runtime
    @Published var isTesting: Bool = false
    @Published var testCurrentIndex: Int = 0
    @Published var testTotalCount: Int = 0
    @Published var activeTestStrategyText: String = ""
    @Published var liveDomainResults: [DomainProbeResult] = []
    @Published var testResults: [StrategyTestItem] = []

    @Published var bannerNotice: String? = nil

    private let keepalive = BackgroundAudioKeepalive()
    private var testerTask: Task<Void, Never>? = nil
    private var didBootstrap = false

    var preferredScheme: ColorScheme? {
        switch theme {
        case .system: return .dark
        case .dark:   return .dark
        case .light:  return .light
        }
    }

    var statusHeadline: String {
        if isTransitioning { return "Подключение..." }
        return isConnected ? "Подключено (Proxy)" : "Отключено (Proxy)"
    }

    var enabledDomains: [String] {
        domainLists.filter(\.isEnabled).flatMap(\.domains)
    }

    var activeSourceStrategies: [String] {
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
    }

    func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true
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
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if isConnected {
            await disconnect()
        } else {
            await connect()
        }
    }

    func connect() async {
        isTransitioning = true
        let outcome = await ByeDPIEngine.shared.start(
            listenIP: listenIP,
            port: port,
            strategy: commandLineArgs,
            fakeSNI: testFakeSNI,
            filterMode: filterMode,
            enabledDomains: enabledDomains
        )

        if let err = outcome.error {
            isConnected = false
            isTransitioning = false
            showBanner("Ошибка запуска ByeDPI: \(err)")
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
        isTransitioning = true
        await ByeDPIEngine.shared.stop()
        keepalive.stop()
        isConnected = false
        isTransitioning = false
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

        testResults = []
        liveDomainResults = []
        activeTestStrategyText = ""
        testCurrentIndex = 0
        testTotalCount = candidates.count
        isTesting = true

        let baseTestPort = (port >= 11000 && port < 11200) ? 12080 : 11080
        let reqPerDomain = max(1, testRequestsPerDomain)
        let timeoutSec = TimeInterval(max(2, testTimeoutSec))
        let delayNs = UInt64(max(0, testDelaySec)) * 300_000_000
        let maxParallel = max(1, min(24, testMaxParallel))
        let fakeSNI = testFakeSNI

        testerTask = Task {
            for (idx, rawStrat) in candidates.enumerated() {
                if Task.isCancelled { break }
                let resolvedStrat = CommandLineParser.resolvePlaceholders(rawStrat, fakeSNI: fakeSNI)

                testCurrentIndex = idx + 1
                activeTestStrategyText = resolvedStrat
                liveDomainResults = domainsToTest.map { DomainProbeResult(domain: $0, successCount: 0, totalCount: reqPerDomain) }

                let currentPort = baseTestPort + (idx % 50)
                let startOutcome = await ByeDPIEngine.shared.start(
                    listenIP: "127.0.0.1",
                    port: currentPort,
                    strategy: resolvedStrat,
                    fakeSNI: fakeSNI,
                    filterMode: .none,
                    enabledDomains: []
                )

                if let err = startOutcome.error {
                    testResults.append(
                        StrategyTestItem(
                            index: idx + 1,
                            strategy: resolvedStrat,
                            effectiveStrategy: nil,
                            successCount: 0,
                            totalCount: domainsToTest.count * reqPerDomain,
                            avgLatencyMs: 0,
                            domainResults: liveDomainResults,
                            errorNote: err
                        )
                    )
                    continue
                }

                // Isolated per-strategy URLSession & bounded TaskGroup
                let outcome = await probeDomainsIsolated(
                    domains: domainsToTest,
                    requestsPerDomain: reqPerDomain,
                    proxyPort: currentPort,
                    timeout: timeoutSec,
                    maxConcurrent: maxParallel
                )

                // Always stop engine cleanly & let sockets drain before moving to next strategy
                await ByeDPIEngine.shared.stop()

                if Task.isCancelled { break }

                let totalRequests = domainsToTest.count * reqPerDomain
                let card = StrategyTestItem(
                    index: idx + 1,
                    strategy: resolvedStrat,
                    effectiveStrategy: startOutcome.adaptedStrategy,
                    successCount: outcome.success,
                    totalCount: totalRequests,
                    avgLatencyMs: outcome.avgMs,
                    domainResults: liveDomainResults,
                    errorNote: nil
                )
                testResults.append(card)
                testResults.sort { lhs, rhs in
                    if lhs.successCount != rhs.successCount {
                        return lhs.successCount > rhs.successCount
                    }
                    return lhs.avgLatencyMs < rhs.avgLatencyMs
                }

                if delayNs > 0 && idx + 1 < candidates.count {
                    try? await Task.sleep(nanoseconds: delayNs)
                }
            }

            await ByeDPIEngine.shared.stop()
            activeTestStrategyText = ""
            isTesting = false
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    private func probeDomainsIsolated(
        domains: [String],
        requestsPerDomain: Int,
        proxyPort: Int,
        timeout: TimeInterval,
        maxConcurrent: Int
    ) async -> (success: Int, avgMs: Int) {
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
                    if dIdx < liveDomainResults.count {
                        liveDomainResults[dIdx].successCount += 1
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

        let avg = totalSuccess > 0 ? totalLatencyMs / totalSuccess : 0
        return (totalSuccess, avg)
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

    func applyStrategy(_ strategy: String) {
        useCommandLine = true
        commandLineArgs = CommandLineParser.resolvePlaceholders(strategy, fakeSNI: testFakeSNI)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        showBanner("Стратегия применена")
    }

    func importLocalStrategiesFromText(_ raw: String) {
        let parsed = Self.parseStrategiesText(raw)
        guard !parsed.isEmpty else {
            showBanner("Список стратегий пуст")
            return
        }
        localStrategiesText = parsed.joined(separator: "\n")
        strategySource = .local
        showBanner("Загружено стратегий: \(parsed.count)")
    }

    func resetToDefaults() {
        language = .auto
        theme = .system
        dnsProvider = .cloudflare
        customDNS = "1.1.1.1"
        ipv6Enabled = false
        filterMode = .none
        backgroundKeepalive = true
        autoConnectOnLaunch = false
        useCommandLine = true
        strategySource = .unofficial
        commandLineArgs = DefaultPresets.unofficialStrategies[0]
        localStrategiesText = DefaultPresets.unofficialStrategies.joined(separator: "\n")
        listenIP = "127.0.0.1"
        port = 1080
        domainLists = DefaultPresets.domainLists
        testDelaySec = 1
        testRequestsPerDomain = 1
        testMaxParallel = 16
        testTimeoutSec = 5
        testFakeSNI = "google.com"
        showBanner("Настройки сброшены")
    }

    func makeExportData() -> ExportableSettings {
        ExportableSettings(
            language: language,
            theme: theme,
            dnsProvider: dnsProvider,
            customDNS: customDNS,
            ipv6Enabled: ipv6Enabled,
            filterMode: filterMode,
            backgroundKeepalive: backgroundKeepalive,
            autoConnectOnLaunch: autoConnectOnLaunch,
            useCommandLine: useCommandLine,
            commandLineArgs: commandLineArgs,
            listenIP: listenIP,
            port: port,
            strategySource: strategySource,
            localStrategiesText: localStrategiesText,
            domainLists: domainLists,
            testDelaySec: testDelaySec,
            testRequestsPerDomain: testRequestsPerDomain,
            testMaxParallel: testMaxParallel,
            testTimeoutSec: testTimeoutSec,
            testFakeSNI: testFakeSNI
        )
    }

    func importSettings(_ s: ExportableSettings) {
        language = s.language
        theme = s.theme
        dnsProvider = s.dnsProvider
        customDNS = s.customDNS
        ipv6Enabled = s.ipv6Enabled
        filterMode = s.filterMode
        backgroundKeepalive = s.backgroundKeepalive
        autoConnectOnLaunch = s.autoConnectOnLaunch
        useCommandLine = s.useCommandLine
        commandLineArgs = s.commandLineArgs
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
            UserDefaults.standard.set(data, forKey: "bbdpi.settings.v2")
        }
    }

    private func loadPersisted() {
        guard let data = UserDefaults.standard.data(forKey: "bbdpi.settings.v2"),
              let saved = try? JSONDecoder().decode(ExportableSettings.self, from: data) else {
            return
        }
        language = saved.language
        theme = saved.theme
        dnsProvider = saved.dnsProvider
        customDNS = saved.customDNS
        ipv6Enabled = saved.ipv6Enabled
        filterMode = saved.filterMode
        backgroundKeepalive = saved.backgroundKeepalive
        autoConnectOnLaunch = saved.autoConnectOnLaunch
        useCommandLine = saved.useCommandLine
        commandLineArgs = saved.commandLineArgs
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

// MARK: - Home Screen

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
                HStack {
                    Text("ByeByeDPI")
                        .font(.system(size: 22, weight: .regular))
                        .foregroundStyle(BBDTheme.textPrimary)

                    Spacer()

                    Menu {
                        Button("Экспорт настроек", action: onExport)
                        Button("Импорт настроек", action: onImport)
                        Button("Сбросить настройки", role: .destructive) {
                            store.resetToDefaults()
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
                                .fill(BBDTheme.accent)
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

                    Text(verbatim: "\(store.listenIP):\(String(store.port))")
                        .font(.system(size: 14, weight: .regular))
                        .monospacedDigit()
                        .foregroundStyle(BBDTheme.textSecondary)

                    Button {
                        showStrategyPicker = true
                    } label: {
                        Text(verbatim: store.commandLineArgs)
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
                }

                Spacer()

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
    @State private var showStratsImporter = false

    var body: some View {
        NavigationStack {
            ZStack {
                BBDTheme.bg.ignoresSafeArea()
                VStack(spacing: 0) {
                    Picker("Источник", selection: $store.strategySource) {
                        Text("romanvht").tag(StrategySource.official)
                        Text("Returner-w0wer").tag(StrategySource.unofficial)
                        Text("Локальный").tag(StrategySource.local)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)

                    if store.strategySource == .local {
                        HStack(spacing: 12) {
                            Button {
                                showStratsImporter = true
                            } label: {
                                Label("Файл *.strats", systemImage: "doc")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(BBDTheme.accent)
                            }
                            Spacer()
                            Button {
                                if let clip = UIPasteboard.general.string {
                                    store.importLocalStrategiesFromText(clip)
                                }
                            } label: {
                                Label("Из буфера", systemImage: "doc.on.clipboard")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(BBDTheme.accent)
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
                                            Text("Стратегия #\(idx + 1)")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(isSelected ? BBDTheme.accent : BBDTheme.textPrimary)
                                            Spacer()
                                            if isSelected {
                                                Image(systemName: "checkmark.circle.fill")
                                                    .foregroundStyle(BBDTheme.accent)
                                            }
                                        }
                                        Text(verbatim: resolved)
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
            }
            .navigationTitle("Выбор стратегии")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                        .foregroundStyle(BBDTheme.accent)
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
                        store.showBanner("Не удалось прочитать файл")
                    }
                }
            }
        }
    }
}

// MARK: - Command-Line Editor

private struct CommandLineEditorScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let onExport: () -> Void
    let onImport: () -> Void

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
                        Button("Экспорт настроек", action: onExport)
                        Button("Импорт настроек", action: onImport)
                        Button("Сбросить настройки", role: .destructive) {
                            store.resetToDefaults()
                            draftArgs = store.commandLineArgs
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

                        Text("\(store.strategySource.rawValue) (\(store.activeSourceStrategies.count))")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(BBDTheme.accent)

                        ForEach(Array(store.activeSourceStrategies.enumerated()), id: \.offset) { idx, rawStrat in
                            let strat = CommandLineParser.resolvePlaceholders(rawStrat, fakeSNI: store.testFakeSNI)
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
                                    Text(verbatim: strat)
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

// MARK: - Standard GUI Editor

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
                            Text(verbatim: store.commandLineArgs)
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
    @Environment(\.dismiss) private var dismiss
    @Binding var path: [AppRoute]
    let onExport: () -> Void
    let onImport: () -> Void

    @State private var dialog: ActiveSettingsDialog? = nil
    @State private var textInput: String = ""
    @State private var showStratsImporter = false

    var body: some View {
        ZStack {
            BBDTheme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                BBDNavHeader(title: "Настройки", onBack: { dismiss() }) {
                    Menu {
                        Button("Экспорт настроек", action: onExport)
                        Button("Импорт настроек", action: onImport)
                        Button("Сбросить настройки", role: .destructive) {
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
                            subtitle: store.filterMode == .none ? "Нет" : "\(store.filterMode.rawValue) (\(store.enabledDomains.count))"
                        ) {
                            dialog = .filter
                        }

                        Divider().overlay(BBDTheme.divider).padding(.vertical, 8)
                        SectionHeader("Автоматизация")

                        SettingsToggleRow(
                            icon: "power",
                            title: "Автозапуск в фоне при подключении",
                            isOn: $store.backgroundKeepalive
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
                        SettingsRow(
                            icon: "tray.full.fill",
                            title: "Источник стратегий",
                            subtitle: store.strategySource.rawValue
                        ) {
                            dialog = .strategySource
                        }

                        Divider().overlay(BBDTheme.divider).padding(.vertical, 8)
                        SectionHeader("Прокси")

                        SettingsRow(icon: "laptopcomputer", title: "Прослушиваемый IP", subtitle: store.listenIP) {
                            textInput = store.listenIP
                            dialog = .listenIP
                        }
                        SettingsRow(icon: "clock", title: "Порт", subtitle: String(store.port)) {
                            textInput = String(store.port)
                            dialog = .port
                        }

                        Divider().overlay(BBDTheme.divider).padding(.vertical, 8)
                        SectionHeader("Списки")

                        SettingsRow(
                            icon: "folder.fill",
                            title: "Списки доменов",
                            subtitle: "Выбрано доменов: \(store.enabledDomains.count)"
                        ) {
                            path.append(.domainLists)
                        }

                        Divider().overlay(BBDTheme.divider).padding(.vertical, 8)
                        SectionHeader("О программе")

                        if let ghURL = URL(string: "https://github.com/romanvht/ByeByeDPI") {
                            Link(destination: ghURL) {
                                SettingsRowContent(icon: "chevron.left.forwardslash.chevron.right", title: "Исходный код", subtitle: nil)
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
                    store.showBanner("Не удалось прочитать файл")
                }
            }
        }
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
                label: { $0.rawValue },
                onSelect: { store.mode = $0; dialog = nil },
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
                options: FilterMode.allCases,
                selected: store.filterMode,
                label: { $0.rawValue },
                onSelect: { store.filterMode = $0; dialog = nil },
                onCancel: { dialog = nil }
            )
        case .strategySource:
            RadioDialogCard(
                title: "Источник стратегий",
                options: StrategySource.allCases,
                selected: store.strategySource,
                label: { $0.rawValue },
                onSelect: { src in
                    store.strategySource = src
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
                Text("Локальные стратегии")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(BBDTheme.textPrimary)

                Button {
                    dialog = nil
                    showStratsImporter = true
                } label: {
                    Label("Открыть файл *.strats", systemImage: "doc.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(BBDTheme.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                }

                Button {
                    if let clip = UIPasteboard.general.string {
                        store.importLocalStrategiesFromText(clip)
                    } else {
                        store.showBanner("Буфер обмена пуст")
                    }
                    dialog = nil
                } label: {
                    Label("Загрузить из буфера обмена", systemImage: "doc.on.clipboard")
                        .font(.system(size: 15))
                        .foregroundStyle(BBDTheme.accent)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 6)
                }

                HStack {
                    Spacer()
                    Button("Закрыть") { dialog = nil }
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(BBDTheme.textSecondary)
                }
            }
            .padding(24)
            .frame(maxWidth: 330)
            .background(RoundedRectangle(cornerRadius: 24).fill(BBDTheme.dialog))
            .padding(.horizontal, 24)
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

// MARK: - Material You Dialog Cards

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

// MARK: - Strategy Tester Screen (matching Android Screenshots 1, 2, 4)

private struct StrategyTesterScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Binding var path: [AppRoute]
    @State private var expandedIds: Set<UUID> = []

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
                                "[\($0.successCount)/\($0.totalCount)] \($0.effectiveStrategy ?? $0.strategy)"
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
                    Text(store.isTesting ? "ОСТАНОВИТЬ ПРОВЕРКУ" : "НАЧАТЬ ПРОВЕРКУ")
                        .font(.system(size: 14, weight: .medium))
                        .tracking(0.6)
                        .foregroundStyle(BBDTheme.bg)
                        .padding(.horizontal, 26)
                        .frame(height: 44)
                        .background(
                            Capsule()
                                .fill(BBDTheme.accent)
                        )
                }
                .buttonStyle(.plain)
                .padding(.top, 16)
                .padding(.bottom, 12)

                if store.isTesting {
                    Text("Проверка \(store.testCurrentIndex)/\(store.testTotalCount)")
                        .font(.system(size: 14))
                        .monospacedDigit()
                        .foregroundStyle(BBDTheme.textSecondary)
                        .padding(.bottom, 12)
                }

                if store.isTesting && store.testResults.isEmpty {
                    // Live domain list while testing current strategy (Screenshot 1)
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(store.liveDomainResults) { item in
                                HStack {
                                    Text(item.domain)
                                        .font(.system(size: 14))
                                        .foregroundStyle(BBDTheme.textSecondary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("\(item.successCount)/\(item.totalCount)")
                                        .font(.system(size: 14))
                                        .monospacedDigit()
                                        .foregroundStyle(item.successCount > 0 ? BBDTheme.textPrimary : BBDTheme.textSecondary)
                                }
                                .padding(.vertical, 6)
                            }
                        }
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(BBDTheme.bgElevated)
                        )
                        .padding(.horizontal, 14)
                        .padding(.bottom, 24)
                    }
                } else if !store.testResults.isEmpty {
                    // Strategy Result Cards with Progress Bar + Expandable Details (Screenshots 2 & 4)
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            if store.isTesting && !store.liveDomainResults.isEmpty {
                                // Show active checking strategy card at top while scanning
                                VStack(alignment: .leading, spacing: 10) {
                                    Text(verbatim: store.activeTestStrategyText)
                                        .font(.system(size: 14))
                                        .foregroundStyle(BBDTheme.textPrimary)
                                        .multilineTextAlignment(.leading)

                                    ForEach(store.liveDomainResults) { dom in
                                        HStack {
                                            Text(dom.domain)
                                                .font(.system(size: 13))
                                                .foregroundStyle(BBDTheme.textSecondary)
                                                .lineLimit(1)
                                            Spacer()
                                            Text("\(dom.successCount)/\(dom.totalCount)")
                                                .font(.system(size: 13))
                                                .monospacedDigit()
                                                .foregroundStyle(BBDTheme.textSecondary)
                                        }
                                    }
                                }
                                .padding(16)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(BBDTheme.bgElevated)
                                )
                            }

                            ForEach(store.testResults) { item in
                                let isExpanded = expandedIds.contains(item.id)
                                VStack(alignment: .leading, spacing: 12) {
                                    Text(verbatim: item.effectiveStrategy ?? item.strategy)
                                        .font(.system(size: 14))
                                        .foregroundStyle(BBDTheme.textPrimary)
                                        .multilineTextAlignment(.leading)

                                    HStack(spacing: 12) {
                                        GeometryReader { geo in
                                            ZStack(alignment: .leading) {
                                                Capsule()
                                                    .fill(BBDTheme.track)
                                                    .frame(height: 4)
                                                Capsule()
                                                    .fill(item.successCount > 0 ? BBDTheme.accent : BBDTheme.danger)
                                                    .frame(
                                                        width: max(0, geo.size.width * item.progressFraction),
                                                        height: 4
                                                    )
                                            }
                                        }
                                        .frame(height: 4)

                                        Text("\(item.successCount)/\(item.totalCount)")
                                            .font(.system(size: 14))
                                            .monospacedDigit()
                                            .foregroundStyle(BBDTheme.textPrimary)
                                    }

                                    if let err = item.errorNote {
                                        Text(err)
                                            .font(.system(size: 11))
                                            .foregroundStyle(BBDTheme.danger)
                                    }

                                    HStack {
                                        Button {
                                            withAnimation(.easeInOut(duration: 0.18)) {
                                                if isExpanded {
                                                    expandedIds.remove(item.id)
                                                } else {
                                                    expandedIds.insert(item.id)
                                                }
                                            }
                                        } label: {
                                            HStack(spacing: 6) {
                                                Text(isExpanded ? "Скрыть детали" : "Показать детали")
                                                    .font(.system(size: 14))
                                                    .foregroundStyle(BBDTheme.accent)
                                                Spacer()
                                                Image(systemName: isExpanded ? "arrowtriangle.up.fill" : "arrowtriangle.down.fill")
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(BBDTheme.textSecondary)
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    if isExpanded {
                                        VStack(spacing: 6) {
                                            ForEach(item.domainResults) { dom in
                                                HStack {
                                                    Text(dom.domain)
                                                        .font(.system(size: 14))
                                                        .foregroundStyle(BBDTheme.textSecondary)
                                                        .lineLimit(1)
                                                    Spacer()
                                                    Text("\(dom.successCount)/\(dom.totalCount)")
                                                        .font(.system(size: 14))
                                                        .monospacedDigit()
                                                        .foregroundStyle(BBDTheme.textSecondary)
                                                }
                                            }
                                        }
                                        .padding(.top, 2)

                                        HStack {
                                            Spacer()
                                            Button("Применить") {
                                                store.applyStrategy(item.effectiveStrategy ?? item.strategy)
                                            }
                                            .font(.system(size: 14, weight: .medium))
                                            .foregroundStyle(BBDTheme.accent)
                                            .padding(.top, 4)
                                        }
                                    }
                                }
                                .padding(16)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(BBDTheme.bgElevated)
                                )
                                .onTapGesture {
                                    store.applyStrategy(item.effectiveStrategy ?? item.strategy)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, 24)
                    }
                } else {
                    Spacer()
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Данный раздел предоставляет возможность протестировать работу приложения с помощью набора заранее подготовленных команд.\nВ процессе тестирования система проверяет доступность различных сайтов через прокси, и вы можете наблюдать за ходом выполнения в режиме реального времени.")
                        Text("Обратите внимание, что результаты тестов могут быть полезны для предварительной оценки работы прокси, однако их успешное прохождение не гарантирует безупречную работу в реальных условиях.")
                    }
                    .font(.system(size: 14))
                    .foregroundStyle(BBDTheme.textSecondary)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 26)
                }
            }
        }
        .navigationBarHidden(true)
    }
}

// MARK: - Tester Settings Screen

private enum TesterFieldDialog: Identifiable {
    case delay, requests, parallel, timeout, sni, sourceSelect, localEditor
    var id: Int { hashValue }
}

private struct TesterSettingsScreen: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Binding var path: [AppRoute]

    @State private var activeField: TesterFieldDialog? = nil
    @State private var textValue: String = ""
    @State private var showStratsImporter = false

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

                        SettingsRow(
                            icon: nil,
                            title: "Источник стратегий",
                            subtitle: "\(store.strategySource.rawValue) (\(store.activeSourceStrategies.count))"
                        ) {
                            activeField = .sourceSelect
                        }

                        SettingsRow(
                            icon: nil,
                            title: "Локальный список / файл *.strats",
                            subtitle: store.strategySource == .local
                                ? "Стратегий: \(store.activeSourceStrategies.count) (нажмите для редактирования)"
                                : "Импорт из файла *.strats или буфера обмена"
                        ) {
                            textValue = store.localStrategiesText
                            activeField = .localEditor
                        }
                    }
                    .padding(.top, 8)
                }
            }

            if let field = activeField {
                Color.black.opacity(0.55).ignoresSafeArea().onTapGesture { activeField = nil }
                if field == .sourceSelect {
                    RadioDialogCard(
                        title: "Источник стратегий",
                        options: StrategySource.allCases,
                        selected: store.strategySource,
                        label: { $0.rawValue },
                        onSelect: { src in
                            store.strategySource = src
                            activeField = nil
                        },
                        onCancel: { activeField = nil }
                    )
                } else if field == .localEditor {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Локальные стратегии (*.strats)")
                            .font(.system(size: 18))
                            .foregroundStyle(BBDTheme.textPrimary)

                        HStack(spacing: 14) {
                            Button("Файл *.strats") {
                                showStratsImporter = true
                            }
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(BBDTheme.accent)

                            Button("Из буфера") {
                                if let clip = UIPasteboard.general.string {
                                    textValue = clip
                                }
                            }
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(BBDTheme.accent)
                        }

                        TextEditor(text: $textValue)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(BBDTheme.textPrimary)
                            .scrollContentBackground(.hidden)
                            .frame(height: 210)
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 10).fill(BBDTheme.bg))

                        HStack {
                            Spacer()
                            Button("Отмена") { activeField = nil }.foregroundStyle(BBDTheme.textSecondary)
                            Button("Сохранить") {
                                store.importLocalStrategiesFromText(textValue)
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
        .fileImporter(
            isPresented: $showStratsImporter,
            allowedContentTypes: [.data, .plainText]
        ) { result in
            if case .success(let url) = result {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let text = try? String(contentsOf: url, encoding: .utf8) {
                    textValue = text
                    store.importLocalStrategiesFromText(text)
                    activeField = nil
                } else {
                    store.showBanner("Не удалось прочитать файл")
                }
            }
        }
    }

    private func fieldTitle(_ f: TesterFieldDialog) -> String {
        switch f {
        case .delay: return "Ожидание (сек)"
        case .requests: return "Запросов к домену"
        case .parallel: return "Макс. параллельных"
        case .timeout: return "Таймаут (сек)"
        case .sni: return "SNI фейк пакетов"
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
