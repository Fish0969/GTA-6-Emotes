"""Everything in one place:
  python emotes.py setup                  once: reads the skeleton and the list of dance clips out of your own game
  python emotes.py add EID_Floss EID_x    emotes out of Fortnite, converted, checked (or: add @emotes.txt)
  python emotes.py adopt <folder>         takes over the emotes of an installed release (the extracted zip), so that new ones go behind them
  python emotes.py install                dances into anim.rpf (the original is kept), wheel into your launcher's scripts folder
  python emotes.py wheel                  only the wheel script again, works while the game runs
  python emotes.py uninstall              the original anim.rpf back, wheel removed"""
import glob, os, shutil, subprocess, sys
H = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(H, 'converter')); a = sys.argv[1:]
if not a or a[0] not in ('setup', 'adopt', 'add', 'install', 'wheel', 'uninstall'): sys.exit(__doc__)
import config
def run(s, *x):
    print('>', s, *x[:6], '...' if len(x) > 6 else '', flush=True)
    if subprocess.run([sys.executable, os.path.join(H, *s.split('/')), *x]).returncode: sys.exit(f'{s} stopped with an error.')
if a[0] == 'setup': run('converter/prepare.py')
if a[0] == 'adopt': run('converter/adopt.py', a[1])
if a[0] == 'add':
    ids = [e for x in a[1:] for e in (open(x[1:]).read().split() if x[0] == '@' else [x])]
    if not ids: sys.exit(__doc__)
    had = set(os.listdir(config.NEW)); run('converter/export.py', *ids); run('converter/add.py', *ids)
    want = {e.lower() for e in ids}; new = [i for i in os.listdir(config.NEW) if config.info(i).get('eid', '').lower() in want]
    if not new: sys.exit('None of them could be exported.')
    run('converter/pack.py', *(['--redo'] if had else []), *new); run('converter/verify.py'); run('converter/music.py')
    print('Done. Next: python emotes.py install')
if a[0] == 'install':
    if config.running(): sys.exit('Close GTA VI first.')
    run('converter/patch.py', '--install'); run('wheel/build_wheel.py')
if a[0] == 'wheel': run('wheel/build_wheel.py')
if a[0] == 'uninstall':
    run('converter/patch.py', '--uninstall')
    for f in glob.glob(os.path.join(glob.escape(config.SCRIPTS), 'lib', 'emotewheel_*.luau')) + [os.path.join(config.SCRIPTS, 'emote_wheel.luau')]:
        if os.path.exists(f): os.remove(f)
    shutil.rmtree(os.path.join(config.SCRIPTS, 'emotewheel'), ignore_errors=True); print('Emote wheel removed.')
