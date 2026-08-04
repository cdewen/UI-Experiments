//
//  ActivityStatusPicker.swift
//  UI Experiments
//
//  Created by Carter Ewen on 4/24/26.
//

import SwiftUI

private struct ActivityOption: Identifiable, Hashable {
    let id: String
    let systemName: String
    let accentColor: Color
    let title: String
    let subtitle: String
}

private let activityOptions: [ActivityOption] = [
    ActivityOption(
        id: "active",
        systemName: "figure.run",
        accentColor: .green,
        title: "Active",
        subtitle: "Staying engaged and healthy"
    ),
    ActivityOption(
        id: "injured",
        systemName: "bandage.fill",
        accentColor: .red,
        title: "Injured",
        subtitle: "Recovering from an injury"
    ),
    ActivityOption(
        id: "sick",
        systemName: "bed.double.fill",
        accentColor: .yellow,
        title: "Sick",
        subtitle: "Resting from illness"
    ),
    ActivityOption(
        id: "break",
        systemName: "beach.umbrella.fill",
        accentColor: .purple,
        title: "On a Break",
        subtitle: "Taking time off from training"
    )
]

private struct GlowingCapsuleIcon: View {
    let option: ActivityOption
    let width: CGFloat
    let namespace: Namespace.ID
    let isSource: Bool
    var showsOuterGlow: Bool = true

    private var height: CGFloat { width * 0.625 }
    private var iconSize: CGFloat { width * 0.3 }
    private var matchedGeometryID: String { "icon-\(option.id)" }

    var body: some View {
        ZStack {
            Capsule()
                .fill(
                    .shadow(.inner(color: .white.opacity(0.5), radius: 2, x: 3, y: -3))
                    .shadow(.inner(color: .black.opacity(0.2), radius: 2, x: -3, y: 3))
                )
                .foregroundStyle(option.accentColor)

            Image(systemName: option.systemName)
                .foregroundStyle(.white)
                .font(.system(size: iconSize))
        }
        .matchedGeometryEffect(
            id: matchedGeometryID,
            in: namespace,
            properties: .frame,
            anchor: .center,
            isSource: isSource
        )
        .frame(width: width, height: height)
        .compositingGroup()
        .shadow(color: .black.opacity(0.3), radius: 1, x: 0, y: 2)
        .shadow(color: showsOuterGlow ? option.accentColor : .clear, radius: 4, x: 0, y: 0)
    }
}

private struct ActivityRow: View {
    let option: ActivityOption
    let namespace: Namespace.ID
    let isIconSource: Bool
    var isSelected: Bool = false

    private enum Layout {
        static let iconWidth: CGFloat = 50
        static let selectionOuterSize: CGFloat = 20
        static let selectionInnerSize: CGFloat = 10
    }

    var body: some View {
        HStack {
            GlowingCapsuleIcon(
                option: option,
                width: Layout.iconWidth,
                namespace: namespace,
                isSource: isIconSource,
                showsOuterGlow: false
            )

            VStack(alignment: .leading) {
                Text(option.title)
                    .font(.caption)
                    .foregroundStyle(.primary)
                    .fontWeight(.semibold)

                Text(option.subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .fontDesign(.rounded)

            Spacer()

            ZStack {
                Circle()
                    .strokeBorder(.secondary, lineWidth: 2)
                    .frame(
                        width: Layout.selectionOuterSize,
                        height: Layout.selectionOuterSize
                    )

                if isSelected {
                    Circle()
                        .fill(.black)
                        .frame(
                            width: Layout.selectionInnerSize,
                            height: Layout.selectionInnerSize
                        )
                }
            }
        }
        .padding()
        .background(
            Capsule()
                .foregroundStyle(.white)
                .shadow(radius: 8)
        )
    }
}

struct ActivityStatusPickerView: View {
    @State private var showsSheet = true

    var body: some View {
        Color.white
            .sheet(isPresented: $showsSheet) {
                SheetContentView()
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.hidden)
                    .presentationBackground(.white)
            }
    }
}

#Preview {
    ActivityStatusPickerView()
}

private struct FirstView: View {
    let options: [ActivityOption]
    let namespace: Namespace.ID
    let isSource: Bool

    private enum Layout {
        static let iconWidth: CGFloat = 80
        static let spacing: CGFloat = 16
    }

    var body: some View {
        Grid(horizontalSpacing: Layout.spacing, verticalSpacing: Layout.spacing) {
            GridRow {
                ForEach(options.prefix(2)) { option in
                    GlowingCapsuleIcon(
                        option: option,
                        width: Layout.iconWidth,
                        namespace: namespace,
                        isSource: isSource
                    )
                }
            }

            GridRow {
                ForEach(options.suffix(2)) { option in
                    GlowingCapsuleIcon(
                        option: option,
                        width: Layout.iconWidth,
                        namespace: namespace,
                        isSource: isSource
                    )
                }
            }
        }
    }
}

private struct SheetContentView: View {
    @Namespace private var iconTransition
    @State private var showSecond = false

    private enum Layout {
        static let spacing: CGFloat = 24
    }

    var body: some View {
        VStack(spacing: Layout.spacing) {
            ZStack {
                FirstView(
                    options: activityOptions,
                    namespace: iconTransition,
                    isSource: !showSecond
                )
                .opacity(showSecond ? 0 : 1)
                .allowsHitTesting(!showSecond)

                SecondView(
                    options: activityOptions,
                    namespace: iconTransition,
                    isIconSource: showSecond
                )
                .opacity(showSecond ? 1 : 0)
                .allowsHitTesting(showSecond)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            Button(showSecond ? "Back" : "Continue") {
                withAnimation {
                    showSecond.toggle()
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}

private struct SecondView: View {
    let options: [ActivityOption]
    let namespace: Namespace.ID
    let isIconSource: Bool

    @State private var selectedID: ActivityOption.ID

    init(
        options: [ActivityOption],
        namespace: Namespace.ID,
        isIconSource: Bool
    ) {
        self.options = options
        self.namespace = namespace
        self.isIconSource = isIconSource
        _selectedID = State(initialValue: options.first?.id ?? "")
    }

    var body: some View {
        VStack {
            ForEach(options) { option in
                Button { selectedID = option.id } label: {
                    ActivityRow(
                        option: option,
                        namespace: namespace,
                        isIconSource: isIconSource,
                        isSelected: selectedID == option.id
                    )
                }
            }
        }
        .buttonStyle(.plain)
    }
}
