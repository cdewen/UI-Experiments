//
//  BumperPlateView.swift
//  UI Experiments
//

import RealityKit
import SwiftUI
import UIKit
import simd
import Foundation

private enum Ease {
    static func out(_ t: Float, power: Float) -> Float {
        1 - pow(max(0, 1 - t), power)
    }

    static func inOutSine(_ t: Float) -> Float {
        -(cos(.pi * t) - 1) / 2
    }
}

/// Shared rolling relationship for the entrance and horizontally paged states.
/// `phase` is a signed page location; one full page away maps to 0.72 m in the
/// RealityKit scene, then the standard no-slip relationship gives theta = x / r.
private enum PlateRollPhysics {
    static let radius: Float = 0.225
    static let displayedScale: Float = 0.5
    static let displayedRadius = radius * displayedScale
}

/// An asset-free, procedural RealityKit display of a standard Olympic bumper plate.
struct BumperPlateView: View {
    @State private var pager = BumperPlatePager()
    @State private var page = 0
    @State private var direction: BumperPagerDirection?
    @State private var introFinished = false
    @State private var usesBlackBackground = true

    private let pages = [
        PlateStyle(color: Color(red: 0.02, green: 0.23, blue: 0.72), weight: "45"),
        PlateStyle(color: Color(red: 0.96, green: 0.66, blue: 0.04), weight: "35"),
        PlateStyle(color: Color(red: 0.06, green: 0.52, blue: 0.30), weight: "25")
    ]

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                RealityView { content in
                    content.add(pager.root)
                    pager.show(style: pages[page])
                    pager.playIntro()
                }
                .background(usesBlackBackground ? Color.black : Color.white)
                .gesture(pagingGesture(width: proxy.size.width))
                .accessibilityLabel("Olympic bumper plate page \(page + 1) of \(pages.count)")

                Toggle("Black background", isOn: $usesBlackBackground)
                    .toggleStyle(.switch)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 20)
            }
        }
        .background(usesBlackBackground ? Color.black : Color.white)
        .task {
            try? await Task.sleep(for: .milliseconds(1_450))
            introFinished = true
        }
    }

    private func pagingGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                guard introFinished, width > 0 else { return }
                if direction == nil {
                    let candidate: BumperPagerDirection = value.translation.width < 0 ? .next : .previous
                    direction = candidate
                    if let destination = destination(for: candidate) {
                        pager.begin(current: pages[page], incoming: pages[destination])
                    } else {
                        pager.beginOverscroll(current: pages[page])
                    }
                }
                guard let direction else { return }
                let rawProgress = min(abs(value.translation.width) / width, 1)
                let progress = destination(for: direction) == nil ? min(rawProgress, 0.15) : rawProgress
                pager.setProgress(progress, direction: direction)
            }
            .onEnded { value in
                guard let direction else { return }
                let rawProgress = min(abs(value.translation.width) / max(width, 1), 1)
                let progress = destination(for: direction) == nil ? min(rawProgress, 0.15) : rawProgress
                let projected = abs(value.predictedEndTranslation.width) / max(width, 1)
                let destination = max(progress, projected) > 0.28 ? self.destination(for: direction) : nil
                pager.animate(
                    from: progress,
                    to: destination == nil ? 0 : 1,
                    direction: direction
                ) {
                    if let destination {
                        self.page = destination
                        self.pager.finish(style: self.pages[destination])
                    } else {
                        self.pager.cancel(style: self.pages[self.page])
                    }
                    self.direction = nil
                }
            }
    }

    private func destination(for direction: BumperPagerDirection) -> Int? {
        let index = page + direction.offset
        return pages.indices.contains(index) ? index : nil
    }
}

private struct PlateStyle {
    let color: Color
    let weight: String
}

private enum BumperPagerDirection {
    case next, previous

    var offset: Int { self == .next ? 1 : -1 }
    var sign: Float { self == .next ? -1 : 1 }
}

@MainActor
private final class BumperPlatePager {
    let root = Entity()
    private let current = BumperPlateScene(includesLighting: true, includesCamera: true)
    private let incoming = BumperPlateScene(includesLighting: false, includesCamera: false)
    private var animationTask: Task<Void, Never>?
    private let travel: Float = 0.72

