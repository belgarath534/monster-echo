import GoogleSignIn
import SwiftUI

@main
struct MonsterEchoApp: App {
    @StateObject private var game = GameModel()
    @StateObject private var online = Online()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(game)
                .environmentObject(online)
                .preferredColorScheme(.dark)
                .tint(.orange)
                .onOpenURL { GIDSignIn.sharedInstance.handle($0) }
        }
    }
}
