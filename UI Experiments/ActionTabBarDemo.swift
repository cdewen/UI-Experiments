import SwiftUI
import UIKit

struct ActionTabBarDemo: View {
    @State private var isShowingActions = false
    @State private var tabBarTopInset: CGFloat = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            EmptyTabsController(
                isShowingActions: $isShowingActions,
                tabBarTopInset: $tabBarTopInset
            )

            if isShowingActions {
                ActionPalette(isPresented: $isShowingActions)
                    .padding(.horizontal, 20)
                    .padding(.bottom, tabBarTopInset + 10)
                    .transition(
                        .opacity.combined(
                            with: .scale(scale: 1.05, anchor: .bottom)
                        )
                    )
            }

        }
        .fontDesign(.rounded)
        .ignoresSafeArea()
    }
}

private struct EmptyTabsController: UIViewControllerRepresentable {
    @Binding var isShowingActions: Bool
    @Binding var tabBarTopInset: CGFloat

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> EmptyTabBarController {
        let controller = EmptyTabBarController(coordinator: context.coordinator)
        context.coordinator.controller = controller
        return controller
    }

    func updateUIViewController(_ controller: EmptyTabBarController, context: Context) {
        context.coordinator.parent = self
        controller.animatePlusIcon(rotated: isShowingActions)
    }

    @MainActor
    final class Coordinator: NSObject, UITabBarControllerDelegate {
        var parent: EmptyTabsController
        weak var controller: EmptyTabBarController?

        init(parent: EmptyTabsController) {
            self.parent = parent
        }

        func tabBarController(
            _ tabBarController: UITabBarController,
            shouldSelect viewController: UIViewController
        ) -> Bool {
            guard viewController.tabBarItem.tag == EmptyTabBarController.actionTabTag else {
                return true
            }

            withAnimation(.snappy(duration: 0.3, extraBounce: 0)) {
                parent.isShowingActions.toggle()
            }
            return false
        }

        func updateTabBarTopInset(_ inset: CGFloat) {
            guard parent.tabBarTopInset != inset else { return }
            parent.tabBarTopInset = inset
        }
    }
}

private final class EmptyTabBarController: UITabBarController {
    static let actionTabTag = 999
    private weak var actionCoordinator: EmptyTabsController.Coordinator?
    private var lastDispatchedInset: CGFloat = -1

    init(coordinator: EmptyTabsController.Coordinator) {
        actionCoordinator = coordinator
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        delegate = actionCoordinator
        tabBar.tintColor = .label
        tabBarMinimizeBehavior = .onScrollDown
        configureTabs()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateTabBarTopInset()
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        updateTabBarTopInset()
    }

    private func configureTabs() {
        let tabs = [
            ("Home", "house.fill"),
            ("Journal", "text.book.closed.fill"),
            ("Fitness", "figure.run"),
            ("Biology", "heart.fill")
        ]

        var controllers = tabs.map { title, icon in
            let controller = UIHostingController(rootView: EmptyView())
            controller.tabBarItem = UITabBarItem(
                title: title,
                image: UIImage(systemName: icon),
                selectedImage: nil
            )
            return controller as UIViewController
        }

        let actionController = UIViewController()
        actionController.tabBarItem = UITabBarItem(
            tabBarSystemItem: .search,
            tag: Self.actionTabTag
        )
        actionController.tabBarItem.image = UIImage(systemName: "plus")
        actionController.tabBarItem.selectedImage = UIImage(systemName: "plus")
        controllers.append(actionController)
        viewControllers = controllers
    }

    private func updateTabBarTopInset() {
        let inset = view.bounds.height - tabBar.frame.minY
        guard inset != lastDispatchedInset else { return }
        lastDispatchedInset = inset
        DispatchQueue.main.async { [weak self] in
            self?.actionCoordinator?.updateTabBarTopInset(inset)
        }
    }

    private func plusTabButton() -> UIView? {
        tabBar.layoutIfNeeded()
        return tabBar.subviews
            .filter { $0.isUserInteractionEnabled && !($0 is UIImageView) }
            .sorted { $0.frame.minX < $1.frame.minX }
            .last
    }

