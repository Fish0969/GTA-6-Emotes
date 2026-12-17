"""All texts of the wheel as pictures (VISE's own font loading lost letters): strings -> PNG sheets + a Lua table {sheet, x, y, w}.
Cells are CH px high; the script draws them at any size through a clip rectangle, as the icons."""
import os, hashlib
from PIL import Image, ImageDraw, ImageFont, ImageFilter
W, H, CH, PX = 2048, 2048, 64, 46
def build(strings, font, out, prefix='text'):
    f = ImageFont.truetype(font, PX); sheets, pos = [], {}; x = W; y = H; im = None
    for s in dict.fromkeys(strings):
        w = int(f.getlength(s)) + 16; assert w <= W, s
        if x + w > W: x = 0; y += CH
        if y + CH > H: im = Image.new('RGBA', (W, H), (255, 255, 255, 0)); sheets.append(im); x = y = 0
        c = Image.new('RGBA', (w, CH), (0, 0, 0, 0)); d = ImageDraw.Draw(c)
        sh = Image.new('L', (w, CH), 0); ImageDraw.Draw(sh).text((8 + 2, CH / 2 + 3), s, font=f, fill=190, anchor='lm'); sh = sh.filter(ImageFilter.GaussianBlur(1.6))
        c.paste((0, 0, 0, 255), (0, 0), sh); c = Image.composite(c, Image.new('RGBA', (w, CH), (0, 0, 0, 0)), sh) if 0 else c
        c.putalpha(sh); t = Image.new('RGBA', (w, CH), (255, 255, 255, 0)); ImageDraw.Draw(t).text((8, CH / 2), s, font=f, fill=(255, 255, 255, 255), anchor='lm')
        im.paste(Image.alpha_composite(c, t), (x, y)); pos[s] = (len(sheets), x, y, w); x += w
    names = []
    for k, i in enumerate(sheets):
        p = os.path.join(out, '_text.png'); i = i.crop((0, 0, W, H)); i.save(p); n = f'{prefix}{k}_' + hashlib.md5(open(p, 'rb').read()).hexdigest()[:6] + '.png'; os.replace(p, os.path.join(out, n)); names.append(n)
    for n in os.listdir(out):
        if n.startswith(prefix) and n.endswith('.png') and n not in names: os.remove(os.path.join(out, n))
    return names, pos
