import SwiftUI

@main
struct MemoriatusApp: App {
    @StateObject private var store = Store()

    init() {
        if CommandLine.arguments.contains("--self-test") {
            exit(SelfTest.run())
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
        .windowResizability(.contentMinSize)
    }
}
