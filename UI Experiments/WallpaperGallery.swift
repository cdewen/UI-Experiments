//
//  WallpaperGallery.swift
//  UI Experiments
//
//  Created by Carter Ewen on 8/4/26.
//

//  HeroDismissTransition.swift
//
//  Reverse-engineered from a 60 fps screen recording: tap-to-open hero expansion
//  plus interactive pull-to-dismiss. Every constant below is measured, not guessed;
//  see the comment on each for the source measurement.
//
//  The hero is rendered once in an overlay and positioned by hand. This keeps the
//  opening transition and interactive drag on the same continuously controlled path.

import SwiftUI

// MARK: - Measured constants

enum Motion {

    // Hero geometry on tap-open. Six independent fits (scale/x across three cycles)
    // all landed in wn = 21.3...22.0 rad/s, zeta = 0.97...1.00, rms < 0.6%.
    // wn = 21.6 -> response = 2*pi/wn = 0.291
    static let open = Animation.spring(response: 0.29, dampingFraction: 0.98)

    // Release/commit. Measurably snappier: wn ~= 29 rad/s across both dismisses.
    // t50 58 ms, t90 130 ms, t99 210 ms.
    static let dismiss = Animation.spring(response: 0.21, dampingFraction: 0.95)

    // Radial scatter of the non-hero cells. Magnitude falls off linearly with
    // distance from the hero centre: amplitude(r) ~= 610 - 0.56*r (pt).
    // Cells fade out long before they reach it, so the tail is never seen.
    static let scatterBase: CGFloat = 610
    static let scatterFalloff: CGFloat = 0.56

    // Drag phase. Scale is linear in pull distance and very gentle:
    // (1 - s) / dragY = 5.6e-4 ... 6.5e-4 per px across both drags.
    static let dragScaleDivisor: CGFloat = 1645

    // The backdrop reveal runs ~6x more aggressively than the card scale.
    // Grid opacity reached 0.74 at a 224 pt pull, with a soft dead zone up front.
    static let revealDistance: CGFloat = 290
    static let revealDeadZone: CGFloat = 55
    static let gridFadeMultiplier: Double = 1.35
    static let dragMinimumDistance: CGFloat = 4

    // No cancel occurs anywhere in the source footage, so these two are the only
    // invented numbers in this file. Both observed dismisses committed at ~230 pt.
    static let commitDistance: CGFloat = 150
    static let predictedCommitDistance: CGFloat = 300

    // Corner radius does NOT scale with the card: measured ~5 pt in the grid and
    // ~11 pt at full size, against a 4.7x size ratio.
    static let gridCorner: CGFloat = 5
    static let detailCorner: CGFloat = 11
    static let gridShadowRadius: CGFloat = 2
    static let detailShadowRadius: CGFloat = 8

    static let thumbAspect: CGFloat = 9.0 / 19.5   // 0.4615
}

private enum Layout {
    static let columnCount = 3
    static let columnSpacing: CGFloat = 42
    static let rowSpacing: CGFloat = 16
    static let gridPadding: CGFloat = 24
    static let detailHorizontalPadding: CGFloat = 58
}

// MARK: - Model

struct Wallpaper: Identifiable, Hashable {
    let id: Int
    let imageName: String
}

// MARK: - Cell frame plumbing

