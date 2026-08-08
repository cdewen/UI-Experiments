//
//  ContentView.swift
//  bevel components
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
        accentColor: Color(red: 0.02, green: 0.76, blue: 0.59),
        title: "Active",
        subtitle: "Staying engaged and healthy"
    ),
    ActivityOption(
        id: "injured",
        systemName: "bandage.fill",
        accentColor: Color(red: 1.0, green: 0.38, blue: 0.35),
        title: "Injured",
        subtitle: "Recovering from an injury"
    ),
    ActivityOption(
        id: "sick",
        systemName: "bed.double.fill",
        accentColor: Color(red: 1.0, green: 0.72, blue: 0.0),
        title: "Sick",
        subtitle: "Resting from illness"
    ),
    ActivityOption(
        id: "break",
        systemName: "beach.umbrella.fill",
        accentColor: Color(red: 0.35, green: 0.56, blue: 0.96),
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
        .shadow(
            color: showsOuterGlow ? option.accentColor.opacity(0.48) : .clear,
            radius: 12,
            x: 0,
            y: 0
        )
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
                    .foregroundStyle(.black)
                    .fontWeight(.semibold)

                Text(option.subtitle)
                    .font(.caption2)
                    .foregroundStyle(.gray)
            }
            .fontDesign(.rounded)

            Spacer()

            ZStack {
                Circle()
                    .strokeBorder(.black, lineWidth: 2)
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

struct ModalView: View {
    @State private var showsSheet = true

    var body: some View {
        Color.white
            .ignoresSafeArea()
            .sheet(isPresented: $showsSheet) {
                SheetContentView()
                    .presentationDetents([.fraction(0.6)])
                    .presentationDragIndicator(.hidden)
                    .presentationBackground(.white)
                    .presentationCornerRadius(44)
            }
    }
}

#Preview {
    ModalView()
}

private struct FirstView: View {
    let options: [ActivityOption]
    let namespace: Namespace.ID
    let isSource: Bool

    private enum Layout {
        static let iconWidth: CGFloat = 80
        static let spacing: CGFloat = 16
        static let copySpacing: CGFloat = 10
    }

    var body: some View {
        VStack(spacing: 0) {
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

            Text("Activity Status")
                .font(.system(.title2, design: .rounded, weight: .semibold))
                .foregroundStyle(.black)
                .padding(.top, 38)

            Text("Set your Activity status to Active, Sick, Injured, or\nOn a Break. Bevel will adjust recommendations to\nmatch how you feel.")
                .font(.system(size: 16, weight: .regular, design: .rounded))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Layout.copySpacing)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct SheetContentView: View {
    @Environment(\.dismiss) private var dismiss
    @Namespace private var iconTransition
    @State private var showSecond = false

    private enum Layout {
        static let horizontalPadding: CGFloat = 20
        static let headerHeight: CGFloat = 52
        static let buttonHeight: CGFloat = 54
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Activity Status")
                    .font(.system(.headline, design: .rounded, weight: .semibold))
                    .foregroundStyle(.black)

                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 24, weight: .regular))
                            .foregroundStyle(.black)
                            .frame(
                                width: Layout.headerHeight,
                                height: Layout.headerHeight
                            )
                    }
                    .glassEffect()

                    Spacer()
                }
            }
            .frame(height: Layout.headerHeight)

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
            .padding(.top, 28)

            Button(showSecond ? "Back" : "Continue") {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
                    showSecond.toggle()
                }
            }
            .font(.system(.title3, design: .rounded, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: Layout.buttonHeight)
            .background(.black.opacity(0.88), in: Capsule())
            .buttonStyle(.plain)
            .padding(.top, 18)
        }
        .padding(.horizontal, Layout.horizontalPadding)
        .padding(.top, 12)
        .padding(.bottom, 16)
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
