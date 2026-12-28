import AuthenticationServices
import MonsterCore
import SwiftUI

struct OnlineView: View {
    @EnvironmentObject var online: Online
    var body: some View {
        switch online.account {
        case .signedOut: SignInView()
        case .loading: LoadingView()
        case .needsName: JoinView()
        case .ready:
            switch online.page {
            case .main: OnlineMainView()
            case .channels: ChannelsView()
            case .chat: ChatView()
            case .friends: FriendsView()
            case .friend: FriendView()
            case .gift: SendGiftView()
            case .reports: ReportsView()
            case .account: AccountView()
            }
        }
    }
}

/// What just happened. It's also announced.
private struct Note: View {
    @EnvironmentObject var online: Online
    var body: some View {
        if !online.note.isEmpty { Text(online.note).font(.title3).multilineTextAlignment(.center) }
    }
}

private struct HomeButton: View {
    @EnvironmentObject var game: GameModel
    var body: some View { BackButton(title: "Home") { game.goHome() } }
}

private struct SignInView: View {
    @EnvironmentObject var online: Online
    var body: some View {
        Heading(text: "Friends and Chat")
        Text("To chat, make friends and send gifts, you need a free account. Signing in makes one for you. The rest of the game works without it.")
            .font(.title3).multilineTextAlignment(.center)
        SignInWithAppleButton(.signIn, onRequest: online.prepare, onCompletion: online.finishSignIn)
            .signInWithAppleButtonStyle(.white)
            .frame(height: 60)
            .disabled(online.working)
        if online.hasGoogle {
            BigButton(title: "Sign in with Google") { online.signInWithGoogle() }.disabled(online.working)
        }
        Text("Other players only see the player name you pick.").multilineTextAlignment(.center)
        Note()
        HomeButton()
    }
}

private struct LoadingView: View {
    @EnvironmentObject var online: Online
    var body: some View {
        Heading(text: "Friends and Chat")
        Text("Connecting. If this takes long, check your internet.").font(.title3)
        BackButton(title: "Sign Out") { online.signOut() }
        HomeButton()
    }
}

