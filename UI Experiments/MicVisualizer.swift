import SwiftUI
import Combine
import MetalKit
import AVFoundation
import Accelerate

struct MicVisualizer: View {
    @StateObject private var model = SiriWaveModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPresented = false
    @State private var isShowingTuning = false

    private var foreground: Color {
        model.darkMode ? .white : Color(red: 0.08, green: 0.08, blue: 0.10)
    }

    var body: some View {
        ZStack {
            (model.darkMode ? Color.black : Color(red: 0.965, green: 0.958, blue: 0.945))
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text("VOICE / LIGHT")
                            .font(.caption2.weight(.semibold))
                            .tracking(1.8)
                            .foregroundStyle(foreground.opacity(0.46))

                        Text("Speak, and the light\nfinds its shape.")
                            .font(.system(size: 30, weight: .medium, design: .rounded))
                            .tracking(-0.7)
                            .foregroundStyle(foreground)
                    }

                    Spacer()

                    Button {
                        withAnimation(.easeInOut(duration: 0.35)) {
                            model.darkMode.toggle()
                        }
                    } label: {
                        Image(systemName: model.darkMode ? "sun.max.fill" : "moon.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 42, height: 42)
                            .background(foreground.opacity(0.075), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(foreground.opacity(0.72))
                    .accessibilityLabel(model.darkMode ? "Use light appearance" : "Use dark appearance")
                }
                .padding(.horizontal, 24)
                .padding(.top, 18)

                SiriWaveMetalView(
                    signal: model.signal,
                    isActive: isPresented && scenePhase == .active,
                    reduceMotion: reduceMotion,
                    darkMode: model.darkMode,
                    tuning: model.tuning
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .stroke(foreground.opacity(model.darkMode ? 0.09 : 0.055), lineWidth: 1)
                }
                .padding(.horizontal, 14)
                .padding(.top, 20)
                .padding(.bottom, 18)

                VStack(spacing: 13) {
                    Button {
                        isShowingTuning = true
                    } label: {
                        Label("Tune Visualizer", systemImage: "slider.horizontal.3")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(foreground.opacity(0.72))
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(foreground.opacity(0.065), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task { await model.toggleMicrophone() }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: model.microphoneIsActive ? "waveform" : "mic.fill")
                                .symbolEffect(.variableColor.iterative, isActive: model.microphoneIsActive && !reduceMotion)
                            Text(model.microphoneIsActive ? "Listening" : "Use Microphone")
                        }
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(model.darkMode ? .black : .white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(model.darkMode ? Color.white : Color.black, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(model.isChangingMicrophone)
                    .opacity(model.isChangingMicrophone ? 0.6 : 1)

                    Text(model.statusText)
                        .font(.caption)
                        .foregroundStyle(foreground.opacity(0.45))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 18)
            }
        }
        .navigationTitle("Siri Glow")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isShowingTuning) {
            SiriTuningPanel(model: model)
        }
        .onAppear {
            isPresented = true
            model.startConversationLoop()
        }
        .onDisappear {
            isPresented = false
            model.stopAllAudio()
        }
    }
}

private nonisolated struct SiriTuning: Equatable, Sendable {
    var sensitivityDB: Float = 0
    var peakCompression: Float = 0
    // Keep ordinary room tone from holding the visualizer open. Typical close
    // speech is comfortably above this while an iPhone's ambient floor is not.
    var noiseGateDB: Float = -56

    var peakHeight: Float = 0.54
    var colorSpread: Float = 3.0
    var detail: Float = 0.56
    var motionSpeed: Float = 2.1
    var maximumWake: Float = 1.0
    var minimumMotion: Float = 0

    var attack: Float = 9
    var release: Float = 3.5

    var lowInfluence: Float = 1
    var midInfluence: Float = 1
    var highInfluence: Float = 1

    var thickness: Float = 1
    var softness: Float = 1
}

private struct SiriTuningPanel: View {
    @ObservedObject var model: SiriWaveModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Input") {
                    TuningSlider(title: "Sensitivity", value: $model.tuning.sensitivityDB, range: 0...36, step: 1) {
                        "+\(Int($0.rounded())) dB"
                    }
                    TuningSlider(title: "Peak compression", value: $model.tuning.peakCompression, range: 0...1, step: 0.05) {
                        "\(Int($0 * 100))%"
                    }
                    TuningSlider(title: "Noise gate", value: $model.tuning.noiseGateDB, range: -80 ... -30, step: 1) {
                        "\(Int($0.rounded())) dBFS"
                    }
                }

