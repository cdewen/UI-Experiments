import Foundation
import SwiftUI

enum AnimationPart: String, CaseIterable, Codable, Identifiable {
    case menuMorph = "Menu open / close"
    case menuRows = "Menu row reveal"
    case plusTrigger = "Plus fade / scale"
    case panelMorph = "Secondary-page expand"
    case closeDissolve = "Close dissolve"
    case composerResize = "Composer attachments"
    case attachmentChip = "Attachment chips"

    var id: String { rawValue }
    var detail: String {
        switch self {
        case .menuMorph: "Glass surface grows from the trigger"
        case .menuRows: "Camera, Photos, and Files rows"
        case .plusTrigger: "Composer plus opacity and scale"
        case .panelMorph: "Menu surface expands into a page"
        case .closeDissolve: "Glass fade at the end of close"
        case .composerResize: "Shared input and attachment surface"
        case .attachmentChip: "Chip insertion and removal"
        }
    }
}

enum TimingCurve: String, CaseIterable, Codable, Identifiable {
    case spring = "Spring", easeOut = "Ease out", easeInOut = "Ease in-out", linear = "Linear"
    var id: String { rawValue }
}

struct AnimationTuning: Codable, Equatable {
    var curve: TimingCurve
    var duration: Double
    var damping: Double
    var delay: Double

    func animation() -> Animation {
        switch curve {
        case .spring: return .spring(response: duration, dampingFraction: damping).delay(delay)
        case .easeOut: return .easeOut(duration: duration).delay(delay)
        case .easeInOut: return .easeInOut(duration: duration).delay(delay)
        case .linear: return .linear(duration: duration).delay(delay)
        }
    }

    static let defaults: [AnimationPart: AnimationTuning] = [
        .menuMorph: .init(curve: .spring, duration: 0.26, damping: 0.79, delay: 0),
        .menuRows: .init(curve: .easeOut, duration: 0.27, damping: 1, delay: 0),
        .plusTrigger: .init(curve: .linear, duration: 0.28, damping: 1, delay: 0.12),
        .panelMorph: .init(curve: .spring, duration: 0.30, damping: 0.84, delay: 0),
        .closeDissolve: .init(curve: .easeOut, duration: 0.11, damping: 1, delay: 0.12),
        .composerResize: .init(curve: .spring, duration: 0.20, damping: 0.72, delay: 0),
        .attachmentChip: .init(curve: .spring, duration: 0.35, damping: 0.75, delay: 0)
    ]
}

struct AnimationTuningDeck: View {
    @Binding var tunings: [AnimationPart: AnimationTuning]
    let save: () -> Void
    @State private var saved = false
    @State private var selection: AnimationPart = .menuMorph

    var body: some View {
        VStack(spacing: 6) {
            TabView(selection: $selection) {
                ForEach(AnimationPart.allCases) { part in
                    TuningPage(part: part, tuning: binding(for: part)) {
                        tunings[part] = AnimationTuning.defaults[part]!
                    }
                        .padding(.horizontal, 8)
                        .tag(part)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(height: 282)

            HStack(spacing: 6) {
                ForEach(AnimationPart.allCases) { part in
                    Circle()
                        .fill(part == selection ? Color.white : Color.white.opacity(0.3))
                        .frame(width: part == selection ? 7 : 6, height: part == selection ? 7 : 6)
                        .onTapGesture { withAnimation(.easeInOut(duration: 0.18)) { selection = part } }
                }
            }
            .frame(height: 16)

            Button {
                save()
                withAnimation(.easeOut(duration: 0.18)) { saved = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                    withAnimation(.easeOut(duration: 0.18)) { saved = false }
                }
            } label: {
                Label(saved ? "Saved to animations.txt" : "Save animation settings", systemImage: saved ? "checkmark" : "square.and.arrow.down")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity).frame(height: 40)
            }
            .buttonStyle(.bordered)
            .tint(saved ? .green : .white)
        }
    }

    private func binding(for part: AnimationPart) -> Binding<AnimationTuning> {
        Binding(get: { tunings[part] ?? .defaults[part]! }, set: { tunings[part] = $0 })
    }
}

private struct TuningPage: View {
    let part: AnimationPart
    @Binding var tuning: AnimationTuning
    let reset: () -> Void
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text(part.rawValue).font(.system(size: 17, weight: .semibold))
                    Spacer()
                    Button("Reset", action: reset).font(.caption.weight(.semibold))
                }
                Text(part.detail).font(.caption).foregroundStyle(.secondary)
                Picker("Curve", selection: $tuning.curve) {
                    ForEach(TimingCurve.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu)
                VStack(spacing: 10) {
                    TuningValue(title: tuning.curve == .spring ? "Response" : "Duration", value: $tuning.duration, range: 0.08...1.2)
                    if tuning.curve == .spring {
                        TuningValue(title: "Damping", value: $tuning.damping, range: 0.35...1)
                    }
                    TuningValue(title: "Delay", value: $tuning.delay, range: 0...0.6)
                }
                .padding(.bottom, 12)
            }
            .padding(.horizontal, 16)
        }
        .foregroundStyle(.white)
    }
}

private struct TuningValue: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            HStack {
                Text(value, format: .number.precision(.fractionLength(2))).font(.caption.monospacedDigit())
                Spacer()
            }
            Slider(value: $value, in: range)
                .tint(.blue)
                .frame(minHeight: 30)
        }
    }
}

enum AnimationTuningStore {
    private static let fileName = "animations.txt"

    static func load() -> [AnimationPart: AnimationTuning] {
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(fileName)
        let bundledURL = Bundle.main.url(forResource: "animations", withExtension: "txt")
        guard let url = FileManager.default.fileExists(atPath: documentsURL.path) ? documentsURL : bundledURL,
              let text = try? String(contentsOf: url, encoding: .utf8) else { return AnimationTuning.defaults }

        var result = AnimationTuning.defaults
        for block in text.components(separatedBy: "\n\n") {
            let lines = block.components(separatedBy: .newlines).filter { !$0.isEmpty }
            guard let title = lines.first, let part = AnimationPart(rawValue: title) else { continue }
            var value = result[part]!
            for line in lines.dropFirst() {
                let pieces = line.trimmingCharacters(in: .whitespaces).components(separatedBy: ": ")
                guard pieces.count == 2 else { continue }
                switch pieces[0] {
                case "curve": value.curve = TimingCurve(rawValue: pieces[1]) ?? value.curve
                case "duration": value.duration = Double(pieces[1]) ?? value.duration
                case "damping": value.damping = Double(pieces[1]) ?? value.damping
                case "delay": value.delay = Double(pieces[1]) ?? value.delay
                default: break
                }
            }
            result[part] = value
        }
        return result
    }

    static func save(_ tunings: [AnimationPart: AnimationTuning]) {
        let text = AnimationPart.allCases.map { part in
            let value = tunings[part] ?? AnimationTuning.defaults[part]!
            return """
            \(part.rawValue)
              curve: \(value.curve.rawValue)
              duration: \(String(format: "%.2f", value.duration))
              damping: \(String(format: "%.2f", value.damping))
              delay: \(String(format: "%.2f", value.delay))
            """
        }.joined(separator: "\n\n") + "\n"
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(fileName)
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }
}
