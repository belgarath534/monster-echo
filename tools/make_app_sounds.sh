#!/bin/bash
# Turns the picked sounds into the app's files: trimmed, evened out, mono 44.1 kHz WAV.
set -euo pipefail
cd "$(dirname "$0")/.."
make() {
  ffmpeg -v error -y -i "sounds/$1.mp3" -af "silenceremove=start_periods=1:start_threshold=-50dB,areverse,silenceremove=start_periods=1:start_threshold=-50dB,areverse,loudnorm=I=-16:TP=-1.5" \
    -map_metadata -1 -ar 44100 -ac 1 -c:a pcm_s16le "App/Sounds/$2.wav"
}
make batch-2/cry_fire_2_beast cry_cindermaw
make batch-1/cry_water_1 cry_brinkle
make batch-1/cry_plant_1 cry_thornling
make batch-1/cry_electric_1 cry_voltgill
make batch-1/cry_stone_1 cry_slagback
make batch-1/cry_ghost_2 cry_mistwraith
for kind in barkhound sparkit drizzlit reedsnapper cavecap ashwing; do make batch-6/$kind cry_$kind; done
for kind in twigglet mossbear hootle pollenpuff cinderhare lanternmoth puddlefrog rainstag shellback glimmereel honkfin pikefang \
  lilyghoul bogbeetle stormgull steamcrab magmole emberwyrm coalhog sootling crystalk rootgolem dripfang newtling gloomworm; do
  make batch-9/$kind cry_$kind
done
# Hybrids sound like two monsters at once, at their own pitch.
hybrid() {
  ffmpeg -v error -y -i "App/Sounds/cry_$1.wav" -i "App/Sounds/cry_$2.wav" -filter_complex \
    "[0]asetrate=44100*$4,aresample=44100[a];[1]asetrate=44100*$5,aresample=44100,adelay=300[b];[a][b]amix=inputs=2:duration=longest:normalize=0,loudnorm=I=-16:TP=-1.5" \
    -ar 44100 -ac 1 -c:a pcm_s16le "App/Sounds/cry_$3.wav"
}
hybrid cindermaw brinkle steamhorn 0.9 0.8
hybrid reedsnapper drizzlit bogmaw 0.85 0.75
hybrid sparkit thornling blazebloom 0.8 0.7
for sound in coins anvil potion evolve; do make batch-6/$sound $sound; done
for sound in sparkle chest chest_open wind merchant giggle; do make batch-7/$sound $sound; done
make batch-8/knock knock
make batch-9/jar_close jar_close
make batch-9/jar_break jar_break
make batch-1/attack_fire_1 attack_fire
make batch-1/attack_water_1 attack_water
make batch-1/attack_plant_1 attack_plant
make batch-5/egg_shell_1 egg
make batch-4/egg_hatch egg_hatch
make batch-4/hit hit
make batch-4/faint faint
make batch-4/level_up level_up
make batch-4/crowd crowd
make places/footsteps footsteps
# Background loops: only the volume changes, so the end still meets the start.
for loop in places/woods places/lake places/caves batch-6/rain batch-6/dungeon batch-8/town batch-9/shrine; do
  place=$(basename $loop)
  level=$(ffmpeg -hide_banner -i "sounds/$loop.mp3" -af volumedetect -f null - 2>&1 | sed -n 's/.*mean_volume: \(.*\) dB/\1/p')
  gain=$(awk "BEGIN { print -28 - ($level) }")
  ffmpeg -v error -y -i "sounds/$loop.mp3" -af "volume=${gain}dB,alimiter=limit=0.8:level=false" -map_metadata -1 -ar 44100 -ac 1 -c:a pcm_s16le "App/Sounds/place_$place.wav"
done
cp music/{menu,explore,win,lose}.mp3 music/arena-loop.m4a music/boss-loop.m4a App/Music/
