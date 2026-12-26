//
//  ContentView.swift
//  UI Experiments
//
//  Created by Carter Ewen on 5/6/26.
//

import SwiftUI

struct ContentView: View {
    private let wallpapers = [
        Wallpaper(id: 1, color: Color(red: 0.95, green: 0.28, blue: 0.31)),
        Wallpaper(id: 2, color: Color(red: 0.98, green: 0.55, blue: 0.22)),
        Wallpaper(id: 3, color: Color(red: 0.98, green: 0.78, blue: 0.25)),
        Wallpaper(id: 4, color: Color(red: 0.45, green: 0.76, blue: 0.31)),
        Wallpaper(id: 5, color: Color(red: 0.15, green: 0.68, blue: 0.53)),
        Wallpaper(id: 6, color: Color(red: 0.16, green: 0.65, blue: 0.78)),
        Wallpaper(id: 7, color: Color(red: 0.18, green: 0.48, blue: 0.88)),
        Wallpaper(id: 8, color: Color(red: 0.35, green: 0.32, blue: 0.82)),
        Wallpaper(id: 9, color: Color(red: 0.58, green: 0.30, blue: 0.82)),
        Wallpaper(id: 10, color: Color(red: 0.82, green: 0.29, blue: 0.69)),
        Wallpaper(id: 11, color: Color(red: 0.72, green: 0.38, blue: 0.48)),
        Wallpaper(id: 12, color: Color(red: 0.38, green: 0.42, blue: 0.50))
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
                    ActivityStatusPickerView()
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
