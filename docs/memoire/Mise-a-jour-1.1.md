# Grosse mise à jour (après la 1.0.4) — demandes du PDG

Ouverte le 2026-12-15. Façon de travailler, demandée par le PDG : je note d'abord toutes les demandes, il dit quand la liste est complète. Ensuite je code tout et je vérifie avec la CI, puis j'envoie sur TestFlight et à Apple (`[testflight] [soumettre]`, version au-dessus de 1.0.4) seulement à son « go ».

## Demandes

### 1. Ajouter un cours plus facilement (calendrier / horaire / matières) — 2026-12-15
- Si on n'a encore rien saisi : juste un petit « + » affiché (pas de texte « Ajouter un cours / un travail… », pas d'écran vide). Précisé par le PDG le 2026-12-15.
- Quand des éléments sont déjà là : le même petit « + » au bout de la liste pour en ajouter un autre sur place. Utile pour enchaîner plusieurs ajouts.
- Valable pour tout ce qui s'ajoute : cours, matière, travail, événement, etc.

### 2. Répétition d'un événement avec dates de début et de fin — 2026-12-15
- Un événement peut se répéter (« tout le temps », chaque semaine) au lieu d'un seul jour.
- Le rythme est choisi par l'utilisateur (chaque jour, chaque semaine, toutes les deux semaines, certains jours de la semaine…).
- Date de début et date de fin choisies dans un calendrier : on touche la date de début puis la date de fin, et toute la période entre les deux est surlignée en bleu. Précisé par le PDG le 2026-12-15.

### 3. Course (tapis ou dehors) dans Fitness — 2026-12-16
- Retour d'un utilisateur italien (courriel au support) : ajouter la course demande séries et répétitions, comme un exercice de salle.
- Il faut des champs de cardio : distance (mètres / km), durée, allure ou vitesse, et ce qui sert à analyser une course.
- Précisé par le PDG le 2026-12-16 : dès qu'on choisit « Tapis de course » (treadmill), plus de kg ni de répétitions ; on saisit ce qui sert au jogging (durée, distance, vitesse / allure, inclinaison, calories…).
- Pareil pour les autres exercices de cardio : vélo, Stairmaster (escalier), etc. Chaque appareil a ses unités : temps, mètres / km, étages ou marches, niveau, selon l'appareil.
- Le PDG lui a annoncé la fonction « dans une mise à jour dans 2 jours » (vers le 2026-12-18).

## À préciser avec le PDG avant de coder
- 1 : quels écrans exactement (Planning, Horaire de la semaine, matières des Études…) ? Par défaut : tous les écrans où l'on ajoute quelque chose.
