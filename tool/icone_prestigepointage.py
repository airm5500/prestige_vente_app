#!/usr/bin/env python3
# Génère l'icône de Prestige Pointage (1.5.3), dans le style de Prestige Mobile V3 (assets/icon/icon_v3.png) :
# boule vert sarcelle brillante en relief (disque 3D, tranche vers le bas à gauche, ombre douce), horloge blanche
# en relief (cadran + aiguilles, même rendu que le chariot de V3) et pastille ambre cochée en haut à droite
# (à la place du badge « V3 »). Dessin à 2048 px puis réduction LANCZOS.
#
#   python3 tool/icone_prestigepointage.py [dossier_export]     (Pillow requis)
#
# Écrit :
#   android/app/src/pointage/res/mipmap-*/launcher_icon.png, launcher_icon_round.png (transparents),
#   android/app/src/pointage/res/mipmap-*/launcher_icon_foreground.png (icône adaptative : dessin dans le
#     cercle de sécurité de 66 dp sur 108 dp ; fond blanc @color/launcher_icon_background),
#   ios/Runner/Assets.xcassets/AppIconPointage.appiconset/Icon-Pointage-1024.png (RGB, fond blanc plein, sans alpha),
#   assets/icon/icon_pointage.png (512, transparent),
#   et, si un dossier d'export est donné : icone_prestige_pointage_v3_512.png et _1024.png (RGB, fond blanc).
import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SS = 4  # sur-échantillonnage : dessin en 512 unités × 4 = 2048 px
N = 512 * SS

# Couleurs
SARCELLE_CLAIR = (64, 222, 200)
SARCELLE = (0, 178, 158)
SARCELLE_FONCE = (0, 138, 124)
TRANCHE_HAUT = (8, 98, 90)
TRANCHE_BAS = (10, 62, 60)
AMBRE = (245, 158, 11)
AMBRE_FONCE = (217, 119, 6)

# Géométrie (unités 512)
BOULE = (274, 236)
RAYON = 234
TRANCHE = (-22, 24)
HORLOGE = (264, 246)
R_CADRAN = 134
EP = 32  # épaisseur des traits blancs
RELIEF = (-6, 8)  # tranche grise du dessin blanc
PASTILLE = (432, 80)
R_PASTILLE = 64


def u(v):
    return v * SS


def disque(masque, c, r, val=255):
    ImageDraw.Draw(masque).ellipse([u(c[0] - r), u(c[1] - r), u(c[0] + r), u(c[1] + r)], fill=val)


def degrade_radial(taille, centre, rayon, arrets):
    """Dégradé radial (centre/rayon en px) ; arrets = [(t, (r,g,b)), ...] t croissant."""
    w, h = taille
    petit = 256
    k = petit / w
    im = Image.new('RGB', (petit, petit))
    px = im.load()
    for y in range(petit):
        for x in range(petit):
            d = math.hypot(x / k - centre[0], y / k - centre[1]) / rayon
            for i in range(len(arrets) - 1):
                t0, c0 = arrets[i]
                t1, c1 = arrets[i + 1]
                if d <= t1 or i == len(arrets) - 2:
                    f = min(max((d - t0) / (t1 - t0), 0), 1)
                    px[x, y] = tuple(round(c0[j] + (c1[j] - c0[j]) * f) for j in range(3))
                    break
    return im.resize(taille, Image.BICUBIC)


def degrade_lineaire(taille, a, b, c0, c1):
    """Dégradé linéaire du point a (couleur c0) au point b (couleur c1), en px."""
    w, h = taille
    petit = 128
    k = petit / w
    im = Image.new('RGB', (petit, petit))
    px = im.load()
    dx, dy = b[0] - a[0], b[1] - a[1]
    l2 = dx * dx + dy * dy
    for y in range(petit):
        for x in range(petit):
            t = ((x / k - a[0]) * dx + (y / k - a[1]) * dy) / l2
            t = min(max(t, 0), 1)
            px[x, y] = tuple(round(c0[j] + (c1[j] - c0[j]) * t) for j in range(3))
    return im.resize(taille, Image.BICUBIC)


def decaler(masque, dx, dy):
    return ImageChops.offset(masque, round(u(dx)), round(u(dy)))


def extrusion(masque, vecteur, pas=24):
    """Union du masque décalé le long du vecteur (unités 512)."""
    m = Image.new('L', masque.size, 0)
    for i in range(1, pas + 1):
        t = i / pas
        m = ImageChops.lighter(m, decaler(masque, vecteur[0] * t, vecteur[1] * t))
    return m