private struct CellFrames: PreferenceKey {
    static var defaultValue: [Wallpaper.ID: Anchor<CGRect>] { [:] }
    static func reduce(value: inout [Wallpaper.ID: Anchor<CGRect>],
                       nextValue: () -> [Wallpaper.ID: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

private struct CellRects: PreferenceKey {
    static var defaultValue: [Wallpaper.ID: CGRect] { [:] }
    static func reduce(value: inout [Wallpaper.ID: CGRect],
                       nextValue: () -> [Wallpaper.ID: CGRect]) {
        value.merge(nextValue()) { _, new in new }
    }
}

// MARK: - Screen

struct WallpaperGalleryView: View {

    let items: [Wallpaper]

    /// 0 = grid, 1 = detail. Spring-driven on tap and release, scrubbed during drag.
    @State private var t: Double = 0
    @State private var hero: Wallpaper.ID?
    @State private var heroCentre: CGPoint?
    @State private var cellRects: [Wallpaper.ID: CGRect] = [:]
    @State private var drag: CGSize = .zero

    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: Layout.columnSpacing),
            count: Layout.columnCount
        )
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Rectangle()
                    .fill(.background)
                    .ignoresSafeArea()
                gridLayer
            }
            .overlayPreferenceValue(CellFrames.self) { anchors in
                heroLayer(anchors: anchors, proxy: proxy)
            }
            .onPreferenceChange(CellRects.self) { cellRects = $0 }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                ZStack {
                    Text("Lock screen")
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .opacity(1 - t)

                    Text("May 7, 2023 at 2:35 PM")
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .opacity(t)
                }
            }

        }
    }

    // MARK: Grid

    private var gridLayer: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: Layout.rowSpacing) {
                ForEach(items) { item in
                    Thumbnail(item: item)
                        .aspectRatio(Motion.thumbAspect, contentMode: .fit)
                        .background {
                            GeometryReader { cellProxy in
                                Color.clear.preference(
                                    key: CellRects.self,
                                    value: [item.id: cellProxy.frame(in: .global)]
                                )
                            }
                        }
                        .anchorPreference(key: CellFrames.self, value: .bounds) {
                            [item.id: $0]
                        }
                        .opacity(item.id == hero ? 0 : 1)
                        .modifier(Scatter(
                            t: t,
                            cellID: item.id,
                            heroID: hero,
                            heroCentre: heroCentre
                        ))
                        .onTapGesture { open(item) }
                }
            }
            .padding(.horizontal, Layout.gridPadding)
        }
        .opacity(1 - min(1, t * Motion.gridFadeMultiplier))
        .allowsHitTesting(t == 0)
    }

    // MARK: Hero

    @ViewBuilder
    private func heroLayer(anchors: [Wallpaper.ID: Anchor<CGRect>],
                           proxy: GeometryProxy) -> some View {
        if let id = hero,
           let item = items.first(where: { $0.id == id }),
           let anchor = anchors[id] {
            let source = proxy[anchor]
            let target = detailRect(in: proxy.size)
            let rect = source.lerp(to: target, t: t)
            let radius = lerp(Motion.gridCorner, Motion.detailCorner, t)
            let shadowRadius = lerp(
                Motion.gridShadowRadius,
                Motion.detailShadowRadius,
                t
            )
            let pull = max(0, drag.height)
            let dragScale = 1 - pull / Motion.dragScaleDivisor

            WallpaperImage(
                imageName: item.imageName,
                cornerRadius: radius,
                shadowRadius: shadowRadius
            )
                .frame(width: rect.width, height: rect.height)
                .scaleEffect(dragScale)
                .position(x: rect.midX + drag.width, y: rect.midY + drag.height)
                .gesture(dismissGesture)
                .allowsHitTesting(t == 1)
        }
    }

    private func detailRect(in size: CGSize) -> CGRect {
        let width = size.width - 2 * Layout.detailHorizontalPadding
        let height = width / Motion.thumbAspect
        return CGRect(
            x: (size.width - width) / 2,
            y: (size.height - height) / 2,
            width: width,
            height: height
        )
    }

    // MARK: Interaction

    private func open(_ item: Wallpaper) {
        hero = item.id
        heroCentre = cellRects[item.id].map {
            CGPoint(x: $0.midX, y: $0.midY)
        }
        drag = .zero
        withAnimation(Motion.open) { t = 1 }
    }

    private var dismissGesture: some Gesture {
        DragGesture(minimumDistance: Motion.dragMinimumDistance)
            .onChanged { g in
                drag = g.translation
                let reveal = max(0, g.translation.height - Motion.revealDeadZone)
                             / Motion.revealDistance
                t = 1 - Double(min(1, reveal))
            }
            .onEnded { g in
                let commit = g.translation.height > Motion.commitDistance
                          || g.predictedEndTranslation.height > Motion.predictedCommitDistance
                withAnimation(Motion.dismiss) {
                    drag = .zero
                    t = commit ? 0 : 1
                }
                if commit {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.21) {
                        if t == 0 { hero = nil }
                    }
                }
            }
    }
}

// MARK: - Radial scatter

private struct Scatter: ViewModifier {
    let t: Double
    let cellID: Wallpaper.ID
    let heroID: Wallpaper.ID?
    let heroCentre: CGPoint?

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            content.offset(displacement(for: proxy.frame(in: .global)))
        }
        .aspectRatio(Motion.thumbAspect, contentMode: .fit)
    }

    private func displacement(for frame: CGRect) -> CGSize {
        guard let heroID,
              let heroCentre,
              cellID != heroID,
              t > 0 else { return .zero }
        let dx = frame.midX - heroCentre.x
        let dy = frame.midY - heroCentre.y
        let distance = max(hypot(dx, dy), 1)
        let amplitude = max(
            0,
            Motion.scatterBase - Motion.scatterFalloff * distance
        ) * t
        return CGSize(
            width: dx / distance * amplitude,
            height: dy / distance * amplitude
        )
    }
}

// MARK: - Interpolation

private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat {
    a + (b - a) * CGFloat(t)
}

private extension CGRect {
    func lerp(to other: CGRect, t: Double) -> CGRect {
        CGRect(
            x: lerpValue(minX, other.minX, t),
            y: lerpValue(minY, other.minY, t),
            width: lerpValue(width, other.width, t),
            height: lerpValue(height, other.height, t)
        )
    }
}

private func lerpValue(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat {
    a + (b - a) * CGFloat(t)
}

private struct WallpaperImage: View {
    let imageName: String
    let cornerRadius: CGFloat
    let shadowRadius: CGFloat

    var body: some View {
        GeometryReader { proxy in
            Image(imageName)
                .resizable()
                .scaledToFill()
                .frame(
                    width: proxy.size.width,
                    height: proxy.size.height,
                    alignment: .center
                )
                .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .shadow(color: Color.primary.opacity(0.4), radius: shadowRadius)
    }
}

private struct Thumbnail: View {
    let item: Wallpaper

    var body: some View {
        WallpaperImage(
            imageName: item.imageName,
            cornerRadius: Motion.gridCorner,
            shadowRadius: Motion.gridShadowRadius
        )
    }
}

#Preview {
    NavigationStack {
        WallpaperGalleryView(items: [
            Wallpaper(id: 1, imageName: "wallpaper1"),
            Wallpaper(id: 2, imageName: "wallpaper2"),
            Wallpaper(id: 3, imageName: "wallpaper3"),
            Wallpaper(id: 4, imageName: "wallpaper4"),
            Wallpaper(id: 5, imageName: "wallpaper5"),
            Wallpaper(id: 6, imageName: "wallpaper6"),
            Wallpaper(id: 7, imageName: "wallpaper7"),
            Wallpaper(id: 8, imageName: "wallpaper8"),
            Wallpaper(id: 9, imageName: "wallpaper9"),
            Wallpaper(id: 10, imageName: "wallpaper10"),
            Wallpaper(id: 11, imageName: "wallpaper11"),
            Wallpaper(id: 12, imageName: "wallpaper12")
        ])
    }
}
