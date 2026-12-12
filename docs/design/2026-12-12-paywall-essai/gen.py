# Generates the four paywall templates (A-D) as HTML, 375x812 pt (iPhone 11 Pro), dark "Noir et or".
import pathlib

D = pathlib.Path(__file__).parent

STATUS = """<div class="status"><div class="time">9:41</div>
<svg width="68" height="12" viewBox="0 0 68 12" fill="#fff">
<rect x="0" y="8" width="3" height="4" rx="1"/><rect x="5" y="6" width="3" height="6" rx="1"/>
<rect x="10" y="3.5" width="3" height="8.5" rx="1"/><rect x="15" y="1" width="3" height="11" rx="1"/>
<path d="M30.5 3.2a8.2 8.2 0 0 1 11 0l-1.3 1.3a6.4 6.4 0 0 0-8.4 0zM33 5.8a4.6 4.6 0 0 1 6 0l-1.3 1.3a2.8 2.8 0 0 0-3.4 0zM36 8.2l1.6 1.6L36 11.4l-1.6-1.6z"/>
<rect x="44.5" y="0.5" width="21" height="11" rx="3" fill="none" stroke="#fff" stroke-opacity=".5"/>
<rect x="46" y="2" width="18" height="8" rx="1.8"/><rect x="66.3" y="4" width="1.5" height="4" rx=".7" fill-opacity=".5"/>
</svg></div>"""

CLOSE = """<div class="close"><svg width="14" height="14" viewBox="0 0 14 14"><path d="M1.5 1.5l11 11M12.5 1.5l-11 11" stroke="#E8E8E6" stroke-width="2" stroke-linecap="round"/></svg></div>"""

CHECK = """<div class="check"><svg width="11" height="9" viewBox="0 0 12 10"><path d="M1.5 5.2l3 3 6-6.4" fill="none" stroke="#0A0A0A" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg></div>"""

LINKS = """<div class="links"><span>Restaurer</span><span class="dot">·</span><span>Code promo</span><span class="dot">·</span><span>Conditions</span><span class="dot">·</span><span>Confidentialité</span></div>"""

LEGAL_SHORT = "Gratuit 7 jours, puis 59,99 $ par an. Renouvellement automatique, sauf annulation au moins 24 h avant la fin de l'essai (Réglages › Abonnements)."
LEGAL_TWO = "Gratuit 7 jours, puis renouvellement automatique, sauf annulation au moins 24 h avant la fin de l'essai (Réglages › Abonnements)."


def plans(top):
    return f"""<div class="plans" style="top:{top}px">
<div class="plan sel">{CHECK}<div class="pname">Annuel</div><div class="pprice">59,99 $</div><div class="pper">par an</div><div class="peq">soit 5,00 $ par mois</div></div>
<div class="plan"><div class="ring"></div><div class="pname">Mensuel</div><div class="pprice">6,99 $</div><div class="pper">par mois</div><div class="peq">sans engagement</div></div>
</div>"""


def bar(two_lines):
    if two_lines:
        cta = """<div class="cta two"><span class="l1">Commencer l'essai gratuit de 7 jours</span><span class="l2">puis 59,99 $ par an</span></div>"""
        legal = LEGAL_TWO
    else:
        cta = """<div class="cta"><span class="l1">Commencer l'essai gratuit de 7 jours</span></div>"""
        legal = LEGAL_SHORT
    return f"""<div class="bar">{cta}<div class="legal">{legal}</div>{LINKS}</div><div class="home"></div>"""


def hero(left, top, width, visible, fade=True):
    mask = (f"-webkit-mask-image: linear-gradient(transparent 0, #000 10px, #000 {visible - 46}px, transparent {visible}px), linear-gradient(90deg, transparent 0, #000 9px, #000 {width - 9}px, transparent {width}px); -webkit-mask-composite: source-in;" if fade else "")
    return f"""<div class="hero" style="left:{left}px; top:{top}px; width:{width}px; height:{visible}px; {mask}"><img src="hero-fr.png" alt=""></div>"""


def page(title, body):
    return f"""<!DOCTYPE html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=375">
<title>{title}</title><link rel="stylesheet" href="base.css"></head><body><div class="screen">
{STATUS}
{body}
</div></body></html>"""


