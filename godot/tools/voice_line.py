"""Voices new lines for the Officer in the Godot port, in the voice all his other lines have.

    PYTHONDONTWRITEBYTECODE=1 PYTHONPATH=../voice_gen/venv/lib/python3.10/site-packages python3.10 tools/voice_line.py "First new line." "Second new line."
    then:  Godot --headless --path . --import
    (../voice_gen/venv's own python is a link to a folder that is gone; its packages are used with the system's
    Python 3.10, and told to write nothing back into that folder.)

The Officer's 74 lines came from ../voice (made by ../voice_gen/gen_voice.py from the first game's script). A line that
exists only in this port is voiced here, the same way: Kokoro v1.0 on this machine (the model, its voices and the
Python environment are read from ../voice_gen and nothing there is changed), the blend bm_george .55 + am_onyx .25 +
am_michael .20 at speed 0.9, British English, then pitched down 6 % and warmed with ffmpeg. The clip goes to
assets/voice/oNN.mp3 under the next free number and into assets/voice/index.json, keyed by the line's text exactly as
the game's script has it. A line already in the index is left alone (--again voices it anew, into the same file).

--brittle voices a line as he speaks once the visitor has refused him (the user: clipped, breathless, brittle; rigid,
fanatical urgency, where until then he was warm and at ease): the same man, but quicker (speed 1.1 for 0.9), less of
the deep voice in the blend, pitched down 3.5 % instead of 6, the warmth taken out of the low end and an edge put on
at 2.8 kHz, and no room left after the last word. The lines so voiced: "Then the time has come.", "You are free.",
"Be just. That is what it says. Look. Be just.", "Be just! It is written there as plainly as anything.", "Then I will
set it myself."
"""
import json, os, shutil, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
GEN = os.path.join(HERE, '..', '..', 'voice_gen')
OUT = os.path.join(HERE, '..', 'assets', 'voice')
again = '--again' in sys.argv
brittle = '--brittle' in sys.argv
lines = [a for a in sys.argv[1:] if not a.startswith('--')]
if not lines:
    sys.exit(__doc__)

import soundfile as sf
from kokoro_onnx import Kokoro
from kokoro_onnx.config import EspeakConfig

idx_path = os.path.join(OUT, 'index.json')
idx = json.load(open(idx_path, encoding='utf-8'))
# espeak-ng fails on long data paths: it is given a copy at a short one (as gen_voice.py does)
esk = os.path.join(tempfile.gettempdir(), 'penal_esk')
if not os.path.isdir(esk):
    shutil.copytree(os.path.join(GEN, 'espeak-data'), esk)
k = Kokoro(os.path.join(GEN, 'kokoro-v1.0.onnx'), os.path.join(GEN, 'voices-v1.0.bin'), espeak_config=EspeakConfig(data_path=esk))
style = .55 * k.get_voice_style('bm_george') + .25 * k.get_voice_style('am_onyx') + .20 * k.get_voice_style('am_michael')
if brittle: style = .62 * k.get_voice_style('bm_george') + .12 * k.get_voice_style('am_onyx') + .26 * k.get_voice_style('am_michael')
n = max([int(v[1:-4]) for v in idx.values()] + [-1]) + 1
tmp = tempfile.mkdtemp()
for text in lines:
    if text in idx and not again:
        print('  already voiced:', idx[text], text[:60]); continue
    name = idx.get(text) or ('o%02d.mp3' % n)
    spoken = text.replace('…', '...').replace('’', "'")
    samples, sr = k.create(spoken, voice=style, speed=1.1 if brittle else 0.9, lang='en-gb')
    wav = os.path.join(tmp, 'k.wav'); sf.write(wav, samples, sr)
    af = ('asetrate=%d*0.94,aresample=%d,atempo=1.0638,highpass=f=60,' % (sr, sr) +
          'equalizer=f=160:t=q:w=1:g=2.5,equalizer=f=3200:t=q:w=1.5:g=-1.5,apad=pad_dur=0.2')
    if brittle:
        af = ('asetrate=%d*0.965,aresample=%d,atempo=1.0363,highpass=f=110,' % (sr, sr) +
              'equalizer=f=180:t=q:w=1:g=-2.5,equalizer=f=2800:t=q:w=1.2:g=3,volume=3dB,alimiter=limit=0.9,apad=pad_dur=0.08')
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', wav, '-af', af, '-ac', '1', '-b:a', '96k', os.path.join(OUT, name)], check=True)
    if text not in idx:
        idx[text] = name; n += 1
    print('  %s  %.2f s  %s' % (name, len(samples) / sr, text[:70]))
json.dump(idx, open(idx_path, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
shutil.rmtree(tmp, ignore_errors=True)
print('lines in the index:', len(idx))
