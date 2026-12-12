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
  -- Only needed if OC does not expose oreNames. Use verified name@damage keys.
  dustItems = {},
  dustOres = {},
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
  config.dustOres["dust" .. name] = "plasma." .. name:lower()
end

return config