ICON = {
    "widgets": """<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#C9A45C" stroke-width="1.9"><rect x="3" y="3" width="7.5" height="7.5" rx="2"/><rect x="13.5" y="3" width="7.5" height="7.5" rx="2"/><rect x="3" y="13.5" width="7.5" height="7.5" rx="2"/><rect x="13.5" y="13.5" width="7.5" height="7.5" rx="2"/></svg>""",
    "styles": """<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#C9A45C" stroke-width="1.9"><path d="M12 3a9 9 0 1 0 0 18c1.2 0 1.8-.8 1.8-1.7 0-1.2-1-1.6-1-2.6 0-1 .8-1.7 1.9-1.7H17a4 4 0 0 0 4-4C21 6.6 17 3 12 3z"/><circle cx="7.5" cy="11" r="1.2" fill="#C9A45C"/><circle cx="10" cy="7" r="1.2" fill="#C9A45C"/><circle cx="15" cy="7.2" r="1.2" fill="#C9A45C"/></svg>""",
    "stats": """<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#C9A45C" stroke-width="1.9" stroke-linecap="round"><path d="M4 20h16"/><path d="M7 16v-5M12 16V6M17 16v-8"/></svg>""",
}


def benefit(icon, title, detail, last=False):
    border = "" if last else "border-bottom:1px solid #242424;"
    return f"""<div style="display:flex; align-items:center; gap:14px; padding:13px 16px; {border}">
<div style="flex:none; width:28px; display:flex; justify-content:center">{ICON[icon]}</div>
<div><div style="font-size:16px; font-weight:650; line-height:21px">{title}</div><div style="font-size:13px; color:#9A9A98; line-height:17px; margin-top:1px">{detail}</div></div></div>"""


# A: close to MyFitnessPal. Gold header card, plans side by side, "Premium t'aide à :", one-line trial button.
A = page("A", f"""{CLOSE}<div class="navtitle">Ardane Premium</div>
<div class="abs" style="left:20px; top:104px; width:335px; height:150px; border-radius:22px; overflow:hidden; background:linear-gradient(135deg,#E8CB86 0%,#C9A45C 60%,#B08A3C 100%)">
  <div class="abs" style="left:20px; top:18px; width:200px; color:#0A0A0A">
    <div style="font-size:34px; font-weight:850; letter-spacing:-0.8px; line-height:40px">Premium</div>
    <div style="font-size:14px; line-height:19px; margin-top:6px; color:#2A2108; font-weight:500">Ton écran d'accueil, à ton image : widgets illimités, 504 styles et fonds d'écran.</div>
  </div>
  <div class="abs" style="right:14px; top:14px; width:96px; height:150px; overflow:hidden; border-radius:16px 16px 0 0"><img src="hero-fr.png" style="width:96px; display:block"></div>
</div>
{plans(270)}
<div class="abs" style="left:20px; top:408px; font-size:20px; font-weight:750; letter-spacing:-0.3px">Premium t'aide à :</div>
<div class="abs card" style="left:20px; top:442px; width:335px; overflow:hidden">
{benefit("widgets", "Créer sans limite", "Widgets illimités, tous les types de widgets")}
{benefit("styles", "Tout personnaliser", "504 styles, fonds d'écran, polices, couleurs")}
{benefit("stats", "Suivre tes progrès", "Statistiques détaillées, analyses de plat illimitées", last=True)}
</div>
{bar(False)}""")


def row(label, free, prem, last=False):
    border = "" if last else "border-bottom:1px solid #242424;"
    return f"""<div style="display:flex; align-items:center; height:37px; {border}">
<div style="flex:1; font-size:14.5px; line-height:18px">{label}</div>
<div style="width:70px; text-align:center; font-size:15px; color:#8E8E8C">{free}</div>
<div style="width:70px; text-align:center; font-size:15px; font-weight:700; color:#E3C47E">{prem}</div></div>"""


