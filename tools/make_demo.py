"""Plays one battle with the real game rules and records how it sounds: python3 tools/make_demo.py out.mp3 [seed]
Needs swift, ffmpeg and espeak-ng. The app speaks with VoiceOver or the iPhone voice instead."""
import json, os, subprocess, sys, tempfile
import numpy as np

SR = 44100
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
out, seed = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else '1'
tmp = tempfile.mkdtemp()

def load(path, extra=()):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', path, *extra, '-f', 'f32le', '-ac', '1', '-ar', str(SR), '-'],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32)

def sound(name, rate=1.0):
    return load(f'{ROOT}/App/Sounds/{name}.wav', ['-af', f'asetrate={int(SR * rate)},aresample={SR}'])

def voice(text):
    subprocess.run(['espeak-ng', '-v', 'en-us', '-s', '180', '-w', f'{tmp}/v.wav', text], check=True)
    return load(f'{tmp}/v.wav') * 0.8

demo = json.loads(subprocess.run(['swift', 'run', 'DemoBattle', seed], cwd=f'{ROOT}/Packages/MonsterCore',
                                 capture_output=True, check=True, text=True).stdout)
mix = np.zeros((SR * 240, 2), np.float32)
at = SR // 2

def put(x, pan=0.0, volume=1.0):
    mix[at:at + len(x), 0] += x * volume * min(1, 1 - pan)
    mix[at:at + len(x), 1] += x * volume * min(1, 1 + pan)

for b in demo['beats']:
    if b['sound']:
        cry = b['sound'].startswith('cry')
        s = sound(b['sound'], 1.45 if cry and b['side'] == 'mine' else 1)
        put(s, {'mine': -0.8, 'wild': 0.8}.get(b['side'], 0), 0.4 if b['sound'] == 'crowd' else 0.8)
        at += int(min(len(s), SR * (3 if cry or b['sound'] == 'faint' else 1.6)))
    v = voice(b['text'])
    put(v)
    at += len(v) + SR // 5
fight = at
if demo['outcome'] == 'won':
    put(sound('crowd'), volume=0.6)
    at += int(1.5 * SR)
    put(sound('level_up'))
    at += int(1.6 * SR)
    v = voice('You won! Blaze is now level 2.')
else:
    at += int(1.5 * SR)
    v = voice('Blaze lost this one. After a rest, you can try again.')
put(v)
at += len(v) + 3 * SR
loop = load(f'{ROOT}/App/Music/arena-loop.m4a')
mix[:fight] += (np.resize(loop, fight) * 0.2)[:, None]
end = load(f"{ROOT}/App/Music/{'win' if demo['outcome'] == 'won' else 'lose'}.mp3")[:at - fight] * 0.3
mix[fight:fight + len(end)] += end[:, None]
mix = mix[:at]
mix[-2 * SR:] *= np.linspace(1, 0, 2 * SR, dtype=np.float32)[:, None]
mix *= 0.95 / max(0.95, float(np.abs(mix).max()))
subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'f32le', '-ac', '2', '-ar', str(SR), '-i', '-', '-b:a', '160k', out],
               input=mix.astype(np.float32).tobytes(), check=True)
print(demo['outcome'], round(at / SR), 'seconds')
for b in demo['beats']:
    print(' ', b['sound'] or '-', '|', b['text'])
