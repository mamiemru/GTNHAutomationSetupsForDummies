-- Run one independent OC computer per worker. No parallel/voltage/energy API.
-- User sets machine energy and parallel in GUI. Full output must fit the
-- ordinary output hatch. Interfaces and all machine IO are exclusively owned.
-- Sides 0..5; fluid tank is ZERO based; item slots are ONE based.
-- Start empty. Run --check then --arm after operator reconciliation on EVERY
-- process launch. OC server filesystem buffering is NOT crash durability.
-- Separate stations can face three hatches on the flat multiblock facade.
-- South-facing module: hatch NORTH of TP, ME interface SOUTH of TP.
-- Inputs: south (3) -> north (2). Output: north (2) -> south (3).
local itemTP = "REPLACE-PLASMA-ITEM-TP-FULL-UUID"
local fluidTP = "REPLACE-PLASMA-FLUID-TP-FULL-UUID"
local outputTP = "REPLACE-PLASMA-OUTPUT-TP-FULL-UUID"
local fluidInterface = "REPLACE-FLUID-EXPORT-INTERFACE-FULL-UUID"
return {
  configured = false,
  role = "plasma",
  modem = "REPLACE-PLASMA-MODEM-FULL-UUID",
  coordinator = "REPLACE-COORDINATOR-MODEM-FULL-UUID",
  controller = "REPLACE-GT-MACHINE-ADAPTER-FULL-UUID",
  port = 871,
  journal = "/home/qgp/plasma.journal",
  -- Recent reply cache, not a lifetime job limit. Evicted IDs fail closed;
  -- replay highwater remains. Stable coordinator prefix; no automatic retry.
  maxRecords = 64,
  timeout = 600,
  maxOutput = 64000,
  maxRecipes = 126,
  maxDustInput = 64,
  itemChunk = 64,
  catalog = require("config_catalog"),
  itemSource = {tp = itemTP, side = 3, slot = 1,
    interface = "REPLACE-ITEM-EXPORT-INTERFACE-FULL-UUID", interfaceSlot = 1},
  itemInput = {tp = itemTP, side = 2, slot = 1},
  fluidSource = {tp = fluidTP, side = 3, tank = 0, interface = fluidInterface, interfaceSlot = 1},
  fluidInput = {tp = fluidTP, side = 2, tank = 0},
  output = {tp = outputTP, side = 2, tank = 0},
  -- Dedicated unconfigured fluid ME interface which accepts injected plasma.
  sink = {tp = outputTP, side = 3, tank = 0}
}