                Section("Motion") {
                    TuningSlider(title: "Peak height", value: $model.tuning.peakHeight, range: 0.10...0.75, step: 0.01) {
                        String(format: "%.2f", $0)
                    }
                    TuningSlider(title: "Motion speed", value: $model.tuning.motionSpeed, range: 0.25...3.0, step: 0.05) {
                        String(format: "%.2f×", $0)
                    }
                    TuningSlider(title: "Maximum wake", value: $model.tuning.maximumWake, range: 0.20...1.0, step: 0.02) {
                        "\(Int($0 * 100))%"
                    }
                    TuningSlider(title: "Minimum motion", value: $model.tuning.minimumMotion, range: 0...0.50, step: 0.01) {
                        "\(Int($0 * 100))%"
                    }
                }

                Section("Spectrum") {
                    TuningSlider(title: "Color spread", value: $model.tuning.colorSpread, range: 0.35...4.5, step: 0.05) {
                        String(format: "%.2f", $0)
                    }
                    TuningSlider(title: "Wave detail", value: $model.tuning.detail, range: 0...0.75, step: 0.01) {
                        String(format: "%.2f", $0)
                    }
                    TuningSlider(title: "Low-band influence", value: $model.tuning.lowInfluence, range: 0...2, step: 0.05) {
                        String(format: "%.2f×", $0)
                    }
                    TuningSlider(title: "Mid-band influence", value: $model.tuning.midInfluence, range: 0...2, step: 0.05) {
                        String(format: "%.2f×", $0)
                    }
                    TuningSlider(title: "High-band influence", value: $model.tuning.highInfluence, range: 0...2, step: 0.05) {
                        String(format: "%.2f×", $0)
                    }
                }

                Section("Envelope") {
                    TuningSlider(title: "Attack", value: $model.tuning.attack, range: 1...18, step: 0.5) {
                        String(format: "%.1f", $0)
                    }
                    TuningSlider(title: "Release", value: $model.tuning.release, range: 0.5...10, step: 0.25) {
                        String(format: "%.2f", $0)
                    }
                }

                Section("Appearance") {
                    TuningSlider(title: "Ribbon thickness", value: $model.tuning.thickness, range: 0.45...2, step: 0.05) {
                        String(format: "%.2f×", $0)
                    }
                    TuningSlider(title: "Glow softness", value: $model.tuning.softness, range: 0.45...2.5, step: 0.05) {
                        String(format: "%.2f×", $0)
                    }
                }
            }
            .navigationTitle("Visualizer Tuning")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { model.tuning = SiriTuning() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }
}

private struct TuningSlider: View {
    let title: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let step: Float
    let formatter: (Float) -> String

    init(
        title: String,
        value: Binding<Float>,
        range: ClosedRange<Float>,
        step: Float,
        formatter: @escaping (Float) -> String
    ) {
        self.title = title
        _value = value
        self.range = range
        self.step = step
        self.formatter = formatter
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(formatter(value))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .font(.subheadline)

            Slider(value: $value, in: range, step: step)
                .accessibilityLabel(title)
                .accessibilityValue(formatter(value))
        }
        .padding(.vertical, 3)
    }
}

@MainActor
private final class SiriWaveModel: ObservableObject {
    let signal = SiriSignalSource()

    @Published var microphoneIsActive = false
    @Published var isChangingMicrophone = false
    @Published var darkMode = false
    @Published var permissionWasDenied = false
    @Published var conversationIsPlaying = false
    @Published var tuning = SiriTuning() {
        didSet { signal.setTuning(tuning) }
    }

    var statusText: String {
        if permissionWasDenied {
            return "Microphone unavailable • using the bundled conversation loop"
        }
        if microphoneIsActive {
            return "Live microphone • audio stays on this device"
        }
        if conversationIsPlaying {
            return "Conversation loop • driving the visualizer locally"
        }
        return "Procedural fallback • nothing is recorded or transmitted"
    }

    func toggleMicrophone() async {
        if microphoneIsActive {
            stopMicrophone()
            return
        }

        isChangingMicrophone = true
        signal.stopConversationLoop()
        conversationIsPlaying = false
        let enabled = await signal.enableMicrophone()
        microphoneIsActive = enabled
        permissionWasDenied = !enabled
        if !enabled { startConversationLoop() }
        isChangingMicrophone = false
    }

    func stopMicrophone() {
        signal.disableMicrophone()
        microphoneIsActive = false
        startConversationLoop()
    }

    func startConversationLoop() {
        guard !microphoneIsActive else { return }
        conversationIsPlaying = signal.startConversationLoop()
    }

    func stopAllAudio() {
        signal.disableMicrophone()
        signal.stopConversationLoop()
        microphoneIsActive = false
        conversationIsPlaying = false
    }

    deinit {
        signal.stopAllAudio()
    }
}

private nonisolated struct AudioBands {
    var low: Float = 0
    var mid: Float = 0
    var high: Float = 0
    var level: Float = 0
}

