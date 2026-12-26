//
//  ContentView.swift
//  UI Experiments
//
//  Created by Carter Ewen on 5/6/26.
//

import SwiftUI

struct ContentView: View {
    private let wallpapers = [
        Wallpaper(id: 1, imageName: "wallpaper1"),
        Wallpaper(id: 2, imageName: "wallpaper2"),
        Wallpaper(id: 3, imageName: "wallpaper3"),
        Wallpaper(id: 4, imageName: "wallpaper4"),
        Wallpaper(id: 5, imageName: "wallpaper5"),
        Wallpaper(id: 6, imageName: "wallpaper6"),
        Wallpaper(id: 7, imageName: "wallpaper7"),
        Wallpaper(id: 8, imageName: "wallpaper8"),
        Wallpaper(id: 9, imageName: "wallpaper9"),
        Wallpaper(id: 10, imageName: "wallpaper10"),
        Wallpaper(id: 11, imageName: "wallpaper11"),
        Wallpaper(id: 12, imageName: "wallpaper12"),
    ]

    var body: some View {
        NavigationStack {
            List {
                NavigationLink("Lookbook Gallery") {
                    LookbookGalleryView()
                }

                NavigationLink("Wallpaper Gallery") {
                    WallpaperGalleryView(items: wallpapers)
                }

                NavigationLink("Unsplash Waterfall") {
                    UnsplashWaterfallDemo()
                }

                NavigationLink("Mic Visualizer") {
                    MicVisualizer()
                }

                NavigationLink("Activity Wheel") {
                    ActivityWheelView()
                }

                NavigationLink("Revenue Chart") {
                    RevenueChartView()
                }

                NavigationLink("Album Cover Flow") {
                    AlbumCoverFlowView()
                }

                NavigationLink("Demo Video") {
                    DemoVideoView()
                }

                NavigationLink("Bottom Tabs") {
                    BottomTabsDemo()
                }

                NavigationLink("Action Tab Bar") {
                    ActionTabBarDemo()
                }

                NavigationLink("Bumper Plate") {
                    BumperPlateView()
                }

                NavigationLink("Charcoal Scribble") {
                    CharcoalScribbleDemo()
                }

                NavigationLink("Morphing Attachment Picker") {
                    MorphingAttachmentPickerView()
                }

                NavigationLink("Movie Card Sorting") {
                    MovieCardSortingView()
                }

                NavigationLink("Activity Status Picker") {
                    ModalView()
                }

                NavigationLink("Items / Outfits Toggle") {
                    ItemsOutfitsToggle()
                }
                
                NavigationLink("Omen Cards") {
                    CardGridView()
                }

                NavigationLink("Task Lists") {
                    TaskLists()
                }

                NavigationLink("Quadra") {
                    QuadraView()
                }
            }
            .navigationTitle("UI Experiments")
        }
    }
}

#Preview {
    ContentView()
}
