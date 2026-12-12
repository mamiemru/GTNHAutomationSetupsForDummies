# QGP - Un Plasma Module pour plusieurs Exotic Modules

GTNH daily 871, GT5-Unofficial 5.09.55.57. Programmes Lua 5.2/OpenOS.
Code teste sur simulations, pas encore qualifie en jeu. Lire AUDIT.md.

## Montage illustre

Voir README.md et les trois schemas setup.svg, facade.svg et purple.svg.
Les exemples ciblent maintenant une facade SUD : hatch au NORD du transposer
(side=2), interface ME ou coffre au SUD (side=3). Les autres orientations demandent
de changer les cotes. Ne pas appliquer ces nouveaux exemples a un ancien montage
vertical sans refaire ses branchements. Les templates restent configured=false.

## Fonctionnement

- Un coordinateur maintient les demandes des exotiques et les reservations.
- Un worker plasma fabrique une seule matiere par job, en quantite comptee.
- Un worker par exotique capture les sept indices, archive ces indices, puis livre les sept doses exactes.
- Les workers fonctionnent sur des ordinateurs independants. Le coordinateur ne bloque pas la production plasma pendant une livraison exotique.
- Priorite aux tours anciens, puis au volume restant. Les demandes de meme matiere peuvent etre regroupees. C'est une heuristique equitable, pas une preuve d'optimalite globale.

## Prerequis

- OpenComputers 1.13.3-GTNH, AE2-NH 1.0.21, Computronics 1.10.0-GTNH.
- Interfaces ME blocs, pas les versions multipart.
- Inspection des stacks OC autorisee et `insertIdsInConverters=true` cote serveur pour obtenir `oreNames`. Si ce dernier reglage est impossible, remplir `config_catalog.lua:dustItems` avec les 70 identites `registry@damage` verifiees sur cette installation. Le programme refuse les inconnues, il ne devine jamais via les noms traduits.
- Stockage disque OpenOS pour les journaux, modems, transposers, adapters pour les composants `gt_machine`.
- Chaine chargee et IO exclusifs. Pas d'autre consommateur des plasmas du tampon, pas de remplissage automatique des entrees machines.
- Aucune autre arrivee de fluide dans la sortie QGP ; uniquement une evacuation independante.

## Montage

### Partie plasma commune

Trois stations distinctes permettent de placer les IO sur la facade plane du module :

1. Interface ME items -> transposer items -> input bus ordinaire.
2. Interface ME fluide configuree par OC -> transposer fluide -> input hatch ordinaire d'au moins 64 000 mB.
3. Output hatch ordinaire -> transposer sortie -> interface ME fluide passive, sans aucun filtre d'export.

Un adapter expose le controleur plasma au worker plasma. L'exemple reserve un slot d'input bus, un reservoir fluide et une sortie de 64 000 mB. Aucun autre input ne doit alimenter le module.

Le worker charge un lot fluide complet avant activation. L'input hatch et l'output
hatch doivent chacune contenir au moins 64 000 mB avec les limites des exemples.

Pour suivre les couleurs du README : le ME des matieres normales alimente les
deux stations d'entree plasma. La sortie plasma injecte dans un ME violet reserve.
Les interfaces de dosage bleues sont sur ce MEME ME violet, pas sur un quatrieme
reseau. Les captures alimentent un ME vert d'archive distinct. Ne pas relier ces
reseaux par un cable ME commun. Un ordinateur OC distinct gere chaque worker.

### Par exotique

1. Deux stations interface ME fluide -> transposer -> Quadruple Input Hatch IV. Les deux hatches offrent huit compartiments de 64 000 mB ; sept sont utilises.
2. Un output bus MV ou superieur pour les indices poussieres. Un transposer lit ce bus puis transfere dans un coffre d'archive. Un import bus ME externe evacue uniquement ce coffre.
3. Six output hatches ordinaires pour les indices fluides. Chaque hatch est lue puis evacuee par transposer dans une interface ME passive. Les sorties de capture ne doivent pas etre videes par un autre systeme.
4. Une output hatch distincte, explicitement verrouillee sur `quarkgluonplasma`, avec une capacite d'au moins `1000 * Pex` mB. Un transposer en surveille le contenu ; une evacuation externe retire le QGP.
5. Un adapter expose le controleur exotique a son worker.

Le choix automatique des compartiments repose sur des hatches vides et des plasmas distincts. Les quatre premieres doses vont dans la premiere quadruple hatch, les trois suivantes dans la seconde. Un transposer doit etre adjacent aux blocs qu'il manipule ; il ne passe pas a travers le controleur.

### Reseaux

- Le stockage ME fournit les matieres normales et transporte les plasmas produits. Les interfaces passives injectent les sorties dans ME.
- Un ordinateur pour le coordinateur, un pour le plasma, un par exotique. Des modems relient les ordinateurs ; leurs reseaux locaux de composants restent separes.
- Les exemples utilisent le port 871 et des adresses modem explicitement autorisees. Ce filtrage n'est pas une protection cryptographique contre un administrateur ou un mod hostile.

## Configuration initiale

Installer ce dossier sous `/home/qgp` sur chaque ordinateur. Renseigner les UUID complets et les cotes dans les fichiers de configuration. Les exemples sont intentionnellement `configured=false` et contiennent des marqueurs `REPLACE` : ils ne doivent pas agir avant installation.

