# Préparation des 45 fonds du 2026-12-29 (gardée pour refaire un lot) : JPEG 1206x2622 + vignette 536 px, imagesets et lignes
# Swift du catalogue, ajoutées à la fin de chaque ambiance. Les sources vivent hors de git, sur l'ordinateur du PDG.
import json, os, re
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageStat
P = 'C:/Users/Etudiant/Documents/GitHub/ardane-hq/workspace/marketing/styles-lib/fonds-pro/pro-%02d.jpg'
F = 'C:/Users/Etudiant/Documents/GitHub/tessera/pub/fonds-ecran/'
A = 'App/Assets.xcassets/Wallpapers/'
SWIFT = 'App/Screens/Explore/WallpaperCollection.swift'
# (source, nom final, ambiance, gratuit). Refusés par le PDG : A3, A13, A19, A20, B17. B27 était déjà dans l'app (holographique-3).
L = [(P % n, name + '-1', cat, free) for n, name, cat, free in [
    (1, 'voile-indigo', 'night', False), (2, 'voile-nacre', 'soft', False), (4, 'alu-brosse', 'mono', False),
    (5, 'soie-marine', 'night', False), (6, 'flammes-satin', 'texture', True), (7, 'aurore-verte', 'night', False),
    (8, 'billes-pastel', 'soft', False), (9, 'prisme-verre', 'texture', False), (10, 'vagues-nuit', 'night', True),
    (11, 'neon-rubans', 'night', False), (12, 'peche-lumiere', 'soft', True), (14, 'metal-liquide', 'texture', False),
    (15, 'spirale-violette', 'night', False), (16, 'dunes-dorees', 'sea', True), (17, 'bleu-flou', 'soft', False),
    (18, 'formes-sauge', 'texture', False), (21, 'courbes-noires', 'night', False), (22, 'vagues-turquoise', 'sea', False),
    (23, 'papier-ivoire', 'soft', True), (24, 'spirale-verte', 'night', False)]]
L += [(F + '001/' + n + '.png', n, cat, free) for n, cat, free in [
    ('cuir-gaufre-2', 'texture', False), ('dentelle-mauve-2', 'soft', False), ('foret-brume-2', 'forest', True),
    ('foret-noire-or-2', 'forest', False), ('leopard-nb-2', 'mono', False), ('mer-crepuscule-2', 'sea', False),
    ('noeuds-roses-2', 'soft', False), ('nuages-nb-2', 'mono', True), ('orage-violet-2', 'night', False),
    ('peinture-epaisse-1', 'texture', True), ('peinture-epaisse-2', 'texture', False), ('collage-rose-1', 'soft', False)]]
L += [(F + '002/' + n + '.png', n, cat, False) for n, cat in [
    ('bibliotheque-1', 'texture'), ('bibliotheque-2', 'texture'), ('holographique-1', 'soft'), ('mousse-foret-2', 'forest')]]
L += [(F + '003-decembre/' + s + '.png', n, cat, free) for s, n, cat, free in [
    ('lune-1', 'lune-neige-1', 'cosmos', True), ('lune-2', 'lune-neige-2', 'cosmos', False), ('lune-3', 'lune-neige-3', 'cosmos', False),
    ('vernis-rose-1', 'satin-rose-3', 'soft', False)]]
L += [(F + 'espace-2026-12-15/' + s + '.png', n, cat, free) for s, n, cat, free in [
    ('neb-2', 'nebuleuse-nb-2', 'cosmos', True), ('neb-3', 'nebuleuse-nb-3', 'cosmos', False), ('neb-4', 'nebuleuse-nb-4', 'cosmos', False),
    ('verrou-1', 'rubans-nuit-1', 'night', False), ('verrou-2', 'rubans-ambre-1', 'soft', False)]]
W, H = 1206, 2622


def contents(fn):
    return json.dumps({"images": [{"filename": fn, "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}, indent=2) + "\n"


def prepare(item):
    src, n, cat, free = item
    name = 'wp-photo-' + n
    im = Image.open(src).convert('RGB')
    w, h = im.size
    tw = round(h * W / H)
    if tw < w:
        x = (w - tw) // 2
        im = im.crop((x, 0, x + tw, h))
    elif tw > w:
        th = round(w * H / W)
        y = (h - th) // 2
        im = im.crop((0, y, w, y + th))
    im = im.resize((W, H), Image.LANCZOS)
    for suffix, img in (('', im), ('-thumb', im.resize((536, round(536 * H / W)), Image.LANCZOS))):
        d = A + name + suffix + '.imageset/'
        os.makedirs(d)
        img.save(d + name + suffix + '.jpg', quality=82, optimize=True, progressive=False)
        with open(d + 'Contents.json', 'w', newline='\n') as f:
            f.write(contents(name + suffix + '.jpg'))
    top, bottom = ('%02X%02X%02X' % tuple(int(v) for v in ImageStat.Stat(im.crop(box)).mean)
                   for box in ((0, 0, W, H // 2), (0, H // 2, W, H)))
    return cat, f'        add(.{cat}, .photo("{name}"), ["{top}", "{bottom}"]' + (', free: true' if free else '') + ')'


if __name__ == '__main__':
    for _, n, _, _ in L:
        assert not os.path.exists(A + 'wp-photo-' + n + '.imageset'), n
    with ThreadPoolExecutor(4) as pool:
        rows = list(pool.map(prepare, L))
    lines = open(SWIFT, encoding='utf8').read().split('\n')
    for cat in ['sea', 'mono', 'soft', 'night', 'forest', 'texture', 'cosmos']:
        new = [r for c, r in rows if c == cat]
        at = [i for i, l in enumerate(lines) if l.startswith(f'        add(.{cat}, ')] or [i for i, l in enumerate(lines) if l.startswith('        add(.')]
        lines[at[-1] + 1:at[-1] + 1] = new
    open(SWIFT, 'w', encoding='utf8', newline='\n').write('\n'.join(lines))
    every = [l for l in lines if l.startswith('        add(.')]
    print(len(L), 'nouveaux ;', len(every), 'en tout ;', sum('free: true' in l for l in every), 'gratuits')
