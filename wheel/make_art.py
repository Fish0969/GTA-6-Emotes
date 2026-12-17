"""Draws the wheel: wheel_bg.png (ring + centre) and wheel_sel0..7.png (arrow at the picked slot). Change the numbers for your own look."""
import math, os
import numpy as np
from PIL import Image, ImageDraw
S, SS = 512, 4                                   # picture size, oversampling for the arrows
K = S / 700                                      # sizes below are for a wheel 700 px wide
def build(out):
    y, x = np.mgrid[0:S, 0:S] + 0.5 - S / 2; r = np.hypot(x, y)
    im = np.zeros((S, S, 4))                     # colour 0-255, alpha 0-1
    def over(rgb, a):
        a = np.clip(a, 0, 1); n = a + im[..., 3] * (1 - a); w = np.where(n > 0, a / np.maximum(n, 1e-9), 0)[..., None]
        im[..., :3] = np.array(rgb) * w + im[..., :3] * (1 - w); im[..., 3] = n
    disc = lambda R, soft=1.0: np.clip((R - r) / soft + 0.5, 0, 1)
    RO = S / 2 - 2; RI = RO * 0.35
    over((0, 4, 26), 0.85 * disc(RO, 4) * (1 - disc(RI, 4)))                                   # the ring
    over((0, 0, 0), 0.70 * disc(122 * K))                                                      # the centre
    g = np.clip((r / (140 * K) - 0.25) / 0.75, 0, 1); over((0, 0, 0), (0.56 * (1 - g) + 0.10 * g) * disc(140 * K))  # darker towards the middle
    over((0, 0, 0), 0.22 * np.clip(1.2 - abs(r - 139 * K), 0, 1))                              # thin dark line around it
    pic = Image.fromarray(np.concatenate([im[..., :3], im[..., 3:] * 255], 2).round().astype('u1'), 'RGBA'); d = ImageDraw.Draw(pic)
    for q in range(int(S / 2 - 105 * K), int(S / 2 + 105 * K), 6): d.ellipse([q, S / 2 - 1, q + 2, S / 2 + 1], fill=(255, 255, 255, 180))
    pic.save(os.path.join(out, 'wheel_bg.png'))
    N = S * SS
    for k in range(8):
        a = math.radians(k * 45); s, c = math.sin(a), math.cos(a); big = Image.new('RGBA', (N, N), (255, 255, 255, 0))
        p = lambda out_, side: (N / 2 + (s * out_ + c * side) * K * SS, N / 2 - (c * out_ - s * side) * K * SS)
        ImageDraw.Draw(big).polygon([p(165, 0), p(139, -18), p(144, 0), p(139, 18)], fill=(255, 255, 255, 255))
        big.resize((S, S), Image.LANCZOS).save(os.path.join(out, f'wheel_sel{k}.png'))
