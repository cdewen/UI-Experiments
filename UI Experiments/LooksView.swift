//
//  LooksView.swift
//  UI Experiments
//
//  Created by Carter Ewen on 6/2/25.
//

import SwiftUI

private struct PhotoSelection: Identifiable {
    let id: Int
}

struct LooksView: View {
    @State private var scale: CGFloat = 2               // 2–6 columns
    @State private var gestureStartScale: CGFloat = 2
    @State private var selectedPhoto: PhotoSelection?
    @GestureState private var isPinching = false
    @Environment(\.dismiss) private var dismiss

    private let sensitivity: CGFloat = 2.2

    private func clamp(_ value: CGFloat) -> CGFloat {
        min(max(value, 2), 6)
    }

    private var magnify: some Gesture {
        MagnificationGesture()
            .updating($isPinching) { _, state, _ in
                state = true
            }
            .onChanged { value in
                let delta = -CGFloat(log2(Double(value)))
                scale = clamp(gestureStartScale + delta * sensitivity)
            }
            .onEnded { _ in
                gestureStartScale = scale
            }
    }
    
    private let allImages = (1...13).map { "img\($0)" }


    var body: some View {
        let columns = Array(repeating: GridItem(.flexible()), count: Int(scale))
            ScrollView(showsIndicators: false) {
                LazyVGrid(columns: columns) {
                    ForEach(allImages.indices, id: \.self) { index in
                        Image(allImages[index])
                            .resizable()
                            .scaledToFill()
                            .aspectRatio(1/3, contentMode: .fit)
                            .clipped()
                            .onTapGesture {
                                selectedPhoto = PhotoSelection(id: index)
                            }
                    }
                }
                .padding(.horizontal)
            }
            .scrollDisabled(isPinching)
            .highPriorityGesture(magnify)
            .fullScreenCover(item: $selectedPhoto) { selection in
                PhotoSheet(startIndex: selection.id, images: allImages)
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    HStack() {
                        Text("Looks")
                            .padding(.vertical)
                            .padding(.leading)
                            

                        Button("Items") {
                            dismiss()
                        }
                            .foregroundStyle(.gray)
                            .padding()
                            .buttonStyle(.plain)
                    }
                    .fixedSize(horizontal: true, vertical: true)
                    .font(.subheadline)
                    .fontDesign(.serif)
                }
            }
            .navigationBarBackButtonHidden(true)
    }
}

struct PhotoSheet: View {
    let images: [String]
    @State private var index: Int                       // paging state
    @Environment(\.dismiss) private var dismiss
    @GestureState private var dragOffset = CGSize.zero

    // example per-photo captions; replace with your own array / lookup
    private let captions = [
        "Prada Cotton Shirt, Edward Cummings Circle Window Jeans in Indigo Blue Wash",
        "Balenciaga B-Logo Denim Jacket, Made up designer pants",
        "Bottega Veneta Intrecciato Pouch, Sick ass pants"
    ]

    init(startIndex: Int, images: [String]) {
        _index = State(initialValue: startIndex)
        self.images = images
    }

    var body: some View {
        NavigationStack {
            VStack {
                GeometryReader { geo in
                    TabView(selection: $index) {
                        ForEach(images.indices, id: \.self) { i in
                            Image(images[i])
                                .resizable()
                                .scaledToFit()
                                .tag(i)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 0, coordinateSpace: .local)
                            .onEnded { value in
                                if abs(value.translation.width) < 10 &&
                                    abs(value.translation.height) < 10 {
                                    let half = geo.size.width / 2
                                    if value.location.x < half {
                                        if index > 0 {
                                            index -= 1
                                        }
                                    } else if index < images.count - 1 {
                                        index += 1
                                    }
                                }
                            }
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                HStack(alignment: .top, spacing: 16) {
                    Text("\(index + 1) / \(images.count)")

                    Text(captions[safe: index % captions.count] ?? "")
                        .lineLimit(2, reservesSpace: true)

                    Spacer()
                }
                .environment(\._lineHeightMultiple, 0.8)
                .fontDesign(.serif)
                .font(.footnote)
                .padding(.horizontal)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(.black)
                    }
                }
            }
        }
        .gesture(
            DragGesture()
                .updating($dragOffset) { value, state, _ in
                    if value.translation.height > 0 {
                        state = value.translation
                    }
                }
                .onEnded { value in
                    if value.translation.height > 150 {
                        dismiss()
                    }
                }
        )
        .animation(.spring(), value: dragOffset)
    }
}

// MARK: – Safe subscript to avoid out-of-range
private extension Array {
    subscript(safe idx: Int) -> Element? {
        indices.contains(idx) ? self[idx] : nil
    }
}

#Preview {
    NavigationStack {
        LooksView()
    }
}

#Preview("Photo Sheet") {
    PhotoSheet(startIndex: 0, images: ["img1", "img2", "img3"])
}
