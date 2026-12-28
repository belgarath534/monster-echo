# The road to Monster Echo 1.0

The version numbers are a plan and can change.

## 0.6: the big one (on TestFlight)

Everything offline at once: shop, blacksmith, dungeon, Echo Stone, auto battle, rare monsters, monster book, night and rain,
daily quests, 12 more kinds of monster, evolving and breeding.

## 0.7: exploring by ear (on TestFlight)

From testing 0.6: it was battle, upgrade, battle, upgrade. Now there's walking, finding items, chests and befriending. 0.7.1 adds the strange merchant.

## 0.8: the town (built)

Houses with neighbors who want things and know secrets, special moves, monster swaps, a house that's locked until night, and
an arena against made-up trainers. Later the same arena is where you fight real friends.

## 0.9: the man with no echo (built)

40 kinds of monster, the story fight, the Echo Shrine, and ten named dungeon bosses with special moves.

## Next: more foundation, before online

- More story: what's in the last jar, and what's behind the door at the bottom of the dungeon.
- Hide and seek at night with something that stalks you, and fishing at the lake by listening for the splash.
- Teams of three.
- More places, monsters and items.
- A tutorial and settings.

## Then: online

Waiting for the Firebase project, which has to be made by hand: its own project, on the Blaze plan.

- **Accounts** with Sign in with Apple. Optional: the game always works without one. With a delete button.
- **Chat**, built from DD Chat, which already has all of this (repo dungeon-descent-ios, branch `chat-update`):
  `firebase/firestore.rules` and its tests, `functions-chat/` for notifications, `swift/Chat/` for the screens.
  Friends, who's online and gifts are in `swift/App/DungeonDescent/AccountFriends.swift` there.
  - Channels: Announcements, Global, General, Help, Bug reports. Friends and private messages. Team chat when there are teams.
- **Echo Assistant**, a real account marked as a bot, like DD Assistant. Serious and helpful, not a character.
  - Posts update news in Announcements, and sends Leo a private round-up every week, like DD Assistant.
  - New here: hides slurs and spam, mutes for a while, and leaves a note for Leo. It never bans. Leo does that.
  - New here: answers game questions in Help from the game's own facts. Not AI, so it can't make things up.
- **Reports:** any player can report a message. Enough reports from different people hide it until Leo looks.
- **Friends** with a short code you can say out loud.
- **Gifting:** a monster, coins or items, arriving inside an egg. The server opens each gift once and limits how many are sent.
- **Battles** against your friends' teams.

## 0.9.1, 0.9.2, 0.9.3...: polish

As many as it takes. No rush to 1.0.

- More monsters. The goal is 100, and there are 40.

## 1.0: the App Store

## Decided

- Fight speed stays as it is in 0.1.
- Coins and orbs are earned, never sold for real money.
- In the dungeon, losing keeps your coins and you try the same floor again.
- Version numbers: 0.x, then 0.9.1, 0.9.2 and so on for as long as it takes, then 1.0. No years.
