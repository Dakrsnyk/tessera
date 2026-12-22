# What your Home Screen says — v4 photoréaliste (plan du 21 déc. 2026, à valider)

Cause commune des défauts de la v3 : moteur de jeu (three.js). La lumière n'y rebondit pas et les objets ne se reflètent pas entre eux. Correctif : Blender 5.2.6 LTS, moteur Cycles (lancer de rayons), objets refabriqués.

| Scène | Défauts vus sur la v3 | Refabrication v4 |
|---|---|---|
| Ouverture | pièces jaune plastique, étoile gonflée, bord lisse, même brillance partout ; table au motif en miroir ; textes de l'écran dédoublés par le flou | pièce frappée Ardane (logo, lauriers, MMXXVI, grènetis, tranche striée), or avec usure ; vrai cuir ou bois ; mise au point nette sur l'écran |
| The gym one | caoutchouc uniforme sans grain ni usure ; moletage qui scintille ; sol plat | caoutchouc grenu, traces, moletage sculpté, acier brossé, sol de salle |
| The planner | avion en triangles plats sans épaisseur, coupé par le cadre ; tablette qui passe sur le widget | papier avec fibres, plis et lumière qui traverse ; atterrissage visible près du compte à rebours |
| The saver | mêmes pièces ; reflets brûlés ; ombres faibles | pluie de pièces frappées sur bois verni, reflets des pièces entre elles et sur le cadre |
| The student | crayons sans grain, sans vernis, jonction droite bois / laque ; bandes blanches | cèdre veiné, festons de laque, vernis, marquage argenté, virole sertie, gomme usée, mine graphite, vrai jean |
| The minimalist | icônes qui éclairent d'elles-mêmes, flou en traînées ; cuir au motif répété | icônes en émail épais, éclairées par la scène, ombres de contact |
| Which one are you? | cinq iPhone immobiles, cuir en miroir, objets posés sans contact | iPhone mis en valeur un par un sur le temps, vraie matière, ombres de contact |
| Fin | logo juste, rien à refaire | inchangée |

iPhone, toutes scènes : cadre refait (aluminium microbillé, lignes d'antenne, boutons, arrondi de 2,6 mm), verre séparé de la dalle, reflets calculés. Écrans : images exactes de l'app, jamais redessinées par une IA.

Lumière : une grande boîte à lumière principale, un liseré, un débouchage ; une seule direction par scène. Caméra : 85 à 100 mm, travelling lent, une mise au point par plan.

Inchangé : textes, cinq accueils, musique, rythme, ordre des scènes.

Outils : Blender (GPL, blender.org, empreinte SHA-256 vérifiée) ; matières et lumières Poly Haven (CC0) ; physique maison déjà simulée ; Remotion pour les textes et le son. Higgsfield : aucun besoin pour ce film. Fichiers : `~/ardane-tools/blender/scenes/` (`relief.py`, `objets.py`, `essai1.py`, `essai2.py`).

## Essais du 21 déc. (dossier `essais-v4/`)
- 1080×1920, 96 échantillons : 95 s (pièces) et 77 s (crayons) par image sur la MX450. 432×768, 24 échantillons : 7,6 s par image.
- Film à 30 i/s, environ 490 images 3D : aperçu complet en 1 h environ, version finale en 8 à 13 h de calcul.
- Table stable image par image (écart résiduel 0,7 à 1,0 sur 255 une fois les pièces posées).
- À corriger : rotation des pièces échantillonnée plus finement (traînées fausses), pièce restée debout, crayon blanc trop gris, iPhone à agrandir dans le cadre, or un peu vert dans les ombres, logo à rendre plus lisible.
- Accélération mesurée (1080×1920, débruitage sur la carte graphique) : 32 échantillons = 35 s par image, 16 = 23 s. À 32, gravure et écran presque identiques à 96 ; à 16, gravure plus molle. Choix : 32, soit environ 5 à 6 h pour le film (scintillement à vérifier dans l'aperçu).
- À corriger aussi : deux pièces semblent se traverser près du bas de l'iPhone.

## Écran de l'iPhone (mission du 21 déc. au soir)
Décision du PDG : scène calculée à **4 échantillons** par point.

| Défaut constaté | Cause | Correction |
|---|---|---|
| Effet autocollant | aucune bande noire : l'image touchait presque le métal | dalle de 66,6 mm, bande noire de 1,65 mm, joint, verre 2.5D, îlot avec objectif |
| Textes en double en mouvement (v3) | flou fait de 20 copies décalées | flou continu calculé sur l'ouverture de l'obturateur |
| Petits textes abîmés à 4 échantillons | le débruiteur prend le texte pour du bruit | affichage calculé à part : 64 échantillons, jamais débruité |
| Verre plat | reflet peint, sans épaisseur | reflet de Fresnel (indice 1,5, traitement antireflet), réglette dont le reflet traverse l'écran |
| Couleurs modifiées | gain et courbe appliqués à tout | force 1, courbe identique sous 0,8, contraste réglé sur la scène seulement |

- Suivi : aucun suivi 2D nécessaire. L'écran est une surface de l'objet 3D, donc il suit la caméra, le flou et les objets qui passent devant par construction. Suivi planaire (OpenCV 5.1, Blender) réservé aux futurs plans filmés pour de vrai. After Effects, Resolve et Fusion : non installés, aucun gain ici.
- Le reflet gris en diagonale du widget « Trip to Japan » fait partie du widget d'origine : ne pas le retirer.
- Scripts : `ecran1.py` (séquence), `couches()` dans `objets.py`, `finir.py` (développement), `controle.py` (alignement et couleurs contre la capture d'origine).
- Contrôle de la séquence (78 images, 540×960, 4 échantillons + 64 pour l'affichage) : décalage maximal 0,20 px, tremblement 0,014 px, 74 images mesurables sur 78 (les 4 autres ont l'écran couvert de pièces). Couleurs : écart médian de 3 niveaux au plus sur 255.
- Défauts trouvés et corrigés : bord du reflet ondulant (rugosité variable du verre), téléphone coupé par le cadre, gravure de l'or instable (stabilisateur `stable.py`, écart entre images de 4,7 à 2,9).
- Reste visible : gravure de l'or légèrement mouvante à 4 échantillons ; pièces de la simulation qui se touchent mal.
- Temps en 1080×1920 : 28 s par image (pièces), 19 s (crayons), soit environ 3 à 4 h pour le film.