    init() {
        root.addChild(current.root)
        root.addChild(incoming.root)
        incoming.root.isEnabled = false
    }

    func show(style: PlateStyle) {
        animationTask?.cancel()
        configure(current, style: style)
        current.showRestingPose(finalXTilt: 20 * .pi / 180)
        incoming.root.isEnabled = false
    }

    func playIntro() {
        current.playReturnAnimation(
            from: .init(position: [0.41, 0.22, -0.90], yaw: 55 * .pi / 180),
            travelDuration: 0.75,
            landingDuration: 0.65,
            finalXTilt: 20 * .pi / 180
        )
    }

    func begin(current style: PlateStyle, incoming next: PlateStyle) {
        animationTask?.cancel()
        configure(current, style: style)
        configure(incoming, style: next)
        current.showRestingPose(finalXTilt: 20 * .pi / 180)
        incoming.showRestingPose(finalXTilt: 20 * .pi / 180)
        incoming.root.isEnabled = true
    }

    func beginOverscroll(current style: PlateStyle) {
        animationTask?.cancel()
        configure(current, style: style)
        current.showRestingPose(finalXTilt: 20 * .pi / 180)
        incoming.root.isEnabled = false
    }

    func setProgress(_ progress: CGFloat, direction: BumperPagerDirection) {
        let progress = Float(min(max(progress, 0), 1))
        current.setPagerPose(x: direction.sign * travel * progress)
        incoming.setPagerPose(x: -direction.sign * travel * (1 - progress))
    }

    func animate(
        from start: CGFloat,
        to target: CGFloat,
        direction: BumperPagerDirection,
        completion: @escaping @MainActor () -> Void
    ) {
        animationTask?.cancel()
        animationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let began = Date()
            while !Task.isCancelled {
                let elapsed = Date().timeIntervalSince(began)
                let t = Float(min(elapsed / 0.24, 1))
                let eased = Ease.out(t, power: 3)
                self.setProgress(CGFloat(Float(start) + (Float(target) - Float(start)) * eased), direction: direction)
                if t == 1 { break }
                try? await Task.sleep(nanoseconds: 8_000_000)
            }
            guard !Task.isCancelled else { return }
            completion()
        }
    }

    func finish(style: PlateStyle) {
        configure(current, style: style)
        current.showRestingPose(finalXTilt: 20 * .pi / 180)
        incoming.root.isEnabled = false
    }

    func cancel(style: PlateStyle) {
        configure(current, style: style)
        current.showRestingPose(finalXTilt: 20 * .pi / 180)
        incoming.root.isEnabled = false
    }

    private func configure(_ scene: BumperPlateScene, style: PlateStyle) {
        scene.setWeight(style.weight)
        scene.apply(baseColor: UIColor(style.color), bumperDarkening: 0.18)
    }
}

@MainActor
private final class BumperPlateScene {
    struct AnimationStart {
        let position: SIMD3<Float>
        let yaw: Float
    }

    let root = Entity()
    private let animationLayer = Entity()
    private let plate = Entity()
    private let wheelSpinner = Entity()
    private let keyLight = DirectionalLight()
    private let rubberBody: ModelEntity
    private let innerBumper: ModelEntity
    private let outerBumper: ModelEntity
    private let outerWrap: ModelEntity
    private let textAnchor = Entity()
    private var raisedLabels: [ModelEntity] = []
    private var displayedWeight = "45"
    private var spinTask: Task<Void, Never>?

