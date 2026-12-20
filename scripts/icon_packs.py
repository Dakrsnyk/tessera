"""Packs d'icônes d'Ardane : 40 symboles originaux (aucun logo de marque, aucun SF Symbol), déclinés en packs.

    python scripts/icon_packs.py sheets <dossier>    # planches PNG (apercu, pack-…)
    python scripts/icon_packs.py export              # images de l'app : App/Assets.xcassets/IconPacks
    CHROME=<chemin de chrome.exe> si Chrome est ailleurs

Un symbole = (corps fermé, détails, traits extérieurs) dans une boîte 100 x 100. Pack « plein » : corps rempli, détails
évidés ; pack « trait » : tout au trait.
"""
import json, math, os, subprocess, sys, tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
WALL = ROOT / "App/Assets.xcassets/Wallpapers"
CHROME = os.environ.get("CHROME", r"C:\Program Files\Google\Chrome\Application\chrome.exe")


def P(d): return f'<path d="{d}"/>'
def C(x, y, r): return f'<circle cx="{x}" cy="{y}" r="{r}"/>'
def R(x, y, w, h, r=6): return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}"/>'
def DOT(x, y, r=3.4): return f'<circle cx="{x}" cy="{y}" r="{r}" class="dot"/>'


def gear():
    pts, n = [], 8
    for i in range(n):
        a = 2 * math.pi * i / n - math.pi / 2
        for da, r in ((-.27, 26), (-.17, 35), (.17, 35), (.27, 26)):
            pts.append(f"{50 + r * math.cos(a + da):.1f} {50 + r * math.sin(a + da):.1f}")
    return P("M" + " L".join(pts) + "Z")


