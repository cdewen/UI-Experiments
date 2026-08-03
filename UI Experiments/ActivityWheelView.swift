import SwiftUI

struct ActivityWheelView: View {
    @State private var tuning = ActivityWheelTuning()
    @State private var isShowingTuning = false
    @State private var centeredActivityID: LoopingActivity.ID?

    private let activities = Activity.sampleData
    private static let loopCycleCount = 21
    private static let middleLoopCycle = loopCycleCount / 2

    private var loopingActivities: [LoopingActivity] {
        (0..<Self.loopCycleCount).flatMap { cycle in
            activities.map { activity in
                LoopingActivity(cycle: cycle, activity: activity)
            }
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let viewportMinY = geometry.frame(in: .global).minY
            let effectTuning = tuning

            ZStack(alignment: .trailing) {
                ActivityWheelPalette.background
                    .ignoresSafeArea()

                ScrollView(.vertical) {
                    LazyVStack(spacing: tuning.rowSpacing) {
                        ForEach(loopingActivities) { item in
                            ActivityWheelRow(
                                activity: item.activity,
                                isSelected: centeredActivityID == item.id,
                                tuning: tuning
                            )
                                .frame(height: tuning.rowHeight)
                                .visualEffect { content, proxy in
                                    content
                                        .rotationEffect(
                                            ActivityWheelCurve.rotationAngle(
                                                at: proxy.frame(
                                                    in: .global
                                                ).midY - viewportMinY,
                                                viewportHeight: size.height,
                                                tuning: effectTuning
                                            ),
                                            anchor: .trailing
                                        )
                                        .offset(
                                            x: ActivityWheelCurve.horizontalOffset(
                                                at: proxy.frame(
                                                    in: .global
                                                ).midY - viewportMinY,
                                                viewportHeight: size.height,
                                                tuning: effectTuning
                                            )
                                        )
                                }
                                .frame(maxWidth: .infinity, alignment: .trailing)
                                .padding(.trailing, tuning.edgeInset + tuning.itemTrackInset)
                                .id(item.id)
                        }
                    }
                    .scrollTargetLayout()
                }
                .contentMargins(
                    .vertical,
                    max((size.height - tuning.rowHeight) / 2, 0),
                    for: .scrollContent
                )
                .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
                .scrollPosition(id: $centeredActivityID, anchor: .center)
                .scrollIndicators(.hidden)
                .task {
                    guard centeredActivityID == nil else { return }
                    await Task.yield()
                    centeredActivityID = LoopingActivity.ID(
                        cycle: Self.middleLoopCycle,
                        activityID: "Cycling"
                    )
                }
                .onChange(of: centeredActivityID) { _, newID in
                    recenterLoopIfNeeded(newID)
                }

                ActivityWheelTracks(tuning: tuning)
                    .allowsHitTesting(false)

                CenterMarker(tuning: tuning)
                    .allowsHitTesting(false)
            }
        }
        .navigationTitle("Select Activity")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaBar(edge: .bottom) {
            Button("Log") {
                isShowingTuning = true
            }
            .controlSize(.large)
            .font(.title3)
            .fontDesign(.rounded)
            .fontWeight(.semibold)
            .buttonStyle(.borderedProminent)
            .tint(.black)
            .buttonBorderShape(.capsule)
            .buttonSizing(.flexible)
            .padding()
        }
        .sheet(isPresented: $isShowingTuning) {
            ActivityWheelTuningSheet(tuning: $tuning)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
    }

    private func recenterLoopIfNeeded(_ id: LoopingActivity.ID?) {
        guard let id,
              id.cycle <= 2 || id.cycle >= Self.loopCycleCount - 3
        else { return }

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            centeredActivityID = LoopingActivity.ID(
                cycle: Self.middleLoopCycle,
                activityID: id.activityID
            )
        }
    }
}

private struct LoopingActivity: Identifiable {
    struct ID: Hashable, Sendable {
        let cycle: Int
        let activityID: Activity.ID
    }

    let cycle: Int
    let activity: Activity
    var id: ID { ID(cycle: cycle, activityID: activity.id) }
}

private struct ActivityWheelRow: View {
    let activity: Activity
    let isSelected: Bool
    let tuning: ActivityWheelTuning

