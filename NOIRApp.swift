import SwiftUI
import Combine
import UIKit

// MARK: - Entry Point

@main
struct NOIRApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
    }
}

// MARK: - Extra OLED Palette

private enum Palette {
    static let oledBlack = Color(hex: 0x000000)
    static let obsidian  = Color(hex: 0x08080A)
    static let carbon    = Color(hex: 0x111114)
    static let graphite  = Color(hex: 0x1A1A1F)
    static let titanium  = Color(hex: 0xF5F5F7)
    static let pewter    = Color(hex: 0x7A7A82)
    static let ash       = Color(hex: 0x3A3A40)
    static let hairline  = Color.white.opacity(0.08)
    static let hairlineStrong = Color.white.opacity(0.16)
}

private enum AccentTone: Int, CaseIterable {
    case pure = 0
    case champagne = 1
    case infrared = 2

    var color: Color {
        switch self {
        case .pure:      return Color(hex: 0xF5F5F7)
        case .champagne: return Color(hex: 0xD8C8B0)
        case .infrared:  return Color(hex: 0xFF3B30)
        }
    }

    var label: String {
        switch self {
        case .pure:      return "PURE"
        case .champagne: return "SAND"
        case .infrared:  return "RED"
        }
    }

    func next() -> AccentTone {
        AccentTone(rawValue: (rawValue + 1) % AccentTone.allCases.count) ?? .pure
    }
}

private enum InstrumentMode: String, CaseIterable {
    case focus = "FOCUS"
    case breath = "BREATH"
}

// MARK: - Haptics

private enum Haptics {
    static func light() {
        let g = UIImpactFeedbackGenerator(style: .light)
        g.prepare()
        g.impactOccurred()
    }

    static func soft() {
        let g = UIImpactFeedbackGenerator(style: .soft)
        g.prepare()
        g.impactOccurred(intensity: 0.75)
    }

    static func medium() {
        let g = UIImpactFeedbackGenerator(style: .medium)
        g.prepare()
        g.impactOccurred()
    }

    static func complete() {
        let g = UINotificationFeedbackGenerator()
        g.prepare()
        g.notificationOccurred(.success)
    }
}

// MARK: - Main View

struct ContentView: View {
    @State private var mode: InstrumentMode = .focus
    @State private var accent: AccentTone = .pure

    @State private var selectedMinutes: Int = 25
    @State private var remainingSeconds: Double = 25 * 60
    @State private var isRunning: Bool = false
    @State private var isComplete: Bool = false

    @State private var breathElapsed: Double = 0
    @State private var lastBreathPhase: Int = -1
    @State private var lastTickDate: Date? = nil

    private let presets = [5, 15, 25, 45]
    private let ticker = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            Palette.oledBlack.ignoresSafeArea()

            VStack(spacing: 0) {
                headerBar
                Spacer(minLength: 24)

                Group {
                    if mode == .focus {
                        focusDial
                    } else {
                        breathInstrument
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.97)))

