-- config.lua : Magmatter plasma feeder (GTNH, OpenComputers)
-- Addresses: right-click a component with the OC Analyzer, click the chat line to copy.
local sides = require("sides")
 
local config = {
  -- ===== Components =====
  greenInterfaceAddress  = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", -- adapter next to ME dual interface / controller of GREEN (input) subnet
  purpleInterfaceAddress = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", -- adapter next to ME dual interface of PURPLE (plasma storage) subnet
 
  outputTransposerAddress = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", -- moves plasma purple -> blue
  purpleSide = sides.west,  -- side touching the PURPLE interface
  blueSide   = sides.east,  -- side touching the BLUE (output) interface
 
  clearTransposerAddress = "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", -- empties green
  greenSide = sides.west,   -- side touching the GREEN interface
  trashSide = sides.east,   -- side touching the item trash
 
  interfaceConfigSlot = 1,  -- config slot of the purple interface used to select the plasma
 
  -- ===== The two fluids to subtract (confirmed names) =====
  enlarged = { name = "spatialfluid",  label = "spatially enlarged" },
  tachyon  = { name = "temporalfluid", label = "tachyon rich" },
 
  -- Permanent Green items to ignore, by exact label. Only the captured dust is trashed.
  ignoreItems = {},
  -- Pack-specific name@damage -> exact key in config.plasmas, if needed.
  dustOverrides = {},
 
  -- ===== Behaviour =====
  chunk        = 16000,
  retrySeconds = 5,
  -- Maximum time allowed for one physical step. A timeout abandons the cycle.
  stageTimeoutSeconds = 120,
  idleSeconds  = 5,
  logFile      = "magmatter.log",
}
 
-- ===== Magmatter plasmas =====
-- Magmatter draw pool in GT5 5.09.55.57 (not all Plasma Module outputs).
local list = {
  { "Awakened Draconium",  "plasma.draconiumawakened" },
  { "Bedrockium",          "plasma.bedrockium" },
  { "Celestial Tungsten",  "plasma.celestialtungsten" },
  { "Chromatic Glass",     "plasma.chromaticglass" },
  { "Cosmic Neutronium",   "plasma.cosmicneutronium" },
  { "Draconium",           "plasma.draconium" },
  { "Dragonblood",         "plasma.dragonblood" },
  { "Flerovium",           "plasma.flerovium_gt5u" },
  { "Hypogen",             "plasma.hypogen" },
  { "Ichorium",            "plasma.ichorium" },
  { "Infinity",            "plasma.infinity" },
  { "Neutronium",          "plasma.neutronium" },
  { "Rhugnor",             "plasma.rhugnor" },
  { "Tritanium",           "plasma.tritanium" },
}
config.plasmas = {}
for _, p in ipairs(list) do config.plasmas[p[1]] = { fluid = p[2] } end
 
-- ===== Plasma selection =====
-- Amount sent to Blue = (Space - Time) * 144 for the one-dust Magmatter clue.
config.multiplier = 144
 
return config
 
