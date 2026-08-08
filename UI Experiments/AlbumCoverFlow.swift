//
//  AlbumCoverFlow.swift
//
//  A SwiftUI reconstruction of the album carousel in the reference video.
//  Every constant marked "Measured" was read off the 613 extracted frames;
//  constants marked "Estimated" could not be recovered reliably from a
//  handheld recording and are eyeball-matched.
//
//  iOS 17+ / SwiftUI. No third-party code.
//

import AVFAudio
import SwiftUI

// MARK: - Model

struct Album: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let artist: String
    let imageName: String
    let color: Color
}

extension Album {
    /// Titles/artists are the ones legible in the reference video.
    static let library: [Album] = [
        Album(title: "Pet Sounds",            artist: "The Beach Boys",     imageName: "AlbumCovers/PetSounds",            color: Color(red: 0.09, green: 0.42, blue: 0.24)),
        Album(title: "Hospice",               artist: "The Antlers",        imageName: "AlbumCovers/Hospice",             color: Color(red: 0.83, green: 0.11, blue: 0.13)),
        Album(title: "My Soft Machine",       artist: "Arlo Parks",         imageName: "AlbumCovers/MySoftMachine",       color: Color(red: 0.11, green: 0.20, blue: 0.72)),
        Album(title: "Wildflower",            artist: "The Avalanches",     imageName: "AlbumCovers/Wildflower",          color: Color(red: 0.95, green: 0.36, blue: 0.44)),
        Album(title: "Rubber Soul",           artist: "The Beatles",        imageName: "AlbumCovers/RubberSoul",          color: Color(red: 0.16, green: 0.31, blue: 0.20)),
        Album(title: "Abbey Road",            artist: "The Beatles",        imageName: "AlbumCovers/AbbeyRoad",           color: Color(red: 0.42, green: 0.66, blue: 0.85)),
        Album(title: "Sidney's Lullaby",      artist: "Washed Out",         imageName: "AlbumCovers/SidneysLullaby",      color: Color(red: 0.94, green: 0.93, blue: 0.90)),
        Album(title: "CHROMAKOPIA",           artist: "Tyler, The Creator", imageName: "AlbumCovers/Chromakopia",         color: Color(red: 0.15, green: 0.53, blue: 0.29)),
        Album(title: "Bon Iver, Bon Iver",    artist: "Bon Iver",           imageName: "AlbumCovers/BonIver",             color: Color(red: 0.55, green: 0.62, blue: 0.45)),
        Album(title: "For Emma, Forever Ago", artist: "Bon Iver",           imageName: "AlbumCovers/ForEmmaForeverAgo",  color: Color(red: 0.78, green: 0.83, blue: 0.87)),
        Album(title: "Baby",                  artist: "Dijon",              imageName: "AlbumCovers/Baby",                color: Color(red: 0.12, green: 0.12, blue: 0.13)),
        Album(title: "Blonde",                artist: "Frank Ocean",        imageName: "AlbumCovers/Blonde",              color: Color(red: 0.85, green: 0.84, blue: 0.82)),
        Album(title: "In Rainbows",           artist: "Radiohead",          imageName: "AlbumCovers/InRainbows",          color: Color(red: 0.72, green: 0.20, blue: 0.09)),
        Album(title: "Untrue",                artist: "Burial",             imageName: "AlbumCovers/Untrue",              color: Color(red: 0.20, green: 0.22, blue: 0.28)),
        Album(title: "Vespertine",            artist: "Björk",              imageName: "AlbumCovers/Vespertine",          color: Color(red: 0.90, green: 0.92, blue: 0.95)),
        Album(title: "Voodoo",                artist: "D'Angelo",           imageName: "AlbumCovers/Voodoo",              color: Color(red: 0.35, green: 0.16, blue: 0.10)),
    ]
}

// MARK: - Metrics & layout curves
//
// The whole layout is a pure function of one number: `u`, the signed distance
// in items between a cover and the focus point. u == 0 is the focused cover.