struct ChatRulesText: View {
    var body: some View {
        Text("""
        Chat rules:
        Be kind. No hate, bullying or threats.
        No swearing, sexual messages or spam.
        Don't share private information, like your address or phone number.
        Bad messages get removed, and people who post them get banned. You can report or block anyone.
        """)
        .font(.title3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct JoinView: View {
    @EnvironmentObject var online: Online
    @State private var name = ""
    var body: some View {
        Heading(text: "Pick Your Name")
        Text("Other players see this name. It can't be changed later. Use 3 to 20 letters and numbers. Spaces are fine.")
            .font(.title3).multilineTextAlignment(.center)
        TextField("Player name", text: $name)
            .font(.title2).textFieldStyle(.roundedBorder)
            .textInputAutocapitalization(.words).autocorrectionDisabled()
        ChatRulesText()
        BigButton(title: "Agree and Join") { online.join(as: name) }.disabled(online.working)
        Note()
        BackButton(title: "Sign Out") { online.signOut() }
        HomeButton()
    }
}

private struct OnlineMainView: View {
    @EnvironmentObject var online: Online
    @EnvironmentObject var game: GameModel
    var body: some View {
        Heading(text: "Friends and Chat")
        Text("You're \(online.name).").font(.title3)
        Note()
        ForEach(online.gifts) { g in
            BigButton(title: "Open a Gift from \(g.from)") { game.openGift(g, online) }.disabled(online.working || game.gifting)
        }
        Line()
        BigButton(title: "Chat", hint: "Global, General, Help and more.") { online.open(.channels) }
        BigButton(title: "Friends, \(online.friends.count)\(online.requests.isEmpty ? "" : ", \(count(online.requests.count, "request"))")") { online.open(.friends) }
        if online.isMod { BigButton(title: "Moderate, \(count(online.reports.count, "report"))") { online.open(.reports) } }
        BigButton(title: "Your Account") { online.open(.account) }
        HomeButton()
    }
}

private struct ChannelsView: View {
    @EnvironmentObject var online: Online
    var body: some View {
        Heading(text: "Chat")
        ForEach(ChatRoom.channels, id: \.path) { room in
            BigButton(title: room.title, hint: room.about) { online.enter(room) }
        }
        Toggle("Read new messages aloud", isOn: $online.readAloud).font(.title3)
        BackButton(title: "Back") { online.open(.main) }
    }
}

private struct ChatView: View {
    @EnvironmentObject var online: Online
    @State private var text = ""
    @State private var reporting: ChatMessage?
    var body: some View {
        if let room = online.room {
            Heading(text: room.title)
            if let silenced = online.silencedText {
                Text(silenced).font(.title3)
            } else if !room.modsOnly || online.isMod {
                TextField("Message", text: $text, axis: .vertical).font(.title3).textFieldStyle(.roundedBorder)
                BigButton(title: "Send") { online.post(text) { text = "" } }.disabled(online.working)
            }
            Note()
            BackButton(title: "Back") { online.open(room.isPrivate ? .friends : .channels) }
            Text(online.shown.isEmpty ? "No messages yet." : "Messages, newest first").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(online.shown) { m in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(m.shownName).font(.headline).foregroundStyle(.orange)
                        Text(m.text).font(.title3)
                        Text(m.date, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                    .contextMenu { actions(m) }
                    .accessibilityActions { actions(m) }
                }
            }
            .confirmationDialog("Why are you reporting this?", isPresented: Binding(get: { reporting != nil }, set: { if !$0 { reporting = nil } }),
                                titleVisibility: .visible, presenting: reporting) { m in
                ForEach(["Hate or bullying", "Swearing or sexual", "Spam", "Something else"], id: \.self) { why in
                    Button(why) { online.report(m, why) }
                }
            }
        }
    }

    @ViewBuilder private func actions(_ m: ChatMessage) -> some View {
        if online.isMine(m) {
            Button("Delete") { online.delete(m) }
        } else if !m.isBot {
            Button("Report") { reporting = m }
            Button("Block \(m.name)") { online.block(m.uid, m.name) }
            if online.room?.isPrivate == false {
                Button("Ask \(m.name) to be friends") { online.ask(m.name) }
                if online.isMod {
                    Button("Delete as moderator") { online.delete(m) }
                    Button("Mute \(m.name) for a day") { online.silence(m.uid, m.name, hours: 24) }
                }
            }
        }
    }
}

private struct FriendsView: View {
    @EnvironmentObject var online: Online
    @State private var name = ""
    var body: some View {
        Heading(text: "Friends")
        Note()
        ForEach(online.requests) { r in
            Text("\(r.name) wants to be your friend.").font(.title3)
            BigButton(title: "Accept \(r.name)") { online.accept(r) }.disabled(online.working)
            BackButton(title: "Decline \(r.name)") { online.decline(r) }
        }
        ForEach(online.friends) { f in
            BigButton(title: f.name, hint: "Message them or send a gift.") { online.show(f) }
        }
        if online.friends.isEmpty { Text("No friends yet. Add one by their player name.").font(.title3) }
        TextField("Player name", text: $name)
            .font(.title2).textFieldStyle(.roundedBorder)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
        BigButton(title: "Add Friend") { online.ask(name) }.disabled(online.working)
        if !online.blocked.isEmpty {
            Text("Blocked").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            ForEach(online.blocked.sorted { $0.value < $1.value }, id: \.key) { uid, name in
                BackButton(title: "Unblock \(name)") { online.unblock(uid) }
            }
        }
        BackButton(title: "Back") { online.open(.main) }
    }
}

private struct FriendView: View {
    @EnvironmentObject var online: Online
    @EnvironmentObject var game: GameModel
    @State private var sure = false
    var body: some View {
        if let f = online.friend {
            Heading(text: f.name)
            Note()
            BigButton(title: "Message") { online.enter(ChatRoom(path: "friendships/\(f.id)", title: f.name)) }
            BigButton(title: "Send a Gift", hint: "A monster, coins or an item. Five gifts a day.") {
                game.clearLine()
                online.open(.gift)
            }
            BackButton(title: sure ? "Yes, Remove \(f.name)" : "Remove Friend") { if sure { online.unfriend(f) } else { sure = true } }
            BackButton(title: "Block \(f.name)") { online.block(f.uid, f.name) }
            BackButton(title: "Back") { online.open(.friends) }
        }
    }
}

private struct SendGiftView: View {
    @EnvironmentObject var online: Online
    @EnvironmentObject var game: GameModel
    /// The monster you tapped once. Giving one away takes a second tap.
    @State private var chosen: Int?
    var body: some View {
        if let f = online.friend {
            let save = game.save
            Heading(text: "A Gift for \(f.name)")
            Line()
            Purse()
            Group {
                ForEach(Gift.coinSizes.filter { $0 <= save.coins }, id: \.self) { n in
                    BigButton(title: "Give \(n) Coins") { give(f) { $0.wrap(coins: n) } }
                }
                ForEach(Loot.allCases.filter { save.has($0) > 0 }, id: \.self) { loot in
                    BigButton(title: "Give \(loot.name), you have \(save.has(loot))") { give(f) { $0.wrap(loot) } }
                }
                ForEach(save.monsters.indices.filter(save.canGive), id: \.self) { i in
                    let m = save.monsters[i]
                    BigButton(title: chosen == i ? "Yes, Give \(m.name) Away" : "Give \(m.name), level \(m.level) \(m.kind)",
                              hint: chosen == i ? "" : "It travels inside an egg. You won't have it anymore.") {
                        if chosen == i { give(f) { $0.wrap(monster: i) } } else { chosen = i }
                    }
                }
            }
            .disabled(game.gifting)
            Text("The monster that's fighting for you stays home.").foregroundStyle(.secondary)
            BackButton(title: "Back") { online.open(.friend) }
        }
    }

    private func give(_ f: Friend, _ wrap: (inout SaveGame) -> Gift?) {
        chosen = nil
        game.sendGift(to: f, online, wrap)
    }
}

private struct ReportsView: View {
    @EnvironmentObject var online: Online
    @State private var banning: String?
    var body: some View {
        Heading(text: "Moderate")
        Note()
        if online.reports.isEmpty { Text("No reports. All quiet.").font(.title3) }
        ForEach(online.reports) { r in
            VStack(alignment: .leading, spacing: 4) {
                Text("\(r.authorName) wrote: \(r.text)").font(.title3)
                Text("Reported by \(r.by): \(r.reason)").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            if r.path.hasPrefix("channels/") { BigButton(title: "Delete the Message") { online.removeReported(r) } }
            BigButton(title: "Mute \(r.authorName) for a Day") { online.silence(r.author, r.authorName, hours: 24) }
            BigButton(title: banning == r.author ? "Yes, Ban \(r.authorName)" : "Ban \(r.authorName)") {
                if banning == r.author { online.silence(r.author, r.authorName, hours: nil); banning = nil } else { banning = r.author }
            }
            BackButton(title: "It's Fine, Dismiss") { online.dismiss(r) }
        }
        if !online.bans.isEmpty {
            Text("Muted and Banned").font(.title2.bold()).accessibilityAddTraits(.isHeader)
            ForEach(online.bans) { b in
                BackButton(title: "Let \(b.name) Post Again, \(b.until.map { "muted until \($0.formatted(date: .abbreviated, time: .shortened))" } ?? "banned")") { online.lift(b) }
            }
        }
        BackButton(title: "Back") { online.open(.main) }
    }
}

private struct AccountView: View {
    @EnvironmentObject var online: Online
    @State private var deleting = false
    var body: some View {
        Heading(text: "Your Account")
        Text("You're \(online.name).").font(.title3)
        Note()
        ChatRulesText()
        BigButton(title: "Sign Out") { online.signOut() }
        if deleting {
            Text("This deletes your name, friends and messages for good. Your game on this device stays. To confirm, sign in once more.")
                .font(.title3).multilineTextAlignment(.center)
            if online.usesGoogle {
                BigButton(title: "Delete with Google") { online.deleteGoogleAccount() }.disabled(online.working)
            } else {
                SignInWithAppleButton(.continue, onRequest: online.prepare, onCompletion: online.deleteAccount)
                    .signInWithAppleButtonStyle(.white).frame(height: 60).disabled(online.working)
            }
            BackButton(title: "Keep My Account") { deleting = false }
        } else {
            BackButton(title: "Delete Account") { deleting = true }
        }
        BackButton(title: "Back") { online.open(.main) }
    }
}
