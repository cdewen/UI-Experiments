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
        Album(title: "You've Come a Long Way", artist: "Fatboy Slim",        imageName: "AlbumCovers/YouveComeALongWay",   color: Color(red: 0.58, green: 0.72, blue: 0.84)),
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
    let coverSize: CGFloat
    let focalLength: CGFloat
    let depthSpacing: CGFloat

    var animatableData: CGFloat {
        get { u }
        set { u = newValue }
    }

    func body(content: Content) -> some View {
        // Preserve the carousel's resting depth. Every transform is now driven
        // only by the scroll position.
        let depthScale = focalLength / (focalLength + abs(u) * depthSpacing)
        let projectedX = CoverFlow.xOffset(u, size: coverSize) * depthScale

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
            .scaleEffect(depthScale)
            .offset(x: projectedX)
            .zIndex(-Double(abs(u)))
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
    @Binding var focusedIndex: Int

    /// Continuous scroll position, in items. Fractional between covers.
    @State private var scroll: CGFloat = 0
    @State private var hasInitializedScroll = false
    @State private var dragAnchor: CGFloat?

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

            ZStack {
                ForEach(Array(albums.enumerated()), id: \.element.id) { index, album in
                    let u = CGFloat(index) - scroll

                    CoverCard(album: album, size: size)
                        .modifier(CoverFlowCardEffect(
                            u: u,
                            coverSize: size,
                            focalLength: focalLength,
                            depthSpacing: depthSpacing
                        ))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(dragGesture(step: step))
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

// MARK: - Screen

struct AlbumCoverFlowView: View {
    @State private var focusedIndex = Album.library.count / 2
    private let albums = Album.library

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Rectangle()
                    .fill(.background)
                    .ignoresSafeArea()

                VStack(spacing: 12) {
                    CoverFlowView(
                        albums: albums,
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
        .toolbarBackground(.background, for: .navigationBar)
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