    init(includesLighting: Bool = true, includesCamera: Bool = true) {
        let model = BumperPlateModel.make()
        rubberBody = model.rubberBody
        innerBumper = model.innerBumper
        outerBumper = model.outerBumper
        outerWrap = model.outerWrap
        root.addChild(animationLayer)
        animationLayer.addChild(plate)
        plate.addChild(wheelSpinner)
        plate.orientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        plate.scale = SIMD3(repeating: PlateRollPhysics.displayedScale)
        wheelSpinner.addChild(model.root)
        wheelSpinner.addChild(textAnchor)
        raisedLabels = makeRaisedLabels(
            weightText: "45",
            material: BumperPlateModel.markingMaterial,
            size: 1.16,
            weight: .black
        )
        raisedLabels.forEach { textAnchor.addChild($0) }

        if includesLighting {
            var key = DirectionalLightComponent()
            key.color = .white
            key.intensity = 7_500
            keyLight.light = key
            configureKeyShadow(orthographicScale: 0.65)
            keyLight.look(at: .zero, from: [0.35, 0.55, 0.4], relativeTo: nil)
            root.addChild(keyLight)

            let revealLight = Entity()
            var reveal = DirectionalLightComponent()
            reveal.color = UIColor(red: 0.74, green: 0.84, blue: 1, alpha: 1)
            reveal.intensity = 1_200
            revealLight.components.set(reveal)
            revealLight.look(at: .zero, from: [-0.4, 0.34, -0.42], relativeTo: nil)
            root.addChild(revealLight)
        }

        if includesCamera {
            let camera = Entity()
            camera.components.set(PerspectiveCameraComponent())
            camera.look(at: [0, 0, 0], from: [0, 0, 0.64], relativeTo: nil)
            root.addChild(camera)
        }
    }

    func setWeight(_ weight: String) {
        guard weight != displayedWeight else { return }
        raisedLabels.forEach { $0.removeFromParent() }
        raisedLabels = makeRaisedLabels(
            weightText: weight,
            material: BumperPlateModel.markingMaterial,
            size: 1.16,
            weight: .black
        )
        raisedLabels.forEach { textAnchor.addChild($0) }
        displayedWeight = weight
    }

    func apply(baseColor: UIColor, bumperDarkening: Float) {
        rubberBody.model?.materials = [BumperPlateModel.rubberMaterial(baseColor: baseColor)]
        let bumperMaterial = BumperPlateModel.bumperMaterial(baseColor: baseColor, darkening: bumperDarkening)
        innerBumper.model?.materials = [bumperMaterial]
        outerBumper.model?.materials = [bumperMaterial]
        outerWrap.model?.materials = [bumperMaterial]
        raisedLabels.forEach { $0.model?.materials = [BumperPlateModel.markingMaterial] }
    }

    func showRestingPose(finalXTilt: Float) {
        spinTask?.cancel()
        spinTask = nil
        animationLayer.stopAllAnimations()
        animationLayer.position = .zero
        animationLayer.orientation = simd_quatf(angle: finalXTilt, axis: [1, 0, 0])
            * simd_quatf(angle: -.pi, axis: [0, 1, 0])
        wheelSpinner.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
        focusKeyShadow(on: .zero)
    }

    func setPagerPose(x: Float) {
        let resting = simd_quatf(angle: 20 * .pi / 180, axis: [1, 0, 0])
            * simd_quatf(angle: -.pi, axis: [0, 1, 0])
        animationLayer.position = [x, 0, 0]
        // This is the same no-slip relationship as the rollout: theta = x / r.
        animationLayer.orientation = simd_quatf(angle: -x / PlateRollPhysics.displayedRadius, axis: [0, 0, 1]) * resting
        wheelSpinner.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
        focusKeyShadow(on: .zero)
    }

    func playReturnAnimation(
        from start: AnimationStart,
        travelDuration: Double,
        landingDuration: Double,
        finalXTilt: Float
    ) {
        spinTask?.cancel()
        spinTask = nil
        animationLayer.stopAllAnimations()
        configureKeyShadow(orthographicScale: 0.65)

        let rollExaggeration: Float = 2.6
        let travelEasePower: Float = 2.0
        let rollEasePower: Float = 1.5
        let startPosition = start.position
        let startYaw = start.yaw
        let handoffYaw: Float = 50 * .pi / 180
        let finalYaw: Float = -.pi
        let presetRoll = presetRoll(for: startPosition, exaggeration: rollExaggeration)

        animationLayer.transform = Transform(
            scale: SIMD3(repeating: 1),
            rotation: simd_quatf(angle: startYaw, axis: [0, 1, 0]),
            translation: startPosition
        )
        focusKeyShadow(on: animationLayer.position)
        wheelSpinner.orientation = simd_quatf(angle: -presetRoll, axis: [0, 1, 0])

        spinTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let began = Date()

            while !Task.isCancelled {
                let elapsed = Date().timeIntervalSince(began)

                if elapsed < travelDuration {
                    let t = Float(elapsed / travelDuration)
                    let move = Ease.out(t, power: travelEasePower)
                    self.animationLayer.position = startPosition * (1 - move)

                    let yaw = startYaw + (handoffYaw - startYaw) * move
                    self.animationLayer.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0])

                    let roll = Ease.out(t, power: rollEasePower)
                    self.focusKeyShadow(on: self.animationLayer.position)
                    self.wheelSpinner.orientation = simd_quatf(
                        angle: -(1 - roll) * presetRoll,
                        axis: [0, 1, 0]
                    )

                } else if elapsed < travelDuration + landingDuration {
                    let t = Float((elapsed - travelDuration) / landingDuration)
                    let turn = Ease.inOutSine(t)
                    let yaw = handoffYaw + (finalYaw - handoffYaw) * turn
                    let xTilt = simd_quatf(angle: finalXTilt * turn, axis: [1, 0, 0])

                    self.wheelSpinner.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
                    self.animationLayer.orientation = xTilt * simd_quatf(angle: yaw, axis: [0, 1, 0])
                    self.animationLayer.position = .zero
                    self.focusKeyShadow(on: .zero)

                } else {
                    break
                }