enum CoverFlow {
    static let overlap = 0.33
    static let maxAngle = 45.0
    static let scaleFalloff = 0.12
    static let dimPerStep = 0.08
    static let settleResponse = 0.42
    static let settleDamping = 0.84
    static let flickScale = 1.0
    static let perspective: CGFloat = 0.36
    static let cornerRadiusFraction = 0.022
    static let tailDecay = 0.78
    static let maximumCameraScale: CGFloat = 6

    static func angle(_ u: CGFloat) -> Double {
        -Double(u.clamped(to: -1...1)) * maxAngle
    }

    static func scale(_ u: CGFloat) -> CGFloat {
        1 / (1 + CGFloat(scaleFalloff) * abs(u))
    }

    static func xOffset(_ u: CGFloat, size: CGFloat) -> CGFloat {
        let distance = Double(abs(u))
        let spacing = 0.72 - overlap * 0.5
        let compressedSteps = (1 - pow(tailDecay, distance)) / (1 - tailDecay)
        let direction = u < 0 ? -1.0 : 1.0
        return CGFloat(direction * spacing * compressedSteps) * size
    }

    static func dim(_ u: CGFloat) -> Double {
        min(0.55, dimPerStep * Double(abs(u)))
    }

    static func cameraScale(
        z: CGFloat,
        focalLength: CGFloat
    ) -> CGFloat {
        let minimumDistance = focalLength / maximumCameraScale
        return focalLength / max(focalLength - z, minimumDistance)
    }

    static func cameraOpacity(
        z: CGFloat,
        focalLength: CGFloat,
        fadeDistance: CGFloat
    ) -> Double {
        let fadeStart = focalLength - fadeDistance
        guard z > fadeStart else { return 1 }
        return Double(((focalLength - z) / fadeDistance).clamped(to: 0...1))
    }

}

private extension Comparable {
    func clamped(to r: ClosedRange<Self>) -> Self {
        min(max(self, r.lowerBound), r.upperBound)
    }
}

/// Animates a cover's position in the stack rather than independently tweening
/// its end transforms. On every frame, all of the cover's geometry is derived
/// from the same fractional item distance, so even long flicks travel through
/// every intervening position without popping into their destination.
private struct CoverFlowCardEffect: AnimatableModifier {
    var u: CGFloat
    var cameraProgress: CGFloat
    let coverSize: CGFloat
    let focalLength: CGFloat
    let depthSpacing: CGFloat
    let cameraTravel: CGFloat
    let fadeDistance: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(u, cameraProgress) }
        set {
            u = newValue.first
            cameraProgress = newValue.second
        }
    }

    func body(content: Content) -> some View {
        let z = -abs(u) * depthSpacing + cameraProgress * cameraTravel
        let cameraScale = CoverFlow.cameraScale(z: z, focalLength: focalLength)
        let projectedX = CoverFlow.xOffset(u, size: coverSize) * cameraScale

        content
            .overlay {
                RoundedRectangle(
                    cornerRadius: coverSize * CoverFlow.cornerRadiusFraction,
                    style: .continuous
                )
                .fill(.black.opacity(CoverFlow.dim(u)))
            }
            .scaleEffect(CoverFlow.scale(u))
            .rotation3DEffect(
                .degrees(CoverFlow.angle(u)),
                axis: (x: 0, y: 1, z: 0),
                anchor: .center,
                perspective: CoverFlow.perspective
            )
            .scaleEffect(cameraScale)
            .offset(x: projectedX)
            .opacity(CoverFlow.cameraOpacity(
                z: z,
                focalLength: focalLength,
                fadeDistance: fadeDistance
            ))
            // Stack order follows the interpolated position too. The incoming
            // cover therefore moves naturally through the fan before emerging.
            .zIndex(-Double(abs(u)))
    }
}

