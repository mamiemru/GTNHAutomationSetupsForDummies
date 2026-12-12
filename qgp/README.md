# LazyQGP
GTNH automation scripts for OC to deal with Quark-Gluon Plasma production, with one shared Plasma Module and several Exotic Modules.

Same idea as the Magmatter setup: Green for the output clues, Blue for plasma input, and Purple for plasma storage.
The difference is that QGP needs **seven different plasmas**, and the program also controls the Plasma Module to produce whatever is needed.
You need one coordinator computer, one plasma computer, and one computer per Exotic Module. Start with a single Exotic Module, so **3 OC computers**.

On Green, clues are first read through the transposers and recorded; only then are they removed.
The six fluid outputs feed passive ME interfaces. The item output feeds a chest with at least 54 slots and an ME import bus.
No trash here, no Space / Time reinsertion, and no network-wide ME read that would mix clues from multiple modules.

Blue uses two ME fluid interfaces, two transposers, and two Quadruple Input Hatches IV: four compartments in the first hatch and three in the second.
These interfaces connect directly to Purple. **Blue is a dosing area, not an additional ME subnet.**
Unlike Magmatter, there is no intermediate tank exposed through a storage bus: the transposer feeds the hatch directly so the program can verify the quantities actually delivered.

Purple receives the plasmas produced by the shared module. Normal materials come from a different ME network.
Green is also a separate ME network. No other consumer may drain Purple while plasma is reserved.
ME interfaces must be **full blocks**, not multipart versions. Output interfaces must have no export configuration.

The finished QGP has its own output hatch, **locked to `quarkgluonplasma`**, with independent extraction.
It must have enough free space for a complete batch, or `1000 * Pex` mB; otherwise, the program will not dose the inputs.
Storage bus priority does not replace this lock or the free-space requirement.

<img width="1000" alt="Overview: plasma production, Purple reserve, Blue dosing, Green clues, and separate QGP output" src="setup.svg" />

The module fronts face **south**. Stand to the south and look north; use F3 to avoid reversing the layout.
Each transposer is directly south of its hatch, with the ME interface or chest one more block to the south.
That puts the machine **north of the transposer, side 2**, and the interface / chest **south, side 3**.
Inputs transfer `3 -> 2`; outputs transfer `2 -> 3`. The adapter must touch the controller directly, not a casing.
Transposer Q reads the QGP output. The pipe extracting the product goes underneath that hatch.

<img width="1000" alt="Hatch positions on the south-facing fronts of the Plasma Module and Exotic Module, with transposer sides" src="facade.svg" />

The Purple subnet looks like this: it exposes only the plasmas needed for QGP and supplies only the dosing interfaces.
The Plasma Module output feeds it through a passive interface; the Exotic worker configures the two Blue interfaces.
An interface buffers 16,000 mB per slot, so the program transfers larger doses in chunks as needed.
Each Quadruple Input Hatch IV compartment holds 64,000 mB. The seventh dose goes into E's third compartment; its fourth compartment stays unused.

<img width="1000" alt="Purple storage and the two dosing stations feeding the seven compartments in use" src="purple.svg" />

To install, copy this folder to `/home/qgp` on every OpenOS computer, then fill in `config_plasma.lua`, `config_exotic.lua`, or `config_coordinator.lua` for that computer's role.
Addresses must be **full UUIDs**. The controller component is named `gt_machine`: do not use the adapter's address instead.
The examples stay at `configured=false` until you fill them in. Configurations for other roles may remain disabled on that computer.
Start with **Pex = 1 in the Exotic GUI and `qgpPerCycle = 1000` in its configuration**, then set `configured=true` in the three configurations being used.
With the supplied limits, the Plasma Module needs both an input hatch **and** an output hatch holding at least **64,000 mB** each.

PS: no T3 database is needed in this version. Set `insertIdsInConverters=true` on the OC server and allow stack inspection; otherwise, fill in all 70 dust identities in `config_catalog.lua`.

For the first startup: empty inputs and clue-capture hardware, no puzzle already generated outside the program, idle machines, a locked QGP output, sufficient power, and loaded chunks.
Run `--check` on all three computers, then `--arm` on the Plasma worker, the Exotic worker, and finally the coordinator. Full commands are in the [technical guide](TECHNICAL-GUIDE.md#startup).

This program waits for resources and free space within its configured timeouts. Do not call it "interruption proof": after a partial transfer or an ambiguous crash, it stops to avoid dosing twice.
**Do not delete journals to force a restart.** The next seven clues are the completion witness, not a product counter in a shared ME network.

For dosing, a dust clue with stack size `n` requires converting `9n` dust into `1296n mB` of plasma; a fluid clue of `a mB` requires converting and delivering `1000a mB`.
**Pex multiplies QGP output, not the seven doses.** The Magmatter formula `|Space - Time| * 144` does not apply here.

Target: GTNH daily 871 / GT5 5.09.55.57, OC 1.13.3-GTNH, AE2-NH 1.0.21, Computronics 1.10.0-GTNH.
**32 simulated tests; not yet validated in-game.** Details, hardware, and adding Exotic Modules: [TECHNICAL-GUIDE.md](TECHNICAL-GUIDE.md). Limitations and code review: [AUDIT.md](AUDIT.md).

Presentation inspired by [LazyMagmatter](../magmatter), with original diagrams and QGP-specific logic.
