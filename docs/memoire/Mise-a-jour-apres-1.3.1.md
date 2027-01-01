# Prochaine mise à jour, après la 1.3.1

Version 1.4.0, envoyée à Apple le 2027-01-01 (build 923, run 923, WAITING_FOR_REVIEW), accord et Nouveautés validés par le PDG. Codé le 2026-12-31. Tests complets du run 912 (commit 44e028e1) : 0 échec. Captures regardées ; un défaut corrigé ensuite (Horaire en grand dans les styles à deux colonnes : la grille prend toute la largeur), revu en capture. Sur TestFlight le 2026-12-31 : build 914 (commit 7291032e). Contrôle de la grille, run 916 : 1 893 réussis, 0 échec. Le PDG a testé le 914 (« tout va bien, sauf » le nom d'un événement d'une heure) : corrigé dans le build 918 (commit be100657), run 920 sans échec. Avant l'envoi à Apple : accord du PDG, Nouveautés à valider (brouillon dans `submit_for_review.py`), et description en ligne à corriger si elle dit « the full exercise library » en Premium (la bibliothèque est gratuite, les fiches sont Premium). Méthode : noter, puis coder à son « go », puis TestFlight, puis Apple à son accord.

## 1. Emploi du temps : heures au format choisi (2026-12-31)
- Accord du PDG le 2026-12-31 : « mets ça dans la prochaine correction à faire ».
- Défaut : le format 12 h n'est pas suivi. Axe de la grille : `Text("\(minute / 60)h")` dans `Shared/Render/Tiles/TileView.swift` (grand widget Horaire) et `App/Screens/MiniApps/Studies/StudiesPages.swift` (page Études).
- Cause du « 13:00 » sur les cours du grand widget : `hour()` dans `StudentTiles.weekSchedule` écrit toujours en 24 h, sans lire `uses24HourClock`.
- Même défaut à regarder : `AgendaItem.timeText` (`App/Core/Agenda.swift`) force `uses24Hour: true` ; chercher les autres `uses24Hour: true`.
- Place : l'axe du widget est étroit (« 10 AM » en taille 7). Vérifier en français et en anglais, 12 h et 24 h.

## 2. Événements du calendrier Apple dans les widgets de calendrier (2026-12-31)
- Demande du PDG : « lorsque nous créons un widget, il faut que […] les événements […] du calendrier Apple soient présents dans nos widgets calendrier aussi ».
- Déjà le cas (lu dans le code, `CalendarService`, avec l'accès au calendrier) : widgets « À venir » (48 h), « Ma journée », « Maintenant », « Ce matin », et « Résumé » (IA) ; dans l'app, Planning.
- Pas le cas : « Calendrier » (`.calendar`, mois seul), « Ma semaine » (`.weekView`) et « Horaire » (`.timetable`, seulement ce qui est saisi dans Ardane). « Prochain cours » (`.nextClass`) ne lit aussi que les données d'Ardane.
- Proposition, à valider par le PDG : Calendrier = un point de la couleur du calendrier sous les jours occupés, et les prochains événements en grand ; Ma semaine = un repère sur les jours occupés ; Horaire = les événements Apple avec les cours, dans la journée et dans la grille.
- À prévoir : demander l'accès au calendrier à la création de ces widgets (`CalendarAccessRow`), sans bloquer si la personne refuse ; `DomainData.needs` ; lecture du mois entier (aujourd'hui 48 h dans l'extension) ; mise à jour du widget quand un événement change ; tous les styles gardent ces informations (`StylesKeepEverythingTests`) ; texte d'autorisation du projet, qui ne cite que « À venir » et Planning ; pas de doublon si un cours existe aussi dans le calendrier Apple.

Fait pour 1 et 2 : `Shared/Data/CalendarDays.swift` (événements fondus dans l'emploi du temps, points, prochains événements), `Fmt.clock` / `Fmt.hourMark` et `Fmt.uses24HourClock` pour toutes les heures de l'app. « Prochain cours » garde les seules données d'Ardane.

## 3. Bibliothèque d'exercices ouverte sans Premium (2026-12-31)
- Demande du PDG : « rendre disponible la bibliothèque d'exercices au non premium, mais seulement l'accès au nom et au petit visuel ».
- Fait : parcourir, chercher, filtrer et choisir pour une séance (programme, séance en cours, page Exercices) est gratuit ; la ligne ne montre que le nom et le petit visuel. Muscles, niveau, fiche et performances restent Premium (`canOpenExercise`).

## 4. Page Habitudes (2026-12-31)
- Demande du PDG : à la place de « À faire », les habitudes dans le style de « Gérer mes habitudes ».
- Fait : une seule liste « Mes habitudes » avec `HabitRow` (coche, série, régularité, carrés des semaines), dans l'ordre choisi ; les groupes « À faire » et « Faites » sont retirés. Toucher le nom ouvre le détail ; modifier, supprimer et ranger restent dans « Gérer mes habitudes ».
