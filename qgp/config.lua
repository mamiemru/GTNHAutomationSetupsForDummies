local sides = require("sides")

local config = {
  -- One computer and isolated Green/Blue networks per Exotic Module.
  greenInterface = "REPLACE-GREEN-DUAL-INTERFACE-UUID",
  purpleInterface = "REPLACE-PURPLE-FLUID-INTERFACE-UUID",
  blueInterface = "REPLACE-BLUE-FLUID-INTERFACE-UUID",
  outputTransposer = "REPLACE-PURPLE-TO-BLUE-TRANSPOSER-UUID",
  clearTransposer = "REPLACE-GREEN-TO-TRASH-TRANSPOSER-UUID",
  purpleSide = sides.west,
  blueSide = sides.east,
  greenSide = sides.west,
  itemTrashSide = sides.east,
  fluidTrashSide = sides.up,
  retrySeconds = 5,
  qgpFluid = "quarkgluonplasma",
  pendingFile = "/home/qgp/qgp.pending",
  -- Optional verified name@damage mappings and exact localized dust labels.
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

-- GT5 5.09.55.57 QGP pool: 70 normal dusts and ten fluids, not all plasmas.
-- https://github.com/GTNewHorizons/GT5-Unofficial/blob/5.09.55.57/src/main/java/tectech/loader/recipe/Godforge.java
-- English display-name aliases also used by Navatusein's God Forge Control:
-- https://github.com/Navatusein/GTNH-OC-God-Forge-Control/blob/d762a0393cfb91e2bd4bfb0a89009017fbc3c424/src/heliofusion-exoticizer-controller.lua
local labels = {
  MeteoricIron = "Meteoric Iron", Silicon = "Raw Silicon",
  Thorium232 = "Thorium 232", Uranium235 = "Uranium 235", Uranium = "Uranium 238"
}
for _, name in ipairs({
  "Aluminium", "Americium", "Antimony", "Ardite", "Arsenic", "Barium",
  "Beryllium", "Caesium", "Calcium", "Cadmium", "Carbon", "Cerium", "Cobalt",
  "Copper", "Desh", "Dysprosium", "Erbium", "Europium", "Gadolinium", "Gallium",
  "Gold", "Holmium", "Indium", "Iron", "Lanthanum", "Lithium", "Lutetium",
  "Magnesium", "Manganese", "MeteoricIron", "Molybdenum", "Neodymium", "Nickel",
  "Niobium", "Oriharukon", "Palladium", "Phosphorus", "Potassium", "Praseodymium",
  "Promethium", "Rubidium", "Samarium", "Silicon", "Silver", "Sodium", "Strontium",
  "Sulfur", "Tantalum", "Tellurium", "Terbium", "Thulium", "Tin", "Titanium",
  "Tungsten", "Uranium235", "Uranium", "Vanadium", "Ytterbium", "Yttrium", "Zinc",
  "Zirconium", "Thorium232", "Germanium", "Thallium", "Ruthenium", "Rhenium",
  "Rhodium", "Hafnium", "Curium", "Iodine"
}) do
  local plasma = "plasma." .. name:lower()
  config.dustOres["dust" .. name] = plasma
  config.dustLabels[(labels[name] or name) .. " Dust"] = plasma
end

return config