def trait(d, a, b, ep, val=255):
    d.line([u(a[0]), u(a[1]), u(b[0]), u(b[1])], fill=val, width=round(u(ep)))
    for p in (a, b):
        d.ellipse([u(p[0] - ep / 2), u(p[1] - ep / 2), u(p[0] + ep / 2), u(p[1] + ep / 2)], fill=val)


def masque_horloge():
    m = Image.new('L', (N, N), 0)
    d = ImageDraw.Draw(m)
    cx, cy = HORLOGE
    d.ellipse([u(cx - R_CADRAN), u(cy - R_CADRAN), u(cx + R_CADRAN), u(cy + R_CADRAN)], fill=255)
    r2 = R_CADRAN - EP
    d.ellipse([u(cx - r2), u(cy - r2), u(cx + r2), u(cy + r2)], fill=0)
    # aiguilles : petite vers 12 h, grande vers 3 h (« L » du pointage)
    trait(d, (cx, cy), (cx, cy - 66), EP)
    trait(d, (cx, cy), (cx + 58, cy + 2), EP)
    d.ellipse([u(cx - 24), u(cy - 24), u(cx + 24), u(cy + 24)], fill=255)
    return m


def masque_coche(c, r):
    m = Image.new('L', (N, N), 0)
    d = ImageDraw.Draw(m)
    ep = r * 0.30
    p1 = (c[0] - r * 0.48, c[1] + r * 0.02)
    p2 = (c[0] - r * 0.12, c[1] + r * 0.38)
    p3 = (c[0] + r * 0.50, c[1] - r * 0.34)
    trait(d, p1, p2, ep)
    trait(d, p2, p3, ep)
    return m


def coller(fond, couleur, masque):
    """Peint `couleur` (RGB ou image) sur fond RGBA selon `masque` (L)."""
    if isinstance(couleur, tuple):
        couleur = Image.new('RGB', fond.size, couleur)
    calque = couleur.convert('RGBA')
    calque.putalpha(masque)
    fond.alpha_composite(calque)


def ombre(fond, masque, dx, dy, flou, opacite, couleur=(0, 0, 0)):
    m = decaler(masque, dx, dy).filter(ImageFilter.GaussianBlur(u(flou)))
    m = m.point(lambda v: round(v * opacite))
    coller(fond, couleur, m)


def dessin():
    im = Image.new('RGBA', (N, N), (0, 0, 0, 0))
    face = Image.new('L', (N, N), 0)
    disque(face, BOULE, RAYON)
    tranche = extrusion(face, TRANCHE, 32)

    # 1. ombre portée douce sous la boule
    ombre(im, ImageChops.lighter(face, tranche), -6, 10, 9, 0.35, (0, 30, 28))
    # 2. tranche du disque (plus sombre en bas à gauche)
    coller(im, degrade_lineaire((N, N), (u(380), u(120)), (u(120), u(470)), TRANCHE_HAUT, TRANCHE_BAS), tranche)
    # 3. face avant : dégradé radial, lumière en haut à gauche
    grad = degrade_radial((N, N), (u(BOULE[0] - 95), u(BOULE[1] - 125)), u(RAYON * 1.7),
                          [(0, SARCELLE_CLAIR), (0.35, SARCELLE), (1.0, SARCELLE_FONCE)])
    coller(im, grad, face)
    # liseré clair au bord haut de la face (arête éclairée)
    bord = ImageChops.subtract(face, decaler(face, 3, 4)).filter(ImageFilter.GaussianBlur(u(1.5)))
    coller(im, (170, 245, 233), bord.point(lambda v: round(v * 0.55)))
    # reflet brillant (ellipse floue en haut à gauche)
    reflet = Image.new('L', (N, N), 0)
    ImageDraw.Draw(reflet).ellipse([u(110), u(40), u(330), u(150)], fill=255)
    reflet = ImageChops.multiply(reflet.filter(ImageFilter.GaussianBlur(u(28))), face)
    coller(im, (255, 255, 255), reflet.point(lambda v: round(v * 0.30)))

    # 4. horloge blanche en relief
    hm = masque_horloge()
    relief = extrusion(hm, RELIEF, 12)
    ombre(im, ImageChops.lighter(hm, relief), -9, 13, 7, 0.38, (0, 40, 36))
    coller(im, degrade_lineaire((N, N), (u(300), u(150)), (u(200), u(390)), (214, 226, 228), (160, 178, 182)), relief)
    blanc = degrade_lineaire((N, N), (u(200), u(110)), (u(320), u(390)), (255, 255, 255), (236, 241, 243))
    coller(im, blanc, hm)
    # biseau doux : ombre interne le long des arêtes basses (rendu « gonflé » du chariot de V3)
    biseau = ImageChops.multiply(hm, ImageChops.invert(decaler(hm, 4, -5).filter(ImageFilter.GaussianBlur(u(4)))))
    coller(im, (178, 196, 202), biseau.filter(ImageFilter.GaussianBlur(u(1.5))).point(lambda v: round(v * 0.55)))

    # 5. pastille ambre cochée (en haut à droite, comme le badge « V3 »)
    pm = Image.new('L', (N, N), 0)
    disque(pm, PASTILLE, R_PASTILLE + 9)  # liseré blanc
    ombre(im, pm, -4, 6, 6, 0.35)
    coller(im, (255, 255, 255), pm)
    pi = Image.new('L', (N, N), 0)
    disque(pi, PASTILLE, R_PASTILLE)
    coller(im, degrade_lineaire((N, N), (u(PASTILLE[0]), u(PASTILLE[1] - R_PASTILLE)),
                                (u(PASTILLE[0]), u(PASTILLE[1] + R_PASTILLE)), (251, 176, 36), AMBRE_FONCE), pi)
    cm = masque_coche(PASTILLE, R_PASTILLE)
    ombre(im, cm, -2, 3, 2.5, 0.30, (120, 53, 15))
    coller(im, (255, 255, 255), cm)
    return im


