# LazyQGP
GTNH automation scripts for OC to deal with Quark-Gluon Plasma production, with one shared Plasma Module and several Exotic Modules.

Même idée que le setup magmatter : green pour les indices en sortie, blue pour l'entrée des plasmas, purple pour leur stockage.
La différence, c'est que le QGP demande **sept plasmas différents**, et le programme pilote aussi le Plasma Module pour fabriquer ce qui manque.
Il faut un PC coordinateur, un PC pour le plasma et un PC par Exotic Module. Pour commencer : un seul exotique, donc **3 PC OC**.

Dans le green, les indices passent d'abord par les transposers pour être lus et enregistrés, ensuite seulement ils sont évacués.
Les six sorties fluides vont dans des interfaces ME passives, la sortie items va dans un coffre d'au moins 54 slots avec un import bus ME.
Pas de trash ici, pas de réinsertion Space / Time, et pas de lecture globale d'un ME qui mélangerait les indices de plusieurs modules.

Le blue utilise deux interfaces ME fluides, deux transposers et deux Quadruple Input Hatches IV : quatre compartiments dans la première, trois dans la seconde.
Ces interfaces sont directement sur le réseau purple. **Blue est une zone de dosage, pas un subnet ME supplémentaire.**
On ne reprend pas le tank avec storage bus de Magmatter : ici le transposer alimente directement la hatch, pour vérifier les quantités réellement livrées.

Le purple reçoit les plasmas produits par le module commun. Les matières normales viennent d'un autre réseau ME.
Le green est également un réseau ME séparé. Aucun autre consommateur ne doit vider le purple pendant une réservation.
Les interfaces ME doivent être des **blocs**, pas des multipart. Celles des sorties restent sans configuration d'export.

Le QGP fini a sa propre output hatch, **verrouillée sur `quarkgluonplasma`**, et son extraction indépendante.
Elle doit garder assez de place libre pour un lot entier, soit `1000 * Pex` mB, sinon le programme ne dose pas.
La priorité d'un storage bus ne remplace pas ce verrou et cette réserve de place.

<img width="1000" alt="Vue d'ensemble : production plasma, reserve purple, dosage blue, indices green et sortie QGP separee" src="setup.svg" />

Les façades regardent vers le **sud**. Place-toi au sud et regarde vers le nord, avec F3 pour ne pas inverser le montage.
Chaque transposer est directement au sud de sa hatch ; l'interface ME ou le coffre est encore un bloc plus au sud.
Donc la machine est au **nord du transposer, côté 2**, et l'interface / coffre au **sud, côté 3**.
Les entrées transfèrent `3 -> 2`, les sorties `2 -> 3`. L'adapter touche directement le contrôleur, pas une casing.
Le transposer Q lit la sortie QGP ; le tuyau qui évacue le produit se place sous cette hatch.

<img width="1000" alt="Placement des hatches sur les facades sud du Plasma Module et de l'Exotic Module, avec les cotes des transposers" src="facade.svg" />

Le subnet Purple ressemble à ça : il n'expose que les plasmas utiles au QGP et n'alimente que les interfaces de dosage.
La sortie du Plasma Module injecte dedans par une interface passive ; les deux interfaces du blue sont configurées par le worker exotique.
Une interface tamponne 16 000 mB par emplacement, donc le programme transfère en plusieurs morceaux quand il faut.
Les compartiments des Quadruple Input Hatches IV font 64 000 mB chacun. La septième dose va dans le troisième compartiment de E, le quatrième reste inutilisé.

<img width="1000" alt="Detail du stockage purple et des deux stations de dosage vers les sept compartiments utilises" src="purple.svg" />

Pour installer : copier ce dossier sous `/home/qgp` sur chacun des PC OpenOS, puis remplir `config_plasma.lua`, `config_exotic.lua` ou `config_coordinator.lua` selon le rôle du PC.
Les adresses sont les **UUID complets**. Le composant du contrôleur s'appelle `gt_machine` : ne pas mettre l'adresse de l'adapter à sa place.
Les exemples restent en `configured=false` tant que tu ne les as pas remplis. Les configurations des autres rôles peuvent rester désactivées sur ce PC.
Commencer avec **Pex = 1 dans la GUI exotique et `qgpPerCycle = 1000` dans sa config**, puis mettre `configured=true` dans les trois configs utilisées.
Le plasma a besoin d'une input hatch **et** d'une output hatch d'au moins **64 000 mB** avec les limites fournies.

PS : pas besoin de database T3 dans cette version. Il faut `insertIdsInConverters=true` côté serveur OC et l'inspection des stacks autorisée ; sinon renseigner les 70 identités de poussières dans `config_catalog.lua`.

Pour le premier lancement : entrées et captures vides, pas de puzzle déjà généré hors programme, machines inactives, sortie QGP verrouillée, énergie et chunks chargés.
Faire `--check` sur les trois PC, puis `--arm` sur le plasma, l'exotique et enfin le coordinateur. Les commandes complètes sont dans le [guide technique](GUIDE-TECHNIQUE.md#lancement).

Ce programme attend les ressources et la place dans les limites de ses timeouts. Il ne faut pas le vendre comme « interruption proof » : après un transfert partiel ou un crash ambigu, il s'arrête pour éviter de redoser.
**Ne pas effacer les journaux pour forcer une reprise.** Les sept nouveaux indices servent de preuve de fin ; pas un compteur de produit dans un ME partagé.

Pour les doses : une poussière d'indice `n` donne `9n` poussières à convertir puis `1296n mB` de plasma ; un indice fluide de `a mB` donne `1000a mB` à convertir et à livrer.
**Pex multiplie la sortie QGP, pas les sept doses.** La formule Magmatter `|Space - Time| * 144` ne s'applique pas ici.

Cible : GTNH daily 871 / GT5 5.09.55.57, OC 1.13.3-GTNH, AE2-NH 1.0.21, Computronics 1.10.0-GTNH.
**32 tests simulés, pas encore validé en jeu.** Détails, matériel et ajout d'exotiques : [GUIDE-TECHNIQUE.md](GUIDE-TECHNIQUE.md). Limites et revue du code : [AUDIT.md](AUDIT.md).

Présentation inspirée de [LazyMagmatter](../magmatter), avec des schémas originaux et une logique propre au QGP.
