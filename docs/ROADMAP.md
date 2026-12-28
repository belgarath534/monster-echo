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

## Online

Done in 0.9.1: accounts (Sign in with Apple, optional, with a delete button), friends by player name, private messages,
chat channels, reports, blocking, moderator tools, and gifts. What's allowed is in `firebase/firestore.rules`.

The Firebase project is `monster-echo` (Firestore in us-central1). Dungeon Descent's service account was invited to it, so
rules are published from the dungeon-descent-ios repo: `.github/workflows/monster-echo-setup.yml`. It takes the rules from here.

Still to do:

- **Moderators:** the first one is added with the setup script, once Leo has picked a player name.
- **Echo Assistant** (a real account marked as a bot, not a character) has made its first post. Next it should:
  - post update news and send Leo a private round-up every week, like DD Assistant
  - hide slurs and spam the word filter misses, mute for a while, and leave a note for Leo. It never bans. Leo does that.
  - answer game questions in Help from the game's own facts. Not AI, so it can't make things up.
- **Notifications** for gifts, friend requests and messages. DD Chat has a server for this: `functions-chat/`.
- Who's online. Team chat when there are teams.
- **Battles** against your friends' teams.
- Before the App Store: deleting an account should also cancel Apple's sign in token (needs an Apple key in Firebase),
  and a banned player can come back by deleting their account and making a new one.

## 0.9.1, 0.9.2, 0.9.3...: polish

As many as it takes. No rush to 1.0.

- More monsters. The goal is 100, and there are 40.

## 1.0: the App Store

## Decided

- Fight speed stays as it is in 0.1.
- Coins and orbs are earned, never sold for real money.
- In the dungeon, losing keeps your coins and you try the same floor again.
- Version numbers: 0.x, then 0.9.1, 0.9.2 and so on for as long as it takes, then 1.0. No years.
