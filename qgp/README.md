# LazyQGP
QGP feeder for OpenComputers, using the same Green / Purple / Blue idea as [LazyMagmatter](../magmatter).

One computer, one Exotic Module, two files: `config.lua` and `main.lua`.
Put **one ME Output Bus and one ME Output Hatch** on the structure, connected to Green, and **one Advanced ME Stocking Input Hatch** connected to Blue. Turn Magmatter mode **off** before generating the puzzle.

Green stores the output clues so OC can read them before trashing them. Use a full-block ME Fluid/Dual Interface and an adapter; it must expose network reads, item configuration and fluid configuration.
A transposer takes items from that interface to an item trash, and fluids to a fluid trash. No Crafting Card on Green, no automatic extraction or unrestricted void storage bus before the script reads the clues.
Route `quarkgluonplasma` to product storage through a QGP-filtered storage bus, priority 1000. The script never selects QGP for trash.

Purple stores/crafts the plasmas. Put a **Crafting Card** in its full-block ME Fluid Interface, with working plasma patterns, ingredients and crafting CPUs on Purple's network.
The output transposer sends exact amounts from that interface into a **passive ME Fluid Interface on Blue**. The descriptor selects the fluid; the program counts how much actually moves.
Purple buffers up to 16,000 mB per slot; keep spare storage for leftovers returned after clearing the selection.

Blue is isolated fluid storage for this module's seven doses. Give it space for at least seven fluid types and all seven quantities.
Connect its stocking hatch, enable **auto-pull**, and set the minimum amount to **1**. No other consumer, bulk-stock connection or automatic refill on Blue.

```text
Exotic ME outputs -> GREEN -> interface -> transposer -> item/fluid trash
PURPLE + crafting -> interface -> transposer -> passive BLUE interface
BLUE fluid storage -> Advanced ME Stocking Input Hatch -> Exotic
```

Default sides, relative to each transposer: Purple/Green interface **west (4)**, Blue interface/item trash **east (5)**, fluid trash **up (1)**.
Connect the three interfaces and two transposers to OC through adapters/cables. Fill their full UUIDs in `config.lua`; adjust sides if your placement differs.
Use full-block interfaces, OC **1.13.3-GTNH**, AE2-NH **1.0.21**, and GT5 **5.09.55.57**. Enable stack inspection for transposer reads. No database or Computronics controller is needed.
Dust mapping includes 70 fixed `name@damage` identities: 60 GT dusts, six BartWorks dusts and four GT++ dusts. These do not depend on the display language or `oreNames`. It cross-checks any recognized ore names and exact English labels, including `Raw Silicon Dust` and isotope names. Pack unification can select a different item: inspect `--materials` and add a verified `dustItems` override or an exact localized `dustLabels` entry. Unknown or conflicting mappings never reach cleanup.

Copy both files to `/home/qgp`. First check the actual methods exposed by your configured UUIDs; `--check` does not change filters or transfer anything. Ordinary item interfaces and multipart interfaces are not substitutes for the full-block fluid/dual interface.
Start with empty Blue storage and clean interface buffers, sufficient power and loaded chunks, then run:
```sh
cd /home/qgp
lua main.lua --check
lua main.lua
```

Only start feeding if every component reports `OK`. A `MISSING` line lists the exact callbacks absent from that address. The ME callbacks and Crafting Card support were checked against the installed OC 1.13.3-GTNH and merged Applied-Energistics-2-NH 1.0.21 binaries, not the old standalone AE2FC 1.0.21 addon.
To inspect the actual Green descriptors and mappings without changing filters or trashing anything, run `lua main.lua --materials`. This needs only Green's two network-read callbacks.

It records seven stable clues, trashes those exact clues, delivers the seven doses, then waits for the stocking hatch to consume them. Dust count `n` needs `1296n` mB plasma; fluid clue `a` mB needs `1000a` mB plasma. **Do not multiply doses by parallel.**
Missing stock, crafting, lag, blocked trash or full Blue storage: wait and retry every 5 seconds, indefinitely. Q stops the program. Unknown clues are left alone.
A lost transfer result pauses instead of guessing. If `qgp.pending` exists after a stop/crash, inspect the machine, clear/reconcile Green and Blue and the interface buffers before removing it and restarting. This is not a crash-atomic delivery guarantee.

One isolated Green/Blue pair per module; Purple may be shared, but use a separate export interface/transposer per computer. Do not refresh recipes or switch modes mid-cycle.
Tested in simulation, **not yet validated in-game**.

Mapping references: the [Huiji QGP guide](https://gtnh.huijiwiki.com/wiki/%E6%8C%87%E5%8D%97:%E7%AE%80%E5%B9%B6%E5%A4%B8%E5%85%8B%E8%83%B6%E5%AD%90%E7%AD%89%E7%A6%BB%E5%AD%90%E4%BD%93%E8%87%AA%E5%8A%A8%E5%8C%96) for registry/metadata mapping, checked against [GT5 material IDs](https://github.com/GTNewHorizons/GT5-Unofficial/blob/5.09.55.57/src/main/java/gregtech/api/enums/MaterialsIDMap.java); [God Forge Control](https://github.com/Navatusein/GTNH-OC-God-Forge-Control/blob/d762a0393cfb91e2bd4bfb0a89009017fbc3c424/src/heliofusion-exoticizer-controller.lua) and [CatForge QGP](https://github.com/sylvie-cat/GTNH-OC-CatForge/blob/8442a9eda4b7c1ac965adf68dc0ba6e3d85f54c0/qgp/qgp_trans.lua) for label-based identification.
The Huiji page mixes 2.8.4 and 2.9+ scripts. Its old database/fluid-drop and slot-0 variants are not used here: the pinned OC 1.13.3 API uses fluid configuration slot 1 and transfer source tank 0. Its one-transposer buffer/condenser layout is a different build, not a drop-in replacement for this Green/Blue setup.
