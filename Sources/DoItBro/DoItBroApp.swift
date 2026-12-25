import SwiftUI

@main
struct DoItBroApp: App {
    @StateObject private var store = TaskStore()

    var body: some Scene {
        MenuBarExtra {
            RootView()
                .environmentObject(store)
        } label: {
            if let image = AppAssets.menuBarImage {
                Image(nsImage: image)
            } else {
                Label("do-it-bro", systemImage: "checkmark.circle.fill")
            }
        }
        .menuBarExtraStyle(.window)
    }
}
