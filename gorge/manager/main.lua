local component = require("component")
local computer = require("computer")
local event = require("event")
local cfg = assert(loadfile("./config.lua"))()
local mode = ...
print("[manager] starting (mode=" .. tostring(mode) .. ")")
assert(mode == nil or mode == "--check", "Usage: lua main.lua [--check]")

local function key(kind, name, damage)
  return kind == "item" and name .. "@" .. damage or kind .. ":" .. name
end

local function integer(n, min)
  return type(n) == "number" and n < math.huge and n >= min and n == math.floor(n)
end

assert(integer(cfg.interval, 1) and integer(cfg.settleSeconds, 0), "Invalid scan or settling interval")
assert(integer(cfg.itemBatch, 1) and integer(cfg.fluidBatch, 1), "Invalid craft batch cap")
assert(integer(cfg.redstoneSide, 0) and cfg.redstoneSide <= 5, "Invalid redstone side")
local catalogue = {}
local labelCatalogue = {}
-- This controller is intentionally limited to the QGP dust inputs.
-- Magmatter, raw fluids and plasma stock are kept in the static config for
-- the other controllers but are not managed here.
local magmatterDusts = {
  ["gregtech:gt.metaitem.01@2976"] = true, ["gregtech:gt.metaitem.01@2395"] = true,
  ["gregtech:gt.metaitem.01@2982"] = true, ["gregtech:gt.metaitem.01@2975"] = true,
  ["DraconicEvolution:draconium_dust@0"] = true, ["gregtech:gt.metaitem.01@2984"] = true,
  ["gregtech:gt.metaitem.01@2978"] = true, ["gregtech:gt.metaitem.01@2397"] = true,
  ["gregtech:gt.metaitem.01@2129"] = true, ["gregtech:gt.metaitem.01@2329"] = true,
  ["miscutils:itemDustCelestialTungsten@0"] = true,
  ["miscutils:itemDustChromaticGlass@0"] = true, ["miscutils:itemDustDragonblood@0"] = true,
  ["miscutils:itemDustHypogen@0"] = true, ["miscutils:itemDustRhugnor@0"] = true,
  ["gregtech:gt.metaitem.01@147"] = true,
}
-- Canonical dust -> plasma correspondence kept in the executable as a fallback
-- when an older local config.lua has no human labels yet.
local knownDusts = {
  ["gregtech:gt.metaitem.01@2019"] = {"Aluminium Dust", "plasma.aluminium"},
  ["gregtech:gt.metaitem.01@2103"] = {"Americium Dust", "plasma.americium"},
  ["gregtech:gt.metaitem.01@2058"] = {"Antimony Dust", "plasma.antimony"},
  ["gregtech:gt.metaitem.01@2382"] = {"Ardite Dust", "plasma.ardite"},
  ["gregtech:gt.metaitem.01@2039"] = {"Arsenic Dust", "plasma.arsenic"},
  ["gregtech:gt.metaitem.01@2063"] = {"Barium Dust", "plasma.barium"},
  ["gregtech:gt.metaitem.01@2008"] = {"Beryllium Dust", "plasma.beryllium"},
  ["gregtech:gt.metaitem.01@2062"] = {"Caesium Dust", "plasma.caesium"},
  ["gregtech:gt.metaitem.01@2026"] = {"Calcium Dust", "plasma.calcium"},
  ["gregtech:gt.metaitem.01@2055"] = {"Cadmium Dust", "plasma.cadmium"},
  ["gregtech:gt.metaitem.01@2010"] = {"Carbon Dust", "plasma.carbon"},
  ["gregtech:gt.metaitem.01@2065"] = {"Cerium Dust", "plasma.cerium"},
  ["gregtech:gt.metaitem.01@2033"] = {"Cobalt Dust", "plasma.cobalt"},
  ["gregtech:gt.metaitem.01@2035"] = {"Copper Dust", "plasma.copper"},
  ["gregtech:gt.metaitem.01@2884"] = {"Desh Dust", "plasma.desh"},
  ["gregtech:gt.metaitem.01@2073"] = {"Dysprosium Dust", "plasma.dysprosium"},
  ["gregtech:gt.metaitem.01@2075"] = {"Erbium Dust", "plasma.erbium"},
  ["gregtech:gt.metaitem.01@2070"] = {"Europium Dust", "plasma.europium"},
  ["gregtech:gt.metaitem.01@2071"] = {"Gadolinium Dust", "plasma.gadolinium"},
  ["gregtech:gt.metaitem.01@2037"] = {"Gallium Dust", "plasma.gallium"},
  ["gregtech:gt.metaitem.01@2086"] = {"Gold Dust", "plasma.gold"},
  ["gregtech:gt.metaitem.01@2074"] = {"Holmium Dust", "plasma.holmium"},
  ["gregtech:gt.metaitem.01@2056"] = {"Indium Dust", "plasma.indium"},
  ["gregtech:gt.metaitem.01@2032"] = {"Iron Dust", "plasma.iron"},
  ["gregtech:gt.metaitem.01@2064"] = {"Lanthanum Dust", "plasma.lanthanum"},
  ["gregtech:gt.metaitem.01@2006"] = {"Lithium Dust", "plasma.lithium"},
  ["gregtech:gt.metaitem.01@2078"] = {"Lutetium Dust", "plasma.lutetium"},
  ["gregtech:gt.metaitem.01@2018"] = {"Magnesium Dust", "plasma.magnesium"},
  ["gregtech:gt.metaitem.01@2031"] = {"Manganese Dust", "plasma.manganese"},
  ["gregtech:gt.metaitem.01@2340"] = {"Meteoric Iron Dust", "plasma.meteoriciron"},
  ["gregtech:gt.metaitem.01@2048"] = {"Molybdenum Dust", "plasma.molybdenum"},
  ["gregtech:gt.metaitem.01@2067"] = {"Neodymium Dust", "plasma.neodymium"},
  ["gregtech:gt.metaitem.01@2034"] = {"Nickel Dust", "plasma.nickel"},
  ["gregtech:gt.metaitem.01@2047"] = {"Niobium Dust", "plasma.niobium"},
  ["gregtech:gt.metaitem.01@2393"] = {"Oriharukon Dust", "plasma.oriharukon"},
  ["gregtech:gt.metaitem.01@2052"] = {"Palladium Dust", "plasma.palladium"},
  ["gregtech:gt.metaitem.01@2021"] = {"Phosphorus Dust", "plasma.phosphorus"},
  ["gregtech:gt.metaitem.01@2025"] = {"Potassium Dust", "plasma.potassium"},
  ["gregtech:gt.metaitem.01@2066"] = {"Praseodymium Dust", "plasma.praseodymium"},
  ["gregtech:gt.metaitem.01@2068"] = {"Promethium Dust", "plasma.promethium"},
  ["gregtech:gt.metaitem.01@2043"] = {"Rubidium Dust", "plasma.rubidium"},
  ["gregtech:gt.metaitem.01@2069"] = {"Samarium Dust", "plasma.samarium"},
  ["gregtech:gt.metaitem.01@2020"] = {"Silicon Dust", "plasma.silicon"},
  ["gregtech:gt.metaitem.01@2054"] = {"Silver Dust", "plasma.silver"},
  ["gregtech:gt.metaitem.01@2017"] = {"Sodium Dust", "plasma.sodium"},
  ["gregtech:gt.metaitem.01@2044"] = {"Strontium Dust", "plasma.strontium"},
  ["gregtech:gt.metaitem.01@2022"] = {"Sulfur Dust", "plasma.sulfur"},
  ["gregtech:gt.metaitem.01@2080"] = {"Tantalum Dust", "plasma.tantalum"},
  ["gregtech:gt.metaitem.01@2059"] = {"Tellurium Dust", "plasma.tellurium"},
  ["gregtech:gt.metaitem.01@2072"] = {"Terbium Dust", "plasma.terbium"},
  ["gregtech:gt.metaitem.01@2076"] = {"Thulium Dust", "plasma.thulium"},
  ["gregtech:gt.metaitem.01@2057"] = {"Tin Dust", "plasma.tin"},
  ["gregtech:gt.metaitem.01@2028"] = {"Titanium Dust", "plasma.titanium"},
  ["gregtech:gt.metaitem.01@2081"] = {"Tungsten Dust", "plasma.tungsten"},
  ["gregtech:gt.metaitem.01@2097"] = {"Uranium 235 Dust", "plasma.uranium235"},
  ["gregtech:gt.metaitem.01@2098"] = {"Uranium 238 Dust", "plasma.uranium"},
  ["gregtech:gt.metaitem.01@2029"] = {"Vanadium Dust", "plasma.vanadium"},
  ["gregtech:gt.metaitem.01@2077"] = {"Ytterbium Dust", "plasma.ytterbium"},
  ["gregtech:gt.metaitem.01@2045"] = {"Yttrium Dust", "plasma.yttrium"},
  ["gregtech:gt.metaitem.01@2036"] = {"Zinc Dust", "plasma.zinc"},
  ["bartworks:gt.bwMetaGenerateddust@3"] = {"Zirconium Dust", "plasma.zirconium"},
  ["bartworks:gt.bwMetaGenerateddust@30"] = {"Thorium 232 Dust", "plasma.thorium232"},
  ["bartworks:gt.bwMetaGenerateddust@64"] = {"Ruthenium Dust", "plasma.ruthenium"},
  ["bartworks:gt.bwMetaGenerateddust@78"] = {"Rhodium Dust", "plasma.rhodium"},
  ["bartworks:gt.bwMetaGenerateddust@11000"] = {"Hafnium Dust", "plasma.hafnium"},
  ["bartworks:gt.bwMetaGenerateddust@11012"] = {"Iodine Dust", "plasma.iodine"},
  ["miscutils:itemDustGermanium@0"] = {"Germanium Dust", "plasma.germanium"},
  ["miscutils:itemDustThallium@0"] = {"Thallium Dust", "plasma.thallium"},
  ["miscutils:itemDustRhenium@0"] = {"Rhenium Dust", "plasma.rhenium"},
  ["miscutils:itemDustCurium@0"] = {"Curium Dust", "plasma.curium"},
  ["gregtech:gt.metaitem.01@2976"] = {"Awakened Draconium Dust", "plasma.draconiumawakened"},
  ["gregtech:gt.metaitem.01@2395"] = {"Bedrockium Dust", "plasma.bedrockium"},
  ["gregtech:gt.metaitem.01@2982"] = {"Cosmic Neutronium Dust", "plasma.cosmicneutronium"},
  ["gregtech:gt.metaitem.01@2975"] = {"Draconium Dust", "plasma.draconium"},
  ["DraconicEvolution:draconium_dust@0"] = {"Draconium Dust", "plasma.draconium"},
  ["gregtech:gt.metaitem.01@2984"] = {"Flerovium Dust", "plasma.flerovium_gt5u"},
  ["gregtech:gt.metaitem.01@2978"] = {"Ichorium Dust", "plasma.ichorium"},
  ["gregtech:gt.metaitem.01@2397"] = {"Infinity Dust", "plasma.infinity"},
  ["gregtech:gt.metaitem.01@2129"] = {"Neutronium Dust", "plasma.neutronium"},
  ["gregtech:gt.metaitem.01@2329"] = {"Tritanium Dust", "plasma.tritanium"},
  ["miscutils:itemDustCelestialTungsten@0"] = {"Celestial Tungsten Dust", "plasma.celestialtungsten"},
  ["miscutils:itemDustChromaticGlass@0"] = {"Chromatic Glass Dust", "plasma.chromaticglass"},
  ["miscutils:itemDustDragonblood@0"] = {"Dragonblood Dust", "plasma.dragonblood"},
  ["miscutils:itemDustHypogen@0"] = {"Hypogen Dust", "plasma.hypogen"},
  ["miscutils:itemDustRhugnor@0"] = {"Rhugnor Dust", "plasma.rhugnor"},
  ["gregtech:gt.metaitem.01@147"] = {"Six-Phased Copper Dust", "plasma.sixphasedcopper"},
}
for _, entry in ipairs(cfg.materials) do
  assert(entry.kind == "item" or entry.kind == "fluid", "Invalid material kind")
  assert(type(entry.name) == "string" and entry.name ~= "", "Invalid material name")
  assert(entry.kind ~= "item" or integer(entry.damage, 0), "Invalid item damage")
  assert(integer(entry.target, 0), "Invalid target for " .. entry.name)
  entry.key = key(entry.kind, entry.name, entry.damage)
  local known = entry.kind == "item" and knownDusts[entry.key]
  if known then entry.label = entry.label or known[1]; entry.plasma = known[2] end
  if entry.kind == "item" and not magmatterDusts[entry.key] then
    assert(not catalogue[entry.key], "Duplicate target: " .. entry.key)
    catalogue[entry.key] = entry
    if entry.label then
      labelCatalogue[entry.label] = entry
      labelCatalogue["Pile of " .. entry.label] = entry
    end
  end
