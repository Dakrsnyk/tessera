#!/usr/bin/env python3
"""Relecture des fonds d'écran du Store (PDG, 2026-12-29 : un léopard coupé au bord, « que ça ne se reproduise plus »).

Un fond ajouté ou modifié doit être regardé EN GRAND avant de partir : `check_swift.py` refuse le commit et la CI tant que
son empreinte n'est pas dans `scripts/wallpapers_reviewed.json`.

    python3 scripts/wallpapers_review.py sheet SORTIE.png      planche des fonds pas encore relus
    python3 scripts/wallpapers_review.py approve NOM [NOM...]  à lancer après les avoir regardés

À refuser : un sujet (animal, visage, statue, objet) coupé par un bord, déformé ou collé au bord ; du texte ou une marque.
Un motif, une matière ou un paysage peut sortir du cadre. Un recadrage se choisit à l'œil, jamais « au centre » d'office.
"""
import glob
import hashlib
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REGISTER = os.path.join(ROOT, "scripts", "wallpapers_reviewed.json")


def wallpapers():
    """{name: path} of the full-size pictures."""
    paths = glob.glob(os.path.join(ROOT, "App", "Assets.xcassets", "Wallpapers", "wp-photo-*.imageset", "*.jpg"))
    return {os.path.basename(p)[:-4]: p for p in sorted(paths) if not p.endswith("-thumb.jpg")}


def digest(path):
    with open(path, "rb") as file:
        return hashlib.sha256(file.read()).hexdigest()[:16]


def register():
    if not os.path.exists(REGISTER):
        return {}
    with open(REGISTER, encoding="utf-8") as file:
        return json.load(file)


def pending():
    seen = register()
    return [name for name, path in wallpapers().items() if seen.get(name) != digest(path)]


def main():
    command, names = (sys.argv[1:2] or [""])[0], sys.argv[2:]
    if command == "sheet" and names:
        from PIL import Image, ImageDraw
        todo, paths = pending(), wallpapers()
        if not todo:
            return print("rien à relire")
        columns, width, height = min(len(todo), 6), 330, 718
        sheet = Image.new("RGB", (columns * (width + 8), ((len(todo) - 1) // columns + 1) * (height + 24)), "white")
        draw = ImageDraw.Draw(sheet)
        for index, name in enumerate(todo):
            x, y = index % columns * (width + 8), index // columns * (height + 24)
            draw.text((x + 2, y + 4), name, fill="black")
            sheet.paste(Image.open(paths[name]).convert("RGB").resize((width, height)), (x, y + 20))
        sheet.save(names[0])
        print(f"{len(todo)} à relire : {names[0]}")
    elif command == "approve" and names:
        paths, seen = wallpapers(), register()
        for name in names:
            if name not in paths:
                sys.exit(f"inconnu : {name}")
            seen[name] = digest(paths[name])
        seen = {name: value for name, value in sorted(seen.items()) if name in paths}
        with open(REGISTER, "w", encoding="utf-8", newline="\n") as file:
            file.write(json.dumps(seen, indent=1) + "\n")
        print(f"{len(names)} relu(s), {len(pending())} restant(s)")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
