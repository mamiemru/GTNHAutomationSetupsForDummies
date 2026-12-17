# LazyMagmatter
GTNH automation script for OC to deal with Magmatter Production in any case scenario


Program par claude code, il demande un subnet green (output des elements)
subnet blue (input des plasma), purple (storage des plasma)

dans le subnet vert placer une storage bus pour virer la magmatter ailleur (prio 1000), une stocking set en space et time pour re insertion.
les 3 subnets ont un adapteur connecté à une interface, le channel purple to blue a un transposer d'une interface vers un tank 
le tank est storage bus sur le blue, il y a un autre transposer depuis l'interface du sub green vers une trash à item.
The current script targets GT5 `5.09.55.57` and OC `1.13.3-GTNH` with full-block ME Dual Interfaces. No database or fluid drops are needed. Enable OC stack inspection for the Green transposer.

Ce que j'ai remarqué des setup déjà présent sur d'autre tuto repo c'est qu'il ne prend pas comptes des lags serveur d'avoir un gros AE ou un serveur de merde.
Aussi que lorsqu'on craft un gros truc (genre la gate) on vide tout le storage qui sert à replanish le purple subnet donc la plus part des programmes crash car ils trouvent
pas les resources. Le miens il préfèrera attendre et toutes les 5 secondes re essayer ce qui est "interuption proof" et "mamie proof" (très important).

The Green interface buffers just the captured dust in item slot 1. The transposer trashes one matching item, then the script clears that filter. Space and Time are still routed by the AE setup, not trashed or used as a condition for Green to be considered empty. Both clues must be visible to OC together before it starts a cycle. Keep the Green cleanup interface dedicated to the script and clear old filters before the first run.

`plasma.neutronium` and `plasma.cosmicneutronium` are different fluids. The script selects dusts by exact registry/metadata first, then exact known labels as a fallback for mod-specific outputs such as Draconic Evolution dust. Six-Phased Copper is accepted by the controller but is not in the [Magmatter draw map for this GT5 version](https://github.com/GTNewHorizons/GT5-Unofficial/blob/5.09.55.57/src/main/java/tectech/loader/recipe/Godforge.java#L714-L733).

Run `lua start.lua` from the directory containing the config. It updates `main.lua` from the repository `main` branch before starting; `config.lua` is never overwritten. Use `lua main.lua` only for an offline/manual start. If interrupted after cleanup starts, inspect Green, Purple and Blue before restarting. The script does not replay a transfer with an unknown result. Not tested in-game.

Start it from the directory where these files were installed, for example: `cd /home/magmatter` then `lua start.lua`. The directory does not need to be under `/home/gorge`.

The current cycle is persisted in `magmatter.state`: selected dust, selected plasma, remaining amount and the `clear`/`feed` step survive a computer restart or a stage timeout. The manager keeps that state in memory too, so it waits for the selected plasma to return instead of starting a new dust cycle. Delete that file only after manually reconciling Green, Purple and Blue.

Each cycle is strict: the next step cannot start until the previous one returns success. `stageTimeoutSeconds` (120 by default) limits detection, dust removal, plasma selection and plasma delivery. On timeout or step failure, the current cycle is abandoned and the program returns to dust detection. If the dust is still present, it is detected again; if it was already moved, the program waits for the next dust instead of replaying the cycle.


<img width="1257" height="1133" alt="image" src="https://github.com/user-attachments/assets/d89095a5-25f6-4971-ad4c-85a7785a4a35" />

<img width="670" height="944" alt="image" src="https://github.com/user-attachments/assets/96e823a1-e5f3-4dd6-a098-47ecfc870246" />


Le subnet Purple resemble à sa, son but est d'exposer que ce qui est utile, les drives sont des "default storages" car il faut vider l'interface après avoir transféré les fluids du purple vers blue subnet.
l'interface du haut est le mainnet de la base.

<img width="803" height="1179" alt="image" src="https://github.com/user-attachments/assets/509a992a-54c8-444b-8ead-405570609954" />