end

local function bind(address, role, required)
  local full = assert(component.get(address), role .. " not connected: " .. address)
  local methods = assert(component.methods(full))
  for _, name in ipairs(required) do
    assert(methods[name] ~= nil, role .. " (" .. full .. ") is missing " .. name)
  end
  return assert(component.proxy(full))
end

local function scan(stock)
  local counts = {}
  local function collect(kind, rows, reason)
    assert(type(rows) == "table", reason or "Cannot read " .. kind .. " stock")
    for _, row in ipairs(rows) do
      assert(type(row) == "table" and type(row.name) == "string", "Invalid " .. kind .. " stock row")
      assert(kind ~= "item" or integer(row.damage, 0), "Invalid item metadata")
      local amount = kind == "item" and row.size or row.amount
      assert(integer(amount, 0), "Invalid stock amount for " .. row.name)
      local id = key(kind, row.name, row.damage)
      local entry = catalogue[id]
      local countedId = id
      if not entry and kind == "item" and row.label then
        entry = labelCatalogue[row.label]
        countedId = entry and entry.key
        if entry and row.label:sub(1, 8) == "Pile of " then amount = amount * 9 end
      end
      if entry and (kind ~= "item" or not row.hasTag) then
        counts[countedId] = (counts[countedId] or 0) + amount
      end
    end
  end
  collect("item", stock.getItemsInNetwork({}))
  collect("fluid", stock.getFluidsInNetwork())
  return counts