CLOUD = "M32 70 A15 15 0 0 1 31 40 A20 20 0 0 1 69 37 A16.5 16.5 0 0 1 69 70 Z"
# clé : (nom affiché, corps, détails, extérieur)
S = {
 "phone": ("Téléphone", P("M33 19 L42 21 L46 37 L38 43 C42 51 49 58 57 62 L63 54 L79 58 L81 67 C81 75 75 81 67 81 C41 78 22 59 19 33 C19 25 25 19 33 19 Z"), "", ""),
 "message": ("Messages", P("M30 22 H70 A12 12 0 0 1 82 34 V56 A12 12 0 0 1 70 68 H48 L33 81 V68 H30 A12 12 0 0 1 18 56 V34 A12 12 0 0 1 30 22 Z"), P("M34 39 H66 M34 52 H54"), ""),
 "chat": ("Discussion", P("M50 19 A31 29 0 1 1 36 74 L21 80 L25 66 A31 29 0 0 1 50 19 Z"), DOT(37, 48, 4) + DOT(50, 48, 4) + DOT(63, 48, 4), ""),
 "mail": ("Courriel", R(17, 26, 66, 48, 9), P("M23 34 L50 55 L77 34"), ""),
 "video": ("Appel vidéo", R(15, 30, 47, 40, 10) + P("M70 45 L84 36 V64 L70 55 Z"), "", ""),
 "people": ("Amis", C(39, 35, 12) + P("M17 75 C17 60 27 54 39 54 C51 54 61 60 61 75 Z"), "", P("M62 25 A11 11 0 0 1 62 46 M69 56 C78 59 83 65 83 75")),
 "camera": ("Appareil photo", P("M27 32 H35 L40 23 H60 L65 32 H73 A10 10 0 0 1 83 42 V66 A10 10 0 0 1 73 76 H27 A10 10 0 0 1 17 66 V42 A10 10 0 0 1 27 32 Z"), C(50, 53, 12.5), ""),
 "photos": ("Photos", R(19, 21, 62, 58, 10), P("M23 70 L41 49 L53 62 L62 53 L77 69") + C(63, 37, 5), ""),
 "clapper": ("Montage", R(18, 42, 64, 38, 7) + P("M18 36 L78 20 L81 30 L21 46 Z"), P("M34 33 L41 39 M52 28 L59 34") + P("M45 53 L58 61 L45 69 Z"), ""),
 "play": ("Vidéos", C(50, 50, 32), P("M43 37 L64 50 L43 63 Z"), ""),
 "music": ("Musique", C(32, 69, 10) + C(68, 62, 10), "", P("M42 69 V31 L78 23 V62 M42 43 L78 35")),
 "headphones": ("Écoute", R(19, 52, 14, 27, 6) + R(67, 52, 14, 27, 6), "", P("M21 54 V48 A29 29 0 0 1 79 48 V54")),
 "mic": ("Balados", R(38, 17, 24, 42, 12), "", P("M26 48 A24 24 0 0 0 74 48 M50 72 V83 M38 83 H62")),
 "calendar": ("Calendrier", R(19, 24, 62, 57, 10), P("M24 42 H76") + DOT(36, 55) + DOT(50, 55) + DOT(64, 55) + DOT(36, 68) + DOT(50, 68), P("M35 16 V28 M65 16 V28")),
 "clock": ("Horloge", C(50, 50, 32), P("M50 31 V50 L63 58"), ""),
 "weather": ("Météo", P("M38 76 A13 13 0 0 1 38 50 A18 18 0 0 1 72 49 A13.5 13.5 0 0 1 72 76 Z"), "", P("M24 47 A15 15 0 1 1 49 30 M34 11 V15 M14 36 H10 M18 19 L15 16 M53 17 L50 20")),
 "pin": ("Plans", P("M50 85 C34 66 25 55 25 42 A25 25 0 0 1 75 42 C75 55 66 66 50 85 Z"), C(50, 42, 8.5), ""),
 "globe": ("Navigateur", C(50, 50, 32), P("M18 50 H82 M50 18 C34 34 34 66 50 82 M50 18 C66 34 66 66 50 82"), ""),
 "search": ("Recherche", C(44, 44, 24), P("M32 43 A12 12 0 0 1 43 32"), P("M62 62 L81 81")),
 "notes": ("Notes", P("M30 17 H58 L76 35 V73 A10 10 0 0 1 66 83 H34 A10 10 0 0 1 24 73 V23 A6 6 0 0 1 30 17 Z"), P("M57 19 V36 H74 M36 50 H62 M36 64 H54"), ""),
 "tasks": ("Tâches", R(20, 20, 60, 60, 13), P("M35 51 L46 62 L66 39"), ""),
 "folder": ("Fichiers", P("M27 25 H42 L50 34 H73 A10 10 0 0 1 83 44 V66 A10 10 0 0 1 73 76 H27 A10 10 0 0 1 17 66 V35 A10 10 0 0 1 27 25 Z"), P("M22 47 H78"), ""),
 "cloud": ("Nuage", P(CLOUD), "", ""),
 "book": ("Livres", P("M50 31 C40 23 29 22 17 24 V73 C29 71 40 72 50 80 C60 72 71 71 83 73 V24 C71 22 60 23 50 31 Z"), P("M50 33 V76"), ""),
 "news": ("Actualités", R(17, 23, 66, 55, 8), P("M29 36 H71 M54 50 H71 M54 64 H71") + R(29, 49, 15, 16, 2), ""),
 "bag": ("Boutique", P("M25 35 H75 L80 73 A9 9 0 0 1 71 83 H29 A9 9 0 0 1 20 73 Z"), DOT(37, 47) + DOT(63, 47), P("M36 33 A14 14 0 0 1 64 33")),
 "card": ("Paiement", R(16, 27, 68, 46, 9), P("M21 43 H79 M28 60 H42"), ""),
 "bank": ("Banque", P("M50 17 L82 37 H18 Z") + R(18, 73, 64, 8, 2), "", P("M29 45 V66 M43 45 V66 M57 45 V66 M71 45 V66")),
 "chart": ("Bourse", R(19, 51, 15, 29, 4) + R(43, 38, 15, 42, 4) + R(67, 24, 15, 56, 4), "", P("M19 36 L40 20")),
 "calculator": ("Calculatrice", R(24, 16, 52, 68, 10), P("M36 32 H64") + DOT(37, 49) + DOT(50, 49) + DOT(63, 49) + DOT(37, 61) + DOT(50, 61) + DOT(63, 61) + DOT(37, 73) + DOT(50, 73) + DOT(63, 73), ""),
 "heart": ("Santé", P("M50 81 C29 65 17 53 17 39 A17 17 0 0 1 50 33 A17 17 0 0 1 83 39 C83 53 71 65 50 81 Z"), P("M26 49 H39 L45 38 L54 59 L60 49 H74"), ""),
 "dumbbell": ("Sport", R(24, 28, 13, 44, 5) + R(63, 28, 13, 44, 5), "", P("M39 50 H61 M15 41 V59 M85 41 V59")),
 "food": ("Repas", P("M66 18 C76 24 78 42 73 53 H66 Z"), "", P("M66 53 V83 M36 45 V83 M24 18 V33 A12 12 0 0 0 48 33 V18 M36 18 V44")),
 "car": ("Transport", P("M29 27 H71 L78 45 C82 47 84 50 84 54 V70 H16 V54 C16 50 18 47 22 45 Z"), P("M28 46 H72") + DOT(30, 58, 4) + DOT(70, 58, 4), P("M25 73 V80 M75 73 V80")),
 "plane": ("Voyage", P("M50 14 C55 14 57 21 57 28 V40 L85 57 V65 L57 57 V72 L66 79 V85 L50 81 L34 85 V79 L43 72 V57 L15 65 V57 L43 40 V28 C43 21 45 14 50 14 Z"), "", ""),
 "home": ("Maison", P("M50 17 L83 45 H76 V73 A8 8 0 0 1 68 81 H32 A8 8 0 0 1 24 73 V45 H17 Z"), P("M42 80 V60 H58 V80"), ""),
 "gear": ("Réglages", gear(), C(50, 50, 10.5), ""),
 "lock": ("Mots de passe", R(22, 44, 56, 39, 10), DOT(50, 60, 5) + P("M50 62 V70"), P("M33 42 V34 A17 17 0 0 1 67 34 V42")),
 "game": ("Jeux", P("M32 31 H68 C80 31 85 49 85 63 C85 76 73 78 67 67 H33 C27 78 15 76 15 63 C15 49 20 31 32 31 Z"), P("M35 41 V55 M28 48 H42") + DOT(62, 53, 3.8) + DOT(70, 44, 3.8), ""),
 "spark": ("Assistant", P("M44 22 C47 43 52 48 73 51 C52 54 47 59 44 80 C41 59 36 54 15 51 C36 48 41 43 44 22 Z") + P("M73 14 C74 24 76 26 86 27 C76 28 74 30 73 40 C72 30 70 28 60 27 C70 26 72 24 73 14 Z"), "", ""),
}
assert len(S) == 40, len(S)

