import SwiftUI

/// A visual-only recreation of the attachment picker. It deliberately uses mock
/// media so the experiment has no privacy prompts or device dependencies.
struct MorphingAttachmentPickerView: View {
    fileprivate enum Phase: Equatable { case closed, items, panel(MenuPanel) }

    @State private var phase: Phase = .closed
    @State private var surfaceMounted = false
    @State private var renderedPanel: MenuPanel?
    @State private var selectedPhotos = Set<Int>()
    @State private var selectedFiles = Set<Int>()
    @State private var attachments: [ComposerAttachment] = []

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(uiColor: .systemBackground)
                .ignoresSafeArea()
                .overlay(alignment: .bottom) {
                    composer.padding(.horizontal, 30)
                }

            if phase != .closed {
                Color.primary.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture { close() }
            }

            if surfaceMounted {
                MorphingSurface(
                    phase: phase,
                    renderedPanel: renderedPanel,
                    bottomInset: 0,
                    selectedPhotos: $selectedPhotos,
                    selectedFiles: $selectedFiles,
                    open: openPanel,
                    back: showItems,
                    close: close,
                    add: addSelection
                )
                .transition(.identity)
            }
        }
    }

    private var composer: some View {
        let composerHeight: CGFloat = attachments.isEmpty ? 45 : 143
        return VStack(spacing: 0) {
            if !attachments.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(attachments) { attachment in
                            AttachmentChip(attachment: attachment) { remove(attachment) }
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 14)
                    .padding(.bottom, 12)
                }
                .frame(height: 98)
            }
            HStack(spacing: 12) {
                Button { showItems() } label: {
                    Image(systemName: "plus").font(.system(size: 21, weight: .medium))
                        .frame(width: 38, height: 38).foregroundStyle(.primary)
                        .opacity(phase == .closed ? 1 : 0)
                        .scaleEffect(phase == .closed ? 1 : 0.72)
                        .animation(.linear(duration: 0.28).delay(0.12), value: phase)
                }
                .buttonStyle(.plain)
                Text("Ask ChatGPT").font(.system(size: 16)).foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "mic").font(.system(size: 18)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12).frame(height: 45)
        }
        // This is the animating surface. Its own content is bottom-aligned so
        // the input row never moves when the attachment area opens or closes.
        .frame(height: composerHeight, alignment: .bottom)
        .background(GlassShape(cornerRadius: 28))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .animation(.spring(response: 0.2, dampingFraction: 0.72), value: attachments.count)
        // Keep the enclosing layout frame fixed. The parent ZStack therefore
        // never has to animate this view's vertical position.
        .frame(height: 143, alignment: .bottom)
    }

    private func showItems() {
        surfaceMounted = true
        phase = .items
    }
    private func openPanel(_ panel: MenuPanel) {
        // Identity updates immediately. MorphingSurface observes the state and
        // animates its own extension after this view has been rendered.
        renderedPanel = panel
        phase = .panel(panel)
    }
    private func close() {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.79)) { phase = .closed }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.46) {
            guard phase == .closed else { return }
            surfaceMounted = false
            renderedPanel = nil
            selectedPhotos.removeAll(); selectedFiles.removeAll()
        }
    }
    private func remove(_ attachment: ComposerAttachment) { withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { attachments.removeAll { $0.id == attachment.id } } }
    private func addSelection(_ panel: MenuPanel) {
        let new: [ComposerAttachment] = panel == .photos ? selectedPhotos.sorted().map { .photo($0) } : selectedFiles.sorted().map { .file($0) }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { attachments.append(contentsOf: new); phase = .closed }
        selectedPhotos.removeAll(); selectedFiles.removeAll()
    }
}

private enum MenuPanel: String { case camera, photos, files }
private struct MockPhoto: Identifiable { let id: Int; let colors: [Color] }
private struct MockFile: Identifiable { let id: Int; let name, size, symbol: String; let color: Color; let folder: Bool }
private enum ComposerAttachment: Identifiable, Equatable {
    case photo(Int), file(Int)
    var id: String { switch self { case .photo(let id): return "p\(id)"; case .file(let id): return "f\(id)" } }
}

