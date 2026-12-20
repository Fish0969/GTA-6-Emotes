"""The emotes of an installed release -> work folder, so that new ones can be added behind them:
  python emotes.py adopt <extracted EmoteWheel-GTA6 folder>
The wheel (names, icons, music, props) is read from your launcher's scripts folder, the dance files from the release's Dances folder."""
import json, os, re, shutil, sys
from PIL import Image
import config
from glb import joaat
CLIPS = 'anim/ingame/ambient/scenarios/clip_stand/'
STR = r'"((?:[^"\\]|\\.)*)"'
def table(row, key):
    """{ a = 1, b = { 2, 3 } } behind key = ... -> its text"""
    i = row.find(f' {key} = {{')
    if i < 0: return ''
    i = row.index('{', i); d = 0
    for j in range(i, len(row)):
        d += (row[j] == '{') - (row[j] == '}')
        if not d: return row[i + 1:j]
def load(n): return json.load(open(config.data(n), encoding='utf-8')) if os.path.exists(config.data(n)) else {}
def main(release):
    dances = os.path.join(release, 'Dances', config.MOD); wheel = os.path.join(config.SCRIPTS, 'emotewheel')
    lua = open(os.path.join(config.SCRIPTS, 'emote_wheel.luau'), encoding='utf-8').read()
    rows = re.findall(r'^    (\{ id = "[^\n]*\}),?$', lua, re.M)
    sheets = [Image.open(os.path.join(wheel, n)).convert('RGBA') for n in re.findall(STR, re.search(r'local SHEETS = \{(.*?)\}', lua).group(1))]
    # the archive names its entries by a hash, the list of the original archive has both
    entry = {e['name32'].lower(): e['hash'][2:] for e in json.load(open(config.data('clip_stand.json'), encoding='utf-8')) if e.get('name32')}
    patch, music, used = load('patchlist.json'), load('music.json'), set(); os.makedirs(config.data('bodies'), exist_ok=True)
    for r in rows:
        g = lambda k: re.search(rf' {k} = {STR}', r).group(1).replace('\\"', '"').replace('\\\\', '\\')
        i, slot, d = g('id'), int(re.search(r' slot = (\d+)', r).group(1)), g('dict')
        clips = dict(re.findall(rf'(\w+) = {STR}', table(r, 'clips'))); ms = {k: int(v) for k, v in re.findall(r'(\w+) = (\d+)', table(r, 'ms'))}
        o = os.path.join(config.NEW, i); os.makedirs(o, exist_ok=True)
        info = [f'slot={slot}', f'name={g("name")}', f'introMs={ms.get("intro", 0)}', f'loops={int("loop" in ms)}', f'moveSpeed={re.search(r" speed = ([0-9.]+)", r).group(1)}']
        info += [f'{k}={v}' for k, v in re.findall(rf' (face|faceLoop) = {STR}', r)] + (['free=1'] if ' free = true' in r else [])
        open(os.path.join(o, 'info.txt'), 'w', encoding='utf-8').write('\n'.join(info) + '\n')
        k = slot % 64; sheets[slot // 64].crop((k % 8 * 128, k // 8 * 128, k % 8 * 128 + 128, k // 8 * 128 + 128)).save(os.path.join(o, 'icon.png'))
        for f in os.listdir(os.path.join(wheel, i)):
            to = o if f.endswith('.wav') else os.path.join(config.MUSIC, i)
            os.makedirs(to, exist_ok=True); shutil.copy2(os.path.join(wheel, i, f), to)
        music[i] = {k: [float(x) for x in v.split(',')] for k, v in re.findall(r'(\w+) = \{([^{}]*)\}', table(r, 'music'))}
        h = 'hash_' + entry['0x%08x' % joaat(d)]; used.add(CLIPS + h)
        shutil.copy2(os.path.join(dances, *CLIPS.split('/'), h), config.data(f'bodies/{i}.bin'))
        patch[i] = dict(dict=d, entry=CLIPS + h, body=f'bodies/{i}.bin', clips=clips, ms=ms)
    # files that belong to no dance (faces): patch.py puts them back as they are
    extra = os.path.join(config.WORK, 'extra'); shutil.rmtree(extra, ignore_errors=True); n = 0
    for p, _, ff in os.walk(dances):
        for f in ff:
            e = os.path.relpath(os.path.join(p, f), dances)
            if e.replace(os.sep, '/') not in used: t = os.path.join(extra, e); os.makedirs(os.path.dirname(t), exist_ok=True); shutil.copy2(os.path.join(p, f), t); n += 1
    shutil.copy2(os.path.join(config.SCRIPTS, 'lib', 'emotewheel_data.luau'), config.data('props.luau'))
    json.dump(patch, open(config.data('patchlist.json'), 'w'), indent=1); json.dump(music, open(config.data('music.json'), 'w'), indent=0)
    print(len(rows), 'emotes taken over,', n, 'other animation files')
if __name__ == '__main__': main(sys.argv[1])