    func animatePlusIcon(rotated: Bool) {
        guard let button = plusTabButton() else { return }
        UIView.animate(
            withDuration: 0.3,
            delay: 0,
            usingSpringWithDamping: 0.7,
            initialSpringVelocity: 0.5
        ) {
            button.transform = CGAffineTransform(rotationAngle: rotated ? .pi / 4 : 0)
        }
    }
}

private struct ActionPalette: View {
    static let coordinateSpaceName = "ACTION_PALETTE"

    private enum Mode: Equatable {
        case idle
        case enteringEdit(EditState)
        case arranging(EditState, pickerOpen: Bool)

        var showsEditingUI: Bool {
            switch self {
            case .idle: false
            case .enteringEdit, .arranging: true
            }
        }

        var canReorder: Bool {
            if case .arranging = self { return true }
            return false
        }

        var isPickerOpen: Bool {
            if case .arranging(_, true) = self { return true }
            return false
        }

        var editState: EditState? {
            switch self {
            case .idle: nil
            case .enteringEdit(let state), .arranging(let state, _): state
            }
        }
    }

    private struct EditState: Equatable {
        var selected: [DemoActionID]
        var available: [DemoActionID]
    }

    private struct DragSession: Equatable {
        let itemID: DemoActionID
        let startRect: CGRect
        let slotFrames: [CGRect]
        var offset: CGSize
        var isLanding = false
        var lastDestinationIndex: Int
    }

    @Binding var isPresented: Bool
    @State private var savedActions = DemoActionID.defaultGrid
    @State private var mode: Mode = .idle
    @State private var drag: DragSession?
    @State private var cellFrames: [DemoActionID: CGRect] = [:]

    private let maxItems = 9
    private let columns = 3
    private let resizeAnimation: Animation = .spring(duration: 0.4, bounce: 0.25)

    var body: some View {
        VStack(spacing: 20) {
            if mode.showsEditingUI {
                editingHeader
            }

            grid

            if case .arranging(let state, true) = mode {
                Divider()
                    .opacity(0.5)
                actionPicker(state)
            }
        }
        .overlay(alignment: .topLeading) {
            if let drag {
                PaletteActionButton(
                    action: drag.itemID.action,
                    isEditing: mode.showsEditingUI,
                    badgeAlignment: .topLeading
                ) {
                    CircleBadge(
                        symbol: "minus",
                        foreground: .actionInkSecondary,
                        background: .actionSurface
                    )
                }
                .allowsHitTesting(false)
                .frame(width: drag.startRect.width, height: drag.startRect.height)
                .scaleEffect(drag.isLanding ? 1 : 1.06)
                .offset(x: drag.startRect.minX, y: drag.startRect.minY)
                .offset(drag.offset)
            }
        }
        .coordinateSpace(.named(Self.coordinateSpaceName))
        .padding(.horizontal, 15)
        .padding(.top, mode.showsEditingUI ? 15 : 20)
        .padding(.bottom, mode.isPickerOpen ? 15 : 20)
        .glassEffect(
            .regular.tint(Color.actionSurface.opacity(0.66)).interactive(),
            in: RoundedRectangle(cornerRadius: 25, style: .continuous)
        )
        .onChange(of: isPresented) { _, isShowing in
            if !isShowing { mode = .idle }
        }
    }

    private var editingHeader: some View {
        HStack {
            Button(mode.isPickerOpen ? "Cancel" : "Add") {
                withAnimation(resizeAnimation) {
                    if mode.isPickerOpen {
                        mode = .idle
                    } else if case .arranging(let state, _) = mode {
                        mode = .arranging(state, pickerOpen: true)
                    }
                }
            }
            .buttonStyle(PaletteHeaderButtonStyle(isPrimary: false))

            Spacer()

            Button("Save") {
                withAnimation(resizeAnimation) {
                    if case .arranging(let state, _) = mode {
                        savedActions = state.selected
                    }
                    mode = .idle
                }
            }
            .buttonStyle(PaletteHeaderButtonStyle(isPrimary: true))
            .disabled(mode.editState?.selected.isEmpty ?? true)
            .opacity((mode.editState?.selected.isEmpty ?? true) ? 0.4 : 1)
        }
        .transition(.opacity)
    }