# Tissage sergé : U = un fil, remplacé selon la taille de l'icône.
# Pop : dix couleurs franches où un symbole blanc reste lisible (pas de jaune ni de vert clair).
POP = [("#FF5A5F", "#D81E4A"), ("#FF8A3D", "#E0531A"), ("#F2A007", "#C46A00"), ("#22B573", "#0B7F55"), ("#14A9A0", "#0A7480"),
       ("#2F9BF0", "#1560C8"), ("#5B6CF5", "#3538C4"), ("#8E5BF2", "#5F2BC0"), ("#D14BD8", "#9420A6"), ("#FF5FA2", "#D4246F")]
CARBON = ("linear-gradient(160deg,#ffffff2e,#0000 45%,#0006),"
          "conic-gradient(from 90deg,#26282c 25%,#17181b 0 50%,#26282c 0 75%,#17181b 0) 0 0/calc(U*2) calc(U*2)")
# mode, fond CSS ou texture, dégradé du symbole, trait, fond d'écran, ombre, couleur du texte, gratuit
PACKS = {
 "papier-creme": dict(name="Papier crème", free=True, line=True, bg="linear-gradient(160deg,#FBF6EC,#EFE5D3)", ink=["#4A3A2C", "#4A3A2C"], wall="ceramique-craquelee-1", shadow="none", text="#3A2E24"),
 "matcha": dict(name="Matcha", free=True, line=False, bg="linear-gradient(160deg,#DDE8C6,#B5C98F)", ink=["#3C5528", "#2C431C"], wall="degrade-sauge-1", shadow="none", text="#26351B"),
 "carbone": dict(name="Carbone", line=False, bg=CARBON, ink=["#FFFFFF", "#AEB4BC"], wall="origami-gris-graphite-2", shadow="0 2px 2px #000a", text="#fff"),
 "chrome": dict(name="Chrome liquide", line=False, tex="argent-liquide-1", tint="linear-gradient(160deg,#ffffff8c,#ffffff40)", ink=["#2A2D33", "#08090B"], wall="orage-argent-1", shadow="0 1px 0 #fffa", text="#fff"),
 "satin-rose": dict(name="Satin rose", line=True, tex="satin-rose-2", tint="linear-gradient(#d98c9680,#b9616f99)", ink=["#FFFFFF", "#FFF1EC"], wall="satin-rose-1", shadow="0 1px 3px #7a3540cc", text="#fff"),
 "bordeaux-or": dict(name="Bordeaux et or", line=False, bg="radial-gradient(circle at 25% 15%,#8E1F33,#4A0A18 75%)", ink=["#FBE7AE", "#B9852F"], wall="bordeaux-or-1", shadow="0 2px 2px #0009", text="#F7E3B4"),
 "verre-fume": dict(name="Verre fumé", line=True, bg="linear-gradient(155deg,#ffffff55,#ffffff14 45%,#00000040),#4b5058cc", ink=["#FFFFFF", "#E7ECF2"], wall="verre-fume-1", shadow="0 1px 2px #0008", text="#fff"),
 "ocean": dict(name="Océan", line=False, tex="eau-turquoise-caustiques-1", tint="linear-gradient(160deg,#0fa3b166,#06507fcc)", ink=["#FFFFFF", "#DDF6FA"], wall="glace-givre-bleu-2", shadow="0 2px 3px #03304f99", text="#fff"),
 # 2026-12-20, 2e lot (32 packs). mode : line, fill ou duo (corps en transparence + traits). hues : une teinte par icône.
 # Clair et doux
 "blanc-pur": dict(name="Blanc pur", free=True, mode="line", bg="linear-gradient(160deg,#FFFFFF,#F0F1F3)", ink=["#111214", "#2A2C30"], wall="plumes-blanches-2", shadow="none", text="#fff"),
 "lilas": dict(name="Lilas", mode="duo", bg="linear-gradient(160deg,#EBDDF7,#C9ADE6)", ink=["#5B3A86", "#46296E"], wall="degrade-lilas-2", shadow="none", text="#3C2560"),
 "nuage-rose": dict(name="Nuage rose", free=True, mode="fill", tex="nuage-coucher-pastel-1", tint="linear-gradient(160deg,#f0a7ad66,#d9738088)", ink=["#FFFFFF", "#FFEFEA"], wall="nuage-coucher-pastel-2", shadow="0 1px 3px #8a3540aa", text="#fff"),
 "nacre": dict(name="Nacre", mode="line", tex="nacre-1", tint="linear-gradient(#ffffff73,#ffffff4d)", ink=["#54496B", "#3E3554"], wall="nacre-1", shadow="none", text="#3E3554"),
 "bonbon": dict(name="Bonbon", mode="fill", hues=lambda h: (f"linear-gradient(160deg,hsl({h} 85% 90%),hsl({h} 75% 79%))", [f"hsl({h} 48% 40%)", f"hsl({h} 52% 32%)"]), wall="fleurs-sechees-pastel-1", shadow="none", text="#4A3A33"),
 "givre": dict(name="Givre", mode="duo", tex="verre-givre-1", tint="linear-gradient(160deg,#ffffff80,#cfe2f055)", ink=["#24506F", "#173B55"], wall="glace-givre-bleu-1", shadow="none", text="#fff"),
 # Sombre
 "noir-pur": dict(name="Noir pur", free=True, mode="line", bg="linear-gradient(160deg,#1B1B1D,#050506)", ink=["#FFFFFF", "#E8E8EA"], wall="satin-noir-1", shadow="none", text="#fff"),
 "ardoise": dict(name="Ardoise", free=True, mode="duo", bg="linear-gradient(160deg,#5A6673,#333C46)", ink=["#FFFFFF", "#D7DEE6"], wall="nuages-nb-1", shadow="none", text="#fff"),
 "minuit": dict(name="Minuit", mode="line", bg="radial-gradient(circle at 25% 10%,#24386B,#0B1430 75%)", ink=["#F6DFA4", "#C9983F"], wall="tweed-bleu-marine-1", shadow="none", text="#fff"),
 "etoiles": dict(name="Nuit étoilée", mode="fill", tex="mercure-etoiles-1", tint="linear-gradient(#0a143055,#0a143088)", ink=["#FFFFFF", "#C4D4F5"], wall="mercure-etoiles-1", shadow="0 0 5px #8fb2ff99", text="#fff"),
 "orage-violet": dict(name="Orage violet", mode="fill", tex="orage-violet-1", tint="linear-gradient(160deg,#6b3fa066,#2a145099)", ink=["#F4E9FF", "#CDB2F2"], wall="orage-violet-1", shadow="0 1px 3px #160628", text="#fff"),
 "satin-noir": dict(name="Satin noir", mode="fill", tex="satin-noir-1", tint="linear-gradient(#0000001a,#00000055)", ink=["#F2F2F2", "#A9ABAF"], wall="leopard-nb-1", shadow="0 2px 3px #000", text="#fff"),
 # Métal et luxe
 "marbre-or": dict(name="Marbre et or", mode="fill", tex="marbre-or-1", tint="linear-gradient(#ffffff80,#ffffff66)", ink=["#B98A35", "#7C5516"], wall="marbre-or-1", shadow="0 1px 0 #fffc", text="#4A3516"),
 "marbre-noir": dict(name="Marbre noir", mode="line", tex="marbre-noir-or-1", tint="linear-gradient(#000000b8,#000000cc)", ink=["#FBE7AE", "#C9983F"], wall="marbre-noir-or-2", shadow="0 1px 3px #000", text="#fff"),
 "champagne": dict(name="Champagne", free=True, mode="duo", bg="linear-gradient(150deg,#F7EAD6,#DDBF93 60%,#EFD9B8)", ink=["#6B4A1E", "#4E3412"], wall="champagne-or-1", shadow="none", text="#fff"),
 "emeraude-or": dict(name="Émeraude et or", mode="fill", tex="velours-emeraude-1", tint="linear-gradient(160deg,#0b5a4066,#022a1ccc)", ink=["#FBE7AE", "#BE8C33"], wall="velours-emeraude-2", shadow="0 2px 2px #0009", text="#fff"),
 "or-rose": dict(name="Or rose", mode="fill", bg="linear-gradient(145deg,#F9D9CC,#D99A86 45%,#F3C5B5 70%,#C98470)", ink=["#5E2A20", "#451B14"], wall="satin-perles-1", shadow="0 1px 0 #fff8", text="#4B2A24"),
 "holographique": dict(name="Holographique", mode="fill", tex="holographique-3", tint="linear-gradient(160deg,#ff9bd655,#8fd0ff66 50%,#c7a6ff66)", ink=["#33285C", "#1F1840"], wall="holographique-2", shadow="0 1px 0 #fff9", text="#33285C"),
 "argent-strass": dict(name="Strass argent", mode="fill", tex="sequins-argent-1", tint="linear-gradient(#20222680,#101114a6)", ink=["#FFFFFF", "#D5D9DF"], wall="sequins-argent-1", shadow="0 2px 3px #000c", text="#fff"),
 # Nature
 "sauge": dict(name="Sauge", free=True, mode="line", bg="linear-gradient(160deg,#A9B79C,#7F9273)", ink=["#FFFFFF", "#F3F7EE"], wall="papier-plisse-sauge-1", shadow="none", text="#fff"),
 "foret": dict(name="Forêt", mode="fill", tex="mousse-foret-1", tint="linear-gradient(160deg,#2f4a2688,#12210fcc)", ink=["#EAF3D2", "#B9CF8E"], wall="foret-aube-2", shadow="0 1px 3px #0009", text="#fff"),
 "terre-cuite": dict(name="Terre cuite", mode="duo", bg="linear-gradient(160deg,#D98B66,#A9502F)", ink=["#FFF3E6", "#FBDCC2"], wall="terre-cuite-arches-1", shadow="none", text="#fff"),
 "sable-dore": dict(name="Sable doré", mode="fill", tex="sable-ondule-dore-1", tint="linear-gradient(160deg,#b9803f88,#6e4218cc)", ink=["#FFF8EA", "#FCE7C4"], wall="sable-ondule-dore-2", shadow="0 1px 3px #4a2a0ccc", text="#fff"),
 "coucher-soleil": dict(name="Coucher de soleil", mode="fill", bg="linear-gradient(170deg,#FFC36B,#F5715C 55%,#8C3A7A)", ink=["#FFFFFF", "#FFEBDD"], wall="mer-crepuscule-1", shadow="0 1px 3px #7a203088", text="#fff"),
 # Matières
 "cuir-cognac": dict(name="Cuir cognac", mode="line", tex="cuir-cognac-1", tint="linear-gradient(160deg,#a85a2433,#5a2a0c80)", ink=["#FFEBD0", "#F2CB97"], wall="cuir-cognac-2", shadow="0 1px 2px #2a1004", text="#fff"),
 "noyer": dict(name="Bois de noyer", mode="fill", tex="bois-noyer-1", tint="linear-gradient(160deg,#5a381f33,#2a160899)", ink=["#F7E6CC", "#DDB98A"], wall="bois-noyer-2", shadow="0 1px 2px #000b", text="#fff"),
 "tweed-marine": dict(name="Tweed marine", free=True, mode="fill", tex="tweed-bleu-marine-1", tint="linear-gradient(160deg,#1f315a55,#0c1730aa)", ink=["#FFFFFF", "#D3DCEE"], wall="tweed-bleu-marine-2", shadow="0 1px 2px #000a", text="#fff"),
 "leopard-rose": dict(name="Léopard rose", mode="fill", tex="leopard-rose-1", tint="linear-gradient(160deg,#f2a3b8aa,#d9688acc)", ink=["#FFFFFF", "#FFF0F3"], wall="soie-leopard-rose-1", shadow="0 1px 3px #7a1c3c", text="#fff"),
 # Couleurs vives
 "pop": dict(name="Pop", free=True, mode="fill", hues=lambda h: (f"linear-gradient(160deg,{POP[h // 36][0]},{POP[h // 36][1]})", ["#FFFFFF", "#FFFFFF"]), wall="degrade-lilas-1", shadow="0 1px 2px #0005", text="#fff"),
 "neon-rose": dict(name="Néon rose", mode="line", bg="radial-gradient(circle at 50% 45%,#3A0F3C,#12051A 80%)", ink=["#FF9BE8", "#FF4FC8"], wall="neon-lignes-rose-1", shadow="0 0 4px #ff3fc4", text="#fff"),
 "neon-bleu": dict(name="Néon bleu", mode="line", bg="radial-gradient(circle at 50% 45%,#07303F,#03101A 80%)", ink=["#B5FBFF", "#2FE3FF"], wall="orage-lointain-1", shadow="0 0 4px #14cfff", text="#fff"),
 "cerise": dict(name="Cerise", mode="duo", bg="radial-gradient(circle at 28% 12%,#F0506A,#B00A2C 60%,#7C041C)", ink=["#FFFFFF", "#FFE1E6"], wall="vernis-cerise-1", shadow="none", text="#fff"),
}