// MARK: - Interaction sound

/// Synthesized interaction sounds keep the carousel self-contained: there are
/// no sound assets to load and the ambient audio category respects Silent Mode.
private final class CoverFlowSoundPlayer {
    private let engine = AVAudioEngine()
    private let tickPlayer = AVAudioPlayerNode()
    private let successPlayer = AVAudioPlayerNode()
    private let tickBuffer: AVAudioPCMBuffer
    private let successBuffer: AVAudioPCMBuffer

    init() {
        let sampleRate = 44_100.0
        let format = AVAudioFormat(
            standardFormatWithSampleRate: sampleRate,
            channels: 1
        )!

        tickBuffer = Self.makeTickBuffer(format: format)
        successBuffer = Self.makeSuccessBuffer(format: format)
        engine.attach(tickPlayer)
        engine.attach(successPlayer)
        engine.connect(tickPlayer, to: engine.mainMixerNode, format: format)
        engine.connect(successPlayer, to: engine.mainMixerNode, format: format)
    }

    private static func makeTickBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer {
        let sampleRate = format.sampleRate
        let masterGain = 0.4
        let attack = 0.001
        let noiseDecay = 0.018
        let noisePeak = 0.14
        let toneDecay = 0.012
        let tonePeak = 0.018
        let frameCount = AVAudioFrameCount(sampleRate * 0.024)
        let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: frameCount
        )!
        buffer.frameLength = frameCount

        // Match the reference tick: 5.4 kHz band-passed noise forms the
        // mechanical transient and a much quieter 2.6 kHz sine adds definition.
        let samples = buffer.floatChannelData![0]
        var noise: UInt32 = 0xC0FFEE
        let filterFrequency = 5_400.0
        let filterQ = 1.8
        let omega = 2 * Double.pi * filterFrequency / sampleRate
        let alpha = sin(omega) / (2 * filterQ)
        let a0 = 1 + alpha
        let b0 = alpha / a0
        let b2 = -alpha / a0
        let a1 = (-2 * cos(omega)) / a0
        let a2 = (1 - alpha) / a0
        var input1 = 0.0
        var input2 = 0.0
        var output1 = 0.0
        var output2 = 0.0

        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / sampleRate
            noise = 1_664_525 &* noise &+ 1_013_904_223
            let random = (Double(noise) / Double(UInt32.max)) * 2 - 1
            let filteredNoise = b0 * random
                + b2 * input2
                - a1 * output1
                - a2 * output2
            input2 = input1
            input1 = random
            output2 = output1
            output1 = filteredNoise