    private func actionPicker(_ state: EditState) -> some View {
        let spots = maxItems - state.selected.count

        return VStack(spacing: 15) {
            HStack {
                Text("Add Actions")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.actionInkPrimary)
                Spacer()
                Text("\(spots) spot\(spots == 1 ? "" : "s") left")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.actionInkTertiary)
                    .monospacedDigit()
            }

            if !state.available.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        ForEach(state.available, id: \.self) { actionID in
                            let isDisabled = spots == 0
                            PaletteActionButton(
                                action: actionID.action,
                                isEditing: true,
                                badgeAlignment: .topTrailing
                            ) {
                                if !isDisabled {
                                    Button {
                                        withAnimation(.snappy(duration: 0.3)) {
                                            mutateEditState { draft in
                                                guard let index = draft.available.firstIndex(of: actionID) else { return }
                                                draft.selected.append(draft.available.remove(at: index))
                                            }
                                        }
                                    } label: {
                                        CircleBadge(
                                            symbol: "plus",
                                            foreground: .actionSurface,
                                            background: .actionInkPrimary
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .opacity(isDisabled ? 0.5 : 1)
                        }
                    }
                }
                .scrollClipDisabled()
                .contentMargins(.horizontal, 15, for: .scrollContent)
                .padding(.horizontal, -15)
            }
        }
        .transition(.opacity)
    }

    @ViewBuilder
    private var grid: some View {
        let actions = mode.editState?.selected ?? savedActions
        if actions.isEmpty {
            VStack(spacing: 4) {
                Text("No actions yet")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                Text("Add your go-to actions for quicker access.")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.actionInkSecondary)
            }
            .padding(.vertical, 18)
        } else {
            let count = min(max(actions.count, 1), columns)
            let gridColumns = (0..<count).map { index in
                GridItem(
                    .flexible(),
                    alignment: count < 3 ? .top : (index == 0 ? .topLeading : (index == count - 1 ? .topTrailing : .top))
                )
            }

            LazyVGrid(columns: gridColumns, spacing: 20) {
                ForEach(actions, id: \.self) { actionID in
                    actionCell(actionID)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                }
            }
        }
    }

    private func actionCell(_ actionID: DemoActionID) -> some View {
        PaletteActionButton(
            action: actionID.action,
            isEditing: mode.showsEditingUI,
            badgeAlignment: .topLeading
        ) {
            if mode.showsEditingUI {
                Button {
                    withAnimation(.snappy(duration: 0.3)) {
                        mutateEditState { draft in
                            draft.selected.removeAll { $0 == actionID }
                            draft.available.insert(actionID, at: 0)
                        }
                    }
                    cellFrames[actionID] = nil
                } label: {
                    CircleBadge(
                        symbol: "minus",
                        foreground: .actionInkSecondary,
                        background: .actionSurface
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.snappy(duration: 0.3), value: mode.showsEditingUI)
        .opacity(drag?.itemID == actionID ? 0 : 1)
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .named(Self.coordinateSpaceName))
        } action: { frame in
            cellFrames[actionID] = frame
        }
        .gesture(
            PaletteDragGesture(
                isEditing: mode.showsEditingUI,
                onChanged: { _, offset in
                    beginEditingIfNeeded()
                    guard mode.canReorder,
                          case .arranging(let state, _) = mode
                    else { return }

                    if drag == nil, let startRect = cellFrames[actionID] {
                        let slotFrames = state.selected.compactMap { cellFrames[$0] }
                        guard slotFrames.count == state.selected.count,
                              let startIndex = state.selected.firstIndex(of: actionID)
                        else { return }

                        drag = DragSession(
                            itemID: actionID,
                            startRect: startRect,
                            slotFrames: slotFrames,
                            offset: offset,
                            lastDestinationIndex: startIndex
                        )
                    } else {
                        drag?.offset = offset
                    }
                    reorder(using: offset)
                },
                onEnded: finishDrag
            )
        )
    }

    private func beginEditingIfNeeded() {
        guard mode == .idle else { return }
        let state = EditState(
            selected: savedActions,
            available: DemoActionID.allCases.filter { !savedActions.contains($0) }
        )
        withAnimation(resizeAnimation, completionCriteria: .logicallyComplete) {
            mode = .enteringEdit(state)
        } completion: {
            if case .enteringEdit(let state) = mode {
                mode = .arranging(state, pickerOpen: false)
            }
        }
    }

    private func mutateEditState(_ mutation: (inout EditState) -> Void) {
        switch mode {
        case .idle:
            break
        case .enteringEdit(var state):
            mutation(&state)
            mode = .enteringEdit(state)
        case .arranging(var state, let pickerOpen):
            mutation(&state)
            mode = .arranging(state, pickerOpen: pickerOpen)
        }
    }

    private func reorder(using offset: CGSize) {
        guard case .arranging(var state, let pickerOpen) = mode,
              let currentDrag = drag,
              let draggedID = drag?.itemID,
              let sourceIndex = state.selected.firstIndex(of: draggedID)
        else { return }

        let draggedCenter = CGPoint(
            x: currentDrag.startRect.midX + offset.width,
            y: currentDrag.startRect.midY + offset.height
        )

        guard let destinationIndex = currentDrag.slotFrames.firstIndex(where: { $0.contains(draggedCenter) }),
              destinationIndex != currentDrag.lastDestinationIndex,
              destinationIndex != sourceIndex
        else { return }

        drag?.lastDestinationIndex = destinationIndex
        state.selected.move(
            fromOffsets: IndexSet(integer: sourceIndex),
            toOffset: destinationIndex > sourceIndex ? destinationIndex + 1 : destinationIndex
        )
        withAnimation(.smooth(duration: 0.18)) {
            mode = .arranging(state, pickerOpen: pickerOpen)
        }
    }

    private func finishDrag() {
        guard let current = drag,
              let finalRect = cellFrames[current.itemID]
        else {
            drag = nil
            return
        }

        let target = CGSize(
            width: finalRect.minX - current.startRect.minX,
            height: finalRect.minY - current.startRect.minY
        )
        withAnimation(.snappy(duration: 0.25), completionCriteria: .logicallyComplete) {
            drag?.offset = target
            drag?.isLanding = true
        } completion: {
            drag = nil
        }
    }
}

