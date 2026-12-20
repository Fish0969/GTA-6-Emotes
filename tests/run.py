"""Plays the built wheel script against a fake game, no GTA needed: run.py <luau.exe> <looping emote> <emote that ends> <another looping emote> [a folder that build_wheel.py has written]
luau.exe: github.com/luau-lang/luau/releases"""
import glob, os, subprocess, sys, tempfile
H = os.path.dirname(os.path.abspath(__file__)); rd = lambda p: open(p, encoding='utf-8').read(); luau, a, b, c = sys.argv[1:5]
with tempfile.TemporaryDirectory() as o:
    built = sys.argv[5] if len(sys.argv) > 5 else o
    if built == o: subprocess.run([sys.executable, os.path.join(H, '..', 'wheel', 'build_wheel.py'), o], check=True)
    lib = {os.path.basename(f)[:-5]: rd(f) for f in glob.glob(os.path.join(glob.escape(built), 'lib', 'emotewheel_*.luau'))}
    lib['emotewheel_settings'] = rd(os.path.join(H, '..', 'wheel', 'emotewheel_settings.luau'))
    w = 'local LIB = {}\n' + ''.join(f'LIB["{n}"] = function()\n{s}\nend\n' for n, s in lib.items()) + 'local function require(n) return LIB[n]() end\n' + rd(os.path.join(built, 'emote_wheel.luau'))
    s = rd(os.path.join(H, 'simtest.luau')).replace('TESTA]', f'"{a}"]').replace('TESTB]', f'"{b}"]').replace('TESTC]', f'"{c}"]').replace('--SCRIPT--', w)
    p = os.path.join(o, 'sim.luau'); open(p, 'w', encoding='utf-8').write(s); sys.exit(subprocess.run([luau, p]).returncode)
