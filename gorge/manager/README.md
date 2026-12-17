# Godforge Stock Maintainer

One OpenComputers PC, two adapters with full-block ME Dual Interfaces, and one OC Redstone I/O block (or Redstone Card). No transposer, database or pattern editing required.

| Component | Connection |
| --- | --- |
| `stockInterface` | The isolated AE subnet exposing the contents of the replenishers. Do not expose the mainnet bulk storage or the Exoticizer clue outputs here. |
| `mainInterface` | The mainnet with processing patterns, ingredients and crafting CPUs. Craft results stay on this network. |
| `redstone` / `redstoneSide` | OC redstone component and the side wired to a lamp or other alarm input. An ME Level Emitter is not an OC output. |

The replenishers must pull from the mainnet independently. Give each configured material a route into the monitored stock, matching its exact identity and target. The two AE networks stay separate even though their adapters share the OC cable.

Set the three addresses and side in `config.lua`. Keep `start.lua`, `bootstrap.lua`, `main.lua` and `config.lua` in the same OpenOS directory, then run:

```sh
cd /home/manager
lua start.lua --check
lua start.lua
```

`--check` reads the stock, shows the lowest entry and checks its pattern without submitting a job or writing redstone. Pass `--check` through the bootstrap when needed. Press Q to stop the running program. Before restarting, check for any previous request still running on a mainnet CPU; job tracking is in memory only. Use one controller per monitored inventory.

Every 20 seconds the script checks the current job or reads the stock and picks the lowest `current / target`. An absent catalogue entry counts as zero after a successful scan. Ties follow catalogue order. The request is capped at 10,000 items or 100,000 mB per craft by default; AE may round up to whole pattern batches. It does not read or count mainnet stock, so it can request material already present there if the replenishers have not pulled it yet.

Logs use the display label returned by the mainnet pattern, so dust and its associated plasma are visible by name; the exact registry key remains included where useful for diagnosis.

Missing patterns, refused crafts and network/callback errors print their reason and raise redstone to 15. AE can report missing resources for an unavailable CPU too. A failed craft is retried on the next 20-second check. The lowest-stock entry can block the queue until its issue is resolved. No second request is submitted while a job is calculating or running. After success, the script waits for the stock to increase, raising an alarm after the settling interval if it has not. If consumption hides the increase, pause consumption and let the stock rise. An ambiguous request exception is not automatically replayed; check the AE CPU before restarting.

The editable catalogue covers GT5 `5.09.55.57` through the dust-first production route: 85 dusts, 10 raw QGP fluids, 95 plasmas, and Space/Time. It excludes optional molten routes and finished QGP/Magmatter. Common entries start at 1,000,000 items or mB, expensive ones at 100,000. These are starter targets, not cost measurements. Set an entry to `0` to disable it. Match dust registry IDs and metadata to your patterns if they use different unified dust stacks.

Magmatter Draconium uses the Draconic Evolution item `DraconicEvolution:draconium_dust@0`; the Magmatter controller also accepts exact known dust labels as a fallback when a mod uses a different registry ID.

Sources: [God Forge Control develop](https://github.com/Navatusein/GTNH-OC-God-Forge-Control/blob/develop/src/heliofusion-exoticizer-controller.lua), [OC 1.13.3-GTNH crafting callbacks](https://github.com/GTNewHorizons/OpenComputers/blob/1.13.3-GTNH/src/main/scala/li/cil/oc/integration/appeng/NetworkControl.scala), [OC request output handling](https://github.com/GTNewHorizons/OpenComputers/blob/1.13.3-GTNH/src/main/scala/li/cil/oc/integration/appeng/RequestedJobs.scala), [GT5 recipes and pools](https://github.com/GTNewHorizons/GT5-Unofficial/blob/5.09.55.57/src/main/java/tectech/loader/recipe/Godforge.java). Not validated in-game.
