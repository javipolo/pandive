"""Frames raw phone screenshots for the Google Play listing.

Usage: python3 scripts/play-screenshots.py <raw dir> fastlane/metadata/android
Raw files are <lang>_<n>.png (adb exec-out screencap -p), lang in en/es/ca/fr/eu,
n: 1 dive list, 2 dive detail, 3 sites map, 4 sites, 5 stats, 6 gas planner,
7 trip route map.
Writes a 1080x1920 JPEG per screen: gradient, caption, rounded screenshot.
"""
import sys, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
shots, out = sys.argv[1], sys.argv[2]
W, H, TOP = 1080, 1920, 330
LOC = {'en': 'en-US', 'es': 'es-ES', 'ca': 'ca', 'fr': 'fr-FR', 'eu': 'eu-ES'}
# (raw shot, bottom crop, caption per language)
SEQ = [
 ('1', 2092, {'en': 'Your whole logbook, always with you', 'es': 'Todo tu logbook, siempre contigo', 'ca': 'Tot el teu logbook, sempre amb tu', 'fr': 'Tout votre carnet, toujours avec vous', 'eu': 'Zure koaderno osoa, beti zurekin'}),
 ('2', 2092, {'en': 'Full profile, deco and gases', 'es': 'Perfil completo, deco y gases', 'ca': 'Perfil complet, deco i gasos', 'fr': 'Profil complet, déco et gaz', 'eu': 'Profil osoa, deskonpresioa eta gasak'}),
 ('5', 1905, {'en': 'Stats and personal records', 'es': 'Estadísticas y récords personales', 'ca': 'Estadístiques i rècords personals', 'fr': 'Statistiques et records personnels', 'eu': 'Estatistikak eta errekor pertsonalak'}),
 ('3', 2092, {'en': 'All your dive sites on the map', 'es': 'Todos tus puntos de buceo en el mapa', 'ca': "Tots els teus punts d'immersió al mapa", 'fr': 'Tous vos sites de plongée sur la carte', 'eu': 'Zure murgilketa-gune guztiak mapan'}),
 ('7', 2092, {'en': 'Follow the route of your trips', 'es': 'La ruta de tus viajes en el mapa', 'ca': 'La ruta dels teus viatges al mapa', 'fr': "L'itinéraire de vos voyages sur la carte", 'eu': 'Zure bidaien ibilbidea mapan'}),
 ('6', 2092, {'en': 'How much gas do I need?', 'es': '¿Cuánto gas necesito?', 'ca': 'Quant de gas necessito?', 'fr': 'De combien de gaz ai-je besoin ?', 'eu': 'Zenbat gas behar dut?'}),
 ('4', 2092, {'en': 'Sites, buddies and trips, organised', 'es': 'Puntos, compañeros y viajes, organizados', 'ca': 'Punts, companys i viatges, ordenats', 'fr': 'Sites, binômes et voyages, organisés', 'eu': 'Guneak, lagunak eta bidaiak, antolatuta'}),
]
font = ImageFont.truetype('/usr/share/fonts/rsms-inter-fonts/Inter-Bold.ttf', 66)
def bg():
    im = Image.new('RGB', (W, H)); d = ImageDraw.Draw(im)
    a, b = (40, 190, 250), (10, 70, 170)
    for y in range(H):
        t = y / (H - 1); d.line([(0, y), (W, y)], fill=tuple(int(p + (q - p) * t) for p, q in zip(a, b)))
    return im
def wrap(d, text):
    words, lines, cur = text.split(), [], ''
    for w in words:
        c = (cur + ' ' + w).strip()
        if d.textlength(c, font=font) > 940 and cur: lines.append(cur); cur = w
        else: cur = c
    return lines + [cur]
for lang, loc in LOC.items():
    dst = os.path.join(out, loc, 'images', 'phoneScreenshots'); os.makedirs(dst, exist_ok=True)
    for i, (n, bottom, caps) in enumerate(SEQ, 1):
        shot = Image.open(os.path.join(shots, f'{lang}_{n}.png')).convert('RGB').crop((0, 135, 960, bottom))
        h = H - TOP - 70; s = h / shot.height; w = round(shot.width * s)
        shot = shot.resize((w, h), Image.LANCZOS)
        im = bg(); x = (W - w) // 2
        sh = Image.new('L', (W, H), 0); ImageDraw.Draw(sh).rounded_rectangle([x + 8, TOP + 14, x + w + 8, TOP + h + 14], 40, fill=140)
        im.paste((5, 30, 80), (0, 0), sh.filter(ImageFilter.GaussianBlur(18)))
        m = Image.new('L', (w, h), 0); ImageDraw.Draw(m).rounded_rectangle([0, 0, w - 1, h - 1], 40, fill=255)
        im.paste(shot, (x, TOP), m)
        d = ImageDraw.Draw(im); lines = wrap(d, caps[lang]); lh = 82
        y0 = (TOP - lh * len(lines)) // 2 + 4
        for k, ln in enumerate(lines):
            d.text((W / 2, y0 + k * lh), ln, font=font, fill='white', anchor='ma')
        im.save(os.path.join(dst, f'{i}_{loc}.jpg'), quality=90)
