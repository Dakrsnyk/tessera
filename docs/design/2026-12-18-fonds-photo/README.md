# 69 nouveaux fonds d'écran (2026-12-18)

Demande du PDG du 2026-12-18 : intégrer dans l'app tous les nouveaux fonds d'écran. La collection passe de 27 à 96 fonds, avec une nouvelle ambiance « Matières ».

## Provenance et droits
- 40 images du lot Kaggle du 16 déc. (`~/ardane-tools/kaggle-fonds/lot-1216/`, consignes `fonds.json`) : Stable Diffusion XL base 1.0 sur le GPU Kaggle du PDG, licence CreativeML Open RAIL++-M, comme le lot du 2026-11-30 (voir `docs/design/2026-11-30-fonds-photo/README.md`).
- 29 images du lot Higgsfield du 15 déc. (`pub/fonds-ecran/higgsfield-2026-12-15/`, voir son LISEZMOI), générées pour Ardane avec le forfait payant du PDG.
- Écartées : `08-velours-bleu-nuit` (une main), `29-chien-chrome` (trop proche d'une œuvre connue), `12-cuir-matelasse` (trop proche d'un sac de marque), ainsi que les fonds de `_rates/`.
- Contrôle visuel de chaque image retenue : ni texte, ni logo, ni marque, ni personne.

## Dans l'app
- `App/Assets.xcassets/Wallpapers/wp-photo-<nom>.imageset` : JPEG 1206 × 2622, qualité 82. Les images Higgsfield (1152 × 2048) sont recadrées au centre. Chaque fond a sa vignette `-thumb`, de 536 px de large.
- Catalogue `App/Screens/Explore/WallpaperCollection.swift` : 19 des nouveaux fonds sont gratuits (26 sur 96 au total) et le reste est Premium. Nouvelle ambiance `.texture` (« Matières ») ; les autres fonds sont répartis dans Mer, Noir et blanc, Dégradés doux, Nuit et Forêt.
- Poids ajouté : environ 34 Mo.
