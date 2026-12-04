import SwiftUI

@main
struct HueApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(model)
                .task { model.start() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1120, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Bridge") {
                Button("Reconnect") { model.retry() }
                    .disabled(model.isPreview)
                Button("Forget Bridge…") { model.prompt = .forgetBridge }
                    .disabled(model.isPreview || model.connection != .online)
            }
        }
    }
}
