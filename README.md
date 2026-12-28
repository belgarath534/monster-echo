# Monster Echo

Hatch, breed and battle by ear. An audio-first monster game, made for VoiceOver and headphones, that sighted players can play too.

- Hatch eggs you can listen to, and collect monsters. The goal is 100.
- Breed two monsters: the baby's cry mixes both parents' cries.
- Battle other monsters in the arena.

## Status: 0.9.1, friends and chat

- Three places to walk around in, choosing left, ahead or right by what you hear: items, chests, eggs, monsters.
- Wild monsters can be fought, avoided, or befriended by echoing their song. Chests open with a song too.
- A strange merchant who turns up at random with two odd offers. He doesn't echo.
- An endless dungeon, 40 kinds of monster, night and rain, bosses, rare monsters you catch by ear.
- Eggs, breeding with cries that mix, secret hybrids, evolving.
- A town with houses to visit, neighbors with favors and secrets, special moves, monster swaps, and an arena of trainers.
- Shop, blacksmith, bag, skill points, daily quests, monster book, auto battle.
- The story: a man who sold his echo takes your monster's if you lose to him. The Echo Shrine can call it home.
- Online: optional accounts, friends, chat, gifts and moderator tools, on Firebase (`App/Online.swift`, `firebase/`).
- What's next is in `docs/ROADMAP.md`.

## Layout

- `Packages/MonsterCore`: the rules (monsters, battles, saving). Plain Swift with no sound or screens, so it's tested on
  Linux too: `cd Packages/MonsterCore && swift test`. A robot plays thousands of battles to check they're fair.
- `App`: the iPhone app. Your monster is heard on the left, the wild one on the right. Speaks through VoiceOver, or with
  the iPhone voice when VoiceOver is off.
- `project.yml`: the Xcode project, made with XcodeGen.
- `tools/make_app_sounds.sh`: turns the picked sounds into the app's files. `tools/make_demo.py`: records a battle.
- `.github/workflows/build.yml`: runs the tests and an unsigned iPhone build on every push.
- `.github/workflows/testflight.yml`: sends the app to TestFlight, the same way as Outbreak 97. Actions tab, TestFlight, Run workflow.
  What testers read is in `store/testflight.txt`.

## Sounds

- `sounds/batch-1-listen.mp3`: every sound in batch 1, numbered and announced by a voice.
- `sounds/batch-1/`: the separate files, two takes each. The ghost cries are approved. The fire cries
  (`cry_fire_1`, `cry_fire_2`) were rejected, so `cry_fire_evolved` and `baby_fire_water`, made from them, need redoing.
- `sounds/batch-2/`: three new fire cries. `cry_fire_2_beast` was picked as the fire monster.
- `sounds/batch-3/`: young, evolved and fire-and-water baby cries made from the beast. Waiting for approval.
  `sounds/fire-family.mp3` plays all three, numbered.
- `sounds/batch-4/`: hatching, getting hit, fainting, level up and the arena crowd are approved. Every monster shares one
  egg sound; the first try (`egg`) was rejected because it sounds like a ball.
- `sounds/batch-5/`: two new tries at the egg. `sounds/new-eggs.mp3` plays both, numbered. Using `egg_shell_1` for now.
- `sounds/places/`: background loops for the three places, and footsteps.

- `sounds/batch-6/`: cries for six new monsters, coins, anvil, potion, evolving, rain and the dungeon. Hybrid cries are mixed
  from two others by `tools/make_app_sounds.sh`.
- `sounds/batch-7/`: twinkling items, locked and opening chests, wind, and the strange merchant.
- `sounds/batch-8/`: the town and a knock on a door.
- `sounds/batch-9/`: cries for 25 more monsters, the shrine, and jars closing and breaking.

## Music

- `music/arena.mp3`: arena battles (orchestra). Approved.
- `music/boss.mp3`: boss battles (metal). Approved.
- `music/arena-loop.m4a`, `music/boss-loop.m4a`: looping versions, made by `tools/make_loops.py`. Approved.
- `music/menu.mp3`, `explore.mp3`, `win.mp3`, `lose.mp3`: free (CC0) music, see `CREDITS.md`. Waiting for approval.