private nonisolated final class SiriSignalSource: @unchecked Sendable {
    private let fftSize = 1024
    private let halfFFT = 512
    private let analysisQueue = DispatchQueue(label: "siri-glow.audio-analysis", qos: .userInteractive)
    private let analysisGate = DispatchSemaphore(value: 1)
    private let lock = NSLock()

    private var microphoneEngine: AVAudioEngine?
    private var playbackEngine: AVAudioEngine?
    private var conversationPlayer: AVAudioPlayerNode?
    private var conversationBuffer: AVAudioPCMBuffer?
    private var rawBands = AudioBands()
    // 0 = procedural fallback, 1 = bundled conversation, 2 = microphone.
    private var inputMode = 0
    private var analysisGeneration: UInt = 0
    private var tuning = SiriTuning()
    private var fftSetup: FFTSetup?
    private var window = [Float](repeating: 0, count: 1024)
    private var smoothedSpectrum = [Float](repeating: 0, count: 512)
    private var spectrumGeneration: UInt = 0
    private var sampleAccumulator: [Float] = []
    private var accumulatorGeneration: UInt = 0

    // These values are consumed only by the Metal render loop.
    private var smoothed = AudioBands()
    private var clock: Float = 0
    private var phraseIndex = 0
    private var phraseTime: Float = 0
    private var previousLive = false
    private(set) var simulatedEnvelope: Float = 0

    private let phrases: [(speak: Float, pause: Float, force: Float)] = [
        (2.6, 1.5, 0.85), (1.3, 0.9, 0.55), (3.9, 2.1, 1.0),
        (1.8, 1.2, 0.70), (3.1, 2.6, 0.90), (1.1, 1.7, 0.45)
    ]

    init() {
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        fftSetup = vDSP_create_fftsetup(vDSP_Length(log2(Float(fftSize))), FFTRadix(kFFTRadix2))
    }

    deinit {
        stopAllAudio()
        if let fftSetup { vDSP_destroy_fftsetup(fftSetup) }
    }

    var hasAnalyzedInput: Bool {
        lock.withLock { inputMode != 0 }
    }

    var isMicrophoneLive: Bool {
        lock.withLock { inputMode == 2 }
    }

    func setTuning(_ newValue: SiriTuning) {
        lock.withLock { tuning = newValue }
    }

    func enableMicrophone() async -> Bool {
        if isMicrophoneLive { return true }

        let allowed = await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
        guard allowed else { return false }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)

            let newEngine = AVAudioEngine()
            let input = newEngine.inputNode
            try input.setVoiceProcessingEnabled(true)
            let format = input.inputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                try? session.setActive(false)
                return false
            }

            let sampleRate = Float(format.sampleRate)
            let generation = lock.withLock { () -> UInt in
                analysisGeneration &+= 1
                inputMode = 2
                rawBands = AudioBands()
                return analysisGeneration
            }

            // Keep at most one FFT in flight. Audio callbacks may arrive faster than a
            // background queue can drain; queuing every frame makes the display lag and
            // releases a visible burst when recording stops.
            input.installTap(onBus: 0, bufferSize: AVAudioFrameCount(fftSize), format: nil) { [weak self] buffer, _ in
                self?.consume(buffer, sampleRate: sampleRate, generation: generation)
            }

            microphoneEngine = newEngine
            newEngine.prepare()
            try newEngine.start()
            return true
        } catch {
            disableMicrophone()
            return false
        }
    }

    func startConversationLoop() -> Bool {
        if lock.withLock({ inputMode == 1 }) { return true }
        guard lock.withLock({ inputMode != 2 }),
              let url = Bundle.main.url(forResource: "conversation", withExtension: "mp3") else {
            return false
        }

        stopConversationLoop()

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)

            let file = try AVAudioFile(forReading: url)
            guard file.length > 0, file.length <= Int64(UInt32.max),
                  let decoded = AVAudioPCMBuffer(
                    pcmFormat: file.processingFormat,
                    frameCapacity: AVAudioFrameCount(file.length)
                  ) else { return false }
            try file.read(into: decoded)

            let engine = AVAudioEngine()
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: file.processingFormat)

            let generation = lock.withLock { () -> UInt in
                analysisGeneration &+= 1
                inputMode = 1
                rawBands = AudioBands()
                return analysisGeneration
            }

            let mixer = engine.mainMixerNode
            mixer.installTap(onBus: 0, bufferSize: AVAudioFrameCount(fftSize), format: nil) { [weak self] buffer, _ in
                self?.consume(buffer, sampleRate: Float(buffer.format.sampleRate), generation: generation)
            }

            playbackEngine = engine
            conversationPlayer = player
            conversationBuffer = decoded
            engine.prepare()
            try engine.start()
            player.scheduleBuffer(decoded, at: nil, options: .loops)
            player.play()
            return true
        } catch {
            stopConversationLoop()
            return false
        }
    }

    func stopConversationLoop() {
        conversationPlayer?.stop()
        if let engine = playbackEngine {
            engine.mainMixerNode.removeTap(onBus: 0)
            engine.stop()
        }
        conversationPlayer = nil
        conversationBuffer = nil
        playbackEngine = nil

        let wasConversation = lock.withLock { () -> Bool in
            guard inputMode == 1 else { return false }
            analysisGeneration &+= 1
            inputMode = 0
            rawBands = AudioBands()
            return true
        }
        if wasConversation {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    func stopAllAudio() {
        disableMicrophone()
        stopConversationLoop()
    }

    private func consume(_ buffer: AVAudioPCMBuffer, sampleRate: Float, generation: UInt) {
        guard let channel = buffer.floatChannelData?.pointee else { return }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }

        guard analysisGate.wait(timeout: .now()) == .success else { return }
        let samples = Array(UnsafeBufferPointer(start: channel, count: count))
        analysisQueue.async {
            defer { self.analysisGate.signal() }
            self.appendForAnalysis(samples, sampleRate: sampleRate, generation: generation)
        }
    }

    private func appendForAnalysis(_ samples: [Float], sampleRate: Float, generation: UInt) {
        if accumulatorGeneration != generation {
            sampleAccumulator.removeAll(keepingCapacity: true)
            accumulatorGeneration = generation
        }
        sampleAccumulator.append(contentsOf: samples)

        // Match AnalyserNode's fixed 1,024-sample FFT instead of zero-padding the
        // smaller 10 ms buffers commonly emitted by iOS voice processing.
        while sampleAccumulator.count >= fftSize {
            analyse(Array(sampleAccumulator.prefix(fftSize)), sampleRate: sampleRate, generation: generation)
            sampleAccumulator.removeFirst(fftSize / 2)
        }
    }

    func disableMicrophone() {
        if let engine = microphoneEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        microphoneEngine = nil

        let wasMicrophone = lock.withLock { () -> Bool in
            guard inputMode == 2 else { return false }
            analysisGeneration &+= 1
            inputMode = 0
            rawBands = AudioBands()
            return true
        }
        if wasMicrophone {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private func analyse(_ samples: [Float], sampleRate: Float, generation: UInt) {
        guard let fftSetup else { return }
        let currentTuning = lock.withLock { tuning }

        var input = [Float](repeating: 0, count: fftSize)
        if samples.count >= fftSize {
            input.replaceSubrange(0..<fftSize, with: samples.suffix(fftSize))
        } else {
            input.replaceSubrange(0..<samples.count, with: samples)
        }

        var mean: Float = 0
        vDSP_meanv(input, 1, &mean, vDSP_Length(fftSize))
        var negativeMean = -mean
        vDSP_vsadd(input, 1, &negativeMean, &input, 1, vDSP_Length(fftSize))

        var windowed = [Float](repeating: 0, count: fftSize)
        vDSP_vmul(input, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))

        var real = [Float](repeating: 0, count: halfFFT)
        var imaginary = [Float](repeating: 0, count: halfFFT)
        var magnitudes = [Float](repeating: 0, count: halfFFT)

        real.withUnsafeMutableBufferPointer { realBuffer in
            imaginary.withUnsafeMutableBufferPointer { imaginaryBuffer in
                var split = DSPSplitComplex(realp: realBuffer.baseAddress!, imagp: imaginaryBuffer.baseAddress!)
                windowed.withUnsafeBufferPointer { source in
                    source.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: halfFFT) { complex in
                        vDSP_ctoz(complex, 2, &split, 1, vDSP_Length(halfFFT))
                    }
                }
                vDSP_fft_zrip(fftSetup, &split, 1, vDSP_Length(log2(Float(fftSize))), FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(halfFFT))
            }
        }
        magnitudes[0] = 0

        if spectrumGeneration != generation {
            smoothedSpectrum = [Float](repeating: 0, count: halfFFT)
            spectrumGeneration = generation
        }

        // WebAudio's getByteFrequencyData maps approximately -100...-30 dB to
        // 0...1 after AnalyserNode has smoothed every FFT bin. Reproduce that
        // behavior before grouping bins by their actual frequency.
        let analyserSmoothing = powf(0.86, 60 * Float(fftSize / 2) / max(sampleRate, 1))
        for index in 1..<halfFFT {
            let amplitude = sqrt(max(0, magnitudes[index])) * (2 / Float(fftSize))
            let decibels = 20 * log10(max(amplitude, 0.000_000_1)) + currentTuning.sensitivityDB
            let byteEquivalent = min(1, max(0, (decibels + 100) / 70))
            smoothedSpectrum[index] = smoothedSpectrum[index] * analyserSmoothing
                + byteEquivalent * (1 - analyserSmoothing)
        }

        func band(_ lowHz: Float, _ highHz: Float) -> Float {
            let binHz = sampleRate / Float(fftSize)
            let lower = max(1, Int(floor(lowHz / binHz)))
            let upper = min(halfFFT, Int(ceil(highHz / binHz)))
            guard upper > lower else { return 0 }
            var total: Float = 0
            for index in lower..<upper { total += smoothedSpectrum[index] }
            return total / Float(upper - lower)
        }

        func response(_ value: Float) -> Float {
            let x = max(0, value) * 2.3
            let mapped = x / (1 + x * 0.55)
            return pow(mapped, 1 - 0.65 * currentTuning.peakCompression)
        }

        var squareMean: Float = 0
        vDSP_measqv(input, 1, &squareMean, vDSP_Length(fftSize))
        let overallRMS = sqrt(max(0, squareMean))
        let inputDB = 20 * log10(max(overallRMS, 0.000_000_1)) + currentTuning.sensitivityDB
        let gate = noiseGateAmount(inputDB, thresholdDB: currentTuning.noiseGateDB)
        // Drive the wake envelope from RMS rather than the averaged FFT bins.
        // This leaves a useful amount of headroom between quiet speech and loud
        // speech instead of letting broadband room noise nearly saturate it.
        let vocalRange = max(12, -18 - currentTuning.noiseGateDB)
        let vocalLevel = min(1, max(0, (inputDB - currentTuning.noiseGateDB) / vocalRange))
        let shapedLevel = pow(vocalLevel, 0.78) * gate
        let low = band(60, 320)
        let mid = band(320, 1_600)
        let high = band(1_600, 6_000)
        let next = AudioBands(
            low: response(low) * gate,
            mid: response(mid) * gate,
            high: response(high) * gate,
            level: shapedLevel
        )

        lock.withLock {
            guard inputMode != 0, generation == analysisGeneration else { return }
            rawBands = next
        }
    }

    private func noiseGateAmount(_ decibels: Float, thresholdDB: Float) -> Float {
        // An 8 dB knee prevents adjacent buffers from snapping fully open/closed.
        let normalized = min(1, max(0, (decibels - (thresholdDB - 4)) / 8))
        return normalized * normalized * (3 - 2 * normalized)
    }

    func read(deltaTime dt: Float) -> AudioBands {
        clock += dt

        let (live, microphoneBands, currentTuning) = lock.withLock {
            (inputMode != 0, rawBands, tuning)
        }
        if live != previousLive {
            smoothed = AudioBands()
            previousLive = live
        }

        let target: AudioBands
        if live {
            target = microphoneBands
        } else {
            let envelope = advancePhrase(by: dt)
            let lowShape = envelope
            let midShape = pow(envelope, 0.85)
            let highShape = pow(envelope, 1.35)
            let low = max(0, (0.45 + 0.45 * sin(clock * 0.8) * sin(clock * 0.37 + 1)) * lowShape)
            let mid = max(0, (0.40 + 0.40 * sin(clock * 1.7 + 2) * sin(clock * 0.53)) * midShape)
            let high = max(0, (0.30 + 0.30 * sin(clock * 2.9 + 4) * sin(clock * 0.71 + 2)) * highShape)
            target = AudioBands(low: low, mid: mid, high: high, level: (low + mid + high) / 2.4)
        }

        smoothed.low = follow(smoothed.low, target.low, dt: dt, attack: currentTuning.attack, release: currentTuning.release)
        smoothed.mid = follow(smoothed.mid, target.mid, dt: dt, attack: currentTuning.attack * 1.1, release: currentTuning.release * 1.12)
        smoothed.high = follow(smoothed.high, target.high, dt: dt, attack: currentTuning.attack * 1.2, release: currentTuning.release * 1.25)
        smoothed.level = follow(smoothed.level, target.level, dt: dt, attack: currentTuning.attack * 0.9, release: currentTuning.release * 0.9)
        return smoothed
    }

    private func advancePhrase(by dt: Float) -> Float {
        phraseTime += dt
        let phrase = phrases[phraseIndex % phrases.count]
        if phraseTime >= phrase.speak + phrase.pause {
            phraseTime -= phrase.speak + phrase.pause
            phraseIndex = (phraseIndex + 1) % phrases.count
        }

        let current = phrases[phraseIndex % phrases.count]
        let u = phraseTime / current.speak
        guard u > 0, u < 1 else {
            simulatedEnvelope = 0
            return 0
        }
        let attack = min(1, u / 0.18)
        let release = min(1, (1 - u) / 0.55)
        let a = attack * attack * (3 - 2 * attack)
        let r = release * release * (3 - 2 * release)
        simulatedEnvelope = a * r * current.force
        return simulatedEnvelope
    }

    private func follow(_ current: Float, _ target: Float, dt: Float, attack: Float, release: Float) -> Float {
        let rate = target > current ? attack : release
        return current + (target - current) * min(1, dt * rate)
    }
}

