# Ardane — notes pour Claude Code

Ardane (anciennement Tessera : depuis le 2026-10-26 le projet Xcode `Ardane.xcodeproj`, le schéma, les cibles, le module, les fichiers et les produits in-app `com.dakrsnyk.ardane.premium…` s'appellent Ardane ; seuls l'App Group `group.com.dakrsnyk.tessera`, le schéma d'URL `tessera://`, les clés internes `tessera.*` et le dossier de données `Tessera/` gardent l'ancien nom, car ils portent les données et la signature ; l'identifiant de l'app est `com.dakrsnyk.ardane` depuis le 2026-10-12). App iOS (SwiftUI, iOS 17, Swift 5) de widgets/mini-apps. Actif de revenu passif visé (50–100 $/jour). Répondre en français.

## Architecture
- `App/` (app), `Shared/` (compilé dans l'app ET l'extension widget), `UITests/`, `scripts/`, `l10n/`.
- Xcode: PBXFileSystemSynchronizedRootGroup → un nouveau fichier rejoint automatiquement les cibles.
- AppModel @Observable @MainActor ; données dans l'App Group `group.com.dakrsnyk.tessera` via SharedStore.
- Pas de Mac : tout se vérifie par la CI GitHub Actions (Dakrsnyk/tessera).

## CI (pilotée par tags dans le message de commit)
`[check]` compile seul (à privilégier ; tokens et temps minimum : ne relire que les 1 à 3 captures liées au changement, en petit) · `[unit]` · `[daily]` (tests logiques + MiniApp/Studio/Profile UITests + captures) · `[studio]` `[apps]` `[demos]` `[shots]` `[langs]` (captures des écrans clés dans les 6 langues, sans tests) `[store]` (tests logiques + captures du Store et des styles) `[stack]` `[marketing]` `[place]` ; workflow_dispatch = tout.
- `[adkit-en]` : kit pub complet en anglais (scènes filmées, écrans fixes, pièces exportées). `[adkit-img]` : même kit réduit aux pièces de `scripts/ad_export.txt` (sans scènes filmées ni écrans fixes), publié au même endroit (`adkit-en/export/` de `ci-report`) ; à finir par une ligne `only …` pour ne rendre que les pièces voulues.
- `[xcode27]` (ajouté le 2026-11-18, à joindre à un autre tag : `[check] [xcode27] …`) : même run sur l'image GitHub `xcode-27` (macOS 27, Xcode 27.2, SDK iOS 27 ; image encore en « aperçu »). Sans lui, la CI reste sur `macos-15` et Xcode 26. Apple exige le SDK iOS 27 pour tout envoi à partir d'avril 2027 (avertissement ITMS-90725 à chaque envoi d'ici là, sans effet). Seul `[check]` est prouvé avec ce tag (run 468) ; tests, captures et envoi TestFlight restent à essayer avant de basculer la CI.
- `[testflight]` : version Release signée avec le compte Apple Developer et envoyée sur TestFlight (pas de simulateur, pas de tests, pas d'IPA de test). Configuration unique et secrets : `scripts/signing/README.md`. Signature manuelle en Release seulement (profils « Ardane App Store » et « Ardane Widgets App Store ») ; Debug reste non signé pour l'IPA de test.
- `[soumettre]` (ajouté le 2026-12-12, avec `[testflight]` seulement) : une fois le build traité par App Store Connect, la CI le met dans la version App Store de `MARKETING_VERSION` (créée au besoin, sortie automatique après validation), écrit les Nouveautés (fr / en) et l'envoie à la vérification d'Apple (`scripts/signing/submit_for_review.py`, clé API de la CI). Elle ne fait rien si une autre version est déjà en attente ou en cours de vérification, ni si une version d'un autre numéro est en préparation. Monter `MARKETING_VERSION` avant si la version actuelle est déjà en vente. Aucun autre envoi signé tant que ce run n'est pas fini (jusqu'à 75 min) : il l'annulerait en pleine soumission. Résultat : lignes `submit:` de `testflight.txt` dans `ci-report`. Comme « [interne] », ne jamais citer ce tag dans une description : il suffit qu'il figure dans le message pour soumettre.
- `[interne]` : comme `[testflight]`, mais Premium débloqué (condition `INTERNAL_PREMIUM`) et envoi « TestFlight Internal Only » : Apple bloque cette version pour l'App Store et les testeurs externes. Jamais dans le projet (check_swift.py le vérifie). Un `[testflight]` suivant la remplace sur l'iPhone (reprendre l'interne dans TestFlight › Versions précédentes). La CI vérifie le binaire et, par l'API, l'étiquette « Internal Only » (sinon la version est expirée). Jamais les deux tags dans un même message, ni « [interne] » cité dans une description.
- IPA (Releases « Version de test ») : seulement sans tag, ou avec `[unit]`, `[daily]`, `[apps]`, `[studio]`, `[store]`, `[demos]`, `[shots]`, `[langs]` (tests sans échec). `[check]`, `[marketing]` et `[place]` n'en publient pas. Depuis le 2026-10-15, l'utilisateur installe par TestFlight : finir chaque série de changements par un `[unit]` (tests logiques) puis un commit `[testflight]` (la version arrive seule sur son iPhone, distribution automatique).
- Suivi : `scratchpad/colorcheck/ci.sh` (si absent : `gh api repos/Dakrsnyk/tessera/actions/runs`).
- Rapport : `git fetch -q origin ci-report && mkdir -p /tmp/rNNN && git archive origin/ci-report | tar -x -C /tmp/rNNN` ; échecs : grep "Test Case .*failed" et "error:" dans report.txt. L'étape de tests finit par `|| true` : le job est vert même si des tests échouent.
- Avant chaque commit : `python3 scripts/check_swift.py` (ordre des labels d'init, catalogue de kinds, sécurité Release).

## Règles impératives
- Le déverrouillage premium DEBUG ne doit JAMAIS être actif en Release (check_swift.py le vérifie).
- Ne pas casser l'existant. Pas d'image_search (sauf autorisation du 2026-10-26 : photos de plats LIBRES DE DROITS seulement, CC0, domaine public ou CC BY, jamais CC BY-SA ni photos protégées, pour les tests de reconnaissance ; licence et auteur notés dans Tests/Fixtures/FoodPhotos/ATTRIBUTIONS.md ; étendue le 2026-11-04 à l'ENTRAÎNEMENT des modèles, photos hors du dépôt, auteurs dans `attributions.csv`). Livrer des PNG/GIF (l'utilisateur ne peut pas ouvrir les artifacts Design).
- Compte Apple Developer acheté le 2026-10-15 : installer par TestFlight (`[testflight]`) ; le sideload de l'IPA de test reste possible mais limite widgets écran verrouillé / Live Activities.
- Le dépôt est public pour la CI : rappeler de le repasser en privé.
- Depuis le 2026-10-25 : à CHAQUE modification terminée, lancer un commit `[interne]` (build Premium sur TestFlight, l'utilisateur le teste sur son iPhone) sans attendre qu'il le redemande ; la vérification sans Premium (`[unit]`/`[daily]`/`[apps]`) vient après ; `[testflight]` (version publique) seulement sur son accord explicite.
- Commits terminés par :
  `Co-Authored-By: Claude <noreply@anthropic.com>`
  `Claude-Session: https://claude.ai/code/session_011SGgP6YLhofhVhTasQukEx`

## Carte du projet (graphify, remplace Obsidian depuis le 2026-10-12)
- `python3 scripts/graph_map.py` : met à jour le graphe de code avec graphify (en local, sans API ; `pip install graphifyy`, ici dans `~/ardane-tools/graphify-venv`) puis écrit la carte dans `graphify-out/` (non versionné) : `index.html` (visionneuse `scripts/graph/viewer.html`), `graph-data.js` et `.json`. Un nœud par fichier, notes de `docs/memoire/` et services externes compris, 8 catégories.
- Mise à jour à chaque tâche : le hook git post-commit relance le script (installer avec `python3 scripts/graph_map.py --install-hook` sur un nouveau clone ; sans hook, lancer le script en fin de tâche). Servie par le serveur « graphe » (`.claude/launch.json`), la page se recharge seule.
- Quand un module, un écran, une donnée, un service ou une relation change : mettre à jour `MODULES`, `FALLBACK` ou `EXTERNAL` dans `scripts/graph_map.py` (rôle et fonctionnalités affichés au clic).
- Version téléphone (instantané, privé) : https://claude.ai/artifact/FQBb8SpokSP57Hu12asBmV. Après un changement d'architecture : `python3 scripts/graph_map.py --artifact`, puis republier `graphify-out/artifact/carte-ardane.html` sur cette URL.

## Mémoire (docs/memoire/, lue aussi par l'utilisateur)
- Début de tâche : lire `Demandes.md` (demandes écrites par l'utilisateur), `Chantiers.md`, et selon le sujet `Decisions.md`, `Pieges-connus.md`, le module concerné dans `MODULES` de `scripts/graph_map.py`.
- Fin de tâche : cocher les demandes faites (avec la date), mettre à jour `Chantiers.md`, ajouter une décision ou un piège nouveau en une ligne. Ce qui doit survivre à la session va dans le dépôt, pas dans le scratchpad.

## Localisation (voir HANDOFF.md pour l'état)
- Code en français ; `tr("texte français")` cherche le texte comme clé dans `Shared/Localizable.xcstrings`. Interpolations → `%@` (`%1$@` pour réordonner), `%` littéral → `%%`.
- Langues cibles : en, es, de, it, pt-BR, ja (+ fr source). Chinois et coréen retirés le 2026-10-08 (traductions de mauvaise qualité ; récupérables dans l'historique git). Glossaire : `l10n/GLOSSARY.md`.
- Dates/nombres : `Fmt.locale`. Pluriels : `Fmt.plural`.
- Mot français à plusieurs sens : `tr("Taille", context: "height")` → clé `"Taille [height]"` (le français affiche « Taille »). Singulier identique au pluriel (cours, repas, mois) : `Fmt.plural(n, tr("cours", context: "one"), tr("cours"))`.
- Scripts : `scripts/l10n_scan.py`, `l10n_rewrite.py`, `l10n_catalog.py extract|merge|build|check|sync`, `l10n_chunk_check.py NN`. Nouveau texte : extract → traduire dans `l10n/parts/NN.<langue>.json` → merge → build → sync (le rapport CI affiche `l10n sync`).
- Les UITests sont forcés en français (`-AppleLanguages (fr) -AppleLocale fr_CA`).

## Équipe multi-agents (Chef orchestrateur) — ajouté le 2026-10-22
La session principale est le **Chef de projet technique** : elle reste responsable de la cohérence finale. Elle ne délègue que si cela apporte un gain réel ; une tâche courte ou sur un seul fichier se fait directement.

Agents (`.claude/agents/`, modèle déclaré dans chaque fichier ; le Chef peut le surcharger par appel avec le paramètre `model` de l'outil Agent) :
- `ios-developer` (sonnet) code Swift/SwiftUI/WidgetKit/Intents/StoreKit · `ui-ux-designer` (sonnet) écrans, widgets, accessibilité · `qa-tester` (sonnet) tests dans `Tests/` · `github-ci` (haiku) état Git/CI, propose les commits, n'exécute rien de public · `security-reviewer` (opus, lecture seule) · `research-architect` (sonnet, lecture seule, web) · `code-reviewer` (sonnet, lecture seule) · `ml-engineer` (sonnet, ajouté le 2026-11-04) `scripts/ml/`, entraînements Kaggle, banc d'essai du scanner. Agents intégrés utiles : `Explore` (haiku, recherche ciblée), `Plan`.
- Modèles : haiku = lecture/recherche/synthèse simple ; sonnet = développement, UI, tests, revue ; opus = architecture difficile, bug délicat, audit critique. Pas d'opus pour une tâche simple ; jamais plusieurs agents coûteux sur la même tâche.

Méthode du Chef :
1. Comprendre le besoin et lire `docs/memoire/` (Demandes, Chantiers) ; ne pas explorer tout le dépôt.
2. Découper en tâches petites et vérifiables, chacune avec : fichiers autorisés, critères d'acceptation, ce qui est hors périmètre.
3. Parallèle seulement si les tâches sont indépendantes et ne touchent pas les mêmes fichiers ; sinon séquentiel. Un seul agent écrit dans un fichier donné.
4. Chaque agent rend un rapport court et structuré (résumé, fichiers, vérifications, risques, prochaine action). Le Chef vérifie le diff lui-même, jamais sur la seule foi du rapport.
5. Toute modification de code est relue par `code-reviewer` (un autre agent que l'auteur) ; sécurité ou données sensibles : `security-reviewer`.
6. Tests : pas de Mac, donc `check_swift.py` en local puis CI (`[check]` d'abord). Seul un rapport CI prouve que ça compile ou que les tests passent ; le dire tel quel.
7. Les sous-agents ne lancent pas d'autres agents. Pas de tâche périodique ni d'agent de surveillance sans besoin concret.

Garde-fous : aucun push, merge, tag CI de publication (`[testflight]`, `[interne]`), changement de workflow GitHub ou de secret sans autorisation explicite de l'utilisateur dans la conversation. Ne jamais afficher un secret ni envoyer de données du dépôt à un service externe sans vérifier la destination.

Outils tiers (état au 2026-10-22, à revérifier) : caveman, ponytail, claude-mem et headroom sont activés dans `.claude/settings.json` mais ne sont pas confirmés chargés en session ; ne pas cumuler caveman et ponytail (deux styles de concision). Graphify : `graphifyy` 0.9.87 dans `~/ardane-tools/graphify-venv`, carte dans `graphify-out/` (lire `GRAPH_REPORT.md` avant d'explorer). Superpowers, un skill « ui-ux-pro-max » et « Claude Security » ne sont pas installés ; pour un audit de branche, le skill `security-review` existe dans la session.
