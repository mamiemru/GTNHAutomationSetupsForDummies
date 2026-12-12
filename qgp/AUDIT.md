# Audit preliminaire QGP

Date : 9 decembre 2026.

## Mise a jour du guide simple

Les exemples de configuration utilisent maintenant une facade sud : entrees
du sud (3) vers le nord (2), sorties du nord (2) vers le sud (3). Les six UUID
des transposers de capture sont explicites pour le formulaire de copie.
La logique de production n'a pas change et les 32 tests simules ont ete relances
avec succes apres cette modification. Ce nouveau placement reste a qualifier
en jeu ; il ne constitue pas une nouvelle validation physique independante.

## Verdict

**Aucun bloquant restant identifie lors de la derniere revue independante du code audite.** Les corrections finales de placement des trois stations plasma et de prechargement des poussieres sont couvertes par les tests locaux. **Pas encore qualifie en jeu et pas d'optimalite globale prouvee.**

32 tests simules executes avec LuaJ 3.0.1 / Java. L'audit couvre dosage, ordre d'activation, reservations multi-exotiques, protocole, reprises refusees et API cibles. Il ne garantit pas la securite d'un montage different du guide.

## Problemes trouves et corriges

| Probleme | Correction |
| --- | --- |
| Les proxies OC peuvent exposer des tables appelables, pas des fonctions Lua | Detection des fonctions et tables `__call`, regression sur les deux checks workers |
| Le coordinateur synchrone immobilisait le plasma pendant une livraison exotique | RPC asynchrones, un job plasma et plusieurs livraisons independantes, test d'integration avec reponses hors ordre |
| Un cache de 64 resultats arretait la production apres 64 jobs | Cache borne et compteur monotone anti-rejeu ; plus de trois vies de cache testees |
| Des tirages faciles pouvaient passer continuellement devant un ancien tirage lourd | Priorite au tour le plus ancien, puis au volume et a l'identifiant |
| Les archives fluides finies bloquaient au changement de matiere | Injection passive ME, quantite effectivement transferee et capture vide comme preuves |
| Une sortie QGP pleine peut deborder vers les hatches d'indices | Reserve d'un lot complet controlee avant dosage et a nouveau avant activation |
| Les journaux OC bufferises ne prouvent pas la durabilite apres crash serveur | `--arm` a chaque lancement et refus d'une reprise non idle ; aucune promesse d'atomicite inter-mods |
| Trop d'IO a placer autour d'un seul transposer sur une facade plane | Trois stations plasma independantes dans la configuration fournie |
| Export poussiere maintenu a un item, inutilement lent | Prechargement du lot borne, test d'une dose de 54 poussieres transferee en une operation |

## Verification des API

- `transferFluid(sourceSide, sinkSide, count, sourceTank)` retourne `boolean, moved`. Le tank source est zero-based dans le tag OC cible. Aucun tank destination en argument.
- Les interfaces ME blocs acceptent les descripteurs de stacks par table. Les buffers fluides ont une capacite de 16 000 mB par emplacement ; le code procede par morceaux.
- Les interfaces fluides passives acceptent l'injection dans le reseau ME. Le code n'attend pas une accumulation dans leur buffer local.
- Computronics expose le suivi d'activite et `setWorkAllowed`, qui prend effet au tick suivant. L'etat est confirme avant le chargement.
- Le remplacement du journal par `filesystem.rename` est supporte sur les backends natifs OC examines, mais ne rend pas les sauvegardes du monde atomiques.
- Le catalogue correspond a 70 poussieres et dix fluides QGP, pas a tous les plasmas craftables.

## Conditions indispensables

- `insertIdsInConverters=true`, ou les 70 overrides poussiere verifes. Par defaut, `oreNames` peut manquer : sans adaptation, le premier puzzle sera refuse.
- Sortie QGP physiquement verrouillee, exclusivement alimentee par son exotique. `qgpPerCycle` doit correspondre au Pex reel capture lors du tirage.
- IO isoles, hatches initialement vides et interfaces blocs. Pas de doublons physiques caches sous plusieurs adresses/cotes.
- Evacuation QGP externe et evacuation du coffre d'archive items. Ne pas extraire les indices avant leur lecture par le worker.
- Energie suffisante au lancement et pour la generation du prochain puzzle. Le solde wireless n'est pas mesure par ces programmes.

## Couverture executee

- Bornes poussiere 1..6 et fluide 1..63, exactement sept identites, refus des inconnues et doublons.
- Conversion sans multiplication des entrees par Pex, batch borne par matiere et equite des tours.
- Ecriture avant action, refus des journaux non idle/temp, exigence de confirmation operateur.
- Authentification par adresses/port/ID, doublons, anciens IDs evinces, reponses hors ordre, refus des reemissions automatiques.
- Confirmation au tick suivant, tables OC appelables, tank zero-based, blocs de 16 000 mB et transfert partiel.
- Production plasma multi-executions, preuve de fin exotique ultrarapide et absence de redosage en l'absence de preuve.
- Sortie QGP pleine, reserve exacte, mauvaise identite et reserve perdue apres dosage.
- Chevauchement plasma/livraisons multi-exotiques et nettoyage sur erreur du lanceur.

## Risques residuels

1. Aucun essai dans un monde GTNH reel. Les temps et les interactions physiques doivent etre qualifies.
2. Les erreurs et redemarrages ambigus demandent une intervention ; aucune reprise automatique n'est livree.
3. Une partition reseau peut retarder une pause distante. L'arret logiciel n'est pas un dispositif de securite materiel.
4. Les plafonds logiciels doivent accepter au moins une dose complete. Le code peut faire executer plusieurs recettes internes, mais ne coupe pas une reservation individuelle en plusieurs jobs reseau.
5. L'heuristique ne minimise pas exactement le makespan sous toutes les contraintes d'energie et de transfert.

## Sources cibles

- [GT5 - puzzle QGP](https://github.com/GTNewHorizons/GT5-Unofficial/blob/5.09.55.57/src/main/java/tectech/thing/metaTileEntity/multi/godforge/MTEExoticModule.java)
- [GT5 - recettes et pools](https://github.com/GTNewHorizons/GT5-Unofficial/blob/5.09.55.57/src/main/java/tectech/loader/recipe/Godforge.java)
- [OC - transferts](https://github.com/GTNewHorizons/OpenComputers/blob/1.13.3-GTNH/src/main/scala/li/cil/oc/server/component/traits/InventoryTransfer.scala)
- [AE2-NH - buffers fluides](https://github.com/GTNewHorizons/Applied-Energistics-2-NH/blob/1.0.21/src/main/java/com/glodblock/github/util/DualityFluidInterface.java)
- [Computronics - machines GT](https://github.com/GTNewHorizons/Computronics/blob/1.10.0-GTNH/src/main/java/pl/asie/computronics/integration/gregtech/gregtech5/DriverMachine.java)