def reduire(im, t):
    return im.resize((t, t), Image.LANCZOS)


def sur_fond_blanc(im, echelle=1.0):
    """Fond blanc plein (RGB, sans alpha), dessin centré à `echelle` du cadre."""
    fond = Image.new('RGBA', im.size, (255, 255, 255, 255))
    t = round(im.width * echelle)
    d = im.resize((t, t), Image.LANCZOS)
    o = (im.width - t) // 2
    fond.alpha_composite(d, (o, o))
    return fond.convert('RGB')


def avant_plan(im, taille):
    """Avant-plan adaptatif 108 dp : tout le dessin tient dans le cercle de sécurité (66 dp de diamètre)."""
    a = im.getchannel('A')
    px = a.resize((256, 256), Image.BILINEAR).load()
    rmax = 0
    for y in range(256):
        for x in range(256):
            if px[x, y] > 8:
                rmax = max(rmax, math.hypot(x + 0.5 - 128, y + 0.5 - 128))
    rmax = rmax / 128 * (N / 2)  # en px de dessin
    k = (33 / 108 * taille) / rmax  # rayon de sécurité 33 dp
    t = round(N * k)
    d = im.resize((t, t), Image.LANCZOS)
    fond = Image.new('RGBA', (taille, taille), (0, 0, 0, 0))
    o = (taille - t) // 2
    fond.alpha_composite(d, (o, o))
    return fond


def main():
    racine = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    im = dessin()
    res = os.path.join(racine, 'android/app/src/pointage/res')
    for dens, t in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
        d = os.path.join(res, 'mipmap-' + dens)
        os.makedirs(d, exist_ok=True)
        r = reduire(im, t)
        r.save(os.path.join(d, 'launcher_icon.png'), optimize=True)
        r.save(os.path.join(d, 'launcher_icon_round.png'), optimize=True)
        avant_plan(im, t * 108 // 48).save(os.path.join(d, 'launcher_icon_foreground.png'), optimize=True)
    # iOS : 1024 opaque, dessin à 86 % sur fond blanc plein cadre (comme AppIconMobile)
    ios = sur_fond_blanc(reduire(im, 1024), 0.86)
    ios.save(os.path.join(racine, 'ios/Runner/Assets.xcassets/AppIconPointage.appiconset/Icon-Pointage-1024.png'),
             optimize=True)
    reduire(im, 512).save(os.path.join(racine, 'assets/icon/icon_pointage.png'), optimize=True)
    if len(sys.argv) > 1:
        os.makedirs(sys.argv[1], exist_ok=True)
        for t in (512, 1024):
            sur_fond_blanc(reduire(im, t), 0.86).save(
                os.path.join(sys.argv[1], 'icone_prestige_pointage_v3_%d.png' % t), optimize=True)


if __name__ == '__main__':
    main()