end

local function selectLowest(counts, skipped)
  local selected, present
  for _, entry in ipairs(cfg.materials) do
    local amount = counts[entry.key] or 0
    if catalogue[entry.key] and amount < entry.target
      and not (skipped and skipped[entry.key])
      and (not selected or amount * selected.target < present * entry.target) then
      selected, present = entry, amount
    end
  end
  return selected, present
end

local function findCraft(main, entry)
  local filters = {{name = entry.name}}
  if entry.kind == "item" then filters[1].damage = entry.damage end
  if entry.label then filters[#filters + 1] = {label = entry.label} end
  filters[#filters + 1] = {}
  for _, filter in ipairs(filters) do
    local called, recipes = pcall(main.getCraftables, filter)
    if called and type(recipes) == "table" then
      for _, recipe in ipairs(recipes) do
        if type(recipe) == "table" or type(recipe) == "userdata" then
          local ok, stack = pcall(recipe.getStack)
          if ok and type(stack) == "table" then
            local stackName, embeddedDamage = tostring(stack.name):match("^(.*)@(%d+)$")
            stackName = stackName or stack.name
            local stackDamage = stack.damage or (embeddedDamage and tonumber(embeddedDamage))
            -- Pattern outputs can expose a harmless NBT marker through OC.
            -- Registry name + numeric metadata remain the authoritative identity.
            local exact = stackName == entry.name
              and (entry.kind == "item"
                and tonumber(stackDamage) == entry.damage
                or entry.kind == "fluid" and type(stack.amount) == "number"
                  and (stackDamage == nil or tonumber(stackDamage) == 0))
            local labelled = entry.label and stack.label == entry.label
            if exact or labelled then return recipe, stack end
          end
        end
      end
    end
  end
end

local function entryName(entry, stack)
  return (stack and stack.label) or entry.label or entry.name
end

local stock, main, redstone
local active, delivery, ambiguous
local function tick()
  if ambiguous then return false, ambiguous end
  if active then
    local job = active.job
    local computing = job.isComputing()
    assert(type(computing) == "boolean", "Unknown craft calculation status")
    if computing then return true, "Calculating " .. active.label end
    local failed, reason = job.hasFailed()
    assert(type(failed) == "boolean", "Unknown craft failure status")
    if not failed then
      failed, reason = job.isCanceled()
      assert(type(failed) == "boolean", "Unknown craft cancellation status")
    end
    if failed then
      local id = active.entry.key
      local label = active.label or entryName(active.entry)
      active = nil
      return false, "Craft failed for " .. label .. " (" .. id .. "): " .. tostring(reason or "canceled")
    end
    local done = job.isDone()
    assert(type(done) == "boolean", "Unknown craft completion status")
    if not done then return true, "Crafting " .. active.label end
    delivery = active
    delivery.deadline = computer.uptime() + cfg.settleSeconds
    active = nil
    return true, "Craft finished; waiting for replenisher: " .. delivery.label
  end

  local counts = scan(stock)
  if delivery then
    local id = delivery.entry.key
    if computer.uptime() < delivery.deadline then return true, "Waiting for replenisher: " .. id end
    if (counts[id] or 0) <= delivery.before then
      return false, "Craft finished but stock did not rise: " .. id .. "; check the replenisher and mainnet"
    end
    delivery = nil
  end
  local skipped = {}
  while true do
    local entry, present = selectLowest(counts, skipped)
    if not entry then
      return true, next(skipped) and "All currently craftable QGP dusts requested; skipped unavailable entries"
        or "All enabled QGP dust targets met"
    end
    local craft, stack = findCraft(main, entry)
    local label = entryName(entry, stack)
    if not craft then
      skipped[entry.key] = true
      print("[skip] Missing mainnet pattern: " .. label .. " [" .. entry.key .. "]")
    else
      local amount = math.min(entry.target - present, entry.kind == "item" and cfg.itemBatch or cfg.fluidBatch)
      -- A thrown request can still have submitted a job; do not blindly repeat it.
      ambiguous = "Unknown request outcome for " .. label .. "; check the mainnet CPU before restarting"
      local called, job, reason = pcall(craft.request, amount)
      if not called then return false, ambiguous .. ": " .. tostring(job) end
      if job == nil and type(reason) == "string" then
        skipped[entry.key] = true
        ambiguous = nil
        print("[skip] Request refused for " .. label .. ": " .. reason)
      elseif type(job) ~= "table" and type(job) ~= "userdata" then
        return false, ambiguous
      else
        active = {job = job, entry = entry, label = label, before = present}
        ambiguous = nil
        return true, string.format("Requested %d %s of %s (%d/%d in stock)",
          amount, entry.kind == "item" and "items" or "mB", label, present, entry.target)
      end
    end
  end
end

local function log(ok, message)
  print(string.format("[%ds] [%s] %s", math.floor(computer.uptime()), ok and "INFO" or "ALARM", message))
end

local function bindNetworks()
  stock = bind(cfg.stockInterface, "Replenisher interface", {"getItemsInNetwork", "getFluidsInNetwork"})
  main = bind(cfg.mainInterface, "Mainnet interface", {"getCraftables"})
  assert(stock.address ~= main.address, "Stock and mainnet interfaces must be distinct")
end

local function step()
  redstone = bind(cfg.redstone, "Redstone I/O", {"setOutput"})
  bindNetworks()
  return tick()
end

if mode == "--check" then
  bindNetworks()
  bind(cfg.redstone, "Redstone I/O", {"setOutput"})
  local entry, present = selectLowest(scan(stock))
  if entry then
    local craft, stack = findCraft(main, entry)
    log(craft ~= nil, string.format("Lowest: %s (%d/%d); mainnet pattern %s",
      entryName(entry, stack) .. " [" .. entry.key .. "]", present, entry.target, craft and "found" or "missing"))
  else log(true, "All enabled targets met") end
  return
end

local function run()
  while true do
    local called, ok, message = pcall(step)
    if not called then
      if tostring(ok):find("interrupted", 1, true) then error(ok, 0) end
      message, ok = tostring(ok), false
    end
    log(ok, message)
    if redstone then
      local written, reason = pcall(redstone.setOutput, cfg.redstoneSide, ok and 0 or 15)
      if not written then log(false, "Redstone output: " .. tostring(reason)) end
    end
    local deadline = computer.uptime() + cfg.interval
    while computer.uptime() < deadline do
      local _, _, _, code = event.pull(math.max(0, deadline - computer.uptime()), "key_down")
      if code == 16 then return end -- Q
    end
  end
end

local ok, reason = pcall(run)
if redstone then pcall(redstone.setOutput, cfg.redstoneSide, 0) end
if not ok then log(false, tostring(reason)) end
if active or ambiguous then log(false, "A craft may still be running; check the mainnet CPU before restarting") end