            let noiseEnvelope = Self.envelope(
                at: time,
                attack: attack,
                decay: noiseDecay
            )
            let toneEnvelope = Self.envelope(
                at: time,
                attack: attack,
                decay: toneDecay
            )
            let tone = sin(2 * .pi * 2_600 * time)
            let mixed = filteredNoise * noiseEnvelope * noisePeak
                + tone * toneEnvelope * tonePeak
            samples[frame] = Float(mixed * masterGain)
        }

        return buffer
    }

    private static func makeSuccessBuffer(format: AVAudioFormat) -> AVAudioPCMBuffer {
        let sampleRate = format.sampleRate
        let masterGain = 0.5
        let shimmerDelay = 0.07
        let shimmerFeedback = 0.35
        let shimmerWet = 0.22
        let shimmerLowpass = 6_000.0
        let duration = 0.72
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        let buffer = AVAudioPCMBuffer(
            pcmFormat: format,
            frameCapacity: frameCount
        )!
        buffer.frameLength = frameCount

        var dry = [Double](repeating: 0, count: Int(frameCount))

        let layers: [(frequency: Double, offset: Double, decay: Double, peak: Double)] = [
            (1_760, 0, 0.09, 0.045),
            (2_217, 0.045, 0.09, 0.04),
            (2_637, 0.09, 0.1, 0.038),
            (3_520, 0.135, 0.12, 0.032),
        ]

        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / sampleRate
            for layer in layers {
                let layerTime = time - layer.offset
                guard layerTime >= 0 else { continue }
                let envelope = envelope(
                    at: layerTime,
                    attack: 0.003,
                    decay: layer.decay
                )
                dry[frame] += sin(2 * .pi * layer.frequency * layerTime)
                    * envelope
                    * layer.peak
            }
        }

        let delayFrames = Int(sampleRate * shimmerDelay)
        let lowpassAmount = 1 - exp(-2 * .pi * shimmerLowpass / sampleRate)
        var delayLine = [Double](repeating: 0, count: Int(frameCount))
        var filteredDelay = 0.0
        let samples = buffer.floatChannelData![0]

        for frame in 0..<Int(frameCount) {
            if frame >= delayFrames {
                delayLine[frame] = dry[frame - delayFrames]
                    + delayLine[frame - delayFrames] * shimmerFeedback
            }
            filteredDelay += lowpassAmount * (delayLine[frame] - filteredDelay)
            let mixed = dry[frame] + filteredDelay * shimmerWet
            samples[frame] = Float(mixed * masterGain)
        }

        return buffer
    }

    private static func envelope(
        at time: Double,
        attack: Double,
        decay: Double
    ) -> Double {
        if time < attack {
            return time / attack
        }

        let progress = (time - attack) / decay
        guard progress < 1 else { return 0 }
        return pow(0.001, progress)
    }

    func playTicks(count: Int = 1) {
        guard count > 0 else { return }
        startEngineIfNeeded()
        guard engine.isRunning else { return }
        for _ in 0..<count {
            // Queue every detent instead of replacing the currently playing
            // one, so a fast flick still produces one tick per crossed album.
            tickPlayer.scheduleBuffer(tickBuffer)
        }
        if !tickPlayer.isPlaying {
            tickPlayer.play()
        }
    }

    func playSuccess() {
        startEngineIfNeeded()
        guard engine.isRunning else { return }
        successPlayer.stop()
        successPlayer.scheduleBuffer(successBuffer, at: nil, options: .interrupts)
        successPlayer.play()
    }

    private func startEngineIfNeeded() {
        guard !engine.isRunning else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        try? engine.start()
    }

    func stop() {
        tickPlayer.stop()
        successPlayer.stop()
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }
}

// MARK: - One cover

struct CoverCard: View {
    let album: Album
    let size: CGFloat

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: size * CoverFlow.cornerRadiusFraction,
                         style: .continuous)
    }

    var body: some View {
        Image(album.imageName)
            .resizable()
            .scaledToFill()
            .frame(width: size, height: size)
            .clipShape(shape)
            .overlay { shape.strokeBorder(.primary.opacity(0.10), lineWidth: 0.5) }
            .frame(width: size, height: size)
            .shadow(color: .primary.opacity(0.55),
                    radius: size * 0.05, x: 0, y: size * 0.02)
    }
}

// MARK: - The carousel

struct CoverFlowView: View {
    let albums: [Album]
    let cameraProgress: Double
    let onActiveAlbumTap: () -> Void
    @Binding var focusedIndex: Int

    /// Continuous scroll position, in items. Fractional between covers.
    @State private var scroll: CGFloat = 0
    @State private var hasInitializedScroll = false
    @State private var dragAnchor: CGFloat?
    @State private var soundPlayer = CoverFlowSoundPlayer()

    private var lastIndex: CGFloat { CGFloat(max(albums.count - 1, 0)) }