- `config_plasma.lua` : worker plasma et ses trois stations.
- `config_exotic.lua` : dupliquer/configurer sur chaque worker exotique, avec son controleur, son modem, ses IO et son journal distincts.
- `config_coordinator.lua` : modem du plasma, liste des modems exotiques et identifiants stables.
- `config_catalog.lua` : liste QGP source de 70 poussieres et dix fluides. Ne pas ajouter tous les plasmas simplement craftables par le module.

Cotes OC : nombres 0..5, a relever selon le placement. Slots items et interfaces : a partir de 1. Tanks de `transferFluid` : a partir de 0 dans cette version OC. Le champ `destination.tank` est un indice de relecture, pas un choix du reservoir de destination dans l'API.

## Reglages en exploitation

1. Energie : tension/OC et reserve wireless dans les GUI. Lua ne dispose pas ici de lecture du solde wireless ni de setter de tension/parallele.
2. Taille des lots : Pex dans la GUI exotique, et `qgpPerCycle = 1000 * Pex` dans sa configuration. Conserver cette correspondance et ne jamais modifier Pex pendant une demande deja generee. Le parallele plasma GUI peut etre reduit ; un job peut alors demander plusieurs executions internes.

Les plafonds logiciels `maxOutput`, `maxRecipes` et `maxDustInput` doivent correspondre entre coordinateur et plasma. Les valeurs d'exemple (64 000 mB, 126 recettes, 64 poussieres) acceptent toute dose QGP individuelle. Ce ne sont pas des objectifs de remplissage : on ne fabrique que les besoins connus regroupables. **Ne pas abaisser ces plafonds sous une dose individuelle** : cette version refuse un tel job, elle ne fractionne pas une reservation individuelle entre plusieurs jobs. Les executions internes du module peuvent en revanche etre multiples.

Le batch natif GT peut rester desactive. Le dosage des ingredients borne la production meme si le parallele machine est superieur au besoin.

## Lancement

Les machines doivent etre inactives, avec entrees et captures vides. La sortie QGP peut contenir du QGP anterieur ; elle devra liberer assez de place avant chaque livraison. Ne pas utiliser un puzzle deja genere hors programme comme premier puzzle : il faut une mise en service propre et reconciliee.

Sur le worker plasma :

```sh
lua /home/qgp/run.lua plasma /home/qgp/config_plasma.lua --check
lua /home/qgp/run.lua plasma /home/qgp/config_plasma.lua --arm
```

Sur chaque worker exotique :

```sh
lua /home/qgp/run.lua exotic /home/qgp/config_exotic.lua --check
lua /home/qgp/run.lua exotic /home/qgp/config_exotic.lua --arm
```

Sur le coordinateur, en dernier :

```sh
lua /home/qgp/run.lua coordinator /home/qgp/config_coordinator.lua --check
lua /home/qgp/run.lua coordinator /home/qgp/config_coordinator.lua --arm
```

`--check` desactive le controleur du worker et verifie les lectures sans exporter ni transferer. Il ne certifie pas le verrou physique QGP, le Pex GUI ou les blocs accessibles par plusieurs transposers. Sur le coordinateur, il ne contacte pas les workers.

`--arm` est requis a chaque lancement. C'est une confirmation operateur apres controle, pas une reparation automatique du journal. Un journal non idle reste bloque.

Pour examiner un journal sans lancer les transferts :

```sh
lua /home/qgp/run.lua exotic /home/qgp/config_exotic.lua --status
```

## Erreurs et redemarrages

- Une erreur de transfert partiel, une matiere inconnue ou un timeout provoque une quarantaine. Le controleur local est desactive et les filtres d'export sont retires autant que possible.
- Desactiver une machine n'annule pas une recette en cours. Les matieres deja consommees et les sorties a venir doivent etre reconciliees.
- Le coordinateur envoie une pause aux workers sur erreur ; une partition reseau ou un worker bloque peut retarder sa prise en compte.
- Aucun retry automatique de job avec un nouvel ID. Les doublons recents renvoient le resultat en cache ; les anciens IDs evinces sont refuses par un compteur monotone persistant.
- Apres crash ou rollback, verifier journaux, fichiers `.tmp`, entrees, sorties, archives, buffers des interfaces et stocks ME, meme si un journal parait idle. Les sauvegardes OC et Minecraft ne sont pas une transaction commune.
- Ne pas supprimer les journaux pour "reparer" sans reconciliation. Cette livraison ne fournit pas d'outil de reprise automatique ni de reset destructif.
- Le worker attend les sept indices suivants comme preuve de fin apres consommation des doses. Un manque d'energie pour generer ces indices peut provoquer un timeout alors que le QGP precedent est deja produit : ne pas redoser.

## Tests

Depuis ce dossier, avec Lua 5.2 ou compatible :

```sh
lua tests/run.lua
```

Verification locale realisee avec LuaJ 3.0.1 :

```sh
java -cp "CHEMIN/luaj-jse-3.0.1.jar" lua tests/run.lua
```

32 tests simules passes. Ce resultat ne remplace pas l'essai materiel : un exotique, puis deux, puis rupture de matiere, sortie pleine et interruption controlee.