    var body: some View {
        HStack(spacing: 4) {
            Text(activity.title)
                .foregroundStyle(
                    isSelected ? Color.black : ActivityWheelPalette.unselectedText
                )
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .overlay {
                    Capsule()
                        .stroke(.quaternary, lineWidth: isSelected ? 1 : 0)
                }
                .offset(x: isSelected ? -12 : 0)
            
            Image(systemName: activity.symbol)
                .foregroundStyle(activity.tint)
                .font(Font.system(size: 22))
                .frame(width: 64, height: 49)
                .background(
                    isSelected
                        ? activity.tint.opacity(0.15)
                        : ActivityWheelPalette.unselectedIconCapsule,
                    in: .capsule
                )
                .overlay {
                    Capsule()
                        .stroke(activity.tint, lineWidth: isSelected ? 2 : 0)
                }
            
        }
        .font(Font.system(size: 18, weight: .semibold, design: .rounded))
        .animation(.smooth(duration: 0.15), value: isSelected)
    }
}

private struct ActivityWheelTracks: View {
    let tuning: ActivityWheelTuning

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size

            ZStack {
                ActivityWheelCurvePath(
                    viewportSize: size,
                    inset: tuning.edgeInset,
                    tuning: tuning
                )
                .stroke(
                    ActivityWheelPalette.arch.opacity(tuning.edgeOpacity),
                    style: StrokeStyle(
                        lineWidth: tuning.lineWidth,
                        lineCap: .round
                    )
                )

                if tuning.showsItemGuide {
                    ActivityWheelCurvePath(
                        viewportSize: size,
                        inset: tuning.edgeInset + tuning.itemTrackInset,
                        tuning: tuning
                    )
                    .stroke(
                        Color.accentColor.opacity(tuning.guideOpacity),
                        style: StrokeStyle(
                            lineWidth: max(tuning.lineWidth * 0.7, 0.5),
                            lineCap: .round,
                            dash: [5, 7]
                        )
                    )
                }
            }
        }
    }
}

private struct CenterMarker: View {
    let tuning: ActivityWheelTuning

    var body: some View {
        GeometryReader { geometry in
            let markerX = ActivityWheelCurve.xPosition(
                at: geometry.size.height / 2,
                viewportSize: geometry.size,
                inset: tuning.edgeInset,
                tuning: tuning
            )

            LeftArrowRectangle(
                arrowDepth: tuning.markerArrowDepth,
                cornerRadius: tuning.markerCornerRadius
            )
                .fill(.black)
                .frame(width: tuning.markerWidth, height: tuning.markerHeight)
                .position(
                    x: markerX,
                    y: geometry.size.height / 2
                )
        }
    }
}

private struct LeftArrowRectangle: Shape {
    let arrowDepth: CGFloat
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let depth = min(max(arrowDepth, 0), rect.width)
        let points = [
            CGPoint(x: rect.minX, y: rect.midY),
            CGPoint(x: rect.minX + depth, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.maxY),
            CGPoint(x: rect.minX + depth, y: rect.maxY)
        ]

        guard cornerRadius > 0 else {
            var path = Path()
            path.addLines(points + [points[0]])
            return path
        }

        var starts: [CGPoint] = []
        var ends: [CGPoint] = []

        for index in points.indices {
            let previous = points[(index - 1 + points.count) % points.count]
            let point = points[index]
            let next = points[(index + 1) % points.count]
            let incomingLength = hypot(previous.x - point.x, previous.y - point.y)
            let outgoingLength = hypot(next.x - point.x, next.y - point.y)
            let trim = min(cornerRadius, incomingLength / 2, outgoingLength / 2)

            starts.append(point.moved(toward: previous, distance: trim))
            ends.append(point.moved(toward: next, distance: trim))
        }

        var path = Path()
        path.move(to: starts[0])

        for index in points.indices {
            if index > 0 {
                path.addLine(to: starts[index])
            }
            path.addQuadCurve(to: ends[index], control: points[index])
        }

        path.addLine(to: starts[0])
        path.closeSubpath()
        return path
    }
}

private enum ActivityWheelPalette {
    static let background = Color(
        red: 242.0 / 255.0,
        green: 242.0 / 255.0,
        blue: 242.0 / 255.0
    )
    static let unselectedText = Color(
        red: 153.0 / 255.0,
        green: 153.0 / 255.0,
        blue: 153.0 / 255.0
    )
    static let unselectedIconCapsule = Color(
        red: 235.0 / 255.0,
        green: 235.0 / 255.0,
        blue: 236.0 / 255.0
    )
    static let arch = Color(
        red: 216.0 / 255.0,
        green: 216.0 / 255.0,
        blue: 216.0 / 255.0
    )
}