private struct SiriWaveMetalView: UIViewRepresentable {
    let signal: SiriSignalSource
    let isActive: Bool
    let reduceMotion: Bool
    let darkMode: Bool
    let tuning: SiriTuning

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> VisibilityMetalView {
        let view = VisibilityMetalView(frame: .zero, device: MTLCreateSystemDefaultDevice())
        view.contentScaleFactor = min(context.environment.displayScale, 2)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true
        view.autoResizeDrawable = true
        view.preferredFramesPerSecond = 60
        view.isOpaque = true

        if let renderer = SiriWaveRenderer(view: view, signal: signal) {
            context.coordinator.renderer = renderer
            view.delegate = renderer
        }
        view.onWindowChange = { [weak view] visible in
            guard let view else { return }
            view.isPaused = !visible || !view.requestedRunning || view.reduceMotion
            if view.isPaused { view.draw() }
        }
        return view
    }

    func updateUIView(_ view: VisibilityMetalView, context: Context) {
        context.coordinator.renderer?.darkMode = darkMode
        context.coordinator.renderer?.reduceMotion = reduceMotion
        context.coordinator.renderer?.tuning = tuning
        view.requestedRunning = isActive
        view.reduceMotion = reduceMotion
        view.isPaused = !isActive || reduceMotion || view.window == nil
        if view.isPaused { view.draw() }
    }

