-- Magmatter feeder for GT5 5.09.55.57 / OC 1.13.3-GTNH.
local component = require("component")
local computer = require("computer")
local event = require("event")
local filesystem = require("filesystem")
local cfg = assert(loadfile("./config.lua"))()
local STOP = {}
local TIMEOUT = {}

local function log(message)
  local line = os.date("%d.%m.%Y %H:%M:%S") .. " " .. message
  print(line)
  pcall(function()
    local file = io.open(cfg.logFile, "a")
    if file then file:write(line .. "\n"); file:close() end
  end)
end

local stateFile = cfg.stateFile or "magmatter.state"
local function saveState(state)
  local file = assert(io.open(stateFile .. ".tmp", "w"), "cannot write " .. stateFile)
  file:write("stage=" .. state.stage .. "\n")
  file:write("name=" .. state.dust.name .. "\n")
  file:write("damage=" .. tostring(state.dust.damage) .. "\n")
  file:write("plasma=" .. state.plasma .. "\n")
  file:write("remaining=" .. tostring(state.remaining) .. "\n")
  file:close()
  local temporary = stateFile .. ".tmp"
  local source = io.open(temporary, "r")
  assert(source, "cannot read temporary state " .. temporary)
  local saved = source:read("*a")
  source:close()
  local target = assert(io.open(stateFile, "w"), "cannot write " .. stateFile)
  target:write(saved)
  target:close()
  filesystem.remove(temporary)
end

local function loadState()
  local file = io.open(stateFile, "r")
  if not file then return nil end
  local values = {}
  for line in file:lines() do
    local key, value = line:match("^([%w_]+)=(.*)$")
    if key then values[key] = value end
  end
  file:close()
  if (values.stage ~= "clear" and values.stage ~= "feed") or not values.name
    or not values.plasma or not tonumber(values.damage) or not tonumber(values.remaining) then
    log("[error] invalid saved Magmatter state; ignoring it")
    return nil
  end
  return {
    stage = values.stage,
    dust = {name = values.name, damage = tonumber(values.damage)},
    plasma = values.plasma,
    remaining = tonumber(values.remaining),
  }
end

local function clearState()
  filesystem.remove(stateFile)
end

local function wait(seconds)
  local deadline = computer.uptime() + seconds
  while computer.uptime() < deadline do
    local _, _, _, code = event.pull(math.max(0, deadline - computer.uptime()), "key_down")
    if code == 16 then error(STOP, 0) end
  end
end

local function interrupted(err)
  return err == STOP or (type(err) == "string" and err:find("interrupted", 1, true))
end

local function retry(operation, fn, deadline)
  while true do
    if deadline and computer.uptime() >= deadline then error(TIMEOUT, 0) end
    local ok, value, reason = pcall(fn)
    if ok and value then return value end
    if not ok and value == TIMEOUT then error(TIMEOUT, 0) end
    if not ok and interrupted(value) then error(value, 0) end
    log("[wait] " .. operation .. ": " .. tostring(ok and (reason or "not ready") or value))
    wait(math.min(cfg.retrySeconds, deadline and math.max(0, deadline - computer.uptime()) or cfg.retrySeconds))
  end
end

local function stage(name, fn)
  local deadline = computer.uptime() + (cfg.stageTimeoutSeconds or 120)
  log("[step] " .. name)
  local ok, result = pcall(fn, deadline)
  if ok then return result end
  if result == TIMEOUT then
    log("[timeout] " .. name .. "; abandoning cycle")
  elseif interrupted(result) then
    error(result, 0)
  else
    log("[failed] " .. name .. ": " .. tostring(result))
  end
  return nil
end

local function bind(address, role, required)
  local full = retry(role, function() return component.get(address) end)
  local methods = assert(component.methods(full), role .. " has no method list")
  for _, name in ipairs(required) do
    assert(methods[name] ~= nil, role .. " " .. full .. " is missing " .. name)
  end
  return assert(component.proxy(full), role .. " proxy unavailable")
end

local function bindDatabase()
  local full = cfg.databaseAddress and component.get(cfg.databaseAddress)
  if full then return assert(component.proxy(full), "Database proxy unavailable") end
  assert(component.isAvailable("database"), "Database Upgrade is not available")
  return component.database
end

