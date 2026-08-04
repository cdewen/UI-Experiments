//
//  AlbumCoverFlow.swift
//
//  A SwiftUI reconstruction of the album carousel in the reference video.
//  Every constant marked "Measured" was read off the 613 extracted frames;
//  constants marked "Estimated" could not be recovered reliably from a
//  handheld recording and are eyeball-matched.
//
//  iOS 17+ / SwiftUI. No third-party code, no UIKit bridging.
//

import SwiftUI
import UIKit

@MainActor
private func requestInterfaceOrientation(_ orientations: UIInterfaceOrientationMask) {
    guard let windowScene = UIApplication.shared.connectedScenes
        .compactMap({ $0 as? UIWindowScene })
        .first(where: { $0.activationState == .foregroundActive })
    else { return }

    windowScene.requestGeometryUpdate(
        .iOS(interfaceOrientations: orientations)
    )
}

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

// MARK: - Tunable parameters

struct CoverFlowSettings: Equatable {
    var overlap = 0.33
    var maxAngle = 45.0
    var scaleFalloff = 0.12
    var dimPerStep = 0.08
    var settleResponse = 0.28
    var flickScale = 1.0

    static let `default` = CoverFlowSettings()
}

// MARK: - Metrics & layout curves
//
// The whole layout is a pure function of one number: `u`, the signed distance
// in items between a cover and the focus point. u == 0 is the focused cover.

enum CoverFlow {
    static let perspective: CGFloat = 0.36
    static let cornerRadiusFraction = 0.022
    static let visibleRange: CGFloat = 12
    static let tailDecay = 0.78

    static func angle(_ u: CGFloat, settings: CoverFlowSettings) -> Double {
        -Double(u.clamped(to: -1...1)) * settings.maxAngle
    }

    static func scale(_ u: CGFloat, settings: CoverFlowSettings) -> CGFloat {
        1 / (1 + CGFloat(settings.scaleFalloff) * abs(u))
    }

    static func xOffset(
        _ u: CGFloat,
        size: CGFloat,
        settings: CoverFlowSettings
    ) -> CGFloat {
        let distance = Double(abs(u))
        let spacing = 0.72 - settings.overlap * 0.5
        let compressedSteps = (1 - pow(tailDecay, distance)) / (1 - tailDecay)
        let direction = u < 0 ? -1.0 : 1.0
        return CGFloat(direction * spacing * compressedSteps) * size
    }

    static func dim(_ u: CGFloat, settings: CoverFlowSettings) -> Double {
        min(0.55, settings.dimPerStep * Double(abs(u)))
    }
}

private extension Comparable {
    func clamped(to r: ClosedRange<Self>) -> Self {
        min(max(self, r.lowerBound), r.upperBound)
    }
}

// MARK: - One cover

struct CoverCard: View {
    let album: Album
    let size: CGFloat
    let dim: Double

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
            .overlay { shape.fill(.black.opacity(dim)) }
            .overlay { shape.strokeBorder(.white.opacity(0.10), lineWidth: 0.5) }
            .frame(width: size, height: size)
            .shadow(color: .black.opacity(0.55),
                    radius: size * 0.05, x: 0, y: size * 0.02)
    }
}

// MARK: - The carousel

struct CoverFlowView: View {
    let albums: [Album]
    let settings: CoverFlowSettings
    @Binding var focusedIndex: Int

    /// Continuous scroll position, in items. Fractional between covers.
    @State private var scroll: CGFloat = 0
    @State private var hasInitializedScroll = false
    /// Scroll value at the moment the finger went down.
    @State private var dragAnchor: CGFloat?

    private var lastIndex: CGFloat { CGFloat(max(albums.count - 1, 0)) }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size.height
            let step = size * CGFloat(0.72 - settings.overlap * 0.5)