    static func dismantleUIView(_ view: VisibilityMetalView, coordinator: Coordinator) {
        view.isPaused = true
        view.delegate = nil
        coordinator.renderer = nil
    }

    final class Coordinator {
        var renderer: SiriWaveRenderer?
    }
}

private final class VisibilityMetalView: MTKView {
    var requestedRunning = false
    var reduceMotion = false
    var onWindowChange: ((Bool) -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        onWindowChange?(window != nil)
    }
}

private struct SiriUniforms {
    var resolutionTime = SIMD4<Float>(0, 0, 0, 0)
    var bands = SIMD4<Float>(0, 0, 0, 0)
    var state = SIMD4<Float>(0, 0, 0, 0)
    var paper = SIMD4<Float>(0.965, 0.958, 0.945, 0)
    var tuningMotion = SIMD4<Float>(0.54, 3, 0.56, 2.1)
    var tuningSpectrum = SIMD4<Float>(1, 1, 1, 1)
    var tuningAppearance = SIMD4<Float>(0.08, 1, 1, 0)
}

private final class SiriWaveRenderer: NSObject, MTKViewDelegate {
    private let commandQueue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let signal: SiriSignalSource
    private let startTime = CACurrentMediaTime()
    private var lastTime = CACurrentMediaTime()
    private var presence: Float = 0
    private var wake: Float = 0
    private var wakeLag: Float = 0
    private var driftPhase: Float = 0
    private var dispersionMid: Float = 0
    private var dispersionHigh: Float = 0
    private var didPrepareStill = false

