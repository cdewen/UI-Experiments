//
//  UnsplashWaterfallDemo.swift
//  UI Experiments
//

import SwiftUI

struct UnsplashWaterfallDemo: View {
    @StateObject private var feed = UnsplashPhotoFeed()

    var body: some View {
        LazyMasonryGrid(
            items: feed.photos,
            columns: 3,
            horizontalSpacing: 8,
            verticalSpacing: 8
        ) { photo in
            UnsplashPhotoCell(photo: photo)
                .onAppear {
                    print("[Masonry] rendered photo \(photo.id)")
                    feed.loadMoreIfNeeded(after: photo)
                }
                .onDisappear {
                    print("[Masonry] unrendered photo \(photo.id)")
                }
        }
        .padding(.horizontal, 16)
        .overlay {
            if feed.photos.isEmpty {
                if feed.isLoading {
                    ProgressView("Loading Unsplash photos…")
                } else if let errorMessage = feed.errorMessage {
                    ContentUnavailableView {
                        Label("Couldn’t Load Photos", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(errorMessage)
                    } actions: {
                        Button("Try Again", action: feed.retry)
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if feed.isLoading, !feed.photos.isEmpty {
                ProgressView()
                    .padding(10)
                    .background(.regularMaterial, in: Capsule())
                    .padding()
            }
        }
        .navigationTitle("Unsplash Waterfall")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await feed.loadInitialPageIfNeeded()
        }
    }
}

private struct UnsplashPhotoCell: View {
    let photo: UnsplashPhoto

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AsyncImage(url: photo.urls.small) { phase in
                switch phase {
                case .empty:
                    placeholder
                        .overlay { ProgressView() }
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                case .failure:
                    placeholder
                        .overlay {
                            Image(systemName: "photo.badge.exclamationmark")
                                .foregroundStyle(.secondary)
                        }
                @unknown default:
                    placeholder
                }
            }

            LinearGradient(
                colors: [.clear, .black.opacity(0.65)],
                startPoint: .center,
                endPoint: .bottom
            )

            Link(destination: photo.user.links.html) {
                Text(photo.user.name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(8)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityLabel(photo.altDescription ?? "Photo by \(photo.user.name)")
    }

    private var placeholder: some View {
        Color(hex: photo.color) ?? Color.secondary.opacity(0.15)
    }
}

private extension Color {
    init?(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard hex.count == 6, let value = Int(hex, radix: 16) else { return nil }

        self.init(
            red: Double((value >> 16) & 0xff) / 255,
            green: Double((value >> 8) & 0xff) / 255,
            blue: Double(value & 0xff) / 255
        )
    }
}