    var body: some View {
        GeometryReader { geo in
            // Keep the covers comfortably inside narrow portrait layouts while
            // preserving the original height-driven scale in landscape.
            // Preview and rotation can briefly propose a zero-sized container.
            // Keep projection and scroll math finite during that layout pass.
            let size = max(1, min(geo.size.height, geo.size.width * 0.72))
            let step = size * CGFloat(0.72 - CoverFlow.overlap * 0.5)
            let focalLength = size * 2.2
            let depthSpacing = size * 0.18
            let boundedScroll = scroll.clamped(to: 0...lastIndex)
            let farthestAlbum = max(boundedScroll, lastIndex - boundedScroll)
            let cameraTravel = focalLength + farthestAlbum * depthSpacing + size * 0.25
            let fadeDistance = focalLength / CoverFlow.maximumCameraScale

            ZStack {
                ForEach(Array(albums.enumerated()), id: \.element.id) { index, album in
                    let u = CGFloat(index) - scroll

                    CoverCard(album: album, size: size)
                        .modifier(CoverFlowCardEffect(
                            u: u,
                            cameraProgress: CGFloat(cameraProgress),
                            coverSize: size,
                            focalLength: focalLength,
                            depthSpacing: depthSpacing,
                            cameraTravel: cameraTravel,
                            fadeDistance: fadeDistance
                        ))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(dragGesture(step: step))
            .simultaneousGesture(SpatialTapGesture().onEnded { value in
                let activeCover = CGRect(
                    x: (geo.size.width - size) * 0.5,
                    y: (geo.size.height - size) * 0.5,
                    width: size,
                    height: size
                )
                guard activeCover.contains(value.location),
                      cameraProgress <= 0.001 else { return }
                soundPlayer.playSuccess()
                onActiveAlbumTap()
            })
            .allowsHitTesting(cameraProgress <= 0.001)
        }
        .onChange(of: scroll) { _, new in
            guard new.isFinite else { return }
            focusedIndex = Int(new.rounded().clamped(to: 0...lastIndex))
        }
        .onAppear {
            guard !hasInitializedScroll else { return }
            hasInitializedScroll = true
            scroll = CGFloat(focusedIndex).clamped(to: 0...lastIndex)
        }
        .onChange(of: focusedIndex) { oldIndex, newIndex in
            soundPlayer.playTicks(count: abs(newIndex - oldIndex))
        }
        .onDisappear {
            soundPlayer.stop()
        }
        // Not observable from the video — a haptic on each snap is the native
        // convention for this kind of picker. Delete if you want it silent.
        .sensoryFeedback(.selection, trigger: focusedIndex)
    }

    private func dragGesture(step: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let anchor = dragAnchor ?? scroll
                if dragAnchor == nil { dragAnchor = anchor }
                // Drag left (negative width) advances to higher indices.
                scroll = rubberBanded(anchor - value.translation.width / step)
            }
            .onEnded { value in
                let anchor = dragAnchor ?? scroll
                dragAnchor = nil

                // The system's deceleration projection provides flick distance.
                let projected = anchor
                    - (value.predictedEndTranslation.width * CGFloat(CoverFlow.flickScale)) / step
                let target = projected.rounded().clamped(to: 0...lastIndex)

                withAnimation(.spring(
                    response: CoverFlow.settleResponse,
                    dampingFraction: CoverFlow.settleDamping
                )) {
                    scroll = target
                }
            }
    }

    /// Saturating resistance past either end of the library.
    private func rubberBanded(_ x: CGFloat) -> CGFloat {
        func resist(_ distance: CGFloat) -> CGFloat {
            0.55 * distance / (1 + distance / 3)
        }
        if x < 0 { return -resist(-x) }
        if x > lastIndex { return lastIndex + resist(x - lastIndex) }
        return x
    }

}

// MARK: - Camera controls

private struct CoverFlowCameraControls: View {
    @Binding var progress: Double
    @Binding var animationDuration: Double
    @Binding var easeInOutStrength: Double
    let onToggle: () -> Void
    let onReset: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var isComplete: Bool { progress >= 0.999 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Duration")
                        Spacer()
                        Text(animationDuration, format: .number.precision(.fractionLength(2)))
                            .monospacedDigit()
                        Text("s")
                            .foregroundStyle(.secondary)
                    }