private struct ItemMenu: View {
    let open: (MenuPanel) -> Void
    @State private var visible = false
    var body: some View {
        VStack(spacing: 0) {
            menuRow("Camera", "camera", 0) { open(.camera) }
            menuRow("Photos", "photo.on.rectangle", 1) { open(.photos) }
            menuRow("Files", "folder", 2) { open(.files) }
        }
        .padding(10)
        .onAppear { withAnimation(.easeOut(duration: 0.27)) { visible = true } }
    }
    private func menuRow(_ title: String, _ icon: String, _ index: Int, action: @escaping () -> Void) -> some View {
        Button(action: action) { HStack(spacing: 16) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).frame(width: 44, height: 44).background(.primary.opacity(0.08), in: Circle())
            Text(title).font(.system(size: 17, weight: .medium)); Spacer()
        }.foregroundStyle(.primary).frame(height: 58).opacity(visible ? 1 : 0).offset(y: visible ? 0 : 14).scaleEffect(visible ? 1 : 0.8)
        }.buttonStyle(.plain).animation(.easeOut(duration: 0.27).delay(Double(index) * 0.055), value: visible)
    }
}

/// This is intentionally one view for all three states.  Keeping the glass
/// surface mounted is what makes the menu feel like it becomes a panel rather
/// than presenting a new panel on top of it.
private struct MorphingSurface: View {
    let phase: MorphingAttachmentPickerView.Phase
    let renderedPanel: MenuPanel?
    let bottomInset: CGFloat
    @Binding var selectedPhotos: Set<Int>
    @Binding var selectedFiles: Set<Int>
    let open: (MenuPanel) -> Void
    let back: () -> Void; let close: () -> Void; let add: (MenuPanel) -> Void
    @State private var menuExpanded = false
    @State private var panelExtended = false
    @State private var surfaceVisible = false
    private var panel: MenuPanel? { if case .panel(let value) = phase { value } else { nil } }
    private var menuOpen: Bool { menuExpanded && phase != .closed }
    private var isExtended: Bool { panelExtended }
    var count: Int { panel == .photos ? selectedPhotos.count : selectedFiles.count }

    var body: some View {
        GeometryReader { proxy in
            let expandedWidth = proxy.size.width - 16
            let expandedHeight = min(560, proxy.size.height - bottomInset - 120)
            let width = isExtended ? expandedWidth : (menuOpen ? 262 : 38)
            let height = isExtended ? expandedHeight : (menuOpen ? 214 : 38)
            let radius = isExtended ? 35.0 : (menuOpen ? 30.0 : 19.0)

            ZStack(alignment: .bottomLeading) {
                GlassShape(cornerRadius: radius)
                // Both layers occupy the same surface. Their cross-fade happens
                // while its frame is springing to the new geometry.
                ItemMenu(open: open)
                    .padding(10)
                    .opacity(isExtended ? 0 : (menuOpen ? 1 : 0))
                    .scaleEffect(isExtended ? 0.97 : 1, anchor: .bottomLeading)
                    .allowsHitTesting(!isExtended && menuOpen)

                if let renderedPanel {
                    panelContent(renderedPanel)
                        .frame(width: width, height: height, alignment: .bottom)
                        .clipped()
                        .opacity(isExtended ? 1 : 0)
                        .allowsHitTesting(isExtended)
                }
            }
            .frame(width: width, height: height, alignment: .bottomLeading)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: .black.opacity(0.28), radius: 24, y: 10)
            // The surface is invisible at the actual 38pt trigger frame. This
            // lets the composer's plus be the visual source/landing target,
            // rather than exposing a separate glass circle on close.
            // At rest this puts the 54pt surface's center on the composer's
            // 45pt-row plus center: bottomInset + 22.5pt from the screen edge.
            // Composer inset 30 + its 8pt inner inset place its plus center at
            // x = 57. The collapsed 38pt surface shares this exact trigger
            // frame, while the open menu retains the reference's 54pt origin.
            // anchor, and grows upward/right from the trigger.
            .offset(x: isExtended ? 8 : (menuOpen ? 30 : 38))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .padding(.bottom, menuOpen ? bottomInset - 4.5 : bottomInset + 3.5)
            .animation(.spring(response: 0.3, dampingFraction: 0.84), value: isExtended)
            .animation(.spring(response: 0.26, dampingFraction: 0.79), value: menuOpen)
            .opacity(surfaceVisible ? 1 : 0)
        }
        .onAppear {
            if phase != .closed {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { surfaceVisible = true }
                withAnimation(.spring(response: 0.26, dampingFraction: 0.79)) { menuExpanded = true }
            }
        }
        .onChange(of: phase) { _, newPhase in
            withAnimation(.spring(response: 0.26, dampingFraction: 0.79)) {
                menuExpanded = newPhase != .closed
            }
        }
        .onChange(of: panel) { _, newPanel in
            withAnimation(.spring(response: 0.3, dampingFraction: 0.84)) {
                panelExtended = newPanel != nil
            }
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .closed {
                // Keep the glass present while it returns to the trigger, then
                // dissolve only in the final 160ms of the close motion.
                withAnimation(.easeOut(duration: 0.11).delay(0.12)) { surfaceVisible = false }
            } else {
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { surfaceVisible = true }
            }
        }
    }

    @ViewBuilder private func panelContent(_ panel: MenuPanel) -> some View {
        ZStack(alignment: .bottom) {
            Group {
                switch panel {
                case .camera: CameraPanel()
                case .photos: PhotosPanel(selected: $selectedPhotos)
                case .files: FilesPanel(selected: $selectedFiles)
                }
            }
            HStack {
                Button(action: back) {
                    Image(systemName: "chevron.left").frame(width: 46, height: 46).background(GlassShape(cornerRadius: 23))
                }.buttonStyle(.plain)
                Spacer()
                if panel != .camera {
                    Button { add(panel) } label: {
                        Text(count == 0 ? "Select" : "Add \(count) \(count == 1 ? (panel == .photos ? "photo" : "file") : (panel == .photos ? "photos" : "files"))")
                            .fontWeight(.semibold).padding(.horizontal, 16).frame(height: 46)
                            .background(count == 0 ? Color.secondary.opacity(0.12) : Color.accentColor, in: Capsule())
                    }
                    .disabled(count == 0).foregroundStyle(count == 0 ? Color.secondary : Color.white)
                }
            }
            .frame(height: 78)
            .padding(.horizontal, 17)
            .foregroundStyle(.primary)
        }
    }
}

