-- QGP feeder: capture Green -> clear clues -> seven exact doses -> wait.
package.path = "./?.lua;" .. package.path
local component, computer, event = require("component"), require("computer"), require("event")
local filesystem, cfg = require("filesystem"), require("config")
local args = {...}
local materialsOnly = args[1] == "--materials"
local checkOnly = args[1] == "--check" or materialsOnly
if args[1] and not checkOnly then print("Usage: lua main.lua [--check|--materials]"); return end
local STOP = {}
local TIMEOUT = {}
local controlsEnabled = false
local DEBUG = cfg.debug ~= false

local function debug(message)
  if DEBUG then print("[debug] " .. message) end
end

local function interrupted(err)
  return err == STOP or (type(err) == "string" and err:find("interrupted", 1, true))
end

local function wait(seconds)
  local name, _, _, code = event.pull(seconds or cfg.retrySeconds, "key_down")
  if name == "key_down" and code == 16 then error(STOP, 0) end
end

local function retry(label, fn, deadline)
  while true do
    if deadline and computer.uptime() >= deadline then error(TIMEOUT, 0) end
    local ok, value = pcall(fn)
    if ok and value then return value end
    if not ok and interrupted(value) then error(value, 0) end
    print("[wait] " .. label .. (ok and "" or ": " .. tostring(value)))
    wait(math.min(cfg.retrySeconds, deadline and math.max(0, deadline - computer.uptime()) or cfg.retrySeconds))
  end
end

local function hold(message)
  while true do print("[paused] " .. message .. "; Q to stop and reconcile."); wait() end
end

