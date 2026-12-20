"""work/emotes + the dances -> the finished VISE script with its pictures and music: build_wheel.py [folder]   (default: the scripts folder of your launcher)"""
import hashlib, json, os, shutil, sys
H = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [os.path.join(H, '..', 'converter'), H]
import config, make_art, textsheet
from PIL import Image
OUT = sys.argv[1] if len(sys.argv) > 1 else config.SCRIPTS
A = os.path.join(OUT, 'emotewheel'); os.makedirs(A, exist_ok=True); make_art.build(A)
J = lambda n: json.load(open(config.data(n), encoding='utf-8')) if os.path.exists(config.data(n)) else {}
ANIMS = J('patchlist.json'); MUSIC = J('music.json')
emotes = []; ICON = {}
for d in [os.path.join(config.NEW, e) for e in sorted(os.listdir(config.NEW))]:
    e = os.path.basename(d)
    if not os.path.isdir(d) or not os.path.exists(os.path.join(d, 'info.txt')): continue
    info = dict(l.split('=', 1) for l in open(os.path.join(d, 'info.txt'), encoding='utf-8', errors='replace').read().splitlines() if '=' in l)
    if 'slot' not in info: continue
    if e not in ANIMS: print('no dance yet:', e); continue
    o = os.path.join(A, e); os.makedirs(o, exist_ok=True)
    if os.path.exists(os.path.join(d, 'icon.png')):
        im = Image.open(os.path.join(d, 'icon.png')).convert('RGBA'); im.thumbnail((128, 128)); ICON[e] = im
    if os.path.exists(os.path.join(o, 'icon.png')): os.remove(os.path.join(o, 'icon.png'))
    for w in ('intro.wav', 'loop.wav'):
        s = os.path.join(d, w)
        if os.path.exists(s) and (not os.path.exists(os.path.join(o, w)) or os.path.getsize(s) != os.path.getsize(os.path.join(o, w))): shutil.copy(s, os.path.join(o, w))
    emotes.append(dict(id=e, slot=int(info['slot']), name=info.get('name', e), introMs=int(info.get('introMs', 0)), loops=info.get('loops', '1') == '1', more=''.join(f', {k} = "{info[k]}"' for k in ('face', 'faceLoop') if k in info) + (', free = true' if info.get('free') == '1' else ''), speed=float(info.get('moveSpeed', 0)),
                       intro=os.path.exists(os.path.join(d, 'intro.wav')), loop=os.path.exists(os.path.join(d, 'loop.wav'))))