                    Slider(value: $animationDuration, in: 0.1...2, step: 0.05)

                    HStack {
                        Text("Ease-in-out strength")
                        Spacer()
                        Text(easeInOutStrength, format: .percent.precision(.fractionLength(0)))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }

                    Slider(value: $easeInOutStrength, in: 0.5...0.95, step: 0.01)

                    Text(
                        "cubic-bezier(\(easeInOutStrength.formatted(.number.precision(.fractionLength(2)))), 0, \((1 - easeInOutStrength).formatted(.number.precision(.fractionLength(2)))), 1)"
                    )
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                } footer: {
                    Text("Higher strength keeps the camera slower for longer at both ends.")
                }

                Section {
                    Button(action: onToggle) {
                        Label(
                            isComplete ? "Reverse camera move" : "Complete camera move",
                            systemImage: isComplete ? "backward.end.fill" : "forward.end.fill"
                        )
                            .frame(maxWidth: .infinity)
                    }
                } footer: {
                    Text("Complete moves past every album; reverse returns to the carousel.")
                }
            }
            .navigationTitle("Camera")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset", action: onReset)
                    .disabled(progress == 0)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Screen

struct AlbumCoverFlowView: View {
    @State private var focusedIndex = Album.library.count / 2
    @State private var cameraProgress = 0.0
    @State private var cameraAnimationDuration = 1.0
    @State private var cameraEaseInOutStrength = 0.70
    @State private var isShowingCameraControls = false
    private let albums = Album.library

    private var cameraAnimation: Animation {
        .timingCurve(
            cameraEaseInOutStrength,
            0,
            1 - cameraEaseInOutStrength,
            1,
            duration: cameraAnimationDuration
        )
    }

    private func toggleCamera() {
        withAnimation(cameraAnimation) {
            cameraProgress = cameraProgress >= 0.999 ? 0 : 1
        }
    }

    private func resetCamera() {
        withAnimation(cameraAnimation) {
            cameraProgress = 0
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Rectangle()
                    .fill(.background)
                    .ignoresSafeArea()

                VStack(spacing: 12) {
                    CoverFlowView(
                        albums: albums,
                        cameraProgress: cameraProgress,
                        onActiveAlbumTap: toggleCamera,
                        focusedIndex: $focusedIndex
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    ZStack {
                        VStack(spacing: 2) {
                            Text(albums[focusedIndex].title)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(albums[focusedIndex].artist)
                                .font(.subheadline)
                                .foregroundStyle(.primary.opacity(0.62))
                        }
                        .id(focusedIndex)
                        .transition(.blurReplace)
                    }
                    .frame(height: 46)
                    .opacity(1 - cameraProgress)
                    .animation(.easeInOut(duration: 0.2), value: focusedIndex)
                    .allowsHitTesting(false)
                }
                .padding(.vertical, 24)
            }
            .ignoresSafeArea(
                .container,
                edges: geo.size.width > geo.size.height ? .bottom : []
            )
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isShowingCameraControls = true
                } label: {
                    Image(systemName: "camera.aperture")
                }
                .accessibilityLabel("Control camera position")
            }
        }
        .toolbarBackground(.background, for: .navigationBar)
        .sheet(isPresented: $isShowingCameraControls) {
            CoverFlowCameraControls(
                progress: $cameraProgress,
                animationDuration: $cameraAnimationDuration,
                easeInOutStrength: $cameraEaseInOutStrength,
                onToggle: toggleCamera,
                onReset: resetCamera
            )
        }
        .persistentSystemOverlays(.hidden)
        .statusBarHidden()
    }
}

#Preview("Portrait") {
    NavigationStack {
        AlbumCoverFlowView()
    }
}

#Preview("Landscape", traits: .landscapeLeft) {
    NavigationStack {
        AlbumCoverFlowView()
    }
}