/// A static rear-camera preview that occupies the same full surface as Expo's
/// permission-granted `CameraView`, without starting a device camera session.
private struct CameraPanel: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                Image("CameraPreview")
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
                Button(action: {}) {
                    Circle()
                        .fill(.white)
                        .frame(width: 54, height: 54)
                        .padding(4)
                        .background(Circle().stroke(.white, lineWidth: 3))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Shutter")
                .padding(.bottom, 12)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct PhotosPanel: View {
    @Binding var selected: Set<Int>
    private let palettes: [[Color]] = [
        [.orange, .pink], [.blue, .mint], [.purple, .indigo], [.yellow, .orange],
        [.teal, .cyan], [.red, .brown], [.mint, .green], [.gray, .black],
        [.pink, .purple], [.cyan, .blue], [.brown, .orange], [.indigo, .mint]
    ]
    private var photos: [MockPhoto] {
        (0..<72).map { MockPhoto(id: $0, colors: palettes[$0 % palettes.count]) }
    }
    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0.3), count: 3), spacing: 0.3) {
                ForEach(photos) { photo in
                    Button { toggle(photo.id) } label: {
                        ZStack(alignment: .topTrailing) {
                            // Offline stand-ins preserve Expo's edge-to-edge image grid.
                            LinearGradient(colors: photo.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                                .overlay(Circle().fill(.white.opacity(0.18)).frame(width: 55).offset(x: -18, y: 15))
                            if let index = selected.sorted().firstIndex(of: photo.id) {
                                Text("\(index + 1)").font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(minWidth: 24, minHeight: 24).padding(.horizontal, 0)
                                    .background(Color.accentColor, in: Capsule())
                                    .overlay(Capsule().stroke(.white, lineWidth: 2)).padding(8)
                            }
                        }
                        .aspectRatio(1, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: selected.contains(photo.id) ? 12 : 0))
                        .scaleEffect(selected.contains(photo.id) ? 0.86 : 1)
                        .animation(.easeInOut(duration: 0.19), value: selected.contains(photo.id))
                    }.buttonStyle(.plain)
                }
            }
            .padding(.bottom, 78)
        }
    }
    private func toggle(_ id: Int) { if selected.contains(id) { selected.remove(id) } else { selected.insert(id) } }
}

