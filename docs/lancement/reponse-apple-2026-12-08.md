# Refus d'Apple du 2026-12-08 (3.1.2(c)) : ce que le PDG fait pour resoumettre

1. Installer la nouvelle version publique (`[testflight]`) sur l'iPhone et ouvrir la page Premium : vérifier que le montant facturé (44,99 $ /an, 4,99 $ /mois) est le prix le plus gros, et que l'essai gratuit n'apparaît qu'en petit sous le bouton « Continuer ».
2. Capture « Review Information » des 2 abonnements : **ne pas y toucher**. Ils sont « Ready for Review », donc Apple la verrouille (« Save » grisé, constaté le 2026-12-08). Le message ci-dessous l'explique. Captures prêtes au cas où elle se débloque : `docs/design/2026-12-08-paywall-3-1-2c/capture-review-premium-annuel.png` et `…-mensuel.png`.
3. Version 1.0 : retirer le build 713, choisir le nouveau build, puis « Resubmit to App Review » avec le message ci-dessous (en réponse au message d'Apple dans App Review, ou dans les notes de la version).

Les prix cités sont ceux de la capture TestFlight du 2026-12-03 (44,99 $ par an, 4,99 $ par mois). S'ils ont changé dans App Store Connect, les remplacer.

---

Hello,

Thank you for your review. We have updated both subscription purchase screens: the main Premium screen, and the offer shown at the end of onboarding.

- On each plan, the billed amount and its period ("$44.99 /year", "$4.99 /month") are now the largest and most prominent pricing element. The billed amount of the selected plan ("$44.99 per year") is also repeated in large type directly above the purchase button.
- The free trial is no longer shown in badges, headlines or on the button. It is mentioned only in small secondary text: under the purchase button and, on the main Premium screen, in the legal terms at the bottom. The text under the button states that the billed amount is charged automatically to the Apple Account when the 7-day free trial ends, unless the user cancels at least 24 hours before it ends. It also states that the subscription renews automatically at the same price.
- The per-month equivalent of the yearly plan ("equal to $3.75 per month") is shown in smaller secondary text under the billed amount. The colored "savings" badge has been removed.
- The purchase button now reads "Continue".

The review screenshot attached to both subscriptions still shows the previous screen: App Store Connect keeps it locked while they are Ready for Review. Build 758, attached to version 1.0, contains the corrected purchase screens.

Thank you.
