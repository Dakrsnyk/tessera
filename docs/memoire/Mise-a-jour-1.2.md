# Mise à jour après la 1.1.0 : demandes du PDG

## 1. Packs d'icônes (2026-12-20)
- Demande du PDG : intégrer des packs d'icônes dans l'app.
- Proposé : rayon « Icônes » du Store, juste avant « Fonds d'écran », et icônes assorties dans la fiche des écrans d'accueil. 2 packs gratuits, les autres inclus dans Premium (pas d'achat séparé). Le PDG a dit oui aux dessins ; prix et emplacement à confirmer avec les planches.
- Dessins : 8 packs de 40 icônes, `docs/design/2026-12-20-packs-icones/`, source `scripts/icon_packs.py`. Symboles originaux : ni logo de marque, ni SF Symbol (Apple interdit leur emploi dans des icônes d'app).
- Installation prévue : enregistrer l'icône, puis raccourci avec l'app Raccourcis, une app à la fois, avec un guide. Pas de profil de configuration au début.
- Validé par le PDG le 2026-12-20 (les 8 packs, prix et emplacement).
- Fait : `App/Screens/Explore/IconPacks.swift`, images `Assets.xcassets/IconPacks` (320 icônes de 512 px et 8 aperçus, 6 Mo), rayon « Packs d'icônes » du Store, « Icônes assorties » dans la fiche d'un écran d'accueil, ligne du comparatif Premium (l'ancienne ligne « Icônes » s'appelle maintenant « Icône de l'app »), 6 langues, `Tests/IconPackTests.swift`, version 1.2.0.
- 2026-12-20, après essai (« tout est super mais je veux beaucoup plus de packs ») : **40 packs, 10 gratuits** (au moins un par ambiance), 6 ambiances (clairs et doux, sombres, métal et luxe, nature, matières, couleurs vives) ; 1 600 icônes, 29 Mo. Nouveau pack : une ligne dans `PACKS` de `scripts/icon_packs.py`, `export`, puis un cas dans `IconPack` et `IconPackCategory.packs`.
- `WHATS_NEW` (fr, en) réécrit pour la 1.2 ; à compléter si d'autres changements s'ajoutent.

## 2. Raccourcis vers chaque catégorie du Store (2026-12-20)
- Demande du PDG, avant l'envoi à Apple : pouvoir aller directement à chaque catégorie (icônes, fonds d'écran, thèmes…).
- Fait : 8 raccourcis en haut du Store (widgets, écrans d'accueil, packs d'icônes, fonds d'écran, styles, packs thématiques, packs, combinés), chacun ouvre sa page. Remplace la suppression des rayons du 2026-11-26.
