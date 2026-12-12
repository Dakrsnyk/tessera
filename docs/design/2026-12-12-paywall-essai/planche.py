# Board of the four templates with a label over each, for the PDG's phone.
import pathlib
from PIL import Image, ImageDraw, ImageFont

D = pathlib.Path(__file__).parent
LABELS = {
    "A": ("A", "Comme MyFitnessPal"),
    "B": ("B", "Comparatif Gratuit / Premium"),
    "C": ("C", "Avant / Après en grand"),
    "D": ("D", "L'essai expliqué"),
}
scale = 0.5
w, h = int(1125 * scale), int(2436 * scale)
gap, top, side = 40, 150, 40
board = Image.new("RGB", (side * 2 + w * 4 + gap * 3, top + h + side), (236, 235, 232))
draw = ImageDraw.Draw(board)
bold = ImageFont.truetype("C:/Windows/Fonts/seguisb.ttf", 46)
reg = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 34)
for i, key in enumerate("ABCD"):
    x = side + i * (w + gap)
    im = Image.open(D / f"modele-{key}.png").convert("RGB").resize((w, h), Image.LANCZOS)
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w - 1, h - 1), radius=44, fill=255)
    board.paste(im, (x, top), mask)
    letter, name = LABELS[key]
    draw.text((x + 4, 34), f"Modèle {letter}", font=bold, fill=(20, 20, 20))
    draw.text((x + 4, 92), name, font=reg, fill=(90, 90, 88))
board.save(D / "planche-offre-essai.png", optimize=True)
print(board.size)