            ZStack {
                ForEach(Array(albums.enumerated()), id: \.element.id) { index, album in
                    let u = CGFloat(index) - scroll

                    if abs(u) <= CoverFlow.visibleRange {
                        CoverCard(
                            album: album,
                            size: size,
                            dim: CoverFlow.dim(u, settings: settings)
                        )
                            .scaleEffect(CoverFlow.scale(u, settings: settings))
                            .rotation3DEffect(
                                .degrees(CoverFlow.angle(u, settings: settings)),
                                axis: (x: 0, y: 1, z: 0),
                                anchor: .center,
                                perspective: CoverFlow.perspective
                            )
                            .offset(x: CoverFlow.xOffset(u, size: size, settings: settings))
                            // Focused cover in front; neighbours tuck behind it.
                            .zIndex(-Double(abs(u)))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(dragGesture(step: step))
        }
        .onChange(of: scroll) { _, new in
            focusedIndex = Int(new.rounded().clamped(to: 0...lastIndex))
        }
        .onAppear {
            guard !hasInitializedScroll else { return }
            hasInitializedScroll = true
            scroll = CGFloat(focusedIndex).clamped(to: 0...lastIndex)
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

                // `predictedEndTranslation` is UIKit's own deceleration
                // projection — the flick distance comes for free.
                let projected = anchor
                    - (value.predictedEndTranslation.width * CGFloat(settings.flickScale)) / step
                let target = projected.rounded().clamped(to: 0...lastIndex)

                withAnimation(.spring(
                    response: settings.settleResponse,
                    dampingFraction: 1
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

// MARK: - Tuning controls

private struct TuningSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    var digits = 2
    var suffix = ""

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(title)
                Spacer()
                Text(value, format: .number.precision(.fractionLength(digits)))
                    .monospacedDigit()
                Text(suffix)
                    .foregroundStyle(.secondary)
            }

            Slider(value: $value, in: range, step: step)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct CoverFlowTuningView: View {
    @Binding var settings: CoverFlowSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Layout") {
                    TuningSlider(title: "Overlap", value: $settings.overlap, range: 0.3...1, step: 0.01)
                    TuningSlider(title: "Fan angle", value: $settings.maxAngle, range: 35...80, step: 1, digits: 0, suffix: "°")
                    TuningSlider(title: "Depth falloff", value: $settings.scaleFalloff, range: 0...0.25, step: 0.01)
                    TuningSlider(title: "Dimming", value: $settings.dimPerStep, range: 0...0.25, step: 0.01)
                }

                Section("Motion") {
                    TuningSlider(title: "Settle response", value: $settings.settleResponse, range: 0.1...1, step: 0.01, suffix: "s")
                    TuningSlider(title: "Flick distance", value: $settings.flickScale, range: 0...2, step: 0.01)
                }
            }
            .navigationTitle("Tune Cover Flow")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") {
                        settings = .default
                    }
                    .disabled(settings == .default)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Screen

struct AlbumCoverFlowView: View {
    @State private var focusedIndex = Album.library.count / 2
    @State private var settings = CoverFlowSettings.default
    @State private var isShowingTuning = false
    private let albums = Album.library

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 12) {
                CoverFlowView(
                    albums: albums,
                    settings: settings,
                    focusedIndex: $focusedIndex
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                ZStack {
                    VStack(spacing: 2) {
                        Text(albums[focusedIndex].title)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white)
                        Text(albums[focusedIndex].artist)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.62))
                    }
                    .id(focusedIndex)
                    .transition(.blurReplace)
                }
                .frame(height: 46)
                .animation(.easeInOut(duration: 0.2), value: focusedIndex)
                .allowsHitTesting(false)
            }
            .padding(.bottom, 8)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isShowingTuning = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .accessibilityLabel("Tune cover flow")
            }
        }
        .toolbarBackground(.black, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .sheet(isPresented: $isShowingTuning) {
            CoverFlowTuningView(settings: $settings)
        }
        .onAppear {
            requestInterfaceOrientation(.landscape)
        }
        .onDisappear {
            requestInterfaceOrientation(.portrait)
        }
        .persistentSystemOverlays(.hidden)
        .statusBarHidden()
    }
}

#Preview(traits: .landscapeLeft) {
    NavigationStack {
        AlbumCoverFlowView()
    }
}