-- Normal dust registry + metadata, not localized labels or partial matches.
local dusts = {}
for damage, material in pairs({
  [2976] = "Awakened Draconium", [2395] = "Bedrockium", [2982] = "Cosmic Neutronium",
  [2975] = "Draconium", [2984] = "Flerovium", [2978] = "Ichorium", [2397] = "Infinity",
  [2129] = "Neutronium", [2329] = "Tritanium", [147] = "Six-Phased Copper",
}) do dusts["gregtech:gt.metaitem.01@" .. damage] = material end
for name, material in pairs({CelestialTungsten = "Celestial Tungsten", ChromaticGlass = "Chromatic Glass",
  Dragonblood = "Dragonblood", Hypogen = "Hypogen", Rhugnor = "Rhugnor"}) do
  dusts["miscutils:itemDust" .. name .. "@0"] = material
end
-- Draconium is supplied by Draconic Evolution in this setup, not by the GT dust item.
dusts["DraconicEvolution:draconiumDust@0"] = "Draconium"
dusts["DraconicEvolution:draconium_dust@0"] = "Draconium"
dusts["draconicEvolution:draconium_dust@0"] = "Draconium"
for id, material in pairs(cfg.dustOverrides or {}) do dusts[id] = material end
local dustLabels = {}
for material in pairs(cfg.plasmas) do
  dustLabels[material .. " Dust"] = material
  dustLabels["Pile of " .. material .. " Dust"] = material
end

local ignored = {}
for _, label in ipairs(cfg.ignoreItems or {}) do ignored[label] = true end
local function dustKey(stack) return stack.name .. "@" .. stack.damage end
local function dustMaterial(stack)
  return dusts[dustKey(stack)] or dustLabels[stack.label]
end

local function readCycle(green)
  local deadline = computer.uptime() + (cfg.stageTimeoutSeconds or 120)
  while true do
    local items = retry("read Green items", function() return green.getItemsInNetwork({}) end, deadline)
    local dust, plasma
    for _, item in ipairs(items) do
      if item.size > 0 and not ignored[item.label] then
        local material = dustMaterial(item)
        local entry = material and cfg.plasmas[material]
        if not entry or item.hasTag then
          error("unexpected Green item: " .. dustKey(item) .. " (" .. tostring(item.label) .. ")", 0)
        end
        if dust or item.size ~= 1 then error("expected exactly one Magmatter dust in Green", 0) end
        dust, plasma = item, entry.fluid
      end
    end
    if dust then
      local fluids = retry("read Green fluids", function() return green.getFluidsInNetwork() end, deadline)
      local space, time = 0, 0
      for _, fluid in ipairs(fluids) do
        if fluid.name == cfg.enlarged.name then space = space + fluid.amount end
        if fluid.name == cfg.tachyon.name then time = time + fluid.amount end
      end
      if space >= 51 and space <= 99 and time >= 1 and time <= 49 then
        return {dust = dust, plasma = plasma, amount = (space - time) * (cfg.multiplier or 144)}
      end
      log(string.format("[wait] dust detected, waiting for valid clues (seen %d/%d mB)", space, time))
    else
      log("[wait] waiting for the Magmatter dust")
    end
    wait(math.min(cfg.retrySeconds, math.max(0, deadline - computer.uptime())))
  end
end

-- Only retry a confirmed zero move. A thrown call could already have moved material.
local function movedCount(moved, reason, limit)
  -- Some transposer builds return (boolean, number) while others return (number, reason).
  if type(moved) == "boolean" and type(reason) == "number" then moved, reason = reason, nil end
  if moved == nil or moved == false then return nil, tostring(reason or "nothing moved") end
  if type(moved) ~= "number" or moved ~= math.floor(moved) or moved < 0 or moved > limit then
    return nil, "unknown transfer result: " .. tostring(reason or moved)
  end
  return moved > 0 and moved or nil, "nothing moved"
end

local function findDatabaseSlot(database, dust, deadline)
  for slot = 16, 78 do
    local result = retry("read Database slot " .. slot, function()
      -- An empty Database slot returns nil; wrap it so retry does not treat it as a failure.
      return {stack = database.get(slot)}
    end, deadline)
    local stack = result.stack
    if stack and stack.name == dust.name and stack.damage == dust.damage and not stack.hasTag then
      return slot
    end
  end
end

