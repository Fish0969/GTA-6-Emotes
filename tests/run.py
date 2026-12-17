"""Plays the built wheel script against a fake game, no GTA needed: run.py <luau.exe> <looping emote> <emote that ends> <another looping emote>
luau.exe: github.com/luau-lang/luau/releases"""
import os, subprocess, sys, tempfile
H = os.path.dirname(os.path.abspath(__file__)); rd = lambda p: open(p, encoding='utf-8').read(); luau, a, b, c = sys.argv[1:5]
with tempfile.TemporaryDirectory() as o:
    subprocess.run([sys.executable, os.path.join(H, '..', 'wheel', 'build_wheel.py'), o], check=True)
    w = rd(os.path.join(o, 'emote_wheel.luau')).replace('require("emotewheel_data")', '(function() ' + rd(os.path.join(o, 'lib', 'emotewheel_data.luau')) + ' end)()').replace('pcall(require, "emotewheel_settings")', 'true, (function() ' + rd(os.path.join(H, '..', 'wheel', 'emotewheel_settings.luau')) + ' end)()')
    s = rd(os.path.join(H, 'simtest.luau')).replace('TESTA]', f'"{a}"]').replace('TESTB]', f'"{b}"]').replace('TESTC]', f'"{c}"]').replace('--SCRIPT--', w)
    p = os.path.join(o, 'sim.luau'); open(p, 'w', encoding='utf-8').write(s); sys.exit(subprocess.run([luau, p]).returncode)
