//
//  ContentView.swift
//  UI Experiments
//
//  Created by Carter Ewen on 5/6/26.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink("Mic Visualizer") {
                    MicVisualizer()
                }

                NavigationLink("Activity Wheel") {
                    ActivityWheelView()
                }

                NavigationLink("Chart") {
                    ChartView()
                }

                NavigationLink("Album Scroll") {
                    AlbumView()
                }

                NavigationLink("Bottom Tabs") {
                    BottomTabsDemo()
                }

                NavigationLink("Bumper Plate") {
                    BumperPlateView()
                }

                NavigationLink("Charcoal Scribble") {
                    CharcoalScribbleDemo()
                }

                NavigationLink("Morphing Menu") {
                    MorphingMenuDemo()
                }

                NavigationLink("Dragging") {
                    Dragging()
                }
            }
            .navigationTitle("UI Experiments")
        }
    }
}

#Preview {
    ContentView()
}