private extension CGPoint {
    func moved(toward destination: CGPoint, distance: CGFloat) -> CGPoint {
        let dx = destination.x - x
        let dy = destination.y - y
        let length = hypot(dx, dy)
        guard length > 0 else { return self }

        return CGPoint(
            x: x + dx / length * distance,
            y: y + dy / length * distance
        )
    }
}

private struct ActivityWheelCurvePath: Shape {
    let viewportSize: CGSize
    let inset: CGFloat
    let tuning: ActivityWheelTuning

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let stride: CGFloat = 3
        var y = rect.minY

        path.move(to: CGPoint(
            x: ActivityWheelCurve.xPosition(
                at: y,
                viewportSize: viewportSize,
                inset: inset,
                tuning: tuning
            ),
            y: y
        ))

        while y <= rect.maxY {
            path.addLine(to: CGPoint(
                x: ActivityWheelCurve.xPosition(
                    at: y,
                    viewportSize: viewportSize,
                    inset: inset,
                    tuning: tuning
                ),
                y: y
            ))
            y += stride
        }

        return path
    }
}

private enum ActivityWheelCurve {
    nonisolated static func horizontalOffset(
        at y: CGFloat,
        viewportHeight: CGFloat,
        tuning: ActivityWheelTuning
    ) -> CGFloat {
        let angle = rotationDegrees(
            at: y,
            viewportHeight: viewportHeight,
            tuning: tuning
        ) * .pi / 180
        let rotatedEdgeClearance = tuning.capsuleHeight / 2 * abs(sin(angle))

        return horizontalShift(
            at: y,
            viewportHeight: viewportHeight,
            tuning: tuning
        ) - rotatedEdgeClearance - tuning.rotationEdgeClearance
    }

    nonisolated static func horizontalShift(
        at y: CGFloat,
        viewportHeight: CGFloat,
        tuning: ActivityWheelTuning
    ) -> CGFloat {
        let halfHeight = max(viewportHeight / 2, 1)
        let normalizedY = abs(y - halfHeight) / halfHeight
        return tuning.curveDepth * pow(normalizedY, tuning.curveExponent)
    }

    nonisolated static func rotationAngle(
        at y: CGFloat,
        viewportHeight: CGFloat,
        tuning: ActivityWheelTuning
    ) -> Angle {
        .degrees(rotationDegrees(
            at: y,
            viewportHeight: viewportHeight,
            tuning: tuning
        ))
    }

    nonisolated static func rotationDegrees(
        at y: CGFloat,
        viewportHeight: CGFloat,
        tuning: ActivityWheelTuning
    ) -> CGFloat {
        let halfHeight = max(viewportHeight / 2, 1)
        let normalizedY = (y - halfHeight) / halfHeight
        let progress = min(abs(normalizedY), 1)
        let direction: CGFloat = normalizedY < 0 ? -1 : 1
        let rampedProgress = pow(progress, tuning.rotationRamp)
        let rotatedDegrees = -direction
            * tuning.maximumRotation
            * rampedProgress
            * tuning.rotationStrength
        let clampedDegrees = min(
            max(rotatedDegrees, -tuning.maximumRotation),
            tuning.maximumRotation
        )

        return clampedDegrees
    }

    static func xPosition(
        at y: CGFloat,
        viewportSize: CGSize,
        inset: CGFloat,
        tuning: ActivityWheelTuning
    ) -> CGFloat {
        viewportSize.width - inset
            + horizontalShift(
                at: y,
                viewportHeight: viewportSize.height,
                tuning: tuning
            )
    }
}

private struct ActivityWheelTuning: Equatable, Sendable {
    var edgeInset: CGFloat = 54
    var itemTrackInset: CGFloat = 54
    var curveDepth: CGFloat = 160
    var curveExponent: CGFloat = 2
    var rowHeight: CGFloat = 72
    var rowSpacing: CGFloat = 14
    var capsuleHeight: CGFloat = 50
    var capsuleHorizontalPadding: CGFloat = 18
    var labelSize: CGFloat = 18
    var rotationStrength: CGFloat = 1
    var rotationRamp: CGFloat = 1
    var maximumRotation: CGFloat = 30
    var rotationEdgeClearance: CGFloat = 0
    var lineWidth: CGFloat = 3
    var edgeOpacity: CGFloat = 1
    var guideOpacity: CGFloat = 0.25
    var markerWidth: CGFloat = 48
    var markerHeight: CGFloat = 20
    var markerCornerRadius: CGFloat = 8
    var markerArrowDepth: CGFloat = 12
    var showsItemGuide = false
}

private struct ActivityWheelTuningSheet: View {
    @Binding var tuning: ActivityWheelTuning

