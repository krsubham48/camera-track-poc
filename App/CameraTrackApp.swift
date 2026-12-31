import SwiftUI

@main
struct CameraTrackApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("CameraTrack", id: "main") {
            ContentView(model: model)
                .frame(minWidth: 960, minHeight: 600)
                .task { await model.start() }
        }
        .defaultSize(width: 1280, height: 780)
    }
}