    var darkMode = false
    var tuning = SiriTuning()
    var reduceMotion = false {
        didSet {
            if oldValue != reduceMotion { didPrepareStill = false }
        }
    }

    init?(view: MTKView, signal: SiriSignalSource) {
        guard let device = view.device,
              let queue = device.makeCommandQueue(),
              let library = try? device.makeLibrary(source: Self.shaderSource, options: nil),
              let vertex = library.makeFunction(name: "siriVertex"),
              let fragment = library.makeFunction(name: "siriFragment") else { return nil }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = view.colorPixelFormat
        guard let state = try? device.makeRenderPipelineState(descriptor: descriptor) else { return nil }

        commandQueue = queue
        pipeline = state
        self.signal = signal
        super.init()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let descriptor = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable,
              let buffer = commandQueue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: descriptor) else { return }

        let now = CACurrentMediaTime()
        let delta = reduceMotion ? Float(0) : min(Float(now - lastTime), 1 / 30)
        lastTime = now

        let bands: AudioBands
        if reduceMotion {
            if !didPrepareStill {
                presence = 1
                wake = 0.82
                wakeLag = 0.82
                didPrepareStill = true
            }
            bands = AudioBands(low: 0.62, mid: 0.48, high: 0.58, level: 0.62)
        } else {
            bands = signal.read(deltaTime: delta)
            presence += (1 - presence) * min(1, delta * 3)
            let target = signal.hasAnalyzedInput
                ? max(tuning.minimumMotion, min(tuning.maximumWake, bands.level * 1.35))
                : 0.12 + 0.88 * signal.simulatedEnvelope
            let wakeRate = target > wake ? tuning.attack * 0.5 : tuning.release * 0.4
            wake += (target - wake) * min(1, delta * max(0.2, wakeRate))
            wakeLag += (wake - wakeLag) * min(1, delta * max(0.5, tuning.attack * 0.85))
        }

