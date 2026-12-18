local sides = require("sides")

local config = {
  -- Replace these with the component addresses from the OC Analyzer.
  -- The manager scans the same mainnet that contains the patterns.
  stockInterface = nil,
  mainInterface = "REPLACE-MAIN-INTERFACE-UUID",
  redstone = "REPLACE-REDSTONE-UUID",
  redstoneSide = sides.east,
  interval = 20,
  settleSeconds = 40,
  itemBatch = 10000,
  fluidBatch = 100000,
  materials = {},
}

-- Single-network mode: dusts and patterns are exposed by mainInterface.
config.stockInterface = config.mainInterface

-- Edit targets in the catalogue below: dust and rawFluid take the input
-- target first, then the plasma target. Set either to 0 to disable only
-- that entry. Targets are item counts for dusts and mB for fluids.
local common, expensive = 1000000, 100000
local gtDust = "gregtech:gt.metaitem.01"
local bwDust = "bartworks:gt.bwMetaGenerateddust"
local plasmas = {}
local labels = {
  meteoriciron = "Meteoric Iron", uranium235 = "Uranium 235", uranium = "Uranium 238",
  thorium232 = "Thorium 232", draconiumawakened = "Awakened Draconium",
  cosmicneutronium = "Cosmic Neutronium", celestialtungsten = "Celestial Tungsten",
  chromaticglass = "Chromatic Glass", dragonblood = "Dragonblood",
  flerovium_gt5u = "Flerovium", sixphasedcopper = "Six-Phased Copper",
}
local function materialLabel(material)
  return labels[material] or material:gsub("^%l", string.upper)
end

local function fluid(name, target)
  return { kind = "fluid", name = name, target = target }
end

