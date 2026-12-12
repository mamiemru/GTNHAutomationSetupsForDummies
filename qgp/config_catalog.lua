-- QGP ONLY, GT5-Unofficial tag 5.09.55.57 (not all Plasma Module recipes).
-- Source: https://github.com/GTNewHorizons/GT5-Unofficial/blob/5.09.55.57/src/main/java/tectech/loader/recipe/Godforge.java
-- plasmaGTMaterialList: 60 dusts + 9 gases; explicit additions: 9 GT++ dusts,
-- Lanthanides Iodine dust, Mercury fluid. Chrome is craftable but NOT sampled.
-- MTEExoticModule.convertItemToPlasma uses plasma.<ore suffix lowercase>.
-- These are FIXED source identities, never derived from observed display labels.
-- OC server insertIdsInConverters=true is REQUIRED for stack oreNames unless
-- dustItems has verified registry@damage overrides covering ALL 70 dusts. If
-- oreNames is still absent, those COMPLETE overrides are required. Unknown
-- identities fail closed. Do not copy metadata IDs from another pack/version.
local dustNames = {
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
}
local c = {
  plasmas = {}, dustOres = {}, dustItems = {},
  fluids = {
    argon = "plasma.argon", chlorine = "plasma.chlorine",
    deuterium = "plasma.deuterium", fluorine = "plasma.fluorine",
    helium = "plasma.helium", hydrogen = "plasma.hydrogen",
    nitrogen = "plasma.nitrogen", radon = "plasma.radon",
    tritium = "plasma.tritium", mercury = "plasma.mercury"
  }
}
assert(#dustNames == 70, "Godforge QGP source list must contain 70 dusts")
for _, name in ipairs(dustNames) do
  local plasma = "plasma." .. name:lower()
  c.dustOres["dust" .. name], c.plasmas[plasma] = plasma, true
end
for _, plasma in pairs(c.fluids) do c.plasmas[plasma] = true end
return c
