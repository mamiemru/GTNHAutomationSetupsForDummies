# QGP - One Plasma Module for Multiple Exotic Modules

GTNH daily 871, GT5-Unofficial 5.09.55.57. Lua 5.2/OpenOS programs.
Code tested in simulations, not yet validated in-game. Read AUDIT.md.

## Illustrated Setup

See README.md and the three diagrams setup.svg, facade.svg and purple.svg.
The examples now target a SOUTH-facing front: hatch NORTH of the transposer
(side=2), ME interface or chest SOUTH (side=3). Other orientations require
changing the sides. Do not apply these new examples to an old vertical setup
without redoing its connections. The templates remain configured=false.

## Operation

- A coordinator maintains the exotic modules' requests and reservations.
- A plasma worker produces a single material per job, in a counted quantity.
- One worker per exotic module captures the seven clues, archives those clues, then delivers the seven exact doses.
- Workers run on independent computers. The coordinator does not block plasma production during an exotic delivery.
- Older rounds take priority, followed by remaining volume. Requests for the same material can be grouped. This is a fair heuristic, not a proof of global optimality.

## Prerequisites

- OpenComputers 1.13.3-GTNH, AE2-NH 1.0.21, Computronics 1.10.0-GTNH.
- Full-block ME interfaces, not the multipart versions.
- OC stack inspection enabled and `insertIdsInConverters=true` on the server to obtain `oreNames`. If the latter setting is not possible, populate `config_catalog.lua:dustItems` with the 70 `registry@damage` identities verified on this installation. The program rejects unknown identities; it never guesses from translated names.
- OpenOS disk storage for journals, modems, transposers, adapters for the `gt_machine` components.
- The entire chain loaded and exclusive IO. No other consumers of the buffered plasmas, no automatic filling of machine inputs.
- No other fluid inflow into the QGP output; only independent extraction.

## Setup

### Shared Plasma Section

Three separate stations allow the IO to be placed on the module's flat front:

1. Item ME interface -> item transposer -> ordinary input bus.
2. Fluid ME interface configured by OC -> fluid transposer -> ordinary input hatch of at least 64 000 mB.
3. Ordinary output hatch -> output transposer -> passive fluid ME interface, without any export filter.

An adapter exposes the plasma controller to the plasma worker. The example reserves one input bus slot, one fluid tank and a 64 000 mB output. No other input may feed the module.

The worker loads a full fluid batch before activation. The input hatch and output
hatch must each be able to hold at least 64 000 mB with the example limits.

Following the README colors: the ME network for normal materials feeds the
two plasma input stations. The plasma output injects into a dedicated purple ME network.
The blue dosing interfaces are on this SAME purple ME network, not on a fourth
network. Captured clues feed a separate green archive ME network. Do not connect these
networks with a shared ME cable. A separate OC computer runs each worker.

### Per Exotic Module

1. Two fluid ME interface -> transposer -> Quadruple Input Hatch IV stations. The two hatches provide eight 64 000 mB compartments; seven are used.
2. An MV or higher output bus for dust clues. A transposer reads this bus, then transfers into an archive chest. An external ME import bus empties only this chest.
3. Six ordinary output hatches for fluid clues. Each hatch is read, then emptied by a transposer into a passive ME interface. The capture outputs must not be emptied by another system.
4. A separate output hatch, explicitly locked to `quarkgluonplasma`, with a capacity of at least `1000 * Pex` mB. A transposer monitors its contents; external extraction removes the QGP.
5. An adapter exposes the exotic controller to its worker.

Automatic compartment selection relies on empty hatches and distinct plasmas. The first four doses go into the first quadruple hatch, the next three into the second. A transposer must be adjacent to the blocks it operates on; it does not reach through the controller.

### Networks

- ME storage supplies normal materials and transports the produced plasmas. Passive interfaces inject outputs into ME.
- One computer for the coordinator, one for plasma, one per exotic module. Modems connect the computers; their local component networks remain separate.
- The examples use port 871 and explicitly allowed modem addresses. This filtering is not cryptographic protection against a hostile administrator or mod.

## Initial Configuration

Install this directory under `/home/qgp` on each computer. Fill in the full UUIDs and sides in the configuration files. The examples are intentionally `configured=false` and contain `REPLACE` placeholders: they must not act before installation.

