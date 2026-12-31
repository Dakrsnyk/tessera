# Prochaine mise à jour, après la 1.3.1

Demandes du PDG notées ici, rien n'est codé. Méthode : noter, puis coder à son « go », puis TestFlight, puis Apple à son accord.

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
