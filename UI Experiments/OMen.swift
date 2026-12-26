import SwiftUI

struct CardView: View {
      var rank: Int
      var isComplete = false
      var size: CGFloat = 35

      var transition =
          AnyTransition.asymmetric(insertion: .move(edge: .top), removal: .move(edge: .bottom)).combined(with: .opacity)
      var color : some View {
          isComplete ? Color.green : Color.white
      }

      var body: some View {
          color
              .frame(width: size, height: size)
              .cornerRadius(8)
              .overlay(
                  Text("\(rank)")
                      .font(.system(size: 24, weight: .bold, design: .rounded))
                      .foregroundColor(.black)
                      .transition(transition)
                      .id(rank)
                      .animation(.spring(), value: rank)
              )
      }
  }

struct CardView_Previews: PreviewProvider {
    struct Preview: View {
        @State var rank = 1

        var body: some View {
            CardView(rank: rank)
                .onTapGesture {
                    rank = Int.random(in: 1 ..< 10)
                }
        }
    }

    static var previews: some View {
        Preview()
            .preferredColorScheme(.dark)
    }
}

struct RingBuffer<Element> {
    var items: [Element]
    var currentIndex: Int = 0

    mutating func pop() -> Element {
        defer { normalizeIndex() }
        return items.remove(at: currentIndex)
    }

    mutating func next() {
        currentIndex += 1
        normalizeIndex()
    }

    private mutating func normalizeIndex() {
        if currentIndex >= items.count {
            currentIndex = 0
        }
    }
}

struct AnkiCard: Identifiable {
    var id = UUID()
    var rank = Int.random(in: 1 ... 9)
}

struct PositionedCardView: View {
    var card: AnkiCard
    var relativeIndex: Int
    var namespace: Namespace.ID

    private let normalCardCount = 3
    private let maximumOverlapCount = 3
    private let cardWidth: CGFloat = 35
    private let spacing: CGFloat = 8

    var isCurrentCard: Bool {
        relativeIndex == 0
    }

    var overlapIndex: Int {
        min(max(0, relativeIndex - normalCardCount), maximumOverlapCount)
    }

    var x: CGFloat {
        if overlapIndex == 0 {
            return CGFloat(relativeIndex) * (cardWidth + spacing)
        }

        let normallySpacedWidth = CGFloat(normalCardCount) * (cardWidth + spacing)
        return normallySpacedWidth + CGFloat(overlapIndex) * (cardWidth / 3)
    }

    var shadow: Double {
        if relativeIndex < 0 {
            return 0.8
        }

        return Double(min(relativeIndex, normalCardCount + maximumOverlapCount)) * 0.15
    }

    var body: some View {
        return CardView(rank: card.rank)
            .overlay(Color.black.opacity(shadow))
            .compositingGroup()
            .cornerRadius(8)
            .shadow(radius: 5)
            .zIndex(-Double(relativeIndex))
            .matchedGeometryEffect(id: card.id, in: namespace)
            .offset(
                x: x,
                y: isCurrentCard ? -15 : 0
            )
    }
}

struct CompletedCardGridView: View {
    let cards: [AnkiCard]
    let namespace: Namespace.ID

    private let spacing: CGFloat = 8
    private let cardSize: CGFloat = 35

    var columns: [GridItem] {
        [GridItem(.adaptive(minimum: cardSize, maximum: cardSize), spacing: spacing)]
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, alignment: .leading, spacing: spacing) {
                ForEach(cards) { card in
                    CardView(rank: card.rank, isComplete: true, size: cardSize)
                        .matchedGeometryEffect(id: card.id, in: namespace)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

struct CardGridView: View {
    @State var cards = RingBuffer(items: (0..<12).map { _ in AnkiCard() })

    @State var completed: [AnkiCard] = []

    @Namespace var namespace

    func completedCardView(index: Int, card: AnkiCard) -> some View {
        let stackDepth = min(index, 3)

        return CardView(rank: card.rank, isComplete: true)
            .overlay(Color.black.opacity(Double(stackDepth) * 0.3))
            .compositingGroup()
            .cornerRadius(8)
            .matchedGeometryEffect(id: card.id, in: namespace)
            .offset(y: CGFloat(stackDepth * (35 / 3)))
            .zIndex(-Double(index))
    }

    var cardQueue: some View {
        ZStack {
            ForEachWithIndex(elements: cards.items) { index, card in
                PositionedCardView(card: card, relativeIndex: index - cards.currentIndex, namespace: namespace)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    var completedView: some View {
        ZStack {
            ForEachWithIndex(elements: completed, content: self.completedCardView)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    func advanceCard() {
        guard !cards.items.isEmpty else { return }
        cards.next()
    }

    func completeCard() {
        guard !cards.items.isEmpty else { return }
        completed.insert(cards.pop(), at: 0)
    }

    var controls: some View {
        HStack(spacing: 48) {
            Button {
                withAnimation(.spring()) {
                    advanceCard()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(.red, in: Circle())
            }
            .accessibilityLabel("Next card")
            .disabled(cards.items.isEmpty)

            Button {
                withAnimation(.spring()) {
                    completeCard()
                }
            } label: {
                Image(systemName: "checkmark")
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(.green, in: Circle())
            }
            .accessibilityLabel("Complete card")
        }
    }

    @ViewBuilder
    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()

            if cards.items.isEmpty {
                CompletedCardGridView(
                    cards: Array(completed.reversed()),
                    namespace: namespace
                )
            } else {
                ZStack {
                    cardQueue
                    completedView
                }
                .frame(maxHeight: .infinity)
                .safeAreaInset(edge: .bottom) {
                    controls
                        .padding(.bottom)
                }
                .padding()
            }
        }
    }
}

struct ForEachWithIndex<Element: Identifiable, Content: View>: View {
    let elements: [Element]
    let content: (Int, Element) -> Content

    var body: some View {
        ForEach(Array(elements.enumerated()), id: \.element.id) {
            content($0.offset, $0.element)
        }
    }
}

struct CardGridView_Previews: PreviewProvider {
    static var previews: some View {
        CardGridView()
            .preferredColorScheme(.dark)
    }
}