- `config_plasma.lua`: plasma worker and its three stations.
- `config_exotic.lua`: duplicate/configure on each exotic worker, with its own separate controller, modem, IO and journal.
- `config_coordinator.lua`: plasma modem, list of exotic modems and stable identifiers.
- `config_catalog.lua`: source QGP list of 70 dusts and ten fluids. Do not add all plasmas merely craftable by the module.

OC sides: numbers 0..5, to be determined from the placement. Item and interface slots: starting at 1. `transferFluid` tanks: starting at 0 in this OC version. The `destination.tank` field is a readback index, not a destination tank selection in the API.

## Operating Settings

1. Energy: voltage/overclocking and wireless reserve in the GUIs. Lua has neither a wireless balance readout nor a voltage/parallelism setter here.
2. Batch size: Pex in the exotic GUI, and `qgpPerCycle = 1000 * Pex` in its configuration. Keep these matched and never change Pex while an already-generated request is pending. The plasma GUI parallelism can be reduced; a job may then require several internal executions.

The software limits `maxOutput`, `maxRecipes` and `maxDustInput` must match between coordinator and plasma. The example values (64 000 mB, 126 recipes, 64 dusts) accommodate any individual QGP dose. These are not fill targets: only known requirements that can be grouped are produced. **Do not lower these limits below an individual dose**: this version rejects such a job; it does not split an individual reservation across several jobs. The module may, however, perform multiple internal executions.

Native GT batch mode can remain disabled. Ingredient dosing limits production even if machine parallelism exceeds the requirement.

## Startup

The machines must be inactive, with empty inputs and capture outputs. The QGP output may contain previous QGP; it must free up enough space before each delivery. Do not use a puzzle already generated outside the program as the first puzzle: commissioning must start from a clean, reconciled state.

On the plasma worker:

```sh
lua /home/qgp/run.lua plasma /home/qgp/config_plasma.lua --check
lua /home/qgp/run.lua plasma /home/qgp/config_plasma.lua --arm
```

On each exotic worker:

```sh
lua /home/qgp/run.lua exotic /home/qgp/config_exotic.lua --check
lua /home/qgp/run.lua exotic /home/qgp/config_exotic.lua --arm
```

On the coordinator, last:

```sh
lua /home/qgp/run.lua coordinator /home/qgp/config_coordinator.lua --check
lua /home/qgp/run.lua coordinator /home/qgp/config_coordinator.lua --arm
```

`--check` disables the worker's controller and checks readings without exporting or transferring. It does not certify the physical QGP lock, the GUI Pex or blocks accessible by multiple transposers. On the coordinator, it does not contact the workers.

`--arm` is required at every startup. It is an operator confirmation after checking, not an automatic journal repair. A non-idle journal remains blocked.

To inspect a journal without starting transfers:

```sh
lua /home/qgp/run.lua exotic /home/qgp/config_exotic.lua --status
```

## Errors and Restarts

- A partial-transfer error, an unknown material or a timeout triggers quarantine. The local controller is disabled and export filters are removed as far as possible.
- Disabling a machine does not cancel a recipe in progress. Materials already consumed and outputs yet to come must be reconciled.
- The coordinator sends a pause to the workers on error; a network partition or a blocked worker may delay it taking effect.
- No automatic job retry with a new ID. Recent duplicates return the cached result; old evicted IDs are rejected by a persistent monotonic counter.
- After a crash or rollback, check journals, `.tmp` files, inputs, outputs, archives, interface buffers and ME stocks, even if a journal appears idle. OC and Minecraft saves are not a shared transaction.
- Do not delete journals to "repair" without reconciliation. This release provides neither an automatic recovery tool nor a destructive reset.
- The worker waits for the next seven clues as proof of completion after the doses are consumed. Insufficient energy to generate these clues can cause a timeout even though the previous QGP has already been produced: do not dose again.

## Tests

From this directory, with Lua 5.2 or compatible:

```sh
lua tests/run.lua
```

Local verification performed with LuaJ 3.0.1:

```sh
java -cp "PATH/luaj-jse-3.0.1.jar" lua tests/run.lua
```

32 simulated tests passed. This result does not replace hardware testing: one exotic module, then two, then material shortage, full output and controlled interruption.
