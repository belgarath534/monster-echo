import SwiftUI

@main
struct MonsterEchoApp: App {
    @StateObject private var game = GameModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(game)
                .preferredColorScheme(.dark)
                .tint(.orange)
        }
    }
}