local function proxy(address, role, required)
  local function resolve()
    local full = assert(component.get(address), "not connected: " .. tostring(address))
    return assert(component.proxy(full), "proxy unavailable")
  end
  local value
  if checkOnly then
    local ok, result = pcall(resolve)
    if not ok then print("[api] " .. role .. ": " .. tostring(result)); return nil, false end
    value = result
  else value = retry(role .. " component", resolve) end
  local ok, methods = pcall(component.methods, value.address or address)
  if not ok or type(methods) ~= "table" then
    print("[api] " .. role .. ": method inventory unavailable")
    return value, false
  end
  local missing = {}
  for _, name in ipairs(required) do
    -- OC maps a present, non-direct callback to false, not nil.
    if methods[name] == nil then missing[#missing + 1] = name end
  end
  print("[api] " .. role .. " " .. (value.address or address) .. " (" .. tostring(value.type) .. "): "
    .. (#missing == 0 and "OK" or "MISSING " .. table.concat(missing, ", ")))
  return value, #missing == 0
end

local function integer(n, low, high)
  return type(n) == "number" and n == math.floor(n) and n >= low and n <= high
end

local function transfer(fn, count)
  debug("transfer requested=" .. tostring(count))
  local ok, moved, reason = pcall(fn)
  if not ok then
    if interrupted(moved) then error(moved, 0) end
    hold("unknown transfer result: " .. tostring(moved))
  end
  if type(moved) == "boolean" and type(reason) == "number" then moved, reason = reason, nil end
  if moved == nil or moved == false then
    if type(reason) == "string" then
      print("[wait] transfer: " .. reason)
      return 0
    end
    hold("unknown transfer result")
  end
  debug("transfer returned moved=" .. tostring(moved) .. " reason=" .. tostring(reason))
  if type(moved) ~= "number" then hold("unknown transfer result") end
  if moved == nil and type(reason) == "string" then
    print("[wait] transfer: " .. reason)
    return 0
  end
  if not integer(moved, 0, count) then hold("invalid transfer count") end
  return moved
end

local stateFile = cfg.pendingFile or "qgp.state"
local stateDirectory = stateFile:match("^(.*)/[^/]+$")
if stateDirectory and not filesystem.exists(stateDirectory) then stateFile = "qgp.state" end
local function saveState(state)
  debug("save state stage=" .. state.stage .. " index=" .. tostring(state.index))
  local temporary = stateFile .. ".tmp"
  local file = assert(io.open(temporary, "w"), "cannot write " .. stateFile)
  file:write("stage=" .. state.stage .. "\n")
  file:write("index=" .. tostring(state.index or 1) .. "\n")
  for i, d in ipairs(state.doses) do
    file:write(string.format("dose%d=%s|%s|%s|%s|%s|%s|%s\n", i, d.kind, d.name,
      tostring(d.damage or ""), tostring(d.amount), d.plasma, tostring(d.dose), tostring(d.remaining or d.dose)))
  end
  file:close()
  local source = assert(io.open(temporary, "r")); local data = source:read("*a"); source:close()
  local target = assert(io.open(stateFile, "w")); target:write(data); target:close()
  filesystem.remove(temporary)
end

local function loadState()
  local file = io.open(stateFile, "r"); if not file then return nil end
  local values = {}; for line in file:lines() do
    local key, value = line:match("^([%w%d]+)=(.*)$"); if key then values[key] = value end
  end; file:close()
  if values.stage ~= "clear" and values.stage ~= "deliver" then return nil end
  local state = {stage = values.stage, index = tonumber(values.index) or 1, doses = {}}
  for i = 1, 7 do
    local kind, name, damage, amount, plasma, dose, remaining = (values["dose" .. i] or ""):match("([^|]+)|([^|]+)|([^|]*)|([^|]+)|([^|]+)|([^|]+)|([^|]+)")
    if not kind or not tonumber(amount) or not tonumber(dose) or not tonumber(remaining) then return nil end
    state.doses[i] = {kind=kind, name=name, damage=damage ~= "" and tonumber(damage), amount=tonumber(amount), plasma=plasma, dose=tonumber(dose), remaining=tonumber(remaining)}
  end
  debug("loaded state stage=" .. state.stage .. " index=" .. tostring(state.index))
  return state
end

local function stage(name, fn)
  local deadline = computer.uptime() + (cfg.stageTimeoutSeconds or 120)
  print("[step] " .. name)
  local ok, result = pcall(fn, deadline)
  if ok then debug("step completed: " .. name); return result end
  if result == TIMEOUT then print("[timeout] " .. name .. "; state preserved")
  elseif interrupted(result) then error(result, 0)
  else print("[failed] " .. name .. ": " .. tostring(result)) end
end

local function dustPlasma(item)
  local plasma = cfg.dustItems[item.name .. "@" .. tostring(item.damage)]
  for key, value in pairs(item.oreNames or {}) do
    local ore = type(key) == "string" and value == true and key or value
    if type(ore) ~= "string" or ore:match("^dustTiny") or ore:match("^dustSmall")
      or ore:match("^dustPure") or ore:match("^dustImpure") then return nil end
    local found = cfg.dustOres[ore]
    if found then
      if plasma and plasma ~= found then return nil end
      plasma = found
    end
  end
  local label = cfg.dustLabels[item.label]
  if label then
    if plasma and plasma ~= label then return nil end
    plasma = label
  end
  debug("dust mapping " .. tostring(item.name) .. "@" .. tostring(item.damage)
    .. " label=" .. tostring(item.label) .. " -> " .. tostring(plasma))
  return plasma
end

local green, purple, output, redstone
local function network(interface, method)
  return retry(method, function()
    local entries, reason = interface[method]()
    assert(type(entries) == "table", reason or "network read unavailable")
    debug(method .. " returned " .. tostring(#entries) .. " entries")
    for index, entry in ipairs(entries) do
      debug(method .. "[" .. index .. "] name=" .. tostring(entry.name)
        .. " damage=" .. tostring(entry.damage) .. " size=" .. tostring(entry.size)
        .. " amount=" .. tostring(entry.amount) .. " label=" .. tostring(entry.label))
    end
    return entries
  end)
end

local function tanks(tp, side)
  return retry("read fluid buffer", function()
    local entries, reason = tp.getFluidInTank(side)
    assert(type(entries) == "table", reason or "fluid buffer unavailable")
    -- OC builds differ: some return one tank table, others return an array of tanks.
    if entries.name ~= nil or entries.amount ~= nil then
      debug("tank side=" .. tostring(side) .. " name=" .. tostring(entries.name)
        .. " amount=" .. tostring(entries.amount))
      return {entries}
    end
    assert(#entries > 0, reason or "fluid buffer unavailable")
    debug("tank side=" .. tostring(side) .. " count=" .. tostring(#entries))
    return entries
  end)
end

local function items()
  return retry("read Green item buffer", function()
    local entries = {}
    local slots, reason = clear.getInventorySize(cfg.greenSide)
    assert(type(slots) == "number" and slots > 0, reason or "item buffer unavailable")
    for slot = 1, slots do
      local item, why = clear.getStackInSlot(cfg.greenSide, slot)
      assert(not why, why)
      entries[slot] = item or false
    end
    return entries
  end)
end

local function fluidConfig(interface, name, deadline)
  retry("configure fluid interface", function()
    if name then return interface.setFluidInterfaceConfiguration(1, {name = name, amount = 1, size = 1}) end
    return interface.setFluidInterfaceConfiguration(1)
  end, deadline)
end

local function release()
  for slot = 1, 9 do
    retry("clear Green item filter", function() return green.setInterfaceConfiguration(slot) end)
  end
  for slot = 1, 6 do
    retry("clear fluid filters", function()
      return green.setFluidInterfaceConfiguration(slot) and purple.setFluidInterfaceConfiguration(slot)
    end)
  end
end

local function emptyBuffer(tp, side)
  for _, fluid in ipairs(tanks(tp, side)) do if fluid.amount > 0 then return false end end
  return true
end

local function clues()
  local doses, seen = {}, {}
  local function add(kind, sample, amount, plasma)
    if not plasma or seen[plasma] or not integer(amount, 1, kind == "item" and 6 or 63) then return false end
    if kind == "item" and (type(sample.name) ~= "string" or not integer(sample.damage, 0, 2147483647)) then return false end
    seen[plasma] = true
    doses[#doses + 1] = {kind = kind, name = sample.name, damage = sample.damage,
      amount = amount, plasma = plasma, dose = amount * (kind == "item" and 1296 or 1000)}
    debug("clue kind=" .. kind .. " name=" .. tostring(sample.name)
      .. " damage=" .. tostring(sample.damage) .. " amount=" .. tostring(amount)
      .. " plasma=" .. plasma .. " dose=" .. tostring(doses[#doses].dose))
    return true
  end
  for _, item in ipairs(network(green, "getItemsInNetwork")) do
    if (item.size or 0) > 0 and not add("item", item, item.size, dustPlasma(item)) then
      print("[mapping] unmapped/conflicting dust " .. tostring(item.name) .. "@" .. tostring(item.damage)
        .. " label=" .. string.format("%q", item.label or "") .. "; inspect with --materials")
      return nil
    end
  end
  local dustCount = #doses
  for _, fluid in ipairs(network(green, "getFluidsInNetwork")) do
    if (fluid.amount or 0) > 0 and fluid.name ~= cfg.qgpFluid
      and not add("fluid", fluid, fluid.amount, cfg.fluids[fluid.name]) then return nil end
  end
  if #doses ~= 7 or dustCount < 1 then return nil end
  table.sort(doses, function(a, b) return a.plasma < b.plasma end)
  local signature = {}
  for _, d in ipairs(doses) do signature[#signature + 1] = d.kind .. ":" .. d.name .. ":" .. tostring(d.damage) .. ":" .. d.dose end
  return doses, table.concat(signature, "|")
end

local function remainingClue(d)
  local entries = network(green, d.kind == "item" and "getItemsInNetwork" or "getFluidsInNetwork")
  for _, entry in ipairs(entries) do
    if entry.name == d.name and (d.kind ~= "item" or entry.damage == d.damage)
      and (d.kind == "item" and entry.size or entry.amount or 0) > 0 then return true end
  end
  return false
end

local function clearGreen(deadline)
  debug("pulse clear redstone side=" .. tostring(cfg.clearRedstoneSide)
    .. " strength=15 duration=" .. tostring(cfg.clearPulseSeconds or 1))
  retry("pulse Ender IO clear", function()
    local ok, reason = pcall(redstone.setOutput, cfg.clearRedstoneSide, 15)
    if not ok then return nil, reason end
    wait(cfg.clearPulseSeconds or 1)
    ok, reason = pcall(redstone.setOutput, cfg.clearRedstoneSide, 0)
    if not ok then return nil, reason end
    return true
  end, deadline)
  retry("wait for Green Ender IO clear", function()
    for _, item in ipairs(network(green, "getItemsInNetwork")) do
      if (item.size or 0) > 0 then return false end
    end
    for _, fluid in ipairs(network(green, "getFluidsInNetwork")) do
      if fluid.name ~= cfg.qgpFluid and (fluid.amount or 0) > 0 then return false end
    end
    return true
  end, deadline)
end

local function dose(d, deadline)
  retry("return Purple leftovers", function() return emptyBuffer(output, cfg.purpleSide) end, deadline)
  fluidConfig(purple, d.plasma, deadline)
  local remaining = d.remaining or d.dose
  while remaining > 0 do
    local source = retry("read Purple output", function() return tanks(output, cfg.purpleSide)[1] end, deadline)
    if source.amount > 0 and source.name == d.plasma then
      local count = math.min(remaining, source.amount, 16000)
      debug("dose plasma=" .. d.plasma .. " remaining=" .. remaining
        .. " source=" .. source.amount .. " sending=" .. count)
      -- A thrown transfer may already have moved fluid. Never replay it blindly.
      local moved = transfer(function()
        local result, n = output.transferFluid(cfg.purpleSide, cfg.outputSide, count, 0)
        if result == nil then return nil, n end
        return n
      end, count)
      remaining = remaining - moved
      d.remaining = remaining
      if moved == 0 then print("[wait] Purple stock/crafting or Blue capacity"); wait() end
    else
      print("[wait] " .. d.plasma .. " stock/crafting; seen=" .. tostring(source.name)
        .. " amount=" .. tostring(source.amount))
      wait()
    end
  end
  retry("clear Purple fluid filter", function() return fluidConfig(purple, nil, deadline) or true end, deadline)
end

local function run()
  if materialsOnly then
    local supported
    green, supported = proxy(cfg.greenInterface, "Green", {"getItemsInNetwork", "getFluidsInNetwork"})
    if not supported then return end
    local entries, reason = green.getItemsInNetwork()
    assert(type(entries) == "table", reason or "item network read unavailable")
    for _, item in ipairs(entries) do
      if (item.size or 0) > 0 then
        print("[material] " .. tostring(item.name) .. "@" .. tostring(item.damage)
          .. " label=" .. string.format("%q", item.label or "") .. " count=" .. tostring(item.size)
          .. " oreNames=" .. (item.oreNames and "present" or "absent")
          .. " -> " .. (dustPlasma(item) or "UNMAPPED / CONFLICT"))
      end
    end
    entries, reason = green.getFluidsInNetwork()
    assert(type(entries) == "table", reason or "fluid network read unavailable")
    for _, fluid in ipairs(entries) do
      if (fluid.amount or 0) > 0 then
        print("[material] " .. tostring(fluid.name) .. " amount=" .. tostring(fluid.amount)
          .. " -> " .. (fluid.name == cfg.qgpFluid and "QGP product (ignored)" or cfg.fluids[fluid.name] or "UNMAPPED"))
      end
    end
    return
  end
  local devices = {
    {"Green", cfg.greenInterface, {"getItemsInNetwork", "getFluidsInNetwork", "setInterfaceConfiguration", "setFluidInterfaceConfiguration"}},
    {"Purple", cfg.purpleInterface, {"setFluidInterfaceConfiguration"}},
    {"output transposer", cfg.outputTransposer, {"getFluidInTank", "transferFluid"}},
    {"clear Redstone", cfg.clearRedstone, {"setOutput"}}
  }
  local resolved, valid = {}, true
  for index, device in ipairs(devices) do
    debug("binding " .. device[1] .. " address=" .. tostring(device[2]))
    local value, supported = proxy(device[2], device[1], device[3])
    resolved[index], valid = value, supported and valid
  end
  green, purple, output, redstone = table.unpack(resolved, 1, 4)
  if checkOnly then
    print(valid and "API check passed; no filters or transfers changed."
      or "API check failed; check the listed UUIDs, block types and OC integrations.")
    return
  end
  if not valid then hold("missing component methods; run lua main.lua --check") end
  local state = loadState()
  controlsEnabled = true
  release()
  retry("Purple buffer must be empty", function() return emptyBuffer(output, cfg.purpleSide) end)
  print("QGP feeder started; Q to quit. Resource waits have no timeout.")
  while true do
    local previous
    local doses = state and state.doses or stage("detect seven stable QGP clues", function(deadline)
      return retry("seven stable QGP clues (unknown clues are not trashed)", function()
      local found, signature = clues()
      if not found then previous = nil; return nil end
      if signature == previous then return found end
      previous = signature
      end, deadline)
    end)
    if not doses then wait(cfg.retrySeconds) goto continue end
    state = state or {stage = "clear", index = 1, doses = doses}
    debug("cycle has " .. tostring(#state.doses) .. " doses")
    saveState(state)
    if state.stage == "clear" and not stage("clear clues", function(deadline)
      clearGreen(deadline); state.index = 8; saveState(state)
      return true
    end) then goto continue end
    release()
    retry("Green buffers must be empty", function()
      for _, item in ipairs(items()) do if item then return false end end
      return emptyBuffer(clear, cfg.greenSide)
    end)
    retry("captured clues must be gone", function()
      for _, d in ipairs(doses) do if remainingClue(d) then return false end end
      return true
    end)
    state.stage = "deliver"; state.index = 1; saveState(state)
    if not stage("deliver doses", function(deadline)
      for i = state.index, 7 do dose(state.doses[i], deadline); state.index = i + 1; saveState(state) end
      return true
    end) then goto continue end
    retry("Ender IO output buffer empty", function() return emptyBuffer(output, cfg.purpleSide) end)
    filesystem.remove(cfg.pendingFile); state = nil
    print("[done] doses consumed; waiting for the next puzzle")
    ::continue::
  end
end

local ok, err = pcall(run)
if not ok and checkOnly then
  print("[api] check failed: " .. tostring(err))
elseif not ok and not interrupted(err) then
  pcall(hold, tostring(err))
end
-- Clearing filters is safe on exit; never discard Blue contents or a pending marker.
if controlsEnabled and purple then for slot = 1, 6 do pcall(purple.setFluidInterfaceConfiguration, slot) end end
if controlsEnabled and green then
  for slot = 1, 9 do pcall(green.setInterfaceConfiguration, slot) end
  for slot = 1, 6 do pcall(green.setFluidInterfaceConfiguration, slot) end
end
if not checkOnly then print("Stopped. Do not remove a pending marker without reconciling the machine.") end