                try? await Task.sleep(nanoseconds: 8_000_000)
            }

            guard !Task.isCancelled else { return }
            self.animationLayer.position = .zero
            self.animationLayer.orientation = simd_quatf(angle: finalXTilt, axis: [1, 0, 0])
                * simd_quatf(angle: finalYaw, axis: [0, 1, 0])
            self.wheelSpinner.orientation = simd_quatf(angle: 0, axis: [0, 1, 0])
            self.configureKeyShadow(orthographicScale: 0.65)
            self.focusKeyShadow(on: .zero)
            self.spinTask = nil
        }
    }

    private func focusKeyShadow(on target: SIMD3<Float>) {
        keyLight.look(
            at: target,
            from: target + SIMD3<Float>(0.35, 0.55, 0.4),
            relativeTo: nil
        )
    }

    private func presetRoll(for startPosition: SIMD3<Float>, exaggeration: Float = 2) -> Float {
        let plateRadius = PlateRollPhysics.radius
        // Z is depth, not ground distance. Only the screen-plane diagonal contributes to roll.
        let travelDistance = simd_length(SIMD2(startPosition.x, startPosition.y))
        return exaggeration * travelDistance / plateRadius
    }


    private func configureKeyShadow(orthographicScale: Float) {
        var shadow = DirectionalLightComponent.Shadow()
        shadow.shadowProjection = .fixed(
            zNear: 0.01,
            zFar: 2,
            orthographicScale: orthographicScale
        )
        shadow.depthBias = 0.25
        keyLight.shadow = shadow
    }

    private func makeRaisedLabels(
        weightText: String,
        material: PhysicallyBasedMaterial,
        size: Float,
        weight: UIFont.Weight
    ) -> [ModelEntity] {
        func roundedFont(_ pointSize: CGFloat) -> UIFont {
            let base = UIFont.systemFont(ofSize: pointSize, weight: weight)
            guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
            return UIFont(descriptor: descriptor, size: pointSize)
        }

        let weightMesh = MeshResource.generateText(
            weightText,
            extrusionDepth: 0.0025,
            font: roundedFont(0.032 * CGFloat(size))
        )
        let unitMesh = MeshResource.generateText(
            "LB",
            extrusionDepth: 0.0025,
            font: roundedFont(0.014 * CGFloat(size))
        )
        let faceUp = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        // Turn within the plate face: upside down, without turning the glyphs sideways.
        let upsideDown = faceUp * simd_quatf(angle: .pi, axis: [0, 0, 1])
        let faceDown = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        let rearUpsideDown = faceDown * simd_quatf(angle: .pi, axis: [0, 0, 1])
        // The flat band runs from the 78 mm inner lip to the 178 mm outer lip.
        let sideLabelCenter: Float = (0.078 + 0.178) / 2

        func label(mesh: MeshResource, rotation: simd_quatf, target: SIMD3<Float>) -> ModelEntity {
            let label = ModelEntity(mesh: mesh, materials: [material])
            label.orientation = rotation
            label.position = target - rotation.act(mesh.bounds.center)
            return label
        }

        return [
            label(mesh: weightMesh, rotation: faceUp, target: [-sideLabelCenter, 0.0126, -0.014]),
            label(mesh: unitMesh, rotation: faceUp, target: [-sideLabelCenter, 0.0126, 0.018]),
            label(mesh: weightMesh, rotation: upsideDown, target: [sideLabelCenter, 0.0126, 0.014]),
            label(mesh: unitMesh, rotation: upsideDown, target: [sideLabelCenter, 0.0126, -0.018]),
            label(mesh: weightMesh, rotation: faceDown, target: [-sideLabelCenter, -0.0126, 0.014]),
            label(mesh: unitMesh, rotation: faceDown, target: [-sideLabelCenter, -0.0126, -0.018]),
            label(mesh: weightMesh, rotation: rearUpsideDown, target: [sideLabelCenter, -0.0126, -0.014]),
            label(mesh: unitMesh, rotation: rearUpsideDown, target: [sideLabelCenter, -0.0126, 0.018])
        ]
    }
}