    var body: some View {
        NavigationStack {
            Form {
                Section("Curve") {
                    TuningSlider(title: "Edge inset", value: $tuning.edgeInset, range: 0...80)
                    TuningSlider(title: "Item inset", value: $tuning.itemTrackInset, range: 0...80)
                    TuningSlider(title: "Depth", value: $tuning.curveDepth, range: 0...320)
                    TuningSlider(title: "Exponent", value: $tuning.curveExponent, range: 1...4)
                    TuningSlider(title: "Line width", value: $tuning.lineWidth, range: 0.5...8)
                    TuningSlider(title: "Line opacity", value: $tuning.edgeOpacity, range: 0...1)
                    Toggle("Show item guide", isOn: $tuning.showsItemGuide)
                    TuningSlider(title: "Guide opacity", value: $tuning.guideOpacity, range: 0...1)
                        .disabled(!tuning.showsItemGuide)
                }

                Section("Items") {
                    TuningSlider(title: "Row height", value: $tuning.rowHeight, range: 44...140)
                    TuningSlider(title: "Row spacing", value: $tuning.rowSpacing, range: 0...60)
                    TuningSlider(title: "Capsule height", value: $tuning.capsuleHeight, range: 32...80)
                    TuningSlider(title: "Capsule padding", value: $tuning.capsuleHorizontalPadding, range: 4...40)
                    TuningSlider(title: "Label size", value: $tuning.labelSize, range: 11...34)
                    TuningSlider(title: "Rotation", value: $tuning.rotationStrength, range: 0...2)
                    TuningSlider(title: "Rotation ramp", value: $tuning.rotationRamp, range: 0.25...4)
                    TuningSlider(title: "Maximum angle", value: $tuning.maximumRotation, range: 0...60)
                    TuningSlider(title: "Edge clearance", value: $tuning.rotationEdgeClearance, range: 0...24)
                }

                Section("Center marker") {
                    TuningSlider(title: "Width", value: $tuning.markerWidth, range: 20...140)
                    TuningSlider(title: "Height", value: $tuning.markerHeight, range: 4...60)
                    TuningSlider(title: "Corner radius", value: $tuning.markerCornerRadius, range: 0...30)
                    TuningSlider(title: "Arrow depth", value: $tuning.markerArrowDepth, range: 0...50)
                }

                Section {
                    Button("Reset to Defaults") {
                        tuning = ActivityWheelTuning()
                    }
                }
            }
            .navigationTitle("Tune Activity Wheel")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

private struct TuningSlider: View {
    let title: String
    @Binding var value: CGFloat
    let range: ClosedRange<CGFloat>

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                Spacer()
                Text(Double(value).formatted(.number.precision(.fractionLength(1))))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Slider(value: $value, in: range)
        }
    }
}

private struct Activity: Identifiable {
    let title: String
    let symbol: String
    let tint: Color
    var id: String { title }

    static let sampleData = [
        Activity(title: "Walking", symbol: "figure.walk", tint: Color(red: 0.42, green: 0.86, blue: 0.65)),
        Activity(title: "Sleep", symbol: "bed.double.fill", tint: Color(red: 0.31, green: 0.65, blue: 0.98)),
        Activity(title: "Skipping", symbol: "figure.jumprope", tint: Color(red: 1.00, green: 0.43, blue: 0.29)),
        Activity(title: "Power Training", symbol: "figure.strengthtraining.traditional", tint: Color(red: 1.00, green: 0.27, blue: 0.35)),
        Activity(title: "Cycling", symbol: "bicycle", tint: Color(red: 0.94, green: 0.25, blue: 0.74)),
        Activity(title: "Swimming", symbol: "figure.pool.swim", tint: Color(red: 0.25, green: 0.72, blue: 0.98)),
        Activity(title: "Tennis", symbol: "tennis.racket", tint: Color(red: 1.00, green: 0.69, blue: 0.12)),
        Activity(title: "Basketball", symbol: "basketball.fill", tint: Color(red: 0.45, green: 0.52, blue: 1.00)),
        Activity(title: "Surfing", symbol: "figure.surfing", tint: Color(red: 0.23, green: 0.79, blue: 0.73)),
        Activity(title: "Hiking", symbol: "figure.hiking", tint: Color(red: 0.42, green: 0.72, blue: 0.25)),
        Activity(title: "Running", symbol: "figure.run", tint: Color(red: 0.65, green: 0.36, blue: 0.96))
    ]
}

#Preview {
    NavigationStack {
        ActivityWheelView()
    }
}
