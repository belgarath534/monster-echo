import AuthenticationServices
import Combine
import CryptoKit
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import GoogleSignIn
import MonsterCore
import UIKit

struct Friend: Identifiable, Equatable {
    /// The friendship's id, which is also where your private messages are.
    let id: String
    let uid: String
    let name: String
}

struct FriendRequest: Identifiable, Equatable {
    let id: String
    let uid: String
    let name: String
}

struct ChatMessage: Identifiable, Equatable {
    static let assistant = "echo-assistant"
    let id: String
    let uid: String
    let name: String
    let text: String
    let date: Date
    let flags: [String]
    var isDev = false
    var isBot: Bool { uid == Self.assistant }
    var shownName: String { isBot ? "\(name), bot" : isDev ? "\(name), developer" : name }
}

struct ChatRoom: Equatable {
    let path: String
    let title: String
    var about = ""
    var modsOnly = false
    var isPrivate: Bool { path.hasPrefix("friendships/") }

    static let channels = [
        ChatRoom(path: "channels/announcements", title: "Announcements", about: "News about the game.", modsOnly: true),
        ChatRoom(path: "channels/global", title: "Global", about: "Everybody."),
        ChatRoom(path: "channels/general", title: "General", about: "Monsters, eggs and the arena."),
        ChatRoom(path: "channels/help", title: "Help", about: "Ask how something works."),
        ChatRoom(path: "channels/bugs", title: "Bug Reports", about: "Tell us what broke."),
    ]
}

struct WaitingGift: Identifiable, Equatable {
    let id: String
    let from: String
    let text: String
}

struct Report: Identifiable, Equatable {
    let id: String
    let by: String
    let path: String
    let author: String
    let authorName: String
    let text: String
    let reason: String
}

struct Ban: Identifiable, Equatable {
    let id: String
    let name: String
    let until: Date?
}

/// Accounts, friends, chat and gifts. What's allowed is decided by firebase/firestore.rules;
/// this only asks, and explains a no in plain words.
@MainActor
final class Online: ObservableObject {
    enum Page: Equatable { case main, channels, chat, friends, friend, gift, reports, account }
    enum Account: Equatable { case signedOut, loading, needsName, ready }

    @Published var page = Page.main
    @Published private(set) var account = Account.signedOut
    @Published private(set) var name = ""
    @Published private(set) var note = ""
    @Published private(set) var working = false
    @Published private(set) var friends: [Friend] = []
    @Published private(set) var requests: [FriendRequest] = []
    @Published private(set) var gifts: [WaitingGift] = []
    @Published private(set) var blocked: [String: String] = [:]
    @Published private(set) var friend: Friend?
    @Published private(set) var room: ChatRoom?
    @Published private(set) var messages: [ChatMessage] = []
    @Published private(set) var isMod = false
    @Published private(set) var isDev = false
    @Published private(set) var reports: [Report] = []
    @Published private(set) var bans: [Ban] = []
    @Published private(set) var silence: Ban?
    @Published var readAloud = UserDefaults.standard.object(forKey: "readChatAloud") as? Bool ?? true {
        didSet { UserDefaults.standard.set(readAloud, forKey: "readChatAloud") }
    }

    private let db: Firestore
    private var uid: String?
    private var nonce = ""
    private var listeners: [ListenerRegistration] = []
    private var modListeners: [ListenerRegistration] = []
    private var chatListener: ListenerRegistration?
    private var signIn: AuthStateDidChangeListenerHandle?