def tex(name): return (WALL / f"wp-photo-{name}.imageset/wp-photo-{name}.jpg").as_uri()


def icon(pack, key, i, size):
    p, (_, body, det, out) = dict(PACKS[pack]), S[key]
    mode = p.get("mode") or ("line" if p["line"] else "fill")
    if "hues" in p: p["bg"], p["ink"] = p["hues"](i * 47 % 360)
    uid, sw = f"{pack}-{key}-{size}", 5.2 if mode == "fill" else 4.6
    if mode == "duo":
        m = f'<g fill="#fff" fill-opacity=".34" stroke="#fff">{body}</g><g fill="none" stroke="#fff">{det}{out}</g>'
        dot = "#fff"
    elif mode == "line":
        m = f'<g fill="none" stroke="#fff">{body}{det}{out}</g>'
        dot = "#fff"
    else:
        m = f'<g fill="#fff" stroke="#fff" stroke-width="3">{body}</g><g fill="none" stroke="#000">{det}</g><g fill="none" stroke="#fff" stroke-width="6">{out}</g>'
        dot = "#000"
    m = m.replace('class="dot"', f'fill="{dot}" stroke="none"')
    sh = "" if p["shadow"] == "none" else f'filter:drop-shadow({p["shadow"]});'
    bg = f'background:{p["bg"].replace("U", f"{size / 22:.2f}px")};' if "bg" in p else (
        f'background:{p.get("tint", "linear-gradient(#0000,#0000)")},url({tex(p["tex"])}) {(i * 37) % 100}% {(i * 23) % 100}%/{size * 4}px auto;')
    return (f'<div class="ic" style="width:{size}px;height:{size}px;border-radius:{size * .225:.1f}px;{bg}">'
            f'<svg viewBox="0 0 100 100" style="width:64%;height:64%;{sh}"><defs>'
            f'<linearGradient id="g{uid}" x1="0" y1="0" x2=".5" y2="1"><stop stop-color="{p["ink"][0]}"/><stop offset="1" stop-color="{p["ink"][1]}"/></linearGradient>'
            f'<mask id="m{uid}" maskUnits="userSpaceOnUse" x="0" y="0" width="100" height="100"><g stroke-width="{sw}" stroke-linecap="round" stroke-linejoin="round">{m}</g></mask></defs>'
            f'<rect width="100" height="100" fill="url(#g{uid})" mask="url(#m{uid})"/></svg></div>')