private enum BumperPlateModel {
    struct Entities {
        let root: Entity
        let rubberBody: ModelEntity
        let innerBumper: ModelEntity
        let outerBumper: ModelEntity
        let outerWrap: ModelEntity
    }

    static let defaultBaseColor = UIColor(red: 0.02, green: 0.23, blue: 0.72, alpha: 1)

    // All dimensions are meters, derived from a 450 mm, 20 kg Olympic plate.
    static func make() -> Entities {
        let plate = Entity()

        let body = ring(
            name: "Blue rubber body",
            innerRadius: 0.040,
            outerRadius: 0.224,
            thickness: 0.025,
            material: rubberMaterial(baseColor: defaultBaseColor)
        )
        plate.addChild(body)
        plate.addChild(ring(
            name: "Steel center sleeve",
            innerRadius: 0.0252,
            outerRadius: 0.040,
            thickness: 0.026,
            material: steelMaterial
        ))
        let innerBumper = ring(
            name: "Inner raised rubber lip",
            innerRadius: 0.040,
            outerRadius: 0.078,
            thickness: 0.045,
            material: bumperMaterial(baseColor: defaultBaseColor, darkening: 0.42)
        )
        plate.addChild(innerBumper)
        let outerBumper = outerRim(
            name: "Outer raised rubber lip",
            innerRadius: 0.178,
            outerRadius: 0.225,
            bodyThickness: 0.025,
            lipThickness: 0.045,
            material: bumperMaterial(baseColor: defaultBaseColor, darkening: 0.42)
        )
        plate.addChild(outerBumper)
        let outerWrap = ring(
            name: "Dark rubber outer wrap",
            innerRadius: 0.224,
            outerRadius: 0.225,
            thickness: 0.025,
            material: bumperMaterial(baseColor: defaultBaseColor, darkening: 0.42)
        )
        plate.addChild(outerWrap)

        return Entities(
            root: plate,
            rubberBody: body,
            innerBumper: innerBumper,
            outerBumper: outerBumper,
            outerWrap: outerWrap
        )
    }

    static func rubberMaterial(baseColor: UIColor) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: baseColor)
        material.metallic = .init(floatLiteral: 0)
        material.roughness = .init(floatLiteral: 0.96)
        return material
    }

    private static let steelMaterial: PhysicallyBasedMaterial = {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: UIColor(white: 0.72, alpha: 1))
        material.metallic = .init(floatLiteral: 0.95)
        material.roughness = .init(floatLiteral: 0.28)
        return material
    }()

    static let markingMaterial: PhysicallyBasedMaterial = {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: UIColor(white: 1, alpha: 1))
        material.metallic = .init(floatLiteral: 0.15)
        material.roughness = .init(floatLiteral: 0.65)
        return material
    }()

    static func bumperMaterial(baseColor: UIColor, darkening: Float) -> PhysicallyBasedMaterial {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        baseColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let multiplier = 1 - CGFloat(min(max(darkening, 0), 0.8))
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: UIColor(
            red: red * multiplier,
            green: green * multiplier,
            blue: blue * multiplier,
            alpha: alpha
        ))
        material.metallic = .init(floatLiteral: 0)
        material.roughness = .init(floatLiteral: 0.94)
        return material
    }

    private static func ring(
        name: String,
        innerRadius: Float,
        outerRadius: Float,
        thickness: Float,
        material: PhysicallyBasedMaterial
    ) -> ModelEntity {
        let mesh = AnnularPrismMesh.make(
            name: name,
            innerRadius: innerRadius,
            outerRadius: outerRadius,
            thickness: thickness,
            segments: 128
        )
        return ModelEntity(mesh: mesh, materials: [material])
    }

    /// The rim reaches the plate's outside edge without duplicating the body wall.
    private static func outerRim(
        name: String,
        innerRadius: Float,
        outerRadius: Float,
        bodyThickness: Float,
        lipThickness: Float,
        material: PhysicallyBasedMaterial
    ) -> ModelEntity {
        let mesh = SteppedOuterRimMesh.make(
            name: name,
            innerRadius: innerRadius,
            outerRadius: outerRadius,
            bodyThickness: bodyThickness,
            lipThickness: lipThickness,
            segments: 128
        )
        return ModelEntity(mesh: mesh, materials: [material])
    }
}