private struct PaletteActionButton<Badge: View>: View {
    let action: DemoAction
    let isEditing: Bool
    let badgeAlignment: Alignment
    @ViewBuilder var badge: Badge

    private let circleSize: CGFloat = 58

    var body: some View {
        VStack(spacing: 6) {
            Group {
                switch action.icon {
                case .asset(let name):
                    Image(name)
                        .resizable()
                        .scaledToFit()
                        .shadow(color: .primary.opacity(0.18), radius: 8, y: 2)
                        .background {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [.pink, .purple.opacity(0.7), .cyan, .yellow],
                                        startPoint: .bottomLeading,
                                        endPoint: .topTrailing
                                    )
                                )
                                .frame(width: circleSize, height: circleSize)
                                .blur(radius: 20)
                                .opacity(0.42)
                        }
                case .system(let name):
                    Image(systemName: name)
                        .font(.system(size: 24, weight: .medium))
                        .frame(width: circleSize, height: circleSize)
                        .glassEffect(.regular.tint(Color.actionSurface.opacity(0.6)))
                        .shadow(color: .primary.opacity(0.1), radius: 8, y: 2)
                }
            }
            .frame(width: circleSize, height: circleSize)
            .overlay {
                Circle()
                    .strokeBorder(Color.actionInkPrimary.opacity(0.2), lineWidth: 3)
                    .opacity(isEditing ? 1 : 0)
            }
            .overlay(alignment: badgeAlignment) {
                badge
            }

