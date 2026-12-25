#!/bin/bash
# Turns the picked sounds into the app's files: trimmed, evened out, mono 44.1 kHz WAV.
set -euo pipefail
cd "$(dirname "$0")/.."
make() {
  ffmpeg -v error -y -i "sounds/$1.mp3" -af "silenceremove=start_periods=1:start_threshold=-50dB,areverse,silenceremove=start_periods=1:start_threshold=-50dB,areverse,loudnorm=I=-16:TP=-1.5" \
    -map_metadata -1 -ar 44100 -ac 1 -c:a pcm_s16le "App/Sounds/$2.wav"
}
make batch-2/cry_fire_2_beast cry_fire
make batch-1/cry_water_1 cry_water
make batch-1/cry_plant_1 cry_plant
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
for place in woods lake caves; do
  level=$(ffmpeg -hide_banner -i "sounds/places/$place.mp3" -af volumedetect -f null - 2>&1 | sed -n 's/.*mean_volume: \(.*\) dB/\1/p')
  gain=$(awk "BEGIN { print -28 - ($level) }")
  ffmpeg -v error -y -i "sounds/places/$place.mp3" -af "volume=${gain}dB,alimiter=limit=0.8:level=false" -map_metadata -1 -ar 44100 -ac 1 -c:a pcm_s16le "App/Sounds/place_$place.wav"
done
cp music/{menu,explore,win,lose}.mp3 music/arena-loop.m4a music/boss-loop.m4a App/Music/
