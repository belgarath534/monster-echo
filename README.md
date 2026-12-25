# Monster Echo

Hatch, breed and battle by ear. An audio-first monster game, made for VoiceOver and headphones, that sighted players can play too.

- Hatch eggs you can listen to, and collect monsters. The goal is 100.
- Breed two monsters: the baby's cry mixes both parents' cries.
- Battle other monsters in the arena.

## Status

Choosing sound effects. Music is next, then the game itself.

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

## Music

- `music/arena.mp3`: arena battles (orchestra). Approved.
- `music/boss.mp3`: boss battles (metal). Approved.
- `music/arena-loop.m4a`, `music/boss-loop.m4a`: looping versions, made by `tools/make_loops.py`. Approved.
- `music/menu.mp3`, `explore.mp3`, `win.mp3`, `lose.mp3`: free (CC0) music, see `CREDITS.md`. Waiting for approval.
