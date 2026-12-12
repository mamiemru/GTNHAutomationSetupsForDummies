# Preliminary QGP Audit

Date: 9 December 2026.

## Simple Guide Update

The configuration examples now use a south-facing front: inputs
from south (3) to north (2), outputs from north (2) to south (3). The six capture
transposer UUIDs are explicit for the copy form.
The production logic has not changed and the 32 simulated tests were rerun
successfully after this change. This new placement still requires in-game
validation; it does not constitute a new independent physical validation.

## Verdict

**No remaining blockers identified during the latest independent review of the audited code.** The final corrections to the placement of the three plasma stations and dust preloading are covered by local tests. **Not yet validated in-game and no proven global optimality.**

32 simulated tests run with LuaJ 3.0.1 / Java. The audit covers dosing, activation order, multi-exotic reservations, protocol, rejected resumptions and target APIs. It does not guarantee the safety of a setup that differs from the guide.

## Issues Found and Fixed

| Issue | Fix |
| --- | --- |
| OC proxies can expose callable tables rather than Lua functions | Detection of functions and `__call` tables, regression testing of both worker checks |
| The synchronous coordinator held up plasma production during an exotic delivery | Asynchronous RPCs, one plasma job and multiple independent deliveries, integration test with out-of-order responses |
| A cache of 64 results stopped production after 64 jobs | Bounded cache and monotonic anti-replay counter; more than three cache lifetimes tested |
| Easy draws could continually jump ahead of an old, demanding draw | Priority to the oldest round, then volume and identifier |
| Finite fluid archives blocked on material changes | Passive ME injection, actual quantity transferred and empty capture as evidence |
| A full QGP output can overflow into the clue hatches | Space for a full batch checked before dosing and again before activation |
| Buffered OC journals do not prove durability after a server crash | `--arm` at every startup and refusal to resume from a non-idle state; no promise of cross-mod atomicity |
| Too much IO to place around a single transposer on a flat front | Three independent plasma stations in the supplied configuration |
| Dust export held at one item, unnecessarily slow | Preloading of the bounded batch, test of a 54-dust dose transferred in one operation |

## API Verification

- `transferFluid(sourceSide, sinkSide, count, sourceTank)` returns `boolean, moved`. The source tank is zero-based in the target OC tag. No destination tank argument.
- Full-block ME interfaces accept table-based stack descriptors. Fluid buffers have a capacity of 16 000 mB per slot; the code works in chunks.
- Passive fluid interfaces accept injection into the ME network. The code does not wait for accumulation in their local buffer.
- Computronics exposes activity tracking and `setWorkAllowed`, which takes effect on the next tick. The state is confirmed before loading.
- Journal replacement using `filesystem.rename` is supported on the native OC backends examined, but does not make world saves atomic.
- The catalog corresponds to 70 QGP dusts and ten QGP fluids, not all craftable plasmas.

## Essential Conditions

- `insertIdsInConverters=true`, or the 70 verified dust overrides. By default, `oreNames` may be missing: without adaptation, the first puzzle will be rejected.
- Physically locked QGP output, fed exclusively by its exotic module. `qgpPerCycle` must match the actual Pex captured at the draw.
- Isolated IO, initially empty hatches and full-block interfaces. No physical duplicates hidden under multiple addresses/sides.
- External QGP extraction and emptying of the item archive chest. Do not extract clues before the worker reads them.
- Sufficient energy at startup and to generate the next puzzle. The wireless balance is not measured by these programs.

## Executed Test Coverage

- Dust bounds 1..6 and fluid bounds 1..63, exactly seven identities, rejection of unknown identities and duplicates.
- Conversion without multiplying inputs by Pex, bounded per-material batches and round fairness.
- Write before action, rejection of non-idle/temp journals, operator confirmation requirement.
- Authentication by addresses/port/ID, duplicates, old evicted IDs, out-of-order responses, refusal of automatic retransmissions.
- Next-tick confirmation, callable OC tables, zero-based tank, 16 000 mB chunks and partial transfer.
- Multi-execution plasma production, ultrafast exotic completion evidence and no redosing without evidence.
- Full QGP output, exact free capacity, wrong identity and free capacity lost after dosing.
- Overlap between plasma production and multi-exotic deliveries, and launcher error cleanup.

## Residual Risks

1. No testing in a real GTNH world. Timing and physical interactions must be validated.
2. Ambiguous errors and restarts require intervention; no automatic recovery is provided.
3. A network partition can delay a remote pause. Software shutdown is not a hardware safety device.
4. Software limits must accommodate at least one full dose. The code can have multiple internal recipes executed, but does not split an individual reservation into multiple network jobs.
5. The heuristic does not exactly minimize makespan under all energy and transfer constraints.

## Target Sources

- [GT5 - QGP puzzle](https://github.com/GTNewHorizons/GT5-Unofficial/blob/5.09.55.57/src/main/java/tectech/thing/metaTileEntity/multi/godforge/MTEExoticModule.java)
- [GT5 - recipes and pools](https://github.com/GTNewHorizons/GT5-Unofficial/blob/5.09.55.57/src/main/java/tectech/loader/recipe/Godforge.java)
- [OC - transfers](https://github.com/GTNewHorizons/OpenComputers/blob/1.13.3-GTNH/src/main/scala/li/cil/oc/server/component/traits/InventoryTransfer.scala)
- [AE2-NH - fluid buffers](https://github.com/GTNewHorizons/Applied-Energistics-2-NH/blob/1.0.21/src/main/java/com/glodblock/github/util/DualityFluidInterface.java)
- [Computronics - GT machines](https://github.com/GTNewHorizons/Computronics/blob/1.10.0-GTNH/src/main/java/pl/asie/computronics/integration/gregtech/gregtech5/DriverMachine.java)