local function clearGreen(green, xp, database, state, deadline)
  local dust = state.dust
  local dbSlot = findDatabaseSlot(database, dust, deadline)
  if not dbSlot then
    retry("store " .. dustKey(dust) .. " in Database", function()
      return green.store({name = dust.name, damage = dust.damage}, database.address, 16, 63)
    end, deadline)
    dbSlot = retry("find " .. dustKey(dust) .. " in Database", function()
      return findDatabaseSlot(database, dust, deadline)
    end, deadline)
  end
  retry("configure Green dust filter for " .. dustKey(dust), function()
    return green.setInterfaceConfiguration(1, database.address, dbSlot, 1)
  end, deadline)
  while true do
    local slot = retry("find " .. dustKey(dust) .. " in Green interface", function()
      local slots, reason = xp.getInventorySize(cfg.greenSide)
      if not slots then return nil, reason end
      for slot = 1, slots do
        local item, why = xp.getStackInSlot(cfg.greenSide, slot)
        if why then return nil, why end
        if item and item.name == dust.name and item.damage == dust.damage and not item.hasTag
          and not ignored[item.label] then return slot end
      end
      return nil, "selected dust is not in the interface buffer"
    end, deadline)
    -- Do not replay a transfer that throws after possibly moving the dust.
    local n, err = xp.transferItem(cfg.greenSide, cfg.trashSide, 1, slot)
    local moved, reason = movedCount(n, err, 1)
    if moved then
      state.stage = "feed"
      saveState(state)
      retry("clear Green item filter", function() return green.setInterfaceConfiguration(1) end, deadline)
      return true
    end
    log("[wait] clear Green: " .. reason)
    wait(math.min(cfg.retrySeconds, math.max(0, deadline - computer.uptime())))
  end
end

local function feed(purple, xp, state, deadline)
  local slot = cfg.interfaceConfigSlot or 1
  retry("select " .. state.plasma, function()
    return purple.setFluidInterfaceConfiguration(slot, {name = state.plasma, amount = 1, size = 1})
  end, deadline)
  local remaining = state.remaining
  while remaining > 0 do
    local tank = retry("read Purple export tank", function() return xp.getFluidInTank(cfg.purpleSide, slot) end, deadline)
    if tank.name == state.plasma and tank.amount > 0 then
      local count = math.min(remaining, tank.amount, cfg.chunk)
      local moved, reason = xp.transferFluid(cfg.purpleSide, cfg.blueSide, count, slot - 1)
      moved, reason = movedCount(moved, reason, count)
      if moved then
        remaining = remaining - moved
        state.remaining = remaining
        saveState(state)
      else log("[wait] Purple -> Blue: " .. reason); wait(math.min(cfg.retrySeconds, math.max(0, deadline - computer.uptime()))) end
    else
      log("[wait] Purple tank needs " .. state.plasma .. "; currently " .. tostring(tank.name or "empty"))
      wait(math.min(cfg.retrySeconds, math.max(0, deadline - computer.uptime())))
    end
  end
  retry("clear Purple fluid filter", function() return purple.setFluidInterfaceConfiguration(slot) end, deadline)
  return true
end

local inCycle = false
local function run()
  local green = bind(cfg.greenInterfaceAddress, "Green interface", {"getItemsInNetwork", "getFluidsInNetwork", "setInterfaceConfiguration"})
  local purple = bind(cfg.purpleInterfaceAddress, "Purple interface", {"setFluidInterfaceConfiguration"})
  local clear = bind(cfg.clearTransposerAddress, "Green transposer", {"getInventorySize", "getStackInSlot", "transferItem"})
  local output = bind(cfg.outputTransposerAddress, "Purple transposer", {"getFluidInTank", "transferFluid"})
  local database = bindDatabase()
  local state = loadState()
  if state then log("[resume] " .. state.stage .. " " .. dustKey(state.dust) .. " -> " .. state.plasma) end
  log("Magmatter feeder started (Q to quit)")
  while true do
    local cycle = state or stage("detect dust and clues", function() return readCycle(green) end)
    if not cycle then wait(cfg.retrySeconds) goto continue end
    if not state then
      state = {stage = "clear", dust = cycle.dust, plasma = cycle.plasma, remaining = cycle.amount}
      saveState(state)
    end
    log(string.format("[cycle] %s -> %d mB %s", dustKey(state.dust), state.remaining, state.plasma))
    inCycle = true
    if state.stage == "clear" and not stage("remove detected dust", function(deadline)
      return clearGreen(green, clear, database, state, deadline)
    end) then
      inCycle = false; goto continue
    end
    if state.stage == "clear" then state.stage = "feed"; saveState(state) end
    if not stage("select and deliver plasma", function(deadline) return feed(purple, output, state, deadline) end) then
      inCycle = false; goto continue
    end
    clearState()
    state = nil
    inCycle = false
    log("[done] plasma delivered")
    wait(cfg.idleSeconds)
    ::continue::
  end
end

local ok, err = pcall(run)
if not ok and not interrupted(err) then log("[error] " .. tostring(err)) end
if inCycle then log("[paused] reconcile Green, Purple and Blue before restarting; cycle not replayed") end