/// Generates a closed ring prism with separate faces, keeping the lip edges crisp.
private enum AnnularPrismMesh {
    static func make(
        name: String,
        innerRadius: Float,
        outerRadius: Float,
        thickness: Float,
        segments: Int
    ) -> MeshResource {
        precondition(innerRadius > 0 && outerRadius > innerRadius && thickness > 0 && segments >= 3)

        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        let top = thickness / 2
        let bottom = -top

        func appendQuad(
            _ a: SIMD3<Float>,
            _ b: SIMD3<Float>,
            _ c: SIMD3<Float>,
            _ d: SIMD3<Float>,
            normals faceNormals: [SIMD3<Float>]
        ) {
            precondition(faceNormals.count == 4)
            let orderedVertices: [SIMD3<Float>]
            let orderedNormals: [SIMD3<Float>]
            if simd_dot(simd_cross(b - a, c - a), faceNormals[0]) >= 0 {
                orderedVertices = [a, b, c, d]
                orderedNormals = faceNormals
            } else {
                // RealityKit culls clockwise triangles; reverse the face to match its normal.
                orderedVertices = [a, d, c, b]
                orderedNormals = [faceNormals[0], faceNormals[3], faceNormals[2], faceNormals[1]]
            }
            let start = UInt32(positions.count)
            positions.append(contentsOf: orderedVertices)
            normals.append(contentsOf: orderedNormals)
            indices.append(contentsOf: [start, start + 1, start + 2, start, start + 2, start + 3])
        }

        func appendFlatQuad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, normal: SIMD3<Float>) {
            appendQuad(a, b, c, d, normals: [normal, normal, normal, normal])
        }

        for index in 0 ..< segments {
            let first = Float(index) / Float(segments) * .pi * 2
            let second = Float(index + 1) / Float(segments) * .pi * 2

            func point(radius: Float, angle: Float, y: Float) -> SIMD3<Float> {
                [cos(angle) * radius, y, sin(angle) * radius]
            }

            let outerA = point(radius: outerRadius, angle: first, y: top)
            let outerB = point(radius: outerRadius, angle: second, y: top)
            let outerC = point(radius: outerRadius, angle: second, y: bottom)
            let outerD = point(radius: outerRadius, angle: first, y: bottom)
            let innerA = point(radius: innerRadius, angle: first, y: top)
            let innerB = point(radius: innerRadius, angle: second, y: top)
            let innerC = point(radius: innerRadius, angle: second, y: bottom)
            let innerD = point(radius: innerRadius, angle: first, y: bottom)

            appendFlatQuad(outerA, outerB, innerB, innerA, normal: [0, 1, 0])
            appendFlatQuad(outerD, innerD, innerC, outerC, normal: [0, -1, 0])

            let firstNormal = SIMD3<Float>(cos(first), 0, sin(first))
            let secondNormal = SIMD3<Float>(cos(second), 0, sin(second))
            appendQuad(outerA, outerD, outerC, outerB, normals: [firstNormal, firstNormal, secondNormal, secondNormal])
            appendQuad(innerB, innerC, innerD, innerA, normals: [-secondNormal, -secondNormal, -firstNormal, -firstNormal])
        }

        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffer(positions)
        descriptor.normals = MeshBuffer(normals)
        descriptor.primitives = .triangles(indices)