        if reduceMotion {
            dispersionMid = bands.mid
            dispersionHigh = bands.high
        } else {
            let midRate: Float = bands.mid > dispersionMid ? 3.8 : 1.8
            let highRate: Float = bands.high > dispersionHigh ? 2.8 : 1.35
            dispersionMid += (bands.mid - dispersionMid) * (1 - exp(-delta * midRate))
            dispersionHigh += (bands.high - dispersionHigh) * (1 - exp(-delta * highRate))

            // Integrating phase keeps it monotonic. Audio can no longer change its
            // direction or make a speed adjustment jump to another point in the wave.
            // A nearly still idle state makes the onset of speech legible even
            // before the wave reaches its full height.
            driftPhase += delta * tuning.motionSpeed * (0.06 + 0.94 * wake)
            if driftPhase > 6_283.185 { driftPhase -= 6_283.185 }
        }

        var renderedBands = bands
        renderedBands.mid = dispersionMid
        renderedBands.high = dispersionHigh

        var uniforms = SiriUniforms(
            resolutionTime: SIMD4(Float(view.drawableSize.width), Float(view.drawableSize.height), Float(now - startTime), driftPhase),
            bands: SIMD4(renderedBands.low, renderedBands.mid, renderedBands.high, renderedBands.level),
            state: SIMD4(presence, wake, wakeLag, darkMode ? 1 : 0),
            paper: SIMD4(0.965, 0.958, 0.945, 0),
            tuningMotion: SIMD4(tuning.peakHeight, tuning.colorSpread, tuning.detail, tuning.motionSpeed),
            tuningSpectrum: SIMD4(tuning.lowInfluence, tuning.midInfluence, tuning.highInfluence, tuning.maximumWake),
            tuningAppearance: SIMD4(tuning.minimumMotion, tuning.thickness, tuning.softness, 0)
        )

        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<SiriUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    private static let shaderSource = #"""
    #include <metal_stdlib>
    using namespace metal;

    struct Uniforms {
        float4 resolutionTime;
        float4 bands;
        float4 state;
        float4 paper;
        float4 tuningMotion;
        float4 tuningSpectrum;
        float4 tuningAppearance;
    };

    struct VertexOut { float4 position [[position]]; };