local function dust(material, damage, target, plasmaTarget, registry)
  config.materials[#config.materials + 1] = {
    kind = "item", name = registry or gtDust, damage = damage, target = target,
    label = materialLabel(material) .. " Dust",
  }
  local plasma = fluid("plasma." .. material, plasmaTarget)
  plasma.label = materialLabel(material) .. " Plasma"
  plasmas[#plasmas + 1] = plasma
end

local function rawFluid(name, target, plasmaTarget)
  local input = fluid(name, target)
  input.label = materialLabel(name)
  config.materials[#config.materials + 1] = input
  local plasma = fluid("plasma." .. name, plasmaTarget)
  plasma.label = materialLabel(name) .. " Plasma"
  plasmas[#plasmas + 1] = plasma
end

-- QGP dusts from the published qgp/config.lua map. No molten alternatives.
dust("aluminium", 2019, common, common)
dust("americium", 2103, expensive, expensive)
dust("antimony", 2058, common, common)
dust("ardite", 2382, common, common)
dust("arsenic", 2039, common, common)
dust("barium", 2063, common, common)
dust("beryllium", 2008, common, common)
dust("caesium", 2062, common, common)
dust("calcium", 2026, common, common)
dust("cadmium", 2055, common, common)
dust("carbon", 2010, common, common)
dust("cerium", 2065, common, common)
dust("cobalt", 2033, common, common)
dust("copper", 2035, common, common)
dust("desh", 2884, common, common)
dust("dysprosium", 2073, common, common)
dust("erbium", 2075, common, common)
dust("europium", 2070, expensive, expensive)
dust("gadolinium", 2071, common, common)
dust("gallium", 2037, common, common)
dust("gold", 2086, common, common)
dust("holmium", 2074, common, common)
dust("indium", 2056, common, common)
dust("iron", 2032, common, common)
dust("lanthanum", 2064, common, common)
dust("lithium", 2006, common, common)
dust("lutetium", 2078, expensive, expensive)
dust("magnesium", 2018, common, common)
dust("manganese", 2031, common, common)
dust("meteoriciron", 2340, common, common)
dust("molybdenum", 2048, common, common)
dust("neodymium", 2067, common, common)
dust("nickel", 2034, common, common)
dust("niobium", 2047, common, common)
dust("oriharukon", 2393, common, common)
dust("palladium", 2052, common, common)
dust("phosphorus", 2021, common, common)
dust("potassium", 2025, common, common)
dust("praseodymium", 2066, common, common)
dust("promethium", 2068, common, common)
dust("rubidium", 2043, common, common)
dust("samarium", 2069, common, common)
dust("silicon", 2020, common, common)
dust("silver", 2054, common, common)
dust("sodium", 2017, common, common)
dust("strontium", 2044, common, common)
dust("sulfur", 2022, common, common)
dust("tantalum", 2080, common, common)
dust("tellurium", 2059, common, common)
dust("terbium", 2072, common, common)
dust("thulium", 2076, common, common)
dust("tin", 2057, common, common)
dust("titanium", 2028, common, common)
dust("tungsten", 2081, common, common)
dust("uranium235", 2097, common, common)
dust("uranium", 2098, common, common)
dust("vanadium", 2029, common, common)
dust("ytterbium", 2077, common, common)
dust("yttrium", 2045, common, common)
dust("zinc", 2036, common, common)

dust("zirconium", 3, common, common, bwDust)
dust("thorium232", 30, common, common, bwDust)
dust("ruthenium", 64, common, common, bwDust)
dust("rhodium", 78, common, common, bwDust)
dust("hafnium", 11000, common, common, bwDust)
dust("iodine", 11012, common, common, bwDust)
dust("germanium", 0, common, common, "miscutils:itemDustGermanium")
dust("thallium", 0, common, common, "miscutils:itemDustThallium")
dust("rhenium", 0, common, common, "miscutils:itemDustRhenium")
dust("curium", 0, expensive, expensive, "miscutils:itemDustCurium")

-- Magmatter dust pool in GT5 5.09.55.57 (Godforge.java and MaterialsIDMap.java).
dust("draconiumawakened", 2976, expensive, expensive)
dust("bedrockium", 2395, expensive, expensive)
dust("cosmicneutronium", 2982, expensive, expensive)
dust("draconium", 0, expensive, expensive, "DraconicEvolution:draconium_dust")
dust("flerovium_gt5u", 2984, expensive, expensive)
dust("ichorium", 2978, expensive, expensive)
dust("infinity", 2397, expensive, expensive)
dust("neutronium", 2129, expensive, expensive)
dust("tritanium", 2329, expensive, expensive)
dust("celestialtungsten", 0, expensive, expensive, "miscutils:itemDustCelestialTungsten")
dust("chromaticglass", 0, expensive, expensive, "miscutils:itemDustChromaticGlass")
dust("dragonblood", 0, expensive, expensive, "miscutils:itemDustDragonblood")
dust("hypogen", 0, expensive, expensive, "miscutils:itemDustHypogen")
dust("rhugnor", 0, expensive, expensive, "miscutils:itemDustRhugnor")
dust("sixphasedcopper", 147, expensive, expensive)

-- QGP raw fluids from the same published map.
rawFluid("argon", common, common)
rawFluid("chlorine", common, common)
rawFluid("deuterium", common, common)
rawFluid("fluorine", common, common)
rawFluid("helium", common, common)
rawFluid("hydrogen", common, common)
rawFluid("nitrogen", common, common)
rawFluid("radon", common, common)
rawFluid("tritium", common, common)
rawFluid("mercury", common, common)

-- Keep all 95 plasmas after the 85 dusts and 10 raw fluids.
for _, plasma in ipairs(plasmas) do
  config.materials[#config.materials + 1] = plasma
end

-- Magmatter's Space and Time inputs. Edit the final argument to change the mB target.
local space = fluid("spatialfluid", expensive)
space.label = "Spatially Enlarged Fluid"
config.materials[#config.materials + 1] = space
local time = fluid("temporalfluid", expensive)
time.label = "Tachyon Rich Temporal Fluid"
config.materials[#config.materials + 1] = time

return config