CSS = """*{box-sizing:border-box;margin:0}body{font-family:'Segoe UI',sans-serif;background:#F3F3F1;color:#1d1f22}
.ic{display:flex;align-items:center;justify-content:center;overflow:hidden;box-shadow:0 2px 7px #0003,inset 0 1px 1px #fff5}
.cell{text-shadow:var(--ts,none);display:flex;flex-direction:column;align-items:center;gap:7px;white-space:nowrap}"""


def shot(html, out, w, h, scale=1):
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as t:
        f = Path(t) / "p.html"
        f.write_text(f'<meta charset="utf-8"><style>{CSS}</style>{html}', encoding="utf-8")
        subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", f"--force-device-scale-factor={scale}", "--allow-file-access-from-files", f"--user-data-dir={t}/u",
                        "--virtual-time-budget=8000", f"--window-size={w + 200},{h + 200}", f"--screenshot={out}", f.as_uri()], check=True, capture_output=True)
    # Chrome compte ses bords dans la fenêtre : image prise plus grande, puis coupée à la bonne taille.
    with Image.open(out) as im:
        im = im.convert("RGB").crop((0, 0, w * scale, h * scale))
    im.save(out)


def tag(p): return "Gratuit" if p.get("free") else "Premium"


def sheets(folder):
    folder = Path(folder).resolve(); folder.mkdir(parents=True, exist_ok=True)
    keys = list(S)
    show = ["calendar", "camera", "photos", "mail", "weather", "clock", "pin", "music", "notes", "tasks", "heart", "dumbbell",
            "bag", "card", "game", "play", "book", "plane", "gear", "lock"]
    for page in range(math.ceil(len(PACKS) / 8)):
        html = '<div style="width:1640px;padding:40px;display:grid;grid-template-columns:repeat(4,1fr);gap:36px 30px">'
        for pk, p in list(PACKS.items())[page * 8:page * 8 + 8]:
            cell = lambda k: f'<div class="cell" style="font-size:12px;color:{p["text"]};--ts:{"0 1px 2px #0008" if p["text"] == "#fff" else "none"}">{icon(pk, k, keys.index(k), 62)}{S[k][0]}</div>'
            dock = "".join(icon(pk, k, keys.index(k), 62) for k in ("phone", "message", "globe", "headphones"))
            html += (f'<div><div style="font-size:25px;font-weight:600;margin-bottom:12px">{p["name"]} <span style="font-size:16px;color:#777;font-weight:400">{tag(p)}</span></div>'
                     f'<div style="height:760px;border-radius:46px;border:7px solid #15161a;background:url({tex(p["wall"])}) center/cover;padding:56px 18px 16px;display:flex;flex-direction:column;justify-content:space-between">'
                     f'<div style="display:grid;grid-template-columns:repeat(4,1fr);gap:22px 4px">{"".join(map(cell, show))}</div>'
                     f'<div style="display:flex;justify-content:space-around;padding:13px 6px;border-radius:30px;background:#ffffff38">{dock}</div></div></div>')
        shot(html + "</div>", folder / f"apercu-packs-{page + 1}.png", 1640, 1750)
    for pk, p in PACKS.items():
        cells = "".join(f'<div class="cell" style="font-size:17px">{icon(pk, k, i, 128)}{S[k][0]}</div>' for i, k in enumerate(keys))
        shot(f'<div style="width:1400px;padding:44px"><div style="font-size:38px;font-weight:600;margin-bottom:30px">{p["name"]} <span style="font-size:22px;color:#777;font-weight:400">40 icônes, {tag(p)}</span></div>'
             f'<div style="display:grid;grid-template-columns:repeat(8,1fr);gap:28px 12px">{cells}</div></div>', folder / f"pack-{pk}.png", 1400, 1110)