    vertex VertexOut siriVertex(uint id [[vertex_id]]) {
        const float2 points[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
        VertexOut out;
        out.position = float4(points[id], 0.0, 1.0);
        return out;
    }

    constant float PI = 3.14159265359;

    float3 spectral4(int sample) {
        const float3 hues[4] = {
            float3(0.26, 0.18, 1.00),
            float3(0.74, 0.17, 0.96),
            float3(1.00, 0.22, 0.52),
            float3(1.00, 0.66, 0.22)
        };
        return hues[sample];
    }

    float waveY(float x, float amplitude, float envelope, float drift, float harmonic) {
        float fundamental = sin(x * 1.1 + drift);
        float partial = sin(x * 2.53 + drift * 1.6 + 1.7);
        float tilt = 1.0 + 0.14 * sin(x * 0.42 - drift * 0.6);
        return amplitude * envelope * tilt * (fundamental + harmonic * partial);
    }

    float thicknessAt(float normalizedX, float mid) {
        float taper = 1.0 - 0.55 * clamp(abs(normalizedX) * 0.75, 0.0, 1.0);
        return (0.020 + 0.016 * taper) * (1.0 + 0.35 * mid);
    }

    float3 ribbon(float2 p, float aspect, float amplitude, float spread, float drift,
                  float harmonic, float mid, float level, float thicknessScale,
                  float softnessScale, float reflectionScale) {
        float normalizedX = p.x / max(aspect, 1.0);
        float envelope = cos(PI * 0.5 * min(abs(0.92 * normalizedX), 1.0));
        envelope *= envelope;

        float thickness = thicknessAt(normalizedX, mid) * reflectionScale;
        float soft = (0.020 + 0.012 * mid) * softnessScale * reflectionScale;
        float intensity = 0.019 * (1.0 + 0.7 * level);
        float mainY = waveY(p.x, amplitude, envelope, drift, harmonic);

        float3 numerator = float3(0.0);
        float3 denominator = float3(0.0);
        for (int sample = 0; sample < 4; sample++) {
            float3 hue = spectral4(sample);
            denominator += hue;
            float phase = mix(-spread, spread, float(sample) / 3.0);
            float lineY = waveY(p.x, amplitude + 0.03 * mid, envelope, drift + phase, harmonic);
            float distanceToLine = abs(p.y - lineY);
            float scaledLineDistance = distanceToLine / max(thicknessScale, 0.1);

            // Lorentzian core: unlike a Gaussian, its long 1/d tail reads as emitted light.
            float line = intensity / (sqrt(scaledLineDistance * scaledLineDistance + soft * soft) + thickness);
            line *= exp(-scaledLineDistance * scaledLineDistance);

            float lower = min(mainY, lineY);
            float upper = max(mainY, lineY);
            float outsideBand = max(0.0, max(p.y - upper, lower - p.y));
            float band = 4.9 * intensity * exp(-outsideBand / (0.08 * softnessScale * reflectionScale));
            numerator += hue * (line + band);
        }

        float denominatorSum = (denominator.r + denominator.g + denominator.b) / 3.0;
        float3 color = numerator / max(denominatorSum, 0.00001);
        float mainDistance = abs(p.y - mainY) / max(thicknessScale, 0.1);
        color += 0.42 * intensity / (sqrt(mainDistance * mainDistance + soft * soft) + thickness);
        return color;
    }

    float hash21(float2 p) {
        p = fract(p * float2(123.34, 456.21));
        p += dot(p, p + 45.32);
        return fract(p.x * p.y);
    }

    fragment float4 siriFragment(VertexOut in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {
        float2 resolution = u.resolutionTime.xy;
        float time = u.resolutionTime.z;
        float low = clamp(u.bands.x * u.tuningSpectrum.x, 0.0, 1.5);
        float mid = clamp(u.bands.y * u.tuningSpectrum.y, 0.0, 1.5);
        float high = clamp(u.bands.z * u.tuningSpectrum.z, 0.0, 1.5);
        float level = u.bands.w;
        float presence = u.state.x;
        float wake = clamp(u.state.y, 0.0, 1.0);
        float wakeLag = clamp(u.state.z, 0.0, 1.0);
        float dark = u.state.w;
        float aspect = resolution.x / resolution.y;

        // Metal pixel coordinates run top-to-bottom, matching the supplied composition.
        float2 p = (in.position.xy + 0.5) * 2.0 / resolution - 1.0;
        p.x *= aspect;
        float screenY = p.y;
        p /= 0.62;

        float idleBreath = 0.012 + 0.005 * sin(time * 0.65) * sin(time * 0.31 + 1.0);
        float activeAmplitude = (0.20 + 0.34 * low) * (u.tuningMotion.x / 0.54);
        float amplitude = mix(idleBreath, activeAmplitude, wake) * presence;
        float activeSpread = (2.2 + 1.6 * high + 0.6 * mid) * (u.tuningMotion.y / 3.0);
        float spread = mix(0.55, activeSpread, wakeLag) * presence;
        float harmonic = mix(0.10, (0.34 + 0.22 * high) * (u.tuningMotion.z / 0.56), wake);
        float normalizedX = p.x / max(aspect, 1.0);
        float drift = u.resolutionTime.w;
        float ends = exp(-pow(normalizedX * 1.55, 2.0));

        float3 color = ribbon(p, aspect, amplitude, spread, drift, harmonic, mid, level,
                              u.tuningAppearance.y, u.tuningAppearance.z, 1.0);

        const float surface = 0.50;
        float2 reflectedPoint = float2(p.x, 2.0 * surface - p.y);
        float3 reflection = ribbon(reflectedPoint, aspect, amplitude * 0.86, spread, drift,
                                   harmonic, mid, level, u.tuningAppearance.y,
                                   u.tuningAppearance.z, 2.1);
        float underSurface = smoothstep(0.0, 0.16, p.y - surface);
        float depth = clamp((p.y - surface) / 0.95, 0.0, 1.0);
        color += reflection * 0.52 * underSurface * (1.0 - depth) * (1.0 - depth);

        color = pow(max(color, float3(0.0)), float3(1.45));
        float above = smoothstep(1.0, 0.34, -screenY);
        float below = smoothstep(1.06, 0.52, screenY);
        float edge = screenY < 0.0 ? above : below;
        color *= edge * ends * presence;

        float3 outputColor;
        if (dark > 0.5) {
            outputColor = color;
        } else {
            float maximum = max(max(color.r, color.g), color.b);
            float density = clamp(maximum * 1.9, 0.0, 1.0);
            float3 hue = color / max(maximum, 0.000001);
            outputColor = u.paper.rgb * (1.0 - density * (1.0 - hue * 0.55));
            outputColor = clamp(outputColor, 0.0, 1.0);
        }

        float grain = hash21(in.position.xy * 0.75 + fract(time) * 91.7);
        float3 softLight = outputColor * (1.0 - 2.0 * (grain - 0.5) * outputColor)
                         + (2.0 * (grain - 0.5)) * sqrt(max(outputColor, float3(0.0)));
        outputColor = mix(outputColor, clamp(softLight, 0.0, 1.0), 0.055);
        float noise = fract(sin(dot(in.position.xy, float2(12.9898, 78.233))) * 43758.5453);
        outputColor += (noise - 0.5) / 255.0;
        return float4(outputColor, 1.0);
    }
    """#
}

#Preview {
    NavigationStack {
        MicVisualizer()
    }
}
