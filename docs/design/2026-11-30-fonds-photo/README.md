# Fonds d'écran « photo » de la collection (2026-11-30)

Demande du PDG : ajouter à l'app des fonds d'écran propres et réalistes, dans l'esprit de ceux que les gens utilisent vraiment (exemples Pinterest montrés le 2026-11-29 : seulement pour l'ambiance, rien n'en est copié).

## Provenance et droits
- 27 images générées POUR Ardane avec Stable Diffusion XL (base 1.0), sur le GPU gratuit du compte Kaggle du PDG (noyau privé `darksnyk/ardane-fonds-ecran`), les 29 et 30 novembre 2026.
- Licence du modèle : CreativeML Open RAIL++-M. Elle laisse les images produites à celui qui les génère, usage commercial compris, hors usages interdits (contenu illégal ou nuisible).
- Consignes écrites par nous, sans nom d'artiste, de marque ni d'œuvre : `fonds-001.json` et `fonds-002.json`. Consigne négative : texte, logo, marque, personne, visage, mains.
- Contrôle visuel de chaque image retenue (planches jointes) : aucune marque, aucun logo, aucun texte, aucune personne.

## Dans l'app
- Images : `App/Assets.xcassets/Wallpapers/wp-photo-<nom>.imageset` (JPEG 1206 x 2622, 6,8 Mo au total).
- Catalogue : `App/Screens/Explore/WallpaperCollection.swift`, style `.photo(nom)`, à la suite de chaque ambiance (les identifiants existants ne changent pas). 7 gratuits, 20 Premium : la collection passe de 43 à 70 fonds, 21 gratuits (30 %).
- Répartition : Mer et vagues 3, Noir et blanc 4, Dégradés doux 10, Nuit et orage 5, Forêt et brume 5.

## Refaire ou compléter
`bash ~/ardane-tools/kaggle-fonds/fonds.sh <fonds.json> <dossier>` puis la préparation en JPEG 1206 x 2622. Tendances et règles de composition : `ardane-hq/knowledge/veille-2026-11-30-fonds-ecran.md`.