def add_image(root, name, image):
    """Une image du catalogue Xcode : carrée et pleine, c'est iOS qui arrondit les coins de l'icône posée."""
    folder = root / f"{name}.imageset"; folder.mkdir(parents=True, exist_ok=True)
    image.save(folder / f"{name}.jpg", quality=86, optimize=True)
    (folder / "Contents.json").write_text(json.dumps({"images": [{"filename": f"{name}.jpg", "idiom": "universal"}],
                                                      "info": {"author": "xcode", "version": 1}}, indent=2) + "\n", encoding="utf-8")


def export():
    root, keys = ROOT / "App/Assets.xcassets/IconPacks", list(S)
    root.mkdir(parents=True, exist_ok=True)
    (root / "Contents.json").write_text(json.dumps({"info": {"author": "xcode", "version": 1}}, indent=2) + "\n", encoding="utf-8")
    with tempfile.TemporaryDirectory() as t:
        for pk, p in PACKS.items():
            flat = "<style>.ic{border-radius:0!important;box-shadow:none}</style>"
            grid = flat + '<div style="display:grid;grid-template-columns:repeat(8,128px);width:1024px">' + "".join(icon(pk, k, i, 128) for i, k in enumerate(keys)) + "</div>"
            shot(grid, f"{t}/g.png", 1024, 640, 4)
            with Image.open(f"{t}/g.png") as im:
                for i, k in enumerate(keys):
                    x, y = i % 8 * 512, i // 8 * 512
                    tile = im.crop((x, y, x + 512, y + 512))
                    assert (243, 243, 241) not in (tile.getpixel(c) for c in ((2, 2), (509, 2), (2, 509), (509, 509))), f"{pk}-{k} : bord coupé"
                    add_image(root, f"icon-{pk}-{k}", tile)
            show = ["phone", "message", "camera", "photos", "music", "calendar", "weather", "heart", "pin", "mail", "bag", "gear"]
            cover = (f'<div style="width:240px;height:320px;background:url({tex(p["wall"])}) center/cover;display:grid;grid-template-columns:repeat(3,56px);'
                     'justify-content:center;align-content:center;gap:16px 18px">' + "".join(icon(pk, k, keys.index(k), 56) for k in show) + "</div>")
            shot(cover, f"{t}/c.png", 240, 320, 3)
            with Image.open(f"{t}/c.png") as im: add_image(root, f"iconpack-{pk}", im)


if __name__ == "__main__":
    if sys.argv[1:] == ["export"]: sys.exit(export())
    if len(sys.argv) != 3 or sys.argv[1] != "sheets": sys.exit(__doc__)
    sheets(sys.argv[2])