            Text(action.label)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.actionInkSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(width: 80)
        .contentShape(Rectangle())
    }
}

private struct CircleBadge: View {
    let symbol: String
    let foreground: Color
    let background: Color

    var body: some View {
        Circle()
            .fill(background)
            .frame(width: 22, height: 22)
            .shadow(color: .primary.opacity(0.09), radius: 6, y: 2)
            .overlay {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(foreground)
            }
    }
}

private struct PaletteHeaderButtonStyle: ButtonStyle {
    let isPrimary: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(isPrimary ? Color.actionSurface : Color.actionInkPrimary)
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .background(isPrimary ? Color.actionInkPrimary : Color.actionInkPrimary.opacity(0.04))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .opacity(configuration.isPressed ? 0.65 : 1)
    }
}

private struct PaletteDragGesture: UIGestureRecognizerRepresentable {
    let isEditing: Bool
    let onChanged: (_ location: CGPoint, _ offset: CGSize) -> Void
    let onEnded: () -> Void
    @State private var startLocation: CGPoint?

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = isEditing ? 0.1 : 0.2
        recognizer.allowableMovement = .greatestFiniteMagnitude
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        recognizer.minimumPressDuration = isEditing ? 0.1 : 0.2
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let location = recognizer.location(in: recognizer.view)

        switch recognizer.state {
        case .began, .changed:
            if startLocation == nil { startLocation = location }
            guard let startLocation else { return }
            let offset = CGSize(width: location.x - startLocation.x, height: location.y - startLocation.y)
            let converted = context.converter.convert(
                globalPoint: location,
                to: .named(ActionPalette.coordinateSpaceName)
            )
            onChanged(converted, offset)
        default:
            startLocation = nil
            onEnded()
        }
    }
}

private enum DemoActionID: String, CaseIterable {
    case describeFood, addHydration, generateTemplates, captureFood
    case askBevel, logActivity, importFood, scanFood, searchFood
    case viewTemplates, logNap, addCaffeine

    static let defaultGrid: [Self] = [
        .describeFood, .addHydration, .generateTemplates,
        .captureFood, .askBevel, .logActivity,
        .importFood, .scanFood, .searchFood
    ]

    var action: DemoAction {
        switch self {
        case .describeFood: DemoAction(icon: .system("character.cursor.ibeam"), label: "Log Food")
        case .addHydration: DemoAction(icon: .system("drop.fill"), label: "Hydration")
        case .generateTemplates: DemoAction(icon: .system("sparkles"), label: "New Template")
        case .captureFood: DemoAction(icon: .system("camera.fill"), label: "Capture Food")
        case .askBevel: DemoAction(icon: .asset("bubble"), label: "Ask Bevel")
        case .logActivity: DemoAction(icon: .system("figure.run"), label: "Log Activity")
        case .importFood: DemoAction(icon: .system("photo.badge.plus"), label: "Import Food")
        case .scanFood: DemoAction(icon: .system("barcode.viewfinder"), label: "Scan Food")
        case .searchFood: DemoAction(icon: .system("magnifyingglass"), label: "Search Food")
        case .viewTemplates: DemoAction(icon: .system("dumbbell.fill"), label: "View Templates")
        case .logNap: DemoAction(icon: .system("moon.fill"), label: "Log Nap")
        case .addCaffeine: DemoAction(icon: .system("cup.and.saucer.fill"), label: "Add Caffeine")
        }
    }
}

private struct DemoAction: Equatable {
    let icon: DemoActionIcon
    let label: String
}

private enum DemoActionIcon: Equatable {
    case system(String)
    case asset(String)
}

private extension Color {
    static let actionInkPrimary = Color.primary
    static let actionInkSecondary = Color.primary.opacity(0.7)
    static let actionInkTertiary = Color.primary.opacity(0.5)
    static let actionSurface = Color(uiColor: .systemBackground)
}

#Preview {
    ActionTabBarDemo()
}