        do {
            return try MeshResource.generate(from: [descriptor])
        } catch {
            fatalError("Unable to generate \(name) mesh: \(error)")
        }
    }
}

/// A raised outer rim that shares the body wall instead of producing coplanar faces.
private enum SteppedOuterRimMesh {
    static func make(
        name: String,
        innerRadius: Float,
        outerRadius: Float,
        bodyThickness: Float,
        lipThickness: Float,
        segments: Int
    ) -> MeshResource {
        var positions: [SIMD3<Float>] = []
        var normals: [SIMD3<Float>] = []
        var indices: [UInt32] = []
        let bodyHalf = bodyThickness / 2
        let lipHalf = lipThickness / 2

        func appendQuad(_ vertices: [SIMD3<Float>], normals faceNormals: [SIMD3<Float>]) {
            let orderedVertices: [SIMD3<Float>]
            let orderedNormals: [SIMD3<Float>]
            if simd_dot(simd_cross(vertices[1] - vertices[0], vertices[2] - vertices[0]), faceNormals[0]) >= 0 {
                orderedVertices = vertices
                orderedNormals = faceNormals
            } else {
                orderedVertices = [vertices[0], vertices[3], vertices[2], vertices[1]]
                orderedNormals = [faceNormals[0], faceNormals[3], faceNormals[2], faceNormals[1]]
            }
            let start = UInt32(positions.count)
            positions.append(contentsOf: orderedVertices)
            normals.append(contentsOf: orderedNormals)
            indices.append(contentsOf: [start, start + 1, start + 2, start, start + 2, start + 3])
        }

        for index in 0 ..< segments {
            let first = Float(index) / Float(segments) * .pi * 2
            let second = Float(index + 1) / Float(segments) * .pi * 2
            func point(radius: Float, angle: Float, y: Float) -> SIMD3<Float> {
                [cos(angle) * radius, y, sin(angle) * radius]
            }

            let outerTopA = point(radius: outerRadius, angle: first, y: lipHalf)
            let outerTopB = point(radius: outerRadius, angle: second, y: lipHalf)
            let outerBodyA = point(radius: outerRadius, angle: first, y: bodyHalf)
            let outerBodyB = point(radius: outerRadius, angle: second, y: bodyHalf)
            let outerBottomA = point(radius: outerRadius, angle: first, y: -lipHalf)
            let outerBottomB = point(radius: outerRadius, angle: second, y: -lipHalf)
            let outerBodyBottomA = point(radius: outerRadius, angle: first, y: -bodyHalf)
            let outerBodyBottomB = point(radius: outerRadius, angle: second, y: -bodyHalf)
            let innerTopA = point(radius: innerRadius, angle: first, y: lipHalf)
            let innerTopB = point(radius: innerRadius, angle: second, y: lipHalf)
            let innerBottomA = point(radius: innerRadius, angle: first, y: -lipHalf)
            let innerBottomB = point(radius: innerRadius, angle: second, y: -lipHalf)
            let firstNormal = SIMD3<Float>(cos(first), 0, sin(first))
            let secondNormal = SIMD3<Float>(cos(second), 0, sin(second))

            appendQuad([outerTopA, outerTopB, innerTopB, innerTopA], normals: [[0, 1, 0], [0, 1, 0], [0, 1, 0], [0, 1, 0]])
            appendQuad([outerBottomA, innerBottomA, innerBottomB, outerBottomB], normals: [[0, -1, 0], [0, -1, 0], [0, -1, 0], [0, -1, 0]])
            appendQuad([innerTopB, innerBottomB, innerBottomA, innerTopA], normals: [-secondNormal, -secondNormal, -firstNormal, -firstNormal])
            appendQuad([outerTopA, outerBodyA, outerBodyB, outerTopB], normals: [firstNormal, firstNormal, secondNormal, secondNormal])
            appendQuad([outerBodyBottomA, outerBottomA, outerBottomB, outerBodyBottomB], normals: [firstNormal, firstNormal, secondNormal, secondNormal])
        }

        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffer(positions)
        descriptor.normals = MeshBuffer(normals)
        descriptor.primitives = .triangles(indices)
        do {
            return try MeshResource.generate(from: [descriptor])
        } catch {
            fatalError("Unable to generate \(name) mesh: \(error)")
        }
    }
}