                Spacer(minLength: 24)
                bottomDock
            }
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 16)
        }
        .onReceive(ticker) { now in
            handleTick(now)
        }
    }

    // MARK: Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Circle()
                    .fill(isRunning ? accent.color : Palette.ash)
                    .frame(width: 6, height: 6)
                    .animation(.easeInOut(duration: 0.3), value: isRunning)

                Text("NØIR")
                    .font(.system(size: 13, weight: .semibold, design: .default))
                    .tracking(4.5)
                    .foregroundStyle(Palette.titanium)
            }

            Spacer()

            HStack(spacing: 2) {
                ForEach(InstrumentMode.allCases, id: \.self) { item in
                    Button {
                        switchMode(to: item)
                    } label: {
                        Text(item.rawValue)
                            .font(.system(size: 10, weight: .medium))
                            .tracking(1.6)
                            .foregroundStyle(mode == item ? Palette.titanium : Palette.pewter)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                Capsule()
                                    .fill(mode == item ? Palette.carbon : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(
                Capsule()
                    .fill(Palette.obsidian)
                    .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 0.5))
            )

            Button {
                Haptics.light()
                withAnimation(.easeInOut(duration: 0.25)) {
                    accent = accent.next()
                }
            } label: {
                Circle()
                    .fill(accent.color)
                    .frame(width: 10, height: 10)
                    .padding(10)
                    .background(
                        Circle()
                            .fill(Palette.obsidian)
                            .overlay(Circle().strokeBorder(Palette.hairline, lineWidth: 0.5))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Accent \(accent.label)")
        }
    }

    // MARK: Focus Dial

    private var focusProgress: Double {
        let total = Double(selectedMinutes * 60)
        guard total > 0 else { return 0 }
        return max(0, min(1, remainingSeconds / total))
    }

    private var formattedTime: String {
        let total = max(0, Int(ceil(remainingSeconds)))
        let m = total / 60
        let s = total % 60
        return String(format: "%02d:%02d", m, s)
    }

    private var focusStatusText: String {
        if isComplete { return "COMPLETE" }
        if isRunning  { return "IN SESSION" }
        if remainingSeconds < Double(selectedMinutes * 60) { return "PAUSED" }
        return "READY"
    }

    private var focusDial: some View {
        ZStack {
            // Precision 60-tick perimeter
            ForEach(0..<60, id: \.self) { index in
                let isMajor = index % 5 == 0
                let tickFraction = Double(index) / 60.0
                let isLit = tickFraction <= focusProgress && focusProgress > 0

                Rectangle()
                    .fill(isLit ? accent.color.opacity(isMajor ? 0.9 : 0.45) : Palette.graphite)
                    .frame(width: isMajor ? 1.5 : 1, height: isMajor ? 8 : 4)
                    .offset(y: -136)
                    .rotationEffect(.degrees(Double(index) * 6))
            }

            // Track
            Circle()
                .stroke(Palette.graphite, lineWidth: 1.5)
                .frame(width: 242, height: 242)

            // Active Arc
            Circle()
                .trim(from: 0, to: focusProgress)
                .stroke(
                    accent.color,
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                )
                .frame(width: 242, height: 242)
                .rotationEffect(.degrees(-90))

            // Readout
            VStack(spacing: 10) {
                Text(focusStatusText)
                    .font(.system(size: 10, weight: .medium))
                    .tracking(3.2)
                    .foregroundStyle(isComplete ? accent.color : Palette.pewter)

                Text(formattedTime)
                    .font(.system(size: 56, weight: .ultraLight, design: .default))
                    .monospacedDigit()
                    .foregroundStyle(Palette.titanium)
                    .contentTransition(.numericText())

                Text("\(selectedMinutes) MIN")
                    .font(.system(size: 10, weight: .regular))
                    .tracking(2.4)
                    .foregroundStyle(Palette.ash)
            }
        }
        .frame(width: 290, height: 290)
    }

    // MARK: Breath Instrument (4-4-4-4)

    private var breathPhaseIndex: Int {
        let pos = breathElapsed.truncatingRemainder(dividingBy: 16.0)
        return min(3, max(0, Int(pos / 4.0)))
    }

    private var breathPhaseLabel: String {
        switch breathPhaseIndex {
        case 0: return "INHALE"
        case 1: return "HOLD"
        case 2: return "EXHALE"
        default: return "REST"
        }
    }

    private var breathCountdown: Int {
        let pos = breathElapsed.truncatingRemainder(dividingBy: 16.0)
        let inPhase = pos.truncatingRemainder(dividingBy: 4.0)
        return max(1, 4 - Int(inPhase))
    }

    private var breathScale: CGFloat {
        let pos = breathElapsed.truncatingRemainder(dividingBy: 16.0)
        switch breathPhaseIndex {
        case 0:
            let t = pos / 4.0
            let eased = 0.5 - 0.5 * cos(.pi * t)
            return CGFloat(0.42 + 0.58 * eased)
        case 1:
            return 1.0
        case 2:
            let t = (pos - 8.0) / 4.0
            let eased = 0.5 - 0.5 * cos(.pi * t)
            return CGFloat(1.0 - 0.58 * eased)
        default:
            return 0.42
        }
    }

    private var breathInstrument: some View {
        ZStack {
            // Outer guide boundary
            Circle()
                .stroke(Palette.graphite, lineWidth: 1)
                .frame(width: 244, height: 244)

            // Secondary harmonic ring
            Circle()
                .stroke(accent.color.opacity(0.18), lineWidth: 1)
                .frame(width: 244, height: 244)
                .scaleEffect(0.4 + 0.6 * breathScale)

            // Core breathing halo
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            accent.color.opacity(0.14),
                            accent.color.opacity(0.03),
                            Color.clear
                        ],
                        center: .center,
                        startRadius: 8,
                        endRadius: 122
                    )
                )
                .frame(width: 244, height: 244)
                .scaleEffect(breathScale)

            // Precision active outline
            Circle()
                .stroke(accent.color.opacity(0.85), lineWidth: 1.2)
                .frame(width: 244, height: 244)
                .scaleEffect(breathScale)

            // Phase Readout
            VStack(spacing: 8) {
                Text(isRunning ? breathPhaseLabel : "4 · 4 · 4 · 4")
                    .font(.system(size: 11, weight: .medium))
                    .tracking(3.4)
                    .foregroundStyle(Palette.pewter)

                Text(isRunning ? "\(breathCountdown)" : "BREATH")
                    .font(.system(size: isRunning ? 48 : 22, weight: .ultraLight))
                    .monospacedDigit()
                    .tracking(isRunning ? 0 : 5)
                    .foregroundStyle(Palette.titanium)
                    .contentTransition(.numericText())
            }
        }
        .frame(width: 290, height: 290)
    }

    // MARK: Bottom Dock

    private var bottomDock: some View {
        VStack(spacing: 16) {
            if mode == .focus {
                HStack(spacing: 6) {
                    ForEach(presets, id: \.self) { mins in
                        let selected = selectedMinutes == mins
                        Button {
                            selectPreset(mins)
                        } label: {
                            Text(String(format: "%02d", mins))
                                .font(.system(size: 13, weight: selected ? .medium : .regular))
                                .monospacedDigit()
                                .foregroundStyle(selected ? Palette.titanium : Palette.pewter)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(
                                    Capsule()
                                        .fill(selected ? Palette.carbon : Color.clear)
                                        .overlay(
                                            Capsule()
                                                .strokeBorder(
                                                    selected ? Palette.hairlineStrong : Color.clear,
                                                    lineWidth: 0.5
                                                )
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(
                    Capsule()
                        .fill(Palette.obsidian)
                        .overlay(Capsule().strokeBorder(Palette.hairline, lineWidth: 0.5))
                )
            }

            HStack(spacing: 12) {
                Button {
                    toggleRun()
                } label: {
                    Text(isRunning ? "PAUSE" : (isComplete ? "RESTART" : "START"))
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(3.0)
                        .foregroundStyle(isRunning ? Palette.titanium : Palette.oledBlack)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(
                            Capsule()
                                .fill(isRunning ? Palette.carbon : accent.color)
                                .overlay(
                                    Capsule()
                                        .strokeBorder(
                                            isRunning ? Palette.hairlineStrong : Color.clear,
                                            lineWidth: 0.75
                                        )
                                )
                        )
                }
                .buttonStyle(.plain)

                Button {
                    resetCurrent()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 15, weight: .light))
                        .foregroundStyle(Palette.pewter)
                        .frame(width: 54, height: 54)
                        .background(
                            Circle()
                                .fill(Palette.obsidian)
                                .overlay(Circle().strokeBorder(Palette.hairline, lineWidth: 0.5))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reset")
            }
        }
    }

    // MARK: Actions & Timer

    private func switchMode(to newMode: InstrumentMode) {
        guard mode != newMode else { return }
        Haptics.light()
        isRunning = false
        lastTickDate = nil
        lastBreathPhase = -1
        withAnimation(.easeInOut(duration: 0.25)) {
            mode = newMode
        }
    }

    private func selectPreset(_ mins: Int) {
        Haptics.light()
        isRunning = false
        isComplete = false
        lastTickDate = nil
        selectedMinutes = mins
        withAnimation(.snappy(duration: 0.25)) {
            remainingSeconds = Double(mins * 60)
        }
    }

    private func toggleRun() {
        Haptics.medium()
        if mode == .focus && isComplete {
            remainingSeconds = Double(selectedMinutes * 60)
            isComplete = false
        }
        isRunning.toggle()
        lastTickDate = isRunning ? Date() : nil
        if !isRunning {
            lastBreathPhase = -1
        }
    }

    private func resetCurrent() {
        Haptics.light()
        isRunning = false
        isComplete = false
        lastTickDate = nil
        lastBreathPhase = -1
        withAnimation(.snappy(duration: 0.25)) {
            if mode == .focus {
                remainingSeconds = Double(selectedMinutes * 60)
            } else {
                breathElapsed = 0
            }
        }
    }

    private func handleTick(_ now: Date) {
        guard isRunning else { return }
        let previous = lastTickDate ?? now
        let delta = min(0.5, max(0, now.timeIntervalSince(previous)))
        lastTickDate = now

        if mode == .focus {
            if remainingSeconds > delta {
                withAnimation(.snappy(duration: 0.15)) {
                    remainingSeconds -= delta
                }
            } else {
                remainingSeconds = 0
                isRunning = false
                isComplete = true
                lastTickDate = nil
                Haptics.complete()
            }
        } else {
            breathElapsed += delta
            let currentPhase = breathPhaseIndex
            if currentPhase != lastBreathPhase {
                lastBreathPhase = currentPhase
                Haptics.soft()
            }
        }
    }
}

// MARK: - Color Hex Helper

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