# order on the wheel = slot in info.txt (the order they were added in)
emotes.sort(key=lambda m: m['slot'])
for i, m in enumerate(emotes): m['slot'] = i
# icons: 8 x 8 per sheet in slot order (the overlay keeps only so many pictures)
SHEETS = []
for k in range(0, len(emotes), 64):
    s = Image.new('RGBA', (1024, 1024))
    for j, m in enumerate(emotes[k:k + 64]):
        if m['id'] in ICON: im = ICON[m['id']]; s.paste(im, (j % 8 * 128 + (128 - im.width) // 2, j // 8 * 128 + (128 - im.height) // 2))
        else: print('no icon', m['id'])
    f = os.path.join(A, '_sheet.png'); s.save(f); n = f'icons{k // 64}_' + hashlib.md5(open(f, 'rb').read()).hexdigest()[:6] + '.png'
    os.replace(f, os.path.join(A, n)); SHEETS.append(n)  # new name = the overlay can't show an old cached sheet
for f in os.listdir(A):
    if f.startswith('icons') and f.endswith('.png') and f not in SHEETS: os.remove(os.path.join(A, f))
def q(s): return '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'
def tab(d, f): return '{ ' + ', '.join(f'{k} = {f(v)}' for k, v in d.items()) + ' }' if d else '{}'
def DANCE(i):
    s = f', music = {tab(MUSIC.get(i, {}), lambda v: "{ %g, %g, %d }" % tuple(v))}'
    return s + (f', dict = {q(ANIMS[i]["dict"])}, clips = {tab(ANIMS[i]["clips"], q)}, ms = {tab(ANIMS[i]["ms"], str)}' if i in ANIMS else '')
for i in MUSIC:
    if not os.path.isdir(os.path.join(A, i)): continue
    o = os.path.join(A, i); src = os.path.join(config.MUSIC, i); keep = set(os.listdir(src)) if os.path.isdir(src) else set()
    for f in os.listdir(o):
        if f.endswith('.opus') and f not in keep: os.remove(os.path.join(o, f))
    for f in keep:
        if not os.path.exists(os.path.join(o, f)) or os.path.getsize(os.path.join(o, f)) != os.path.getsize(os.path.join(src, f)): shutil.copy(os.path.join(src, f), os.path.join(o, f))
ROWS = [f'    {{ id = {q(m["id"])}, slot = {m["slot"]}, name = {q(m["name"])}, caps = {q(m["name"].upper())}, speed = {m["speed"]:g}{m["more"]}{DANCE(m["id"])} }}' for m in emotes]
PJ = os.path.join(H, 'props.json')  # optional, see README
def PROP(p):
    s = [f'h = {q(p["h"])}']
    if 'float' in p: s += [f'float = {p["float"]:g}', f'spin = {p["spin"]:g}']
    else: s += [f'bone = {q(p["bone"])}', f'show = {p["show"]:g}', f'hide = {p["hide"]:g}', 't = ' + tab(p['t'], q)]
    return '{ ' + ', '.join(s) + ' }'
PR = json.load(open(PJ, encoding='utf-8')) if os.path.exists(PJ) else {}
prows = ',\n'.join(f'    {i} = {{ ' + ', '.join(PROP(p) for p in v) + ' }' for i, v in sorted(PR.items()))
BUTTONS = ['DPAD UP', 'DPAD DOWN', 'DPAD LEFT', 'DPAD RIGHT'] + 'LB RB LT RT LS RS L1 R1 L2 R2 L3 R3 A B X Y CROSS CIRCLE SQUARE TRIANGLE TOUCHPAD SHARE BACK SELECT VIEW'.split()
KEYS = [chr(65 + k) for k in range(26)] + [str(k) for k in range(10)] + [f'F{k}' for k in range(1, 25)] + [f'NUMPAD{k}' for k in range(10)] + list("`-=[];'#,./\\") + \
    'TAB CAPSLOCK SHIFT LSHIFT RSHIFT CTRL LCTRL RCTRL ALT LALT RALT SPACE ENTER BACKSPACE INSERT DELETE HOME END PAGEUP PAGEDOWN UP DOWN LEFT RIGHT MOUSE3 MOUSE4 MOUSE5'.split()
HINTS = ['RIGHT STICK: PICK', 'MOUSE / WASD / 1-8: PICK', ': PAGE', 'RELEASE: PLAY', ': NPCS ONLY', 'NOW HOLD', '+', '>', '/'] + BUTTONS + KEYS
PAGES = -(-len(emotes) // 8)
TEXTS, POS = textsheet.build([m['name'].upper() for m in emotes] + ['CANCEL'] + HINTS + [f'{p} / {PAGES}' for p in range(1, PAGES + 1)], config.font(), A)
trows = ',\n'.join(f'    [{q(s)}] = {{ {n}, {x}, {y}, {w} }}' for s, (n, x, y, w) in POS.items())
LISTS = {f'emotewheel_list{k // 400 + 1}': ROWS[k:k + 400] for k in range(0, len(ROWS), 400)}
lua = open(os.path.join(H, 'emote_wheel.template.luau'), encoding='utf-8').read().replace('--LISTS--', ', '.join(q(n) for n in LISTS)).replace('--SHEETS--', ', '.join(q(x) for x in SHEETS)).replace('--TEXTSHEETS--', ', '.join(q(x) for x in TEXTS))
os.makedirs(os.path.join(OUT, 'lib'), exist_ok=True); data = '-- prop movements of the emote wheel, generated\nreturn {\n' + prows + '\n}\n'
if os.path.exists(config.data('props.luau')): data = open(config.data('props.luau'), encoding='utf-8').read()   # taken over from a release (adopt.py)
FILES = {os.path.join('lib', n + '.luau'): '-- emotes of the wheel, generated\nreturn {\n' + ',\n'.join(r) + '\n}\n' for n, r in LISTS.items()}
FILES[os.path.join('lib', 'emotewheel_texts.luau')] = '-- where each text is on the text sheets, generated\nreturn {\n' + trows + '\n}\n'
for n, s in (*FILES.items(), (os.path.join('lib', 'emotewheel_data.luau'), data), ('emote_wheel.luau', lua)):
    assert len(s.encode()) < 255000, (n, len(s.encode()), 'VISE loads no script over 262144 bytes')
    open(os.path.join(OUT, n), 'w', encoding='utf-8', newline='\n').write(s)
print(f'{len(emotes)} emotes, pages {max(m["slot"] for m in emotes) // 8 + 1} -> {OUT}')
sf = os.path.join(OUT, 'lib', 'emotewheel_settings.luau')   # your own settings are never overwritten
if not os.path.exists(sf): shutil.copy(os.path.join(H, 'emotewheel_settings.luau'), sf)