private struct FilesPanel: View {
    @Binding var selected: Set<Int>

    private let files: [MockFile] = [
        .init(
            id: 0,
            name: "SKSL",
            size: "12 items",
            symbol: "folder.fill",
            color: .blue,
            folder: true
        ),
        .init(
            id: 1,
            name: "Q3 Report.pdf",
            size: "2.4 MB",
            symbol: "doc.richtext",
            color: .red,
            folder: false
        ),
        .init(
            id: 2,
            name: "Pitch Deck.key",
            size: "8.1 MB",
            symbol: "rectangle.on.rectangle",
            color: .orange,
            folder: false
        ),
        .init(
            id: 3,
            name: "assets.zip",
            size: "16.3 MB",
            symbol: "archivebox",
            color: .yellow,
            folder: false
        ),
        .init(
            id: 4,
            name: "README.md",
            size: "4 KB",
            symbol: "text.document",
            color: .gray,
            folder: false
        )
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass")
                    Text("Search")
                }
                .font(.system(size: 16))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 13)
                .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                .background(
                    .primary.opacity(0.07),
                    in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                )
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Search files")

                Text("Recent")
                    .font(.headline)

                LazyVGrid(
                    columns: Array(
                        repeating: GridItem(.flexible(), spacing: 9),
                        count: 3
                    ),
                    spacing: 9
                ) {
                    ForEach(files) { file in
                        fileCard(file)
                    }
                }
            }
            .padding(14)
            .padding(.bottom, 70)
        }
    }

    private func fileCard(_ file: MockFile) -> some View {
        Button {
            if selected.contains(file.id) {
                selected.remove(file.id)
            } else {
                selected.insert(file.id)
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 7) {
                    Image(systemName: file.symbol)
                        .font(.system(size: 28))
                        .foregroundStyle(file.color)
                        .frame(height: 35)

                    Text(file.name)
                        .font(.caption.weight(.medium))
                        .lineLimit(1)

                    Text(file.size)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)

                if selected.contains(file.id) {
                    Image(systemName: "checkmark")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(Color.accentColor, in: Circle())
                        .padding(5)
                }
            }
            .frame(height: 105)
            .background(
                .primary.opacity(0.06),
                in: RoundedRectangle(cornerRadius: 18)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .stroke(
                        selected.contains(file.id) ? Color.accentColor : .clear,
                        lineWidth: 2
                    )
            }
        }
        .buttonStyle(.plain)
    }
}

private struct AttachmentChip: View {
    let attachment: ComposerAttachment
    let remove: () -> Void

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Group {
                switch attachment {
                case .photo(let id):
                    LinearGradient(
                        colors: id.isMultiple(of: 2)
                            ? [.orange, .pink]
                            : [.blue, .purple],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                case .file(let id):
                    VStack(spacing: 5) {
                        Image(
                            systemName: [
                                "folder.fill",
                                "doc.richtext",
                                "rectangle.on.rectangle",
                                "archivebox",
                                "text.document"
                            ][id]
                        )
                        .font(.title3)
                        .foregroundStyle(.blue)

                        Text(
                            [
                                "SKSL",
                                "Q3 Report",
                                "Pitch Deck",
                                "assets.zip",
                                "README"
                            ][id]
                        )
                        .font(.caption2)
                        .lineLimit(1)
                    }
                }
            }
            .frame(width: 72, height: 72)
            .background(
                .primary.opacity(0.08),
                in: RoundedRectangle(cornerRadius: 14)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            Button(action: remove) {
                Image(systemName: "xmark")
                    .font(.caption2.bold())
                    .frame(width: 22, height: 22)
                    .background(
                        Color(uiColor: .systemBackground).opacity(0.82),
                        in: Circle()
                    )
            }
            .offset(x: 7, y: -7)
        }
        .foregroundStyle(.primary)
    }
}

private struct GlassShape: View {
    let cornerRadius: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(.primary.opacity(0.12), lineWidth: 0.7)
            }
            .background(
                Color(uiColor: .systemBackground).opacity(0.82),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
    }
}