# B: our Gratuit / Premium table on the first screen, plans side by side, two-line trial button.
B = page("B", f"""{CLOSE}<div class="navtitle">Ardane Premium</div>
<h1 class="abs" style="left:0; right:0; top:106px">Ton écran d'accueil, à ton image</h1>
<div class="abs card" style="left:20px; top:150px; width:335px; padding:10px 16px 6px">
  <div style="display:flex; align-items:center; height:30px">
    <div style="flex:1"></div>
    <div style="width:70px; text-align:center; font-size:12.5px; font-weight:650; color:#9A9A98">Gratuit</div>
    <div style="width:70px; display:flex; justify-content:center"><span style="font-size:12.5px; font-weight:700; color:#0A0A0A; background:linear-gradient(90deg,#B8913F,#E3C47E); border-radius:10px; padding:2px 9px">Premium</span></div>
  </div>
  {row("Widgets enregistrés", "3", "∞")}
  {row("Styles de widget", "4", "504")}
  {row("Habitudes", "3", "∞")}
  {row("Analyses de plat", "10", "∞")}
  {row("Statistiques détaillées", "—", "✓")}
  {row("Fonds photo et polices", "—", "✓", last=True)}
</div>
{plans(442)}
{bar(True)}""")


# C: the "Avant / Après" picture kept large, plans side by side right under the title, two-line trial button.
C = page("C", f"""{CLOSE}
{hero(92, 58, 191, 270)}
<div class="pills" style="top:334px"><div class="pill before">Avant</div><div class="pill with">Avec Ardane ✦</div></div>
<h1 class="abs" style="left:0; right:0; top:376px">Ton écran d'accueil, à ton image</h1>
<div class="sub abs" style="left:24px; right:24px; top:407px">Widgets illimités · 504 styles · fonds d'écran</div>
{plans(442)}
{bar(True)}""")


def step(dot, when, what, last=False):
    line = "" if last else """<div class="abs" style="left:9px; top:24px; bottom:-6px; width:2px; background:#3A3326"></div>"""
    return f"""<div style="position:relative; padding-left:34px; padding-bottom:{0 if last else 12}px">
{line}<div class="abs" style="left:0; top:3px; width:20px; height:20px; border-radius:10px; background:{dot}; display:flex; align-items:center; justify-content:center"></div>
<div style="font-size:15px; font-weight:700; line-height:20px">{when}</div><div style="font-size:13.5px; color:#A8A8A6; line-height:18px; margin-top:2px">{what}</div></div>"""


# D: how the trial works (to reassure people who think the app is paid), plans side by side, two-line trial button.
D_ = page("D", f"""{CLOSE}<div class="navtitle">Ardane Premium</div>
<div class="abs" style="left:20px; top:104px; width:335px; height:132px; border-radius:22px; overflow:hidden; background:radial-gradient(ellipse 90% 120% at 80% 0%, #2E2E2E, #161616); border:1px solid #2A2A2A">
  <div class="abs" style="left:18px; top:22px; width:212px">
    <div style="font-size:20px; font-weight:800; letter-spacing:-0.4px; line-height:25px">Ton écran d'accueil,<br>à ton image</div>
    <div style="font-size:13px; color:#9A9A98; line-height:18px; margin-top:7px">Widgets illimités · 504 styles · fonds d'écran</div>
  </div>
  <div class="abs" style="right:16px; top:14px; width:92px; height:132px; overflow:hidden; border-radius:15px 15px 0 0"><img src="hero-fr.png" style="width:92px; display:block"></div>
</div>
{plans(250)}
<div class="abs card" style="left:20px; top:380px; width:335px; padding:15px 18px 14px">
  <div style="font-size:13px; font-weight:700; letter-spacing:0.6px; color:#9A9A98; text-transform:uppercase; margin-bottom:12px">Comment marche l'essai</div>
  {step("#C9A45C", "Aujourd'hui", "Tout Premium débloqué, sans rien payer.")}
  {step("#6E5A33", "Dans 7 jours", "<b style='color:#F4F4F2'>59,99 $</b> facturés, sauf annulation avant.")}
  {step("#3A3A3A", "À tout moment", "Annule quand tu veux dans Réglages.", last=True)}
</div>
{bar(True)}""")

for name, html in {"A": A, "B": B, "C": C, "D": D_}.items():
    (D / f"modele-{name}.html").write_text(html, encoding="utf-8")
print("ok")
