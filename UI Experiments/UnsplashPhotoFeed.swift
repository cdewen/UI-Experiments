//
//  UnsplashPhotoFeed.swift
//  UI Experiments
//

import Combine
import CoreGraphics
import Foundation

struct UnsplashPhoto: MasonryItem, Decodable {
    struct URLs: Decodable {
        let small: URL
    }

    struct User: Decodable {
        struct Links: Decodable {
            let html: URL
        }

        let name: String
        let links: Links
    }

    let id: String
    let width: CGFloat
    let height: CGFloat
    let color: String
    let altDescription: String?
    let urls: URLs
    let user: User

    var aspectRatio: CGFloat { width / height }

    enum CodingKeys: String, CodingKey {
        case id, width, height, color, urls, user
        case altDescription = "alt_description"
    }
}

nonisolated struct UnsplashAPIClient {
    let perPage = 30

    func photos(page: Int) async throws -> [UnsplashPhoto] {
        guard let credentialsURL = Bundle.main.url(
            forResource: "UnsplashSecrets",
            withExtension: "plist"
        ),
              let credentialsData = try? Data(contentsOf: credentialsURL),
              let credentials = try? PropertyListDecoder().decode(Credentials.self, from: credentialsData),
              !credentials.accessKey.isEmpty else {
            throw APIError.missingAccessKey
        }

        var components = URLComponents(string: "https://api.unsplash.com/photos")!
        components.queryItems = [
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "per_page", value: String(perPage))
        ]

        var request = URLRequest(url: components.url!)
        request.setValue("Client-ID \(credentials.accessKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse,
              200..<300 ~= httpResponse.statusCode else {
            throw APIError.badResponse((response as? HTTPURLResponse)?.statusCode)
        }

        return try JSONDecoder().decode([UnsplashPhoto].self, from: data)
    }

    private struct Credentials: Decodable {
        let accessKey: String
    }

    enum APIError: LocalizedError {
        case missingAccessKey
        case badResponse(Int?)

        var errorDescription: String? {
            switch self {
            case .missingAccessKey:
                return "Add your access key to UnsplashSecrets.plist."
            case .badResponse(let statusCode):
                return "Unsplash returned HTTP \(statusCode.map(String.init) ?? "unknown")."
            }
        }
    }
}

@MainActor
final class UnsplashPhotoFeed: ObservableObject {
    @Published private(set) var photos: [UnsplashPhoto] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private let client: UnsplashAPIClient
    private var nextPage = 1
    private var canLoadMore = true

    init(client: UnsplashAPIClient = UnsplashAPIClient()) {
        self.client = client
    }

    func loadInitialPageIfNeeded() async {
        guard photos.isEmpty else { return }
        await loadNextPage()
    }

    func loadMoreIfNeeded(after photo: UnsplashPhoto) {
        guard let index = photos.firstIndex(where: { $0.id == photo.id }) else { return }
        let prefetchThreshold = max(photos.count - 8, 0)
        guard index >= prefetchThreshold else { return }

        Task {
            await loadNextPage()
        }
    }

    func retry() {
        Task {
            await loadNextPage()
        }
    }

    private func loadNextPage() async {
        guard !isLoading, canLoadMore else { return }

        isLoading = true
        errorMessage = nil
        let page = nextPage
        print("[Unsplash] fetching page \(page), \(client.perPage) photos")

        do {
            let newPhotos = try await client.photos(page: page)
            photos.append(contentsOf: newPhotos)
            nextPage += 1
            canLoadMore = newPhotos.count == client.perPage
            print("[Unsplash] loaded page \(page): \(newPhotos.count) photos")
        } catch {
            errorMessage = error.localizedDescription
            print("[Unsplash] page \(page) failed: \(error.localizedDescription)")
        }

        isLoading = false
    }
}