    init() {
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        db = Firestore.firestore()
        let settings = FirestoreSettings()
        settings.cacheSettings = MemoryCacheSettings()
        db.settings = settings
        signIn = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            let uid = user?.uid
            Task { @MainActor in self?.start(uid) }
        }
    }

    // MARK: Talking

    func tell(_ text: String) {
        note = text
        guard !text.isEmpty else { return }
        speak(text)
    }

    private func speak(_ text: String) {
        UIAccessibility.post(notification: .announcement, argument: NSAttributedString(
            string: text, attributes: [.accessibilitySpeechQueueAnnouncement: true]))
    }

    func open(_ new: Page) {
        note = ""
        if new != .chat { leaveRoom() }
        page = new
    }

    /// Does one thing at a time, and says so if it didn't work.
    private func work(_ failed: String, _ steps: @escaping @MainActor () async throws -> Void) {
        guard !working else { return }
        working = true
        Task {
            do { try await steps() } catch { tell(Self.explain(error, failed)) }
            working = false
        }
    }

    private static func explain(_ error: Error, _ failed: String) -> String {
        let e = error as NSError
        if e.domain == FirestoreErrorDomain, e.code == FirestoreErrorCode.unavailable.rawValue {
            return "You seem to be offline. Try again when you're connected."
        }
        return failed
    }

    /// Everything goes through here: all of it happens or none of it, and never later by surprise when you're offline.
    nonisolated private static func commit(_ db: Firestore, _ write: @escaping @Sendable (FirebaseFirestore.Transaction) throws -> Void) async throws {
        _ = try await db.runTransaction { tx, problem in
            do { try write(tx) } catch { problem?.pointee = error as NSError }
            return nil
        }
    }

    // MARK: Your account

    func prepare(_ request: ASAuthorizationAppleIDRequest) {
        let letters = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        nonce = String((0..<32).map { _ in letters.randomElement()! })
        // No email and no real name: the game doesn't need them.
        request.requestedScopes = []
        request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func credential(_ result: Result<ASAuthorization, Error>) -> AuthCredential? {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled { tell("Apple sign in didn't work. Please try again.") }
            return nil
        case .success(let done):
            guard let apple = done.credential as? ASAuthorizationAppleIDCredential,
                  let token = apple.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
                tell("Apple sign in didn't work. Please try again.")
                return nil
            }
            return OAuthProvider.appleCredential(withIDToken: token, rawNonce: nonce, fullName: nil)
        }
    }

    func finishSignIn(_ result: Result<ASAuthorization, Error>) {
        guard let credential = credential(result) else { return }
        work("Signing in didn't work. Please try again.") { _ = try await Auth.auth().signIn(with: credential) }
    }

    /// Google needs its ID in GoogleService-Info.plist, which is there once Google is turned on in Firebase.
    var hasGoogle: Bool { FirebaseApp.app()?.options.clientID != nil }
    var usesGoogle: Bool { Auth.auth().currentUser?.providerData.contains { $0.providerID == "google.com" } ?? false }

    private func googleCredential() async throws -> AuthCredential? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        guard let id = FirebaseApp.app()?.options.clientID, let screen = scene?.keyWindow?.rootViewController else { return nil }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: id)
        do {
            let user = try await GIDSignIn.sharedInstance.signIn(withPresenting: screen).user
            guard let token = user.idToken?.tokenString else { return nil }
            return GoogleAuthProvider.credential(withIDToken: token, accessToken: user.accessToken.tokenString)
        } catch let error as GIDSignInError where error.code == .canceled {
            return nil
        }
    }

    func signInWithGoogle() {
        work("Google sign in didn't work. Please try again.") { [self] in
            if let credential = try await googleCredential() { _ = try await Auth.auth().signIn(with: credential) }
        }
    }

    func signOut() {
        GIDSignIn.sharedInstance.signOut()
        try? Auth.auth().signOut()
        open(.main)
        tell("Signed out. Your game stays on this device.")
    }

    func join(as wanted: String) {
        let name = wanted.trimmingCharacters(in: .whitespaces)
        if let problem = ChatRules.problem(withName: name) { return tell(problem) }
        guard let uid else { return }
        let nameRef = db.document("names/\(ChatRules.key(forName: name))"), memberRef = db.document("members/\(uid)")
        work("Choosing that name didn't work. Please try again.") { [self] in
            if try await nameRef.getDocument(source: .server).exists { return tell("Somebody already has that name. Try another.") }
            try await Self.commit(db) { tx in
                tx.setData(["uid": uid, "name": name], forDocument: nameRef)
                tx.setData(["name": name, "createdAt": FieldValue.serverTimestamp(), "lastPostAt": FieldValue.serverTimestamp(),
                            "agreedAt": FieldValue.serverTimestamp()], forDocument: memberRef)
            }
            tell("Welcome, \(name)!")
        }
    }

    private func start(_ new: String?) {
        guard new != uid else { return }
        (listeners + modListeners).forEach { $0.remove() }
        listeners = []
        modListeners = []
        leaveRoom()
        uid = new
        name = ""
        friends = []; requests = []; gifts = []; blocked = [:]; reports = []; bans = []
        friend = nil; silence = nil
        isMod = false
        isDev = false
        page = .main
        account = new == nil ? .signedOut : .loading
        guard let uid = new else { return }

        listeners.append(db.document("members/\(uid)").addSnapshotListener { [weak self] doc, _ in
            // An empty answer from this phone's memory only means it hasn't asked the server yet.
            guard let doc, doc.exists || !doc.metadata.isFromCache else { return }
            let name = doc["name"] as? String
            Task { @MainActor in
                guard let self, self.uid == uid else { return }
                self.name = name ?? ""
                self.account = name == nil ? .needsName : .ready
            }
        })
        listeners.append(db.document("bans/\(uid)").addSnapshotListener { [weak self] doc, _ in
            let ban = doc.flatMap { $0.exists ? Ban(id: uid, name: "", until: ($0["until"] as? Timestamp)?.dateValue()) : nil }
            Task { @MainActor in self?.silence = ban }
        })
        listeners.append(db.collection("friendships").whereField("members", arrayContains: uid).addSnapshotListener { [weak self] snap, _ in
            guard let snap else { return }
            let list = snap.documents.compactMap { d -> Friend? in
                guard let other = (d["members"] as? [String])?.first(where: { $0 != uid }) else { return nil }
                return Friend(id: d.documentID, uid: other, name: (d["names"] as? [String: String])?[other] ?? "Friend")
            }.sorted { $0.name.lowercased() < $1.name.lowercased() }
            Task { @MainActor in self?.friends = list }
        })
        listeners.append(db.collection("friendRequests").whereField("to", isEqualTo: uid).addSnapshotListener { [weak self] snap, _ in
            guard let snap else { return }
            let list = snap.documents.map { FriendRequest(id: $0.documentID, uid: $0["from"] as? String ?? "", name: $0["fromName"] as? String ?? "Somebody") }
            Task { @MainActor in self?.requests = list }
        })
        listeners.append(db.collection("gifts").whereField("to", isEqualTo: uid).whereField("claimed", isEqualTo: false).addSnapshotListener { [weak self] snap, _ in
            guard let snap else { return }
            let list = snap.documents.map { WaitingGift(id: $0.documentID, from: $0["fromName"] as? String ?? "A friend", text: $0["gift"] as? String ?? "") }
            Task { @MainActor in self?.gifts = list }
        })
        listeners.append(db.collection("members/\(uid)/blocks").addSnapshotListener { [weak self] snap, _ in
            guard let snap else { return }
            let map = Dictionary(snap.documents.map { ($0.documentID, $0["name"] as? String ?? "Player") }, uniquingKeysWith: { a, _ in a })
            Task { @MainActor in self?.blocked = map }
        })
        listeners.append(db.document("mods/\(uid)").addSnapshotListener { [weak self] doc, _ in
            let mod = doc?.exists == true, dev = doc?["dev"] as? Bool ?? false
            Task { @MainActor in
                guard let self, self.uid == uid else { return }
                self.isDev = dev
                guard self.isMod != mod else { return }
                self.isMod = mod
                mod ? self.watchReports() : self.modListeners.forEach { $0.remove() }
            }
        })
    }

    /// Everything about you, then the sign in itself. The game on this device stays.
    func deleteAccount(_ result: Result<ASAuthorization, Error>) {
        guard let credential = credential(result) else { return }
        work(Self.notDeleted) { [self] in try await deleteAccount(with: credential) }
    }

    func deleteGoogleAccount() {
        work(Self.notDeleted) { [self] in
            if let credential = try await googleCredential() { try await deleteAccount(with: credential) }
        }
    }

    private static let notDeleted = "Deleting didn't finish. Please try again, with the same account you signed in with."

    private func deleteAccount(with credential: AuthCredential) async throws {
        guard let uid, let user = Auth.auth().currentUser else { return }
        let name = name
        try await user.reauthenticate(with: credential)
        var refs: [DocumentReference] = []
        for room in ChatRoom.channels {
            refs += try await db.collection("\(room.path)/messages").whereField("uid", isEqualTo: uid).getDocuments(source: .server).documents.map(\.reference)
        }
        for f in friends {
            refs += try await db.collection("friendships/\(f.id)/messages").whereField("uid", isEqualTo: uid).getDocuments(source: .server).documents.map(\.reference)
        }
        for field in ["from", "to"] {
            refs += try await db.collection("friendRequests").whereField(field, isEqualTo: uid).getDocuments(source: .server).documents.map(\.reference)
            // Today's gifts stay until they're opened, so the five a day can't be used twice.
            refs += try await db.collection("gifts").whereField(field, isEqualTo: uid).getDocuments(source: .server).documents
                .filter { ($0["day"] as? Int ?? .max) < Self.today }.map(\.reference)
        }
        refs += try await db.collection("members/\(uid)/blocks").getDocuments(source: .server).documents.map(\.reference)
        for ref in refs { try await ref.delete() }
        for f in friends { try await db.document("friendships/\(f.id)").delete() }
        // Names from 0.9.1 were kept with their underscores.
        for key in Set([ChatRules.key(forName: name), name.lowercased()]) where !key.isEmpty {
            let ref = db.document("names/\(key)")
            if try await ref.getDocument(source: .server)["uid"] as? String == uid { try await ref.delete() }
        }
        try await db.document("members/\(uid)").delete()
        try await user.delete()
        GIDSignIn.sharedInstance.signOut()
        tell("Your account is deleted. Your game stays on this device.")
    }

    // MARK: Friends

    func ask(_ wanted: String) {
        let wanted = wanted.trimmingCharacters(in: .whitespaces)
        guard let uid, !wanted.isEmpty else { return }
        guard ChatRules.problem(withName: wanted) == nil else { return tell("Nobody is called that. Check the spelling.") }
        let mine = name
        work("That request couldn't be sent.") { [self] in
            let found = try await db.document("names/\(ChatRules.key(forName: wanted))").getDocument(source: .server)
            guard let other = found["uid"] as? String, let theirs = found["name"] as? String else { return tell("Nobody is called \(wanted). Check the spelling.") }
            if other == uid { return tell("That's you!") }
            if friends.contains(where: { $0.uid == other }) { return tell("You're already friends with \(theirs).") }
            if let waiting = requests.first(where: { $0.uid == other }) { return try await makeFriends(waiting) }
            let ref = db.document("friendRequests/\(uid)_\(other)")
            let sent = try await db.collection("friendRequests").whereField("from", isEqualTo: uid).getDocuments(source: .server)
            if sent.documents.contains(where: { $0.documentID == ref.documentID }) { return tell("You already asked \(theirs). They still have to say yes.") }
            try await Self.commit(db) { tx in
                tx.setData(["from": uid, "to": other, "fromName": mine, "toName": theirs, "at": FieldValue.serverTimestamp()], forDocument: ref)
            }
            tell("You asked \(theirs) to be your friend. They'll see it in Friends.")
        }
    }

    func accept(_ request: FriendRequest) {
        work("That didn't work. Please try again.") { [self] in try await makeFriends(request) }
    }

    private func makeFriends(_ request: FriendRequest) async throws {
        guard let uid else { return }
        let members = [uid, request.uid].sorted(), names = [uid: name, request.uid: request.name]
        let ref = db.document("friendships/\(members.joined(separator: "_"))"), asked = db.document("friendRequests/\(request.id)")
        try await Self.commit(db) { tx in
            tx.setData(["members": members, "names": names, "since": FieldValue.serverTimestamp()], forDocument: ref)
            tx.deleteDocument(asked)
        }
        tell("You and \(request.name) are friends!")
    }

    func decline(_ request: FriendRequest) {
        work("That didn't work. Please try again.") { [self] in
            try await db.document("friendRequests/\(request.id)").delete()
            tell("Declined.")
        }
    }

    func show(_ f: Friend) {
        open(.friend)
        friend = f
    }

    func unfriend(_ f: Friend) {
        work("That didn't work. Please try again.") { [self] in
            try await db.document("friendships/\(f.id)").delete()
            open(.friends)
            tell("\(f.name) isn't your friend anymore.")
        }
    }

    func block(_ other: String, _ theirs: String) {
        guard let uid, other != uid else { return }
        work("That didn't work. Please try again.") { [self] in
            try await db.document("members/\(uid)/blocks/\(other)").setData(["name": theirs])
            if let f = friends.first(where: { $0.uid == other }) {
                try await db.document("friendships/\(f.id)").delete()
                if page != .channels { open(.friends) }
            }
            tell("\(theirs) is blocked. You won't see their messages, and they can't ask to be your friend.")
        }
    }

    func unblock(_ other: String) {
        guard let uid else { return }
        work("That didn't work. Please try again.") { [self] in
            try await db.document("members/\(uid)/blocks/\(other)").delete()
            tell("Unblocked.")
        }
    }

    // MARK: Chat

    func enter(_ new: ChatRoom) {
        open(.chat)
        leaveRoom()
        room = new
        var first = true
        chatListener = db.collection("\(new.path)/messages").order(by: "ts", descending: true).limit(to: 50).addSnapshotListener { [weak self] snap, _ in
            guard let snap else { return }
            let list = snap.documents.map { d in
                ChatMessage(id: d.documentID, uid: d["uid"] as? String ?? "", name: d["name"] as? String ?? "Player", text: d["text"] as? String ?? "",
                            date: (d.get("ts", serverTimestampBehavior: .estimate) as? Timestamp)?.dateValue() ?? Date(), flags: d["flags"] as? [String] ?? [], isDev: d["dev"] as? Bool ?? false)
            }
            let added = Set(snap.documentChanges.filter { $0.type == .added }.map(\.document.documentID))
            Task { @MainActor in
                guard let self, self.room == new else { return }
                self.messages = list
                if !first && self.readAloud {
                    for m in self.shown.reversed() where added.contains(m.id) && m.uid != self.uid && Date().timeIntervalSince(m.date) < 60 {
                        self.speak("\(m.shownName): \(m.text)")
                    }
                }
                first = false
            }
        }
    }

    private func leaveRoom() {
        chatListener?.remove()
        chatListener = nil
        room = nil
        messages = []
    }

    /// Newest first, without people you blocked and messages several people reported.
    var shown: [ChatMessage] {
        messages.filter { blocked[$0.uid] == nil && (isMod || $0.flags.count < ChatRules.flagsToHide) && !(uid.map($0.flags.contains) ?? false) }
    }

    func isMine(_ m: ChatMessage) -> Bool { m.uid == uid }

    var silencedText: String? {
        guard let silence else { return nil }
        guard let until = silence.until else { return "You can't post, because a moderator banned this account." }
        return until > Date() ? "You're muted until \(until.formatted(date: .abbreviated, time: .shortened)). You can still read." : nil
    }

    func post(_ words: String, sent: @escaping () -> Void) {
        let text = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let uid, let room, !text.isEmpty else { return }
        if let silencedText { return tell(silencedText) }
        if text.count > ChatRules.longestMessage { return tell("That's too long. Please keep it under \(ChatRules.longestMessage) letters.") }
        if !ChatRules.isClean(text) { return tell("That has a word we don't allow in chat. Please change it.") }
        let ref = db.collection("\(room.path)/messages").document(), me = db.document("members/\(uid)"), name = name, dev = isDev
        work("That didn't send. Wait a few seconds and try again.") { [self] in
            try await Self.commit(db) { tx in
                var message: [String: Any] = ["uid": uid, "name": name, "text": text, "ts": FieldValue.serverTimestamp()]
                if dev { message["dev"] = true }
                tx.setData(message, forDocument: ref)
                tx.updateData(["lastPostAt": FieldValue.serverTimestamp()], forDocument: me)
            }
            sent()
            tell("Sent.")
        }
    }

    func delete(_ m: ChatMessage) {
        guard let room else { return }
        work("That didn't work. Please try again.") { [self] in
            try await db.document("\(room.path)/messages/\(m.id)").delete()
            tell("Deleted.")
        }
    }

    func report(_ m: ChatMessage, _ reason: String) {
        guard let uid, let room else { return }
        let ref = db.document("\(room.path)/messages/\(m.id)"), paper = db.document("reports/\(m.id)_\(uid)")
        let isPrivate = room.isPrivate, path = ref.path, mine = name
        work("You may have reported that already.") { [self] in
            try await Self.commit(db) { tx in
                if !isPrivate {
                    let flags = try tx.getDocument(ref).data()?["flags"] as? [String] ?? []
                    tx.updateData(["flags": flags + [uid]], forDocument: ref)
                }
                tx.setData(["by": uid, "byName": mine, "path": path, "author": m.uid, "authorName": m.name, "text": m.text,
                            "reason": reason, "at": FieldValue.serverTimestamp()], forDocument: paper)
            }
            tell("Reported, and hidden for you. A moderator will look at it. Thank you.")
        }
    }

    // MARK: Moderating

    private func watchReports() {
        modListeners.append(db.collection("reports").addSnapshotListener { [weak self] snap, _ in
            guard let snap else { return }
            let list = snap.documents.map { d in
                Report(id: d.documentID, by: d["byName"] as? String ?? "", path: d["path"] as? String ?? "", author: d["author"] as? String ?? "",
                       authorName: d["authorName"] as? String ?? "", text: d["text"] as? String ?? "", reason: d["reason"] as? String ?? "")
            }
            Task { @MainActor in self?.reports = list }
        })
        modListeners.append(db.collection("bans").addSnapshotListener { [weak self] snap, _ in
            guard let snap else { return }
            let list = snap.documents.map { Ban(id: $0.documentID, name: $0["name"] as? String ?? "Player", until: ($0["until"] as? Timestamp)?.dateValue()) }
            Task { @MainActor in self?.bans = list }
        })
    }

    private func close(_ report: Report) async throws {
        for r in reports where r.path == report.path { try await db.document("reports/\(r.id)").delete() }
    }

    func removeReported(_ r: Report) {
        work("That didn't work. Private messages can't be deleted by a moderator.") { [self] in
            try await db.document(r.path).delete()
            try await close(r)
            tell("Message deleted.")
        }
    }

    func dismiss(_ r: Report) {
        work("That didn't work. Please try again.") { [self] in
            // It may be gone already, or be private.
            if r.path.hasPrefix("channels/") { try? await db.document(r.path).updateData(["flags": [String]()]) }
            try await close(r)
            tell("Dismissed. Everyone can see it again.")
        }
    }

    func silence(_ other: String, _ theirs: String, hours: Double?) {
        guard let uid else { return }
        var ban: [String: Any] = ["by": uid, "name": theirs, "reason": "", "at": FieldValue.serverTimestamp()]
        if let hours { ban["until"] = Timestamp(date: Date().addingTimeInterval(hours * 3600)) }
        work("That didn't work. Please try again.") { [self] in
            try await db.document("bans/\(other)").setData(ban)
            tell(hours == nil ? "\(theirs) is banned." : "\(theirs) is muted for a day.")
        }
    }

    func lift(_ ban: Ban) {
        work("That didn't work. Please try again.") { [self] in
            try await db.document("bans/\(ban.id)").delete()
            tell("\(ban.name) can post again.")
        }
    }

    // MARK: Gifts

    private static var today: Int { Int(Date().timeIntervalSince1970 / 86400) }

    enum GiftProblem: Error { case dailyLimit, failed }

    func send(_ gift: Gift, to friend: Friend) async throws {
        guard let uid else { throw GiftProblem.failed }
        let day = Self.today, name = name, text = gift.text
        let sent = try await db.collection("gifts").whereField("from", isEqualTo: uid).whereField("day", isEqualTo: day).getDocuments(source: .server)
        let used = Set(sent.documents.compactMap { $0["n"] as? Int })
        guard let n = (1...5).first(where: { !used.contains($0) }) else { throw GiftProblem.dailyLimit }
        let ref = db.document("gifts/\(uid)_\(day)_\(n)")
        do {
            try await Self.commit(db) { tx in
                tx.setData(["from": uid, "to": friend.uid, "fromName": name, "gift": text, "day": day, "n": n,
                            "at": FieldValue.serverTimestamp(), "claimed": false], forDocument: ref)
            }
        } catch {
            // The answer can get lost after the gift went through, so look before giving it back.
            let again = try? await db.collection("gifts").whereField("from", isEqualTo: uid).whereField("day", isEqualTo: day).getDocuments(source: .server)
            guard again?.documents.contains(where: { $0.documentID == ref.documentID }) == true else { throw GiftProblem.failed }
        }
    }

    /// Marks it opened, which only works once. Then it's safe to hand out what's inside.
    func claim(_ gift: WaitingGift) async throws {
        let ref = db.document("gifts/\(gift.id)")
        try await Self.commit(db) { tx in tx.updateData(["claimed": true], forDocument: ref) }
        gifts.removeAll { $0.id == gift.id }
    }
}
