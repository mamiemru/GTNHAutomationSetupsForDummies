local sides = require("sides")

local config = {
  -- One computer and isolated Green/Blue networks per Exotic Module.
  greenInterface = "REPLACE-GREEN-DUAL-INTERFACE-UUID",
  purpleInterface = "REPLACE-PURPLE-FLUID-INTERFACE-UUID",
  outputTransposer = "REPLACE-PURPLE-TO-ENDER-IO-PORT-TRANSPOSER-UUID",
  clearRedstone = "REPLACE-ENDER-IO-CLEAR-REDSTONE-UUID",
  clearRedstoneSide = sides.east,
  clearPulseSeconds = 1,
  purpleSide = sides.west,
  -- Optional: second full-block Purple interface on a free face of the same transposer.
  -- purpleExtraInterface = "REPLACE-SECOND-PURPLE-INTERFACE-UUID",
  -- purpleExtraSide = sides.north,
  outputSide = sides.east,
  greenSide = sides.west,
  retrySeconds = 5,
  qgpFluid = "quarkgluonplasma",
  pendingFile = "/home/qgp/qgp.pending",
  -- Optional overrides; the GT5 5.09.55.57 identities below fill missing entries.
  dustItems = {},
  dustOres = {},
  dustLabels = {},
  fluids = {
    argon = "plasma.argon", chlorine = "plasma.chlorine",
    deuterium = "plasma.deuterium", fluorine = "plasma.fluorine",
    helium = "plasma.helium", hydrogen = "plasma.hydrogen",
    nitrogen = "plasma.nitrogen", radon = "plasma.radon",
    tritium = "plasma.tritium", mercury = "plasma.mercury"
  }
}

-- Fixed normal-dust identities, not arbitrary metadata/name decoding.
-- GT IDs: MaterialsIDMap + the normal-dust prefix (2000 + material ID).
-- https://github.com/GTNewHorizons/GT5-Unofficial/blob/5.09.55.57/src/main/java/gregtech/api/enums/MaterialsIDMap.java
local gtDusts = {
  Aluminium = 2019, Americium = 2103, Antimony = 2058, Ardite = 2382,
  Arsenic = 2039, Barium = 2063, Beryllium = 2008, Caesium = 2062,
  Calcium = 2026, Cadmium = 2055, Carbon = 2010, Cerium = 2065,
  Cobalt = 2033, Copper = 2035, Desh = 2884, Dysprosium = 2073,
  Erbium = 2075, Europium = 2070, Gadolinium = 2071, Gallium = 2037,
  Gold = 2086, Holmium = 2074, Indium = 2056, Iron = 2032,
  Lanthanum = 2064, Lithium = 2006, Lutetium = 2078, Magnesium = 2018,
  Manganese = 2031, MeteoricIron = 2340, Molybdenum = 2048, Neodymium = 2067,
  Nickel = 2034, Niobium = 2047, Oriharukon = 2393, Palladium = 2052,
  Phosphorus = 2021, Potassium = 2025, Praseodymium = 2066, Promethium = 2068,
  Rubidium = 2043, Samarium = 2069, Silicon = 2020, Silver = 2054,
  Sodium = 2017, Strontium = 2044, Sulfur = 2022, Tantalum = 2080,
  Tellurium = 2059, Terbium = 2072, Thulium = 2076, Tin = 2057,
  Titanium = 2028, Tungsten = 2081, Uranium235 = 2097, Uranium = 2098,
  Vanadium = 2029, Ytterbium = 2077, Yttrium = 2045, Zinc = 2036
}
-- The Huiji QGP guide's special-material approach, checked against GT5 sources.
-- BW keeps its bartworks registry namespace even when packaged in the GT jar.
local specialDusts = {
  ["bartworks:gt.bwMetaGenerateddust@3"] = "Zirconium",
  ["bartworks:gt.bwMetaGenerateddust@30"] = "Thorium232",
  ["bartworks:gt.bwMetaGenerateddust@64"] = "Ruthenium",
  ["bartworks:gt.bwMetaGenerateddust@78"] = "Rhodium",
  ["bartworks:gt.bwMetaGenerateddust@11000"] = "Hafnium",
  ["bartworks:gt.bwMetaGenerateddust@11012"] = "Iodine",
  ["miscutils:itemDustGermanium@0"] = "Germanium",
  ["miscutils:itemDustThallium@0"] = "Thallium",
  ["miscutils:itemDustRhenium@0"] = "Rhenium",
  ["miscutils:itemDustCurium@0"] = "Curium"
}
-- English display-name aliases also used by Navatusein's God Forge Control:
-- https://github.com/Navatusein/GTNH-OC-God-Forge-Control/blob/d762a0393cfb91e2bd4bfb0a89009017fbc3c424/src/heliofusion-exoticizer-controller.lua
local labels = {
  MeteoricIron = "Meteoric Iron", Silicon = "Raw Silicon",
  Thorium232 = "Thorium 232", Uranium235 = "Uranium 235", Uranium = "Uranium 238"
}
local function registerDust(name, item)
  local plasma = "plasma." .. name:lower()
  config.dustItems[item] = config.dustItems[item] or plasma
  config.dustOres["dust" .. name] = plasma
  config.dustLabels[(labels[name] or name) .. " Dust"] = plasma
end
for name, damage in pairs(gtDusts) do registerDust(name, "gregtech:gt.metaitem.01@" .. damage) end
for item, name in pairs(specialDusts) do registerDust(name, item) end

return config
