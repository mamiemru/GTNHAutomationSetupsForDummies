# LazyQGP
QGP feeder for OpenComputers, using Green/Purple interfaces and Ender IO ports.

One computer, one Exotic Module, `config.lua` and `main.lua`.
Put **one ME Output Bus and one ME Output Hatch** on the structure, connected to Green, and **one Advanced ME Stocking Input Hatch** connected to Blue. Turn Magmatter mode **off** before generating the puzzle.

Green stores the output clues so OC can read them before clearing them. Use a full-block ME Fluid/Dual Interface and an adapter for network reads. The clear Redstone output controls the Ender IO conduit/IO-port route. No cleanup transposer is used.
Route `quarkgluonplasma` to product storage through a QGP-filtered storage bus, priority 1000. The script never selects QGP for trash.

Purple stores/crafts the plasmas. Put a **Crafting Card** in its full-block ME Fluid Interface, with working plasma patterns, ingredients and crafting CPUs on Purple's network.
Place a passive full-block ME Dual Interface on `outputSide`, on the dedicated Blue subnet with fluid storage and the stocking hatch. Leave its filters empty. The interface inserts into Blue's ME storage, not its local tanks; it needs power, a channel and available fluid storage, but no OC adapter. An existing fluid tank can still be used instead.
The feeder prepares up to six different plasmas at once in Purple, with 16,000 mB per slot. Transfers are serial and journaled by dose, so a ready slot can deliver without waiting for another plasma. The seventh dose uses the first released slot once its leftovers have returned to Purple. Keep spare Purple storage for those leftovers.

For seven plasmas in parallel, attach a second full-block ME Dual Interface to another face of the **same output transposer** and to the Purple ME network. Connect its adapter to OC, set `purpleExtraInterface` to the new `fluid_interface` UUID and `purpleExtraSide` to that transposer face. Add a Crafting Card if it should request missing plasma through AE. The feeder uses only slot 1 of the second interface, for dose 7. Leave both settings unset to keep the six-slot setup.

```text
Exotic ME outputs -> GREEN -> interface -> Ender IO conduit/IO port
PURPLE + crafting -> interface -> transposer -> BLUE Dual Interface -> ME fluid storage -> stocking hatch
```

Default sides: Purple interface **west (4)** and destination **east (5)**; keep your actual configured sides when replacing the tank in place. Set `clearRedstone` and `clearRedstoneSide` to the OC Redstone I/O controlling the Ender IO clear route.
Connect Green, Purple, the output transposer and Redstone I/O to OC through adapters/cables. Fill their full UUIDs in `config.lua`; adjust sides if your placement differs.
Use full-block interfaces, OC **1.13.3-GTNH**, AE2-NH **1.0.21**, and GT5 **5.09.55.57**. Enable stack inspection for transposer reads. No database or Computronics controller is needed.
Dust mapping includes 70 fixed `name@damage` identities: 60 GT dusts, six BartWorks dusts and four GT++ dusts. These do not depend on the display language or `oreNames`. It cross-checks any recognized ore names and exact English labels, including `Raw Silicon Dust` and isotope names. Pack unification can select a different item: inspect `--materials` and add a verified `dustItems` override or an exact localized `dustLabels` entry. Unknown or conflicting mappings never reach cleanup.

Copy `start.lua`, `bootstrap.lua`, `main.lua` and `config.lua` to any directory. `start.lua` follows the active QGP branch until the PR is merged. First check the actual methods exposed by your configured UUIDs; `--check` does not change filters or transfer anything. Ordinary item interfaces and multipart interfaces are not substitutes for the full-block fluid/dual interface.
Start with clean interface buffers and empty destination storage for this cycle, a working Ender IO clear route, sufficient power and loaded chunks, then run:
```sh
cd /home/qgp
lua main.lua --check
lua start.lua
```

Only start feeding if every component reports `OK`. A `MISSING` line lists the exact callbacks absent from that address. The ME callbacks and Crafting Card support were checked against the installed OC 1.13.3-GTNH and merged Applied-Energistics-2-NH 1.0.21 binaries, not the old standalone AE2FC 1.0.21 addon.
To inspect the actual Green descriptors and mappings without changing filters or trashing anything, run `lua main.lua --materials`. This needs only Green's two network-read callbacks.

It records seven stable clues, holds the Green clear signal high while polling the remaining items and fluids, and turns it off before sending doses. It also turns it off on timeout or a controlled stop. Configure the Ender IO extraction to run while the signal is high. The clear route must protect finished QGP independently of the script. Dust count `n` needs `1296n` mB plasma; fluid clue `a` mB needs `1000a` mB plasma. **Do not multiply doses by parallel.** The transposer confirms acceptance by the destination, not consumption by the hatch.

`--check` lists the exposed tank count on all six transposer faces. `purpleSide` and the optional `purpleExtraSide` must each expose six tanks; `outputSide` must expose at least one. An empty tank reports `amount=0`; seeing a tank does not prove that the destination network can accept fluid.

Missing stock, crafting, lag, a blocked output or a busy clear route are retried without forgetting completed doses. Q stops the program. A leftover `.transfer` marker is cleared automatically only when the matching journal entry already records the full attempted quantity. Otherwise, or if the journal is invalid or unversioned, automatic resumption is blocked. Inspect the module's **Expected Inputs**, the destination and the saved quantities before reconciling those files. Do not remove the marker and blindly restart: a transfer may have partially or fully succeeded.

The saved cycle is limited to 4 KiB and its `.transfer` marker to 256 bytes. Oversized files pause the feeder without changing the saved progress. The journal format is unchanged.

One isolated Green/Ender IO route per module; Purple may be shared, but use a separate export interface/transposer per computer. Do not refresh recipes or switch modes mid-cycle.
Tested in simulation, **not yet validated in-game**.

Mapping references: the [Huiji QGP guide](https://gtnh.huijiwiki.com/wiki/%E6%8C%87%E5%8D%97:%E7%AE%80%E5%B9%B6%E5%A4%B8%E5%85%8B%E8%83%B6%E5%AD%90%E7%AD%89%E7%A6%BB%E5%AD%90%E4%BD%93%E8%87%AA%E5%8A%A8%E5%8C%96) for registry/metadata mapping, checked against [GT5 material IDs](https://github.com/GTNewHorizons/GT5-Unofficial/blob/5.09.55.57/src/main/java/gregtech/api/enums/MaterialsIDMap.java); [God Forge Control](https://github.com/Navatusein/GTNH-OC-God-Forge-Control/blob/d762a0393cfb91e2bd4bfb0a89009017fbc3c424/src/heliofusion-exoticizer-controller.lua) and [CatForge QGP](https://github.com/sylvie-cat/GTNH-OC-CatForge/blob/8442a9eda4b7c1ac965adf68dc0ba6e3d85f54c0/qgp/qgp_trans.lua) for label-based identification.
The Huiji page mixes 2.8.4 and 2.9+ scripts. This setup uses OC fluid configuration and inspection slots 1-6 and transfer source indices 0-5. Its one-transposer buffer/condenser layout is a different build, not a drop-in replacement for this Green/Blue setup.
